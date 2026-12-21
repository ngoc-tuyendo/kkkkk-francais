#!/usr/bin/env swift
// render_pdf_pages.swift
// Renders PDF pages to PNG/JPEG images using native macOS PDFKit + CoreGraphics
// and extracts any embedded text layer + metadata into a manifest.json.
//
// Usage:
//   swift scripts/render_pdf_pages.swift \
//     --pdf "books/Grammaire active A1.pdf" \
//     --out "build/rendered/a1" \
//     --pages "all" \
//     --dpi 200 \
//     --extract-text

import AppKit
import CoreGraphics
import Foundation
import PDFKit

struct CLIOptions {
    var pdfPath: String = ""
    var outDir: String = ""
    var pagesSpec: String = "all"
    var dpi: CGFloat = 200.0
    var format: String = "png" // png | jpg
    var jpegQuality: Double = 0.90
    var extractText: Bool = true
    var force: Bool = false
    var infoOnly: Bool = false
}

struct PageRecord: Codable {
    let pdfPage: Int
    let widthPt: Int
    let heightPt: Int
    let pixelWidth: Int
    let pixelHeight: Int
    let hasTextLayer: Bool
    let textLength: Int
    let imagePath: String?
    let textPath: String?
}

struct RenderManifest: Codable {
    let pdfPath: String
    let pdfFileName: String
    let totalPages: Int
    let renderedPagesCount: Int
    let dpi: Int
    let format: String
    let generatedAt: String
    let pages: [PageRecord]
}

func printUsage() {
    let usage = """
    Usage:
      swift scripts/render_pdf_pages.swift --pdf <path> --out <dir> [options]

    Options:
      --pdf <path>        Path to source PDF (required)
      --out <dir>         Output directory for rendered images & manifest.json (required unless --info-only)
      --pages <spec>      Pages to render: 'all' (default) or comma/range list e.g. '3-9,16-22,92-95' (1-based PDF pages)
      --dpi <number>      Render resolution in DPI (default: 200)
      --format <png|jpg>  Image format (default: png)
      --no-text           Skip writing per-page extracted text files
      --force             Re-render pages even if output image already exists
      --info-only         Print PDF metadata & text-layer summary without rendering images
      -h, --help          Show this help
    """
    print(usage)
}

func parseArgs() -> CLIOptions {
    var opts = CLIOptions()
    let args = Array(CommandLine.arguments.dropFirst())
    var i = 0
    while i < args.count {
        let arg = args[i]
        switch arg {
        case "-h", "--help":
            printUsage()
            exit(0)
        case "--pdf":
            i += 1
            guard i < args.count else { fail("Missing value for --pdf") }
            opts.pdfPath = args[i]
        case "--out":
            i += 1
            guard i < args.count else { fail("Missing value for --out") }
            opts.outDir = args[i]
        case "--pages":
            i += 1
            guard i < args.count else { fail("Missing value for --pages") }
            opts.pagesSpec = args[i]
        case "--dpi":
            i += 1
            guard i < args.count, let val = Double(args[i]), val >= 72, val <= 600 else {
                fail("Invalid --dpi value (expected 72..600)")
            }
            opts.dpi = CGFloat(val)
        case "--format":
            i += 1
            guard i < args.count else { fail("Missing value for --format") }
            let fmt = args[i].lowercased()
            guard fmt == "png" || fmt == "jpg" || fmt == "jpeg" else {
                fail("Invalid --format '\(fmt)' (expected png or jpg)")
            }
            opts.format = (fmt == "jpeg") ? "jpg" : fmt
        case "--no-text":
            opts.extractText = false
        case "--force":
            opts.force = true
        case "--info-only":
            opts.infoOnly = true
        default:
            fail("Unknown argument: \(arg)")
        }
        i += 1
    }

    if opts.pdfPath.isEmpty {
        printUsage()
        fail("--pdf is required")
    }
    if !opts.infoOnly && opts.outDir.isEmpty {
        printUsage()
        fail("--out is required unless --info-only is set")
    }
    return opts
}

