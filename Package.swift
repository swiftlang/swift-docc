// swift-tools-version:6.1
/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2021-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import PackageDescription
import class Foundation.ProcessInfo

func swiftSettings(_ languageMode: SwiftLanguageMode) -> [SwiftSetting] {
    var settings: [SwiftSetting] = [
        .unsafeFlags(["-Xfrontend", "-warn-long-expression-type-checking=1000"], .when(configuration: .debug)),
        
        .swiftLanguageMode(languageMode),
        
        .enableUpcomingFeature("ExistentialAny"), // SE-0335: https://github.com/swiftlang/swift-evolution/blob/main/proposals/0335-existential-any.md
        .enableUpcomingFeature("InternalImportsByDefault"), // SE-0409: https://github.com/swiftlang/swift-evolution/blob/main/proposals/0409-access-level-on-imports.md
        .enableUpcomingFeature("MemberImportVisibility"), // SE-0444: https://github.com/swiftlang/swift-evolution/blob/main/proposals/0444-member-import-visibility.md
    ]
    
    // Some upcoming language features are enabled by default in the Swift 6 language mode and warn if they're redundantly explicitly enabled.
    
    switch languageMode {
    case .v4, .v4_2, .v5:
        settings.append(
            .enableUpcomingFeature("ConciseMagicFile") // SE-0274: https://github.com/swiftlang/swift-evolution/blob/main/proposals/0274-magic-file.md
        )
    default:
        break
    }
    
    return settings
}

// NIOHTTP1 is not available on Windows.
let NIOPlatforms: [Platform] = [.macOS, .iOS, .linux, .android]
// The preview server requires NIOHTTP1.
// Gate it behind a trait so it can be excluded from builds.
let previewServerTrait = "PreviewServer"

// This variable is set in Swift.org CI, and is used to point to local checkouts of dependencies,
// and skip gating SwiftNIO behind package traits so it can resolve with SwiftPM's `--multiroot-data-file`.
let useLocalDependencies = ProcessInfo.processInfo.environment["SWIFTCI_USE_LOCAL_DEPS"] != nil

let previewServerSettings: [SwiftSetting] = [
    .define("PREVIEW_SERVER", .when(platforms: NIOPlatforms, traits: [previewServerTrait]))
]

// Disable the preview server trait by default on hosts where SwiftNIO does not build.
// This allows dependency resolution to exclude SwiftNIO.
//
// Note: This will also disable the trait when cross-compiling for targets where SwiftNIO *does* build.
// In such cases, manually enable the trait with `--traits PreviewServer`.
#if os(macOS) || os(iOS) || os(Linux) || os(Android)
let previewServerEnabledByDefault = true
#else
let previewServerEnabledByDefault = false
#endif

