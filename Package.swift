// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "rw-speech-transcribe",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "rw-speech-transcribe", targets: ["RWSpeechTranscribe"])
    ],
    dependencies: [
        .package(
            url: "https://github.com/argmaxinc/argmax-oss-swift.git",
            from: "1.1.0"
        )
    ],
    targets: [
        .executableTarget(
            name: "RWSpeechTranscribe",
            dependencies: [
                .product(name: "WhisperKit", package: "argmax-oss-swift")
            ]
        )
    ]
)
