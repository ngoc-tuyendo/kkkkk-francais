#!/usr/bin/env swift
// extract_pdf_columns.swift
// Extracts full text lines from a 1-column or 2-column PDF in exact visual reading order
// (left column top-to-bottom, then right column top-to-bottom per page) using native macOS PDFKit.
//
// Usage:
//   swift scripts/extract_pdf_columns.swift --pdf "books/Grammaire active A1 answer key.pdf"

import Foundation
import PDFKit

struct PageLinesOutput: Codable {
    let page: Int
    let lines: [String]
}

struct PDFTextOutput: Codable {
    let pdfPath: String
    let totalPages: Int
    let pages: [PageLinesOutput]
}

func fail(_ msg: String) -> Never {
    fputs("ERROR: \(msg)\n", stderr)
    exit(1)
}

var pdfPath = ""
var singleColumn = false

var idx = 1
let args = CommandLine.arguments
while idx < args.count {
    switch args[idx] {
    case "--pdf":
        idx += 1
        guard idx < args.count else { fail("Missing value for --pdf") }
        pdfPath = args[idx]
    case "--single-column":
        singleColumn = true
    default:
        fail("Unknown argument: \(args[idx])")
    }
    idx += 1
}

guard !pdfPath.isEmpty else { fail("Provide --pdf <path>") }
let url = URL(fileURLWithPath: pdfPath)
guard let doc = PDFDocument(url: url) else { fail("Could not open PDF: \(pdfPath)") }

var pagesOut: [PageLinesOutput] = []
pagesOut.reserveCapacity(doc.pageCount)

for pIdx in 0..<doc.pageCount {
    guard let page = doc.page(at: pIdx) else { continue }
    let bounds = page.bounds(for: .mediaBox)
    guard let fullSel = page.selection(for: bounds) else {
        pagesOut.append(PageLinesOutput(page: pIdx + 1, lines: []))
        continue
    }

    let lineSels = fullSel.selectionsByLine()
    struct PositionedLine {
        let col: Int
        let y: CGFloat
        let x: CGFloat
        let text: String
    }

    let positioned: [PositionedLine] = lineSels.compactMap { sel in
        let raw = (sel.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        let r = sel.bounds(for: page)
        let col: Int
        if singleColumn {
            col = 0
        } else {
            col = r.minX < bounds.midX - 10 ? 0 : 1
        }
        return PositionedLine(col: col, y: r.midY, x: r.minX, text: raw)
    }.sorted { lhs, rhs in
        if lhs.col != rhs.col { return lhs.col < rhs.col }
        if abs(lhs.y - rhs.y) > 2.0 { return lhs.y > rhs.y }
        return lhs.x < rhs.x
    }

    pagesOut.append(PageLinesOutput(page: pIdx + 1, lines: positioned.map(\.text)))
}

let out = PDFTextOutput(pdfPath: pdfPath, totalPages: doc.pageCount, pages: pagesOut)
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted]
if let data = try? encoder.encode(out), let str = String(data: data, encoding: .utf8) {
    print(str)
} else {
    fail("Failed to encode JSON")
}