let package = Package(
    name: "SwiftDocC",
    platforms: [
        .macOS(.v13),
        .iOS(.v16)
    ],
    products: [
        .library(
            name: "SwiftDocC",
            targets: ["SwiftDocC"]
        ),
        .executable(
            name: "docc",
            targets: ["docc"]
        ),
    ],
    traits: [
        .trait(
            name: previewServerTrait,
            description: "Build the DocC preview server, which depends on SwiftNIO."
        ),
        .default(enabledTraits: previewServerEnabledByDefault ? [previewServerTrait] : [])
    ],
    targets: [
        // SwiftDocC library
        .target(
            name: "SwiftDocC",
            dependencies: [
                .target(name: "DocCCommon"),
                .target(name: "DocCHTML"),
                .target(name: "Zip"),
                .product(name: "Markdown", package: "swift-markdown"),
                .product(name: "SymbolKit", package: "swift-docc-symbolkit"),
                .product(name: "CLMDB", package: "swift-lmdb"),
                .product(name: "Crypto", package: "swift-crypto"),
            ],
            exclude: ["CMakeLists.txt"],
            swiftSettings: swiftSettings(.v5)
        ),
        .testTarget(
            name: "SwiftDocCTests",
            dependencies: [
                .target(name: "SwiftDocC"),
                .target(name: "DocCCommon"),
                .target(name: "DocCTestUtilities"),
            ],
            resources: [
                .copy("Test Resources"),
                .copy("Test Bundles"),
                .copy("Converter/Converter Fixtures"),
                .copy("Rendering/Rendering Fixtures"),
            ],
            swiftSettings: swiftSettings(.v5)
        ),
        // Command-line tool library
        .target(
            name: "DocCCommandLine",
            dependencies: [
                .target(name: "SwiftDocC"),
                .target(name: "DocCCommon"),
                // build-script-helper.py uses a multiroot workspace, which does not work with trait-conditional dependencies.
                // When building in Swift.org CI, do not use a package trait gate for SwiftNIO.
                .product(name: "NIOHTTP1", package: "swift-nio", condition: useLocalDependencies ? .when(platforms: NIOPlatforms) : .when(platforms: NIOPlatforms, traits: [previewServerTrait])),
                .product(name: "ArgumentParser", package: "swift-argument-parser")
            ],
            exclude: ["CMakeLists.txt"],
            swiftSettings: swiftSettings(.v5) + previewServerSettings
        ),
        .testTarget(
            name: "DocCCommandLineTests",
            dependencies: [
                .target(name: "DocCCommandLine"),
                .target(name: "SwiftDocC"),
                .target(name: "DocCCommon"),
                .target(name: "DocCTestUtilities"),
            ],
            resources: [
                .copy("Test Resources"),
                .copy("Test Bundles"),
            ],
            swiftSettings: swiftSettings(.v5) + previewServerSettings
        ),

        // Test utility library
        .target(
            name: "DocCTestUtilities",
            dependencies: [
                .target(name: "SwiftDocC"),
                .target(name: "DocCCommon"),
                .product(name: "SymbolKit", package: "swift-docc-symbolkit"),
            ],
            swiftSettings: swiftSettings(.v5)
        ),

        // Command-line tool
        .executableTarget(
            name: "docc",
            dependencies: [
                .target(name: "DocCCommandLine"),
            ],
            exclude: ["CMakeLists.txt"],
            swiftSettings: swiftSettings(.v5)
        ),

        // A few common types and core functionality that's useable by all other targets.
        .target(
            name: "DocCCommon",
            dependencies: [
                // This target shouldn't have any local dependencies so that all other targets can depend on it.
                // Dependencies on SymbolKit and Markdown are find to add if they're needed for any functionality.
                .product(name: "SymbolKit", package: "swift-docc-symbolkit"),
                .product(name: "Markdown", package: "swift-markdown"),
            ],
            exclude: ["CMakeLists.txt"],
            swiftSettings: swiftSettings(.v6)
        ),

        .testTarget(
            name: "DocCCommonTests",
            dependencies: [
                .target(name: "DocCCommon"),
                .target(name: "DocCTestUtilities"),
                .product(name: "Markdown", package: "swift-markdown"),
            ],
            swiftSettings: swiftSettings(.v6)
        ),

        .target(
            name: "DocCHTML",
            dependencies: [
                .target(name: "DocCCommon"),
                .product(name: "Markdown", package: "swift-markdown"),
                .product(name: "SymbolKit", package: "swift-docc-symbolkit"),
            ],
            exclude: ["CMakeLists.txt"],
            swiftSettings: swiftSettings(.v6)
        ),
        .testTarget(
            name: "DocCHTMLTests",
            dependencies: [
                .target(name: "DocCHTML"),
                .target(name: "SwiftDocC"),
                .product(name: "Markdown", package: "swift-markdown"),
                .target(name: "DocCTestUtilities"),
            ],
            swiftSettings: swiftSettings(.v6)
        ),

        // Test app for DocCCommandLine
        .executableTarget(
            name: "signal-test-app",
            dependencies: [
                .target(name: "DocCCommandLine"),
            ],
            path: "Tests/signal-test-app",
            swiftSettings: swiftSettings(.v5)
        ),

        .executableTarget(
            name: "generate-symbol-graph",
            dependencies: [
                .target(name: "SwiftDocC"),
                .product(name: "SymbolKit", package: "swift-docc-symbolkit"),
            ],
            swiftSettings: swiftSettings(.v5)
        ),

        // Zip file handling
        .target(
            name: "Zip",
            dependencies: [
                .target(name: "ZLib")
            ],
            exclude: ["CMakeLists.txt"],
            swiftSettings: swiftSettings(.v6)
        ),
        .testTarget(
            name: "ZipTests",
            dependencies: [
                .target(name: "Zip")
            ],
            swiftSettings: swiftSettings(.v6)
        ),

        .systemLibrary(
            name: "CZLib",
            pkgConfig: "zlib"
        ),
        .target(
            name: "ZLib",
            dependencies: [
                .target(name: "CZLib")
            ],
            exclude: ["CMakeLists.txt"],
            swiftSettings: swiftSettings(.v6)
        )
    ]
)

if useLocalDependencies {
    // Building in the Swift.org CI system, so rely on local versions of dependencies.
    package.dependencies += [
        .package(path: "../swift-nio"),
        .package(path: "../swift-markdown"),
        .package(path: "../swift-lmdb"),
        .package(path: "../swift-argument-parser"),
        .package(path: "../swift-docc-symbolkit"),
        .package(path: "../swift-crypto"),
    ]
} else {
    // Building standalone, so fetch all dependencies remotely.
    package.dependencies += [
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.92.2"),
        .package(url: "https://github.com/swiftlang/swift-markdown.git", branch: "main"),
        .package(url: "https://github.com/swiftlang/swift-lmdb.git", branch: "main"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.8.2"),
        .package(url: "https://github.com/swiftlang/swift-docc-symbolkit.git", branch: "main"),
        .package(url: "https://github.com/apple/swift-crypto.git", from: "3.0.0"),
        .package(url: "https://github.com/swiftlang/swift-docc-plugin.git", from: "1.2.0"),
    ]
}
