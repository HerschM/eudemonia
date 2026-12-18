// swift-tools-version: 5.9
import Foundation
import PackageDescription

// Two targets: EudaeCore, the platform-neutral capture rules (Foundation only, tested on the Mac with
// `swift test`), and eudae_ios, the Flutter plugin with the AVFoundation and UIKit parts.
//
// Flutter links a plugin through `ios/Flutter/ephemeral/Packages/.packages/eudae_ios`, a link to this
// folder, with its generated `FlutterFramework` package beside that link. Outside a Flutter build there
// is no such sibling, so only EudaeCore and its tests are declared. The parent folder is taken from the
// path as given (string operations), not from where the link points, as SwiftPM does for
// `../FlutterFramework`.
let flutterFrameworkPath = ((Context.packageDirectory as NSString).deletingLastPathComponent as NSString)
  .appendingPathComponent("FlutterFramework")
let isFlutterBuild = FileManager.default.fileExists(atPath: flutterFrameworkPath)

var products: [Product] = [
  .library(name: "EudaeCore", targets: ["EudaeCore"])
]
var dependencies: [Package.Dependency] = []
var targets: [Target] = [
  .target(name: "EudaeCore"),
  .testTarget(name: "EudaeCoreTests", dependencies: ["EudaeCore"]),
]

if isFlutterBuild {
  products.append(.library(name: "eudae-ios", targets: ["eudae_ios"]))
  dependencies.append(.package(name: "FlutterFramework", path: "../FlutterFramework"))
  targets.append(
    .target(
      name: "eudae_ios",
      dependencies: [
        "EudaeCore",
        .product(name: "FlutterFramework", package: "FlutterFramework"),
      ]
    )
  )
}

let package = Package(
  name: "eudae_ios",
  platforms: [
    .iOS(.v15),
    .macOS(.v12),
  ],
  products: products,
  dependencies: dependencies,
  targets: targets
)
