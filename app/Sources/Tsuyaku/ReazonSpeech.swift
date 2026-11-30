import CSherpaOnnx
import Foundation

/// ReazonSpeech の日英版（sherpa-onnx の zipformer transducer）で、区切った音声を文字にする。
/// 日本語と英語がまじった発言も1つのモデルで書き起こす。出力に句読点はなく、英語は全部大文字で出るため小文字に直す。
/// モデルはリポジトリのルートの models/reazonspeech/ に置く（準備は app/README.md の「ReazonSpeech の準備」）
actor ReazonSpeechService: SegmentRecognizer {
    static let shared = ReazonSpeechService()
    static let modelDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("models/reazonspeech/sherpa-onnx-zipformer-ja-en-reazonspeech-2025-01-17")
    static let encoder = "encoder-epoch-35-avg-1.int8.onnx"
    static let decoder = "decoder-epoch-35-avg-1.onnx"
    static let joiner = "joiner-epoch-35-avg-1.int8.onnx"
    static let tokens = "tokens.txt"

    nonisolated let name = "ReazonSpeech"
    private let sampleRate: Int32 = 16_000
    /// 区切りの最後の音を取りこぼさないよう、末尾に足す無音の秒数
    private let tailPadding = 0.3
    private var recognizer: OpaquePointer?

    func load() throws {
        if recognizer != nil { return }
        let dir = Self.modelDir
        let files = [Self.encoder, Self.decoder, Self.joiner, Self.tokens]
        let missing = files.filter { !FileManager.default.fileExists(atPath: dir.appendingPathComponent($0).path) }
        guard missing.isEmpty else {
            throw NSError(domain: "Tsuyaku", code: 20, userInfo: [NSLocalizedDescriptionKey:
                "ReazonSpeech のモデルが見つかりません（\(missing.joined(separator: "・"))）。app/README.md の「ReazonSpeech の準備」を参照"])
        }
        let started = Date()
        guard let created = Self.makeRecognizer(dir: dir, sampleRate: sampleRate) else {
            throw NSError(domain: "Tsuyaku", code: 21, userInfo: [NSLocalizedDescriptionKey: "ReazonSpeech のモデルを読み込めません"])
        }
        recognizer = created
        DebugTrace.log(String(format: "ReazonSpeech：読み込み完了（%.1f秒）", Date().timeIntervalSince(started)))
    }

    func transcribe(_ samples: [Float], language: String) -> String {
        guard let recognizer, !samples.isEmpty else { return "" }
        let started = Date()
        let padded = samples + [Float](repeating: 0, count: Int(tailPadding * Double(sampleRate)))
        guard let stream = SherpaOnnxCreateOfflineStream(recognizer) else { return "" }
        defer { SherpaOnnxDestroyOfflineStream(stream) }
        padded.withUnsafeBufferPointer { buffer in
            SherpaOnnxAcceptWaveformOffline(stream, sampleRate, buffer.baseAddress, Int32(buffer.count))
        }
        SherpaOnnxDecodeOfflineStream(recognizer, stream)
        guard let result = SherpaOnnxGetOfflineStreamResult(stream) else { return "" }
        defer { SherpaOnnxDestroyOfflineRecognizerResult(result) }
        let raw = result.pointee.text.map { String(cString: $0) } ?? ""
        let text = Self.tidy(raw)
        DebugTrace.detail(String(format: "ReazonSpeech：完了（%.1f秒分を %.2f秒で処理、%d文字）",
                                 Double(samples.count) / Double(sampleRate), Date().timeIntervalSince(started), text.count))
        return text
    }

    /// 全部大文字で出る英語を小文字に直す（読みやすくし、翻訳で英語が訳されずに残るのを防ぐ）。一人称の I は大文字に戻す
    static func tidy(_ raw: String) -> String {
        let lowered = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lowered.split(separator: " ", omittingEmptySubsequences: false).map { word -> String in
            if word == "i" || word.hasPrefix("i'") { return "I" + word.dropFirst() }
            return String(word)
        }.joined(separator: " ")
    }

    /// 設定に渡す文字列は、作り終えるまで生きている必要があるため、strdup で複製してから渡し、最後に解放する
    private static func makeRecognizer(dir: URL, sampleRate: Int32) -> OpaquePointer? {
        var owned: [UnsafeMutablePointer<CChar>] = []
        defer { owned.forEach { free($0) } }
        func cString(_ value: String) -> UnsafePointer<CChar> {
            let copy = strdup(value)!
            owned.append(copy)
            return UnsafePointer(copy)
        }

        var config = SherpaOnnxOfflineRecognizerConfig()
        config.feat_config.sample_rate = sampleRate
        config.feat_config.feature_dim = 80
        config.model_config.transducer.encoder = cString(dir.appendingPathComponent(encoder).path)
        config.model_config.transducer.decoder = cString(dir.appendingPathComponent(decoder).path)
        config.model_config.transducer.joiner = cString(dir.appendingPathComponent(joiner).path)
        config.model_config.tokens = cString(dir.appendingPathComponent(tokens).path)
        config.model_config.num_threads = 2
        config.model_config.provider = cString("cpu")
        config.decoding_method = cString("greedy_search")
        return SherpaOnnxCreateOfflineRecognizer(&config)
    }
}
