// swift-tools-version: 6.2
import PackageDescription

// Swift 6 language mode is the default for this tools version. These two upcoming
// features complete what Xcode calls Approachable Concurrency, so the package
// compiles under the same rules as the app targets.
let approachableConcurrency: [SwiftSetting] = [
  .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
  .enableUpcomingFeature("InferIsolatedConformances"),
]

let package = Package(
  name: "OkurisakiKit",
  platforms: [.macOS("27.0")],
  products: [
    .library(name: "OkurisakiKit", targets: ["OkurisakiKit"]),
    // Only the host links the copy engine. The extension never copies anything.
    .library(name: "CopyEngine", targets: ["CopyEngine"]),
  ],
  targets: [
    .target(name: "OkurisakiKit", swiftSettings: approachableConcurrency),
    .target(name: "CopyEngine", swiftSettings: approachableConcurrency),
    .testTarget(
      name: "OkurisakiKitTests",
      dependencies: ["OkurisakiKit"],
      swiftSettings: approachableConcurrency
    ),
    .testTarget(
      name: "CopyEngineTests",
      dependencies: ["CopyEngine"],
      swiftSettings: approachableConcurrency
    ),
  ]
)
