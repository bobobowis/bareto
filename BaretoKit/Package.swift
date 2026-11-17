// swift-tools-version:6.0
import PackageDescription

let package = Package(
  name: "BaretoKit",
  defaultLocalization: "en",
  platforms: [.macOS(.v14)],
  products: [
    .library(name: "BaretoKit", targets: ["BaretoKit"]),
    .executable(name: "BaretoExec", targets: ["BaretoExec"]),
  ],
  dependencies: [
    .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", from: "2.0.0"),
    .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
  ],
  targets: [
    .target(
      name: "BaretoKit",
      dependencies: [
        .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts"),
        .product(name: "Sparkle", package: "Sparkle"),
      ]
    ),
    // Mirrors App/main.swift so the app also builds with SwiftPM alone, without Xcode.
    .executableTarget(name: "BaretoExec", dependencies: ["BaretoKit"]),
    .testTarget(name: "BaretoKitTests", dependencies: ["BaretoKit"]),
  ],
  swiftLanguageModes: [.v6]
)