func fail(_ message: String) -> Never {
    fputs("ERROR: \(message)\n", stderr)
    exit(1)
}

func parsePageSpec(_ spec: String, totalPages: Int) -> [Int] {
    let trimmed = spec.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if trimmed.isEmpty || trimmed == "all" {
        return Array(1...totalPages)
    }

    var selected = Set<Int>()
    for token in trimmed.split(separator: ",") {
        let part = token.trimmingCharacters(in: .whitespaces)
        if part.contains("-") {
            let bounds = part.split(separator: "-", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
            guard bounds.count == 2, let start = Int(bounds[0]), let end = Int(bounds[1]), start <= end else {
                fail("Invalid page range '\(part)'")
            }
            for p in max(1, start)...min(totalPages, end) {
                selected.insert(p)
            }
        } else {
            guard let p = Int(part) else {
                fail("Invalid page number '\(part)'")
            }
            if p >= 1 && p <= totalPages {
                selected.insert(p)
            } else {
                fputs("WARN: Page \(p) is outside 1...\(totalPages), skipping.\n", stderr)
            }
        }
    }
    return selected.sorted()
}

func renderPageToImageData(page: PDFPage, dpi: CGFloat, format: String, jpegQuality: Double) -> (Data, Int, Int)? {
    let mediaBox = page.bounds(for: .mediaBox)
    let scale = dpi / 72.0
    let pixelWidth = max(1, Int((mediaBox.width * scale).rounded()))
    let pixelHeight = max(1, Int((mediaBox.height * scale).rounded()))

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

    guard let ctx = CGContext(
        data: nil,
        width: pixelWidth,
        height: pixelHeight,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else {
        return nil
    }

    // White paper background so scanned/transparent layers render crisply
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0))
    ctx.fill(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))

    ctx.interpolationQuality = .high
    ctx.scaleBy(x: scale, y: scale)
    ctx.translateBy(x: -mediaBox.origin.x, y: -mediaBox.origin.y)

    page.draw(with: .mediaBox, to: ctx)

    guard let cgImage = ctx.makeImage() else {
        return nil
    }

    let rep = NSBitmapImageRep(cgImage: cgImage)
    let data: Data?
    if format == "jpg" {
        data = rep.representation(using: .jpeg, properties: [.compressionFactor: jpegQuality])
    } else {
        data = rep.representation(using: .png, properties: [:])
    }

    guard let encoded = data else { return nil }
    return (encoded, pixelWidth, pixelHeight)
}

// MARK: - Main

let opts = parseArgs()
let pdfURL = URL(fileURLWithPath: opts.pdfPath).standardizedFileURL
guard FileManager.default.fileExists(atPath: pdfURL.path) else {
    fail("PDF file not found: \(pdfURL.path)")
}
guard let document = PDFDocument(url: pdfURL) else {
    fail("PDFKit failed to open PDF: \(pdfURL.path)")
}

let totalPages = document.pageCount
guard totalPages > 0 else {
    fail("PDF has 0 pages: \(pdfURL.path)")
}

let targetPages = parsePageSpec(opts.pagesSpec, totalPages: totalPages)

if opts.infoOnly {
    var textPages: [Int] = []
    var scanPages: [Int] = []
    for p in 1...totalPages {
        let txt = document.page(at: p - 1)?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if txt.count > 20 {
            textPages.append(p)
        } else {
            scanPages.append(p)
        }
    }
    print("PDF: \(pdfURL.lastPathComponent)")
    print("Total pages: \(totalPages)")
    print("Pages with embedded text (>20 chars): \(textPages.count) (first=\(textPages.first ?? 0), last=\(textPages.last ?? 0))")
    print("Image-only scan pages: \(scanPages.count) (first=\(scanPages.first ?? 0), last=\(scanPages.last ?? 0))")
    exit(0)
}

let outURL = URL(fileURLWithPath: opts.outDir).standardizedFileURL
let pagesDir = outURL.appendingPathComponent("pages", isDirectory: true)
let textDir = outURL.appendingPathComponent("text", isDirectory: true)

