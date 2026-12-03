// swift-tools-version: 6.1
import PackageDescription

let package = Package(
  name: "AudioUnitHost",
  platforms: [
    .iOS(.v17),
    .macOS(.v14),
  ],
  products: [
    .library(
      name: "AudioUnitHost",
      targets: ["AudioUnitHost"])
  ],
  dependencies: [
    .package(url: "https://github.com/swiftlang/swift-docc-plugin", from: "1.4.0")
  ],
  targets: [
    .target(name: "AudioUnitHost"),
    .testTarget(
      name: "AudioUnitHostTests",
      dependencies: ["AudioUnitHost"]),
  ]
)
