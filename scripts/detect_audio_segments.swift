#!/usr/bin/env swift
// detect_audio_segments.swift
// Uses native macOS AVFoundation to measure exact duration and speech bursts
// (silence-delimited intervals) in an MP3/M4A/WAV audio file, outputting JSON.
//
// Usage:
//   swift scripts/detect_audio_segments.swift --audio "data/audios/a1/01 Traccia 1.mp3"

import AVFoundation
import Foundation

struct SpeechSegment: Codable {
    let index: Int
    let startSec: Double
    let endSec: Double
    let durationSec: Double
}

struct AudioAnalysis: Codable {
    let filePath: String
    let durationSec: Double
    let sampleRate: Double
    let thresholdDb: Double
    let minSilenceSec: Double
    let segments: [SpeechSegment]
}

func fail(_ msg: String) -> Never {
    fputs("ERROR: \(msg)\n", stderr)
    exit(1)
}

var audioPath = ""
var thresholdDb: Double = -36.0
var minSilenceSec: Double = 0.45
var minSpeechSec: Double = 0.12
var padSec: Double = 0.10

let args = Array(CommandLine.arguments.dropFirst())
var i = 0
while i < args.count {
    switch args[i] {
    case "--audio":
        i += 1
        guard i < args.count else { fail("Missing value for --audio") }
        audioPath = args[i]
    case "--threshold-db":
        i += 1
        guard i < args.count, let v = Double(args[i]) else { fail("Invalid --threshold-db") }
        thresholdDb = v
    case "--min-silence":
        i += 1
        guard i < args.count, let v = Double(args[i]) else { fail("Invalid --min-silence") }
        minSilenceSec = v
    case "--pad":
        i += 1
        guard i < args.count, let v = Double(args[i]) else { fail("Invalid --pad") }
        padSec = v
    default:
        fail("Unknown arg: \(args[i])")
    }
    i += 1
}

guard !audioPath.isEmpty else { fail("--audio is required") }
let url = URL(fileURLWithPath: audioPath)
guard FileManager.default.fileExists(atPath: url.path) else { fail("File not found: \(url.path)") }

let file = try AVAudioFile(forReading: url)
let format = file.processingFormat
let sampleRate = format.sampleRate
let totalFrames = AVAudioFrameCount(file.length)
let durationSec = Double(file.length) / sampleRate

guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: totalFrames) else {
    fail("Failed to allocate PCM buffer")
}
try file.read(into: buffer)

let frameLength = Int(buffer.frameLength)
let channels = Int(format.channelCount)
guard let channelData = buffer.floatChannelData, frameLength > 0 else {
    fail("Empty PCM data")
}

// Compute RMS in 20ms windows
let windowSec = 0.02
let windowFrames = max(1, Int((sampleRate * windowSec).rounded()))
let numWindows = (frameLength + windowFrames - 1) / windowFrames
let thresholdAmp = pow(10.0, thresholdDb / 20.0)

var isSpeech = [Bool](repeating: false, count: numWindows)
for w in 0..<numWindows {
    let start = w * windowFrames
    let end = min(frameLength, start + windowFrames)
    var sumSq: Double = 0.0
    var count = 0
    for c in 0..<channels {
        let ptr = channelData[c]
        for f in start..<end {
            let s = Double(ptr[f])
            sumSq += s * s
        }
        count += (end - start)
    }
    let rms = count > 0 ? sqrt(sumSq / Double(count)) : 0.0
    isSpeech[w] = rms >= thresholdAmp
}

// Bridge brief silence gaps shorter than minSilenceSec
let maxBridgeWindows = Int((minSilenceSec / windowSec).rounded())
var wIdx = 0
while wIdx < numWindows {
    if !isSpeech[wIdx] {
        let gapStart = wIdx
        while wIdx < numWindows && !isSpeech[wIdx] { wIdx += 1 }
        let gapLen = wIdx - gapStart
        if gapStart > 0 && wIdx < numWindows && gapLen < maxBridgeWindows {
            for k in gapStart..<wIdx { isSpeech[k] = true }
        }
    } else {
        wIdx += 1
    }
}

// Collect contiguous speech segments
var rawSegments: [(Double, Double)] = []
wIdx = 0
while wIdx < numWindows {
    if isSpeech[wIdx] {
        let segStart = wIdx
        while wIdx < numWindows && isSpeech[wIdx] { wIdx += 1 }
        let s = max(0.0, Double(segStart) * windowSec - padSec)
        let e = min(durationSec, Double(wIdx) * windowSec + padSec)
        if e - s >= minSpeechSec {
            rawSegments.append((s, e))
        }
    } else {
        wIdx += 1
    }
}

// Merge any segments that overlapped after padding
var merged: [(Double, Double)] = []
for seg in rawSegments {
    if let last = merged.last, seg.0 <= last.1 {
        merged[merged.count - 1] = (last.0, max(last.1, seg.1))
    } else {
        merged.append(seg)
    }
}

func round2(_ x: Double) -> Double {
    (x * 100.0).rounded() / 100.0
}

let segments = merged.enumerated().map { idx, seg in
    SpeechSegment(
        index: idx,
        startSec: round2(seg.0),
        endSec: round2(seg.1),
        durationSec: round2(seg.1 - seg.0)
    )
}

let output = AudioAnalysis(
    filePath: audioPath,
    durationSec: round2(durationSec),
    sampleRate: sampleRate,
    thresholdDb: thresholdDb,
    minSilenceSec: minSilenceSec,
    segments: segments
)

let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
let data = try encoder.encode(output)
FileHandle.standardOutput.write(data)
FileHandle.standardOutput.write("\n".data(using: .utf8)!)
