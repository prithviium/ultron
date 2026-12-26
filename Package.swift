// swift-tools-version: 6.2
import PackageDescription

let ort = Context.packageDirectory + "/vendor/onnxruntime"
let package = Package(
  name: "Ultron",
  platforms: [.macOS("26.0")],
  dependencies: [
    .package(url: "https://github.com/ml-explore/mlx-swift-lm", exact: "3.33.0"),
    .package(url: "https://github.com/huggingface/swift-transformers", from: "1.4.0"),
  ],
  targets: [
    .target(name: "COrt", cSettings: [.unsafeFlags(["-I\(ort)/include"])], linkerSettings: [.unsafeFlags(["-L\(ort)/lib", "-lonnxruntime"])]),
    .executableTarget(name: "Ultron",
      dependencies: ["COrt", .product(name: "MLXLLM", package: "mlx-swift-lm"), .product(name: "MLXLMCommon", package: "mlx-swift-lm"), .product(name: "MLXHuggingFace", package: "mlx-swift-lm"), .product(name: "Tokenizers", package: "swift-transformers")],
      swiftSettings: [.swiftLanguageMode(.v5)],
      linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks", "-Xlinker", "-rpath", "-Xlinker", "\(ort)/lib"])]),
  ]
)
