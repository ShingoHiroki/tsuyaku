import HaasCoreML
import XCTest
@testable import Tsuyaku

final class HaasModelFilesTests: XCTestCase {
    /// フォルダーだけあって中の重みがない状態も、見つけられる
    func testListsOnlyFilesThatAreMissing() throws {
        let weight = "encoder.mlpackage/Data/com.apple.CoreML/weights/weight.bin"
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        for name in HaasService.requiredFiles where name != weight {
            let file = dir.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: file)
        }
        XCTAssertEqual(HaasService.missingFiles(in: dir), [weight])
    }
}

final class RemoteEngineWarningTests: XCTestCase {
    @MainActor
    func testWarnsOnlyWhenHaasIsUsedForEnglishSpeaker() {
        let model = SessionModel()
        model.remoteEngine = .haas
        model.remoteLocale = "en-US"
        XCTAssertNotNil(model.remoteEngineWarning)
        model.remoteLocale = "ja-JP"
        XCTAssertNil(model.remoteEngineWarning)
        model.remoteEngine = .whisper
        model.remoteLocale = "en-US"
        XCTAssertNil(model.remoteEngineWarning)
    }
}

/// モデル（app/fetch-haas-model.sh で取得）と、見本の音声（app/fetch-reazonspeech-model.sh で取得）があるときだけ動く
final class HaasTranscribeTests: XCTestCase {
    private let samplesDir = ReazonSpeechService.modelDir.appendingPathComponent("test_wavs")

    override func setUp() async throws {
        guard HaasService.missingFiles(in: HaasService.modelDir).isEmpty else {
            throw XCTSkip("Haas のモデルがないため飛ばす")
        }
        guard FileManager.default.fileExists(atPath: samplesDir.path) else {
            throw XCTSkip("見本の音声がないため飛ばす")
        }
        try await HaasService.shared.load()
    }

    func testJapaneseSample() async throws {
        let text = try await transcribe("test_ja_2.wav")
        XCTAssertTrue(text.contains("日本語"), text)
        XCTAssertTrue(text.contains("聞き取れて"), text)
    }

    /// 相手側と自分側から同時に呼ばれても、1件ずつ処理して結果が混ざらない
    func testConcurrentCallsReturnTheSameTextAsSequentialCalls() async throws {
        let first = try loadAudio(url: samplesDir.appendingPathComponent("test_ja_2.wav"))
        let second = Array(first.prefix(first.count / 2))
        let expected = [
            try await HaasService.shared.transcribe(first, language: "ja"),
            try await HaasService.shared.transcribe(second, language: "ja"),
        ]
        XCTAssertNotEqual(expected[0], expected[1])
        async let a = HaasService.shared.transcribe(first, language: "ja")
        async let b = HaasService.shared.transcribe(second, language: "ja")
        let actual = try await [a, b]
        XCTAssertEqual(actual, expected)
    }

    func testEmptyAudioReturnsEmptyText() async throws {
        let text = try await HaasService.shared.transcribe([], language: "ja")
        XCTAssertEqual(text, "")
    }

    /// 見本の音声を文字にし、かかった時間を表示する
    private func transcribe(_ name: String) async throws -> String {
        let samples = try loadAudio(url: samplesDir.appendingPathComponent(name))
        let started = Date()
        let text = try await HaasService.shared.transcribe(samples, language: "ja")
        let seconds = Double(samples.count) / 16_000
        let elapsed = Date().timeIntervalSince(started)
        print(String(format: "[Haas] %@：%.1f秒分を %.2f秒で処理（実時間の %.3f 倍）→ %@", name, seconds, elapsed, elapsed / seconds, text))
        return text
    }
}
