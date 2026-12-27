import CoreML
import Foundation
import HaasCoreML

/// Haas-ja-v1.5（日本語用の音声認識モデル）の Core ML 版で、区切った音声を文字にする。句読点つきで出る。
/// モデルはリポジトリのルートの models/haas/ に置く（準備は app/README.md の「Haas の準備」）
actor HaasService: SegmentRecognizer {
    static let shared = HaasService()
    static let modelDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("models/haas/Haas-ja-v1.5-int8")
    static let requiredFiles = [
        "config.json", "decoder.bin",
        "encoder.mlpackage/Manifest.json",
        "encoder.mlpackage/Data/com.apple.CoreML/model.mlmodel",
        "encoder.mlpackage/Data/com.apple.CoreML/weights/weight.bin",
        "mel_filterbank.f32", "mel_window.f32", "tokenizer.json", "vocab.json",
    ]
    /// 「えー」などのつなぎ言葉と言い直しを除いて書き出す（字幕と翻訳を読みやすくするため）
    static let mode = "intended"
    /// アプリが渡す区切りの最大の長さ（秒）。これが入る大きさの入力枠までを、準備の段階で読み込む
    private static let longestSegment = 12.0

    nonisolated let name = "Haas"
    /// M1 では、Neural Engine 用の変換に失敗して読み込めない。GPU は、翻訳の PLaMo と取り合ううえ、CPU より遅くメモリも多く使う
    private static let computeUnits = MLComputeUnits.cpuOnly
    private var transcriber: HaasTranscriber?
    /// 直前に受け付けた処理。HaasTranscriber は同時に使えず、actor は await の間に次の呼び出しを受け付けるため、これを待ってから始める
    private var tail: Task<Void, Never>?

    func load() async throws {
        if transcriber != nil { return }
        let missing = Self.missingFiles(in: Self.modelDir)
        guard missing.isEmpty else {
            throw Self.error(30, "Haas のモデルが見つかりません（\(missing.joined(separator: "・"))）。app/README.md の「Haas の準備」を参照")
        }
        let started = Date()
        DebugTrace.log("Haas：読み込み中")
        do {
            let loaded = try await HaasTranscriber.load(directory: Self.modelDir, computeUnits: Self.computeUnits)
            try await loaded.prepare(windows: Self.windowsToPrepare(loaded.config))
            transcriber = loaded
        } catch {
            // HaasError は localizedDescription に中身が出ないため、説明を取り出して渡す
            throw Self.error(31, "Haas のモデルを読み込めません（\(error)）。app/fetch-haas-model.sh を実行すると、壊れたファイルを取り直します")
        }
        DebugTrace.log(String(format: "Haas：読み込み完了（%.1f秒）", Date().timeIntervalSince(started)))
    }

    /// 日本語用のモデルのため、language は使わない
    func transcribe(_ samples: [Float], language: String) async throws -> String {
        guard let transcriber, !samples.isEmpty else { return "" }
        let previous = tail
        let job = Task { () throws -> String in
            await previous?.value
            let started = Date()
            let text = try await transcriber.transcribe(samples, mode: Self.mode).trimmingCharacters(in: .whitespacesAndNewlines)
            DebugTrace.detail(String(format: "Haas：完了（%.1f秒分を %.2f秒で処理、%d文字）",
                                     Double(samples.count) / 16_000, Date().timeIntervalSince(started), text.count))
            return text
        }
        tail = Task { _ = try? await job.value }
        do {
            return try await job.value
        } catch {
            DebugTrace.log("Haas：失敗（\(error)）")
            throw error
        }
    }

    static func missingFiles(in directory: URL) -> [String] {
        requiredFiles.filter { !FileManager.default.fileExists(atPath: directory.appendingPathComponent($0).path) }
    }

    /// 最大の長さの区切りが入る入力枠まで。それより大きい枠は、メモリを使うだけなので読み込まない
    private static func windowsToPrepare(_ config: ModelConfig) -> [Int] {
        let frames = Int(longestSegment * Double(config.sampleRate) / Double(config.mel.hop))
        guard let largest = config.windows.first(where: { $0 > frames }) else { return config.windows }
        return config.windows.filter { $0 <= largest }
    }

    private static func error(_ code: Int, _ message: String) -> NSError {
        NSError(domain: "Tsuyaku", code: code, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
