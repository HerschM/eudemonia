// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "eudae_llama_apple",
  platforms: [
    .iOS(.v15)
  ],
  products: [
    .library(name: "eudae-llama-apple", targets: ["eudae_llama_apple"])
  ],
  dependencies: [
    .package(name: "FlutterFramework", path: "../FlutterFramework")
  ],
  targets: [
    .binaryTarget(
      name: "llama",
      path: "llama.xcframework"
    ),
    .target(
      name: "eudae_llama_apple",
      dependencies: [
        .product(name: "FlutterFramework", package: "FlutterFramework"),
        "llama",
      ]
    )
  ]
)
