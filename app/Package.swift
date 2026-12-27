// swift-tools-version: 6.2
import PackageDescription

/// sherpa-onnx の静的ライブラリの置き場所（app/fetch-sherpa-onnx.sh が取得する）
let sherpaLibDir = Context.packageDirectory + "/../vendor/sherpa-onnx/lib"

let package = Package(
    name: "Tsuyaku",
    platforms: [.macOS(.v26)],
    dependencies: [
        // 版は固定する（動作を確かめた版）
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", exact: "1.1.1"),
        // Haas を動かす公式のパッケージ（app/fetch-haas-coreml.sh が取得する）
        .package(path: "../vendor/haas-coreml"),
    ],
    targets: [
        .systemLibrary(name: "CSherpaOnnx", path: "Sources/CSherpaOnnx"),
        .executableTarget(
            name: "Tsuyaku",
            dependencies: [
                .product(name: "WhisperKit", package: "WhisperKit"),
                .product(name: "HaasCoreML", package: "haas-coreml"),
                "CSherpaOnnx",
            ],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .unsafeFlags(["-L", sherpaLibDir]),
                .linkedLibrary("sherpa-onnx-c-api"),
                .linkedLibrary("sherpa-onnx-core"),
                .linkedLibrary("sherpa-onnx-fstfar"),
                .linkedLibrary("sherpa-onnx-fst"),
                .linkedLibrary("sherpa-onnx-kaldifst-core"),
                .linkedLibrary("kaldi-decoder-core"),
                .linkedLibrary("kaldi-hmm-gmm-core"),
                .linkedLibrary("kaldi-native-io-core"),
                .linkedLibrary("kaldi-native-fbank-core"),
                .linkedLibrary("kissfft-float"),
                .linkedLibrary("ssentencepiece_core"),
                .linkedLibrary("utf8proc"),
                .linkedLibrary("onnxruntime"),
                .linkedLibrary("c++"),
                .linkedFramework("Foundation"),
            ]
        ),
        .testTarget(
            name: "TsuyakuTests",
            dependencies: ["Tsuyaku"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
