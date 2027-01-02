// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Smudge",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "SmudgeCore", resources: [.copy("Resources/lexicon.tsv"), .copy("Resources/bigrams.tsv"),
                                                  .copy("Resources/telugu.tsv"), .copy("Resources/tech.txt")],
                swiftSettings: [.unsafeFlags(["-O"])]),
        .executableTarget(name: "Smudge", dependencies: ["SmudgeCore"]),
        .executableTarget(name: "smudge-eval", dependencies: ["SmudgeCore"]),
        .testTarget(name: "SmudgeCoreTests", dependencies: ["SmudgeCore"]),
    ],
    swiftLanguageModes: [.v5]
)
