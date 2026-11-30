import AVFoundation
import XCTest
@testable import Tsuyaku

final class ReazonSpeechTidyTests: XCTestCase {
    func testLowercasesUppercaseEnglishAndKeepsJapanese() {
        XCTAssertEqual(ReazonSpeechService.tidy("JUST STOP THE SERVER ひどいなすごく"), "just stop the server ひどいなすごく")
    }

    func testCapitalizesFirstPersonI() {
        XCTAssertEqual(ReazonSpeechService.tidy("I DON'T KNOW I'M NOT SURE"), "I don't know I'm not sure")
    }

    func testTrimsSurroundingWhitespace() {
        XCTAssertEqual(ReazonSpeechService.tidy("  これはテストです \n"), "これはテストです")
    }
}

/// モデル（app/fetch-reazonspeech-model.sh で取得）と見本の音声があるときだけ動く
final class ReazonSpeechTranscribeTests: XCTestCase {
    private var samplesDir: URL { ReazonSpeechService.modelDir.appendingPathComponent("test_wavs") }

    override func setUp() async throws {
        let model = ReazonSpeechService.modelDir.appendingPathComponent(ReazonSpeechService.encoder)
        guard FileManager.default.fileExists(atPath: model.path) else {
            throw XCTSkip("ReazonSpeech のモデルがないため飛ばす")
        }
        try await ReazonSpeechService.shared.load()
    }

    func testJapaneseSample() async throws {
        let text = try await transcribe("test_ja_2.wav")
        XCTAssertTrue(text.contains("日本語"), text)
        XCTAssertTrue(text.contains("聞き取れて"), text)
    }

    func testEnglishSample() async throws {
        let text = try await transcribe("test_en_1.wav")
        XCTAssertTrue(text.contains("transformer"), text)
        XCTAssertEqual(text, ReazonSpeechService.tidy(text.uppercased()), "英語が小文字に直っていない：\(text)")
    }

    /// 日英がまじった16秒の音声は、まとめて渡すとほとんど書き起こされない（公式の Python 版でも同じ）。
    /// アプリは息継ぎで数秒ずつに区切って渡すため、4秒ずつに切って確かめる
    func testMixedSampleInShortSegments() async throws {
        let text = try await transcribe("test_ja_en.wav", segmentSeconds: 4)
        XCTAssertTrue(text.contains("stop"), text)
        XCTAssertTrue(text.contains("ありがとう"), text)
    }

    /// 見本の音声を 16kHz・1ch にそろえて文字にし、かかった時間を表示する。segmentSeconds を渡すと、その秒数ずつ切って文字にする
    private func transcribe(_ name: String, segmentSeconds: Int? = nil) async throws -> String {
        let samples = try loadSamples(samplesDir.appendingPathComponent(name))
        let size = segmentSeconds.map { $0 * 16_000 } ?? samples.count
        let started = Date()
        var parts: [String] = []
        for start in stride(from: 0, to: samples.count, by: size) {
            let segment = Array(samples[start..<min(start + size, samples.count)])
            parts.append(await ReazonSpeechService.shared.transcribe(segment, language: "ja"))
        }
        let text = parts.joined(separator: " | ")
        let seconds = Double(samples.count) / 16_000
        let elapsed = Date().timeIntervalSince(started)
        print(String(format: "[ReazonSpeech] %@：%.1f秒分を %.2f秒で処理（実時間の %.3f 倍）→ %@", name, seconds, elapsed, elapsed / seconds, text))
        return text
    }

    private func loadSamples(_ url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else {
            throw XCTSkip("音声を読めない：\(url.lastPathComponent)")
        }
        try file.read(into: buffer)
        // ファイル全体を1回で渡すため、変換の内部に残った音も最後まで出し切る（endOfStream まで繰り返す）
        let outputFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!
        guard let converter = AVAudioConverter(from: buffer.format, to: outputFormat) else {
            throw XCTSkip("形式を変換できない：\(url.lastPathComponent)")
        }
        var samples: [Float] = []
        var supplied = false
        while true {
            let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: 16_000)!
            var error: NSError?
            let status = converter.convert(to: output, error: &error) { _, inputStatus in
                if supplied {
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                supplied = true
                inputStatus.pointee = .haveData
                return buffer
            }
            if let data = output.floatChannelData?[0] {
                samples += UnsafeBufferPointer(start: data, count: Int(output.frameLength))
            }
            if status == .endOfStream || status == .error || output.frameLength == 0 { break }
        }
        return samples
    }
}