let fm = FileManager.default
try fm.createDirectory(at: pagesDir, withIntermediateDirectories: true)
if opts.extractText {
    try fm.createDirectory(at: textDir, withIntermediateDirectories: true)
}

// Merge with any existing manifest so partial page batches preserve previously rendered entries
let manifestURL = outURL.appendingPathComponent("manifest.json")
var existingByPage: [Int: PageRecord] = [:]
if let existingData = try? Data(contentsOf: manifestURL),
   let existingManifest = try? JSONDecoder().decode(RenderManifest.self, from: existingData) {
    for rec in existingManifest.pages {
        existingByPage[rec.pdfPage] = rec
    }
}

let targetSet = Set(targetPages)
var renderedNow = 0
var skippedCached = 0

print("Rendering \(targetPages.count)/\(totalPages) pages from '\(pdfURL.lastPathComponent)' at \(Int(opts.dpi)) DPI (\(opts.format))...")

for pageNum in targetPages {
    autoreleasepool {
        guard let page = document.page(at: pageNum - 1) else {
            fputs("WARN: Could not load page \(pageNum)\n", stderr)
            return
        }

        let bounds = page.bounds(for: .mediaBox)
        let rawText = page.string ?? ""
        let trimmedText = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasText = trimmedText.count > 20

        let padded = String(format: "%03d", pageNum)
        let imgRelPath = "pages/page_\(padded).\(opts.format)"
        let imgURL = outURL.appendingPathComponent(imgRelPath)

        var textRelPath: String? = nil
        if opts.extractText && hasText {
            let rel = "text/page_\(padded).txt"
            let tURL = outURL.appendingPathComponent(rel)
            try? rawText.write(to: tURL, atomically: true, encoding: .utf8)
            textRelPath = rel
        }

        let expectedScale = opts.dpi / 72.0
        var pxW = max(1, Int((bounds.width * expectedScale).rounded()))
        var pxH = max(1, Int((bounds.height * expectedScale).rounded()))

        if !opts.force && fm.fileExists(atPath: imgURL.path) {
            if let prev = existingByPage[pageNum] {
                pxW = prev.pixelWidth
                pxH = prev.pixelHeight
            }
            skippedCached += 1
        } else {
            guard let (imgData, w, h) = renderPageToImageData(
                page: page,
                dpi: opts.dpi,
                format: opts.format,
                jpegQuality: opts.jpegQuality
            ) else {
                fail("Failed to render page \(pageNum)")
            }
            do {
                try imgData.write(to: imgURL, options: .atomic)
            } catch {
                fail("Failed to write \(imgURL.path): \(error)")
            }
            pxW = w
            pxH = h
            renderedNow += 1
        }

        existingByPage[pageNum] = PageRecord(
            pdfPage: pageNum,
            widthPt: Int(bounds.width.rounded()),
            heightPt: Int(bounds.height.rounded()),
            pixelWidth: pxW,
            pixelHeight: pxH,
            hasTextLayer: hasText,
            textLength: trimmedText.count,
            imagePath: imgRelPath,
            textPath: textRelPath
        )

        if targetSet.count >= 20 && (renderedNow + skippedCached) % 10 == 0 {
            print("  Progress: \(renderedNow + skippedCached)/\(targetSet.count) pages...")
        }
    }
}

let allRecords = existingByPage.values.sorted { $0.pdfPage < $1.pdfPage }
let iso = ISO8601DateFormatter().string(from: Date())
let manifest = RenderManifest(
    pdfPath: opts.pdfPath,
    pdfFileName: pdfURL.lastPathComponent,
    totalPages: totalPages,
    renderedPagesCount: allRecords.count,
    dpi: Int(opts.dpi),
    format: opts.format,
    generatedAt: iso,
    pages: allRecords
)

let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
let manifestData = try encoder.encode(manifest)
try manifestData.write(to: manifestURL, options: .atomic)

print("Done! Rendered \(renderedNow) new page(s), reused \(skippedCached) cached page(s).")
print("Manifest written to: \(manifestURL.path)")
