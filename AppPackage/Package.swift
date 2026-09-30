// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "AppPackage",
  platforms: [
    .iOS(.v18)
  ],
  products: [
    .library(name: "APIClient", targets: ["APIClient"]),
    .library(name: "AppFeature", targets: ["AppFeature"]),
    .library(name: "Core", targets: ["Core"]),
    .library(name: "DesignSystem", targets: ["DesignSystem"]),
    .library(name: "Models", targets: ["Models"]),
    .library(name: "PostsFeature", targets: ["PostsFeature"]),
    .library(name: "SearchFeature", targets: ["SearchFeature"]),
    .library(name: "SettingsFeature", targets: ["SettingsFeature"]),
  ],
  dependencies: [
    // Xcode 27: TCA ≥ 1.26 (key path to a main-actor subscript in NavigationStack+Observation),
    // Sharing ≥ 2.8.1 (linker: Shared.__generation), IssueReporting ≥ 2.1.1 (caches the dlsym
    // in TestContext.current — without it tests starve on the TCA lock).
    .package(
      url: "https://github.com/pointfreeco/swift-composable-architecture",
      from: "1.26.2",
      // Surfaces upcoming TCA 2.0 deprecations today. Enable the
      // `ComposableArchitecture2DeprecationOverloads` trait only temporarily while
      // migrating — its overloads slow down the type checker.
      traits: ["ComposableArchitecture2Deprecations"]
    ),
    .package(url: "https://github.com/pointfreeco/swift-dependencies", from: "1.17.1"),
    .package(url: "https://github.com/pointfreeco/swift-issue-reporting", from: "2.1.1"),
    .package(url: "https://github.com/pointfreeco/swift-sharing", from: "2.8.1"),
  ],
  targets: [
    .target(
      name: "APIClient",
      dependencies: [
        "Models",
        .product(name: "Dependencies", package: "swift-dependencies"),
        .product(name: "DependenciesMacros", package: "swift-dependencies"),
      ]
    ),
    .target(
      name: "AppFeature",
      dependencies: [
        "APIClient",
        "Core",
        "DesignSystem",
        "Models",
        "PostsFeature",
        "SearchFeature",
        "SettingsFeature",
        .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
      ]
    ),
    .target(
      name: "Core",
      dependencies: [
        "APIClient",
        .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
        .product(name: "Sharing", package: "swift-sharing"),
      ]
    ),
    .target(name: "DesignSystem"),
    .target(name: "Models"),
    .target(
      name: "PostsFeature",
      dependencies: [
        "APIClient",
        "Core",
        "DesignSystem",
        "Models",
        .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
      ]
    ),
    .target(
      name: "SearchFeature",
      dependencies: [
        "APIClient",
        "Core",
        "DesignSystem",
        "Models",
        "PostsFeature",
        .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
      ]
    ),
    .target(
      name: "SettingsFeature",
      dependencies: [
        "Core",
        "DesignSystem",
        .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
      ]
    ),
    .testTarget(
      name: "AppPackageTests",
      // Only what `AppFeature` doesn't already bring in transitively: linking the same
      // module twice gives "Class … is implemented in both" and flaky casts.
      dependencies: [
        "AppFeature",
        .product(name: "DependenciesTestSupport", package: "swift-dependencies"),
        // Without it `TestContext.current` misses a dlsym lookup on every `_CancelID`
        // under TCA's global lock → flaky "condition not met within 5 s" failures.
        .product(name: "IssueReportingTestSupport", package: "swift-issue-reporting"),
      ]
    ),
  ]
)

// Explicit module imports in production code; in tests it only gets in the way
// (transitive OrderedCollections/CustomDump, etc.).
for target in package.targets where target.type != .test {
  target.swiftSettings = (target.swiftSettings ?? []) + [
    .enableUpcomingFeature("MemberImportVisibility")
  ]
}
