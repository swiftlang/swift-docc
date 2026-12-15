/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2021-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Foundation
import XCTest
@testable import SwiftDocC
import DocCCommon

class PlatformAvailabilityTests: XCTestCase {
    @available(*, deprecated, message: "This test calls deprecated API")
    func testDecodePlatformAvailability() throws {
        let platformAvailabilityURL = Bundle.module.url(
            forResource: "platform-availability", withExtension: "json", subdirectory: "Rendering Fixtures")!
        
        let data = try Data(contentsOf: platformAvailabilityURL)
        let symbol = try RenderNode.decode(fromJSON: data)
        
        guard let platforms = symbol.metadata.platforms else {
            XCTFail("No platform data found in fixture")
            return
        }
        
        // The "macOS" platform in the fixture is unconditionally deprecated
        XCTAssertEqual(true, platforms.first { $0.name == "macOS" }?.unconditionallyDeprecated)

        // The "iOS" platform in the fixture is unconditionally unavailable
        XCTAssertEqual(true, platforms.first { $0.name == "iOS" }?.unconditionallyUnavailable)
    }

    /// Ensure that adding `@Available` directives in an article causes the final RenderNode to contain the appropriate availability data.
    func testPlatformAvailabilityFromArticle() async throws {
        let (_, context) = try await testBundleAndContext(named: "AvailabilityBundle")
        let reference = ResolvedTopicReference(
            bundleID: context.inputs.id,
            path: "/documentation/AvailableArticle",
            sourceLanguage: .swift
        )
        let article = try XCTUnwrap(context.entity(with: reference).semantic as? Article)
        var translator = RenderNodeTranslator(context: context, identifier: reference)
        let renderNode = try XCTUnwrap(translator.visitArticle(article) as? RenderNode)
        let availabilities = try XCTUnwrap(renderNode.metadata.platformsVariants.defaultValue)
        // iOS introduces iPadOS and Mac Catalyst as fallback platforms
        XCTAssertEqual(availabilities.count, 3)
        XCTAssertEqual(availabilities.compactMap { $0.name }, ["iOS", "iPadOS", "Mac Catalyst"])
        let iosAvailability = try XCTUnwrap(availabilities.first)
        XCTAssertEqual(iosAvailability.introduced, "16.0")
        XCTAssertFalse(iosAvailability.beta)
        // Ensure that the fallback platforms have the same version and beta status as iOS
        for availability in availabilities.dropFirst() {
            XCTAssertEqual(availability.introduced, iosAvailability.introduced)
            XCTAssertEqual(availability.beta, iosAvailability.beta)
        }
    }

    /// Ensure that adding `@Available` directives in an extension file overrides the symbol's availability for those platforms.
    func testPlatformAvailabilityFromExtension() async throws {
        let (_, context) = try await testBundleAndContext(named: "AvailabilityBundle")
        let reference = ResolvedTopicReference(
            bundleID: context.inputs.id,
            path: "/documentation/MyKit/MyClass",
            sourceLanguage: .swift
        )
        let symbol = try XCTUnwrap(context.entity(with: reference).semantic as? Symbol)
        var translator = RenderNodeTranslator(context: context, identifier: reference)
        let renderNode = try XCTUnwrap(translator.visitSymbol(symbol) as? RenderNode)
        let availabilities = try XCTUnwrap(renderNode.metadata.platformsVariants.defaultValue)
        // iOS introduces iPadOS and Mac Catalyst as fallback platforms
        XCTAssertEqual(availabilities.count, 6)
        XCTAssertEqual(availabilities.compactMap(\.name), ["iOS", "iPadOS", "Mac Catalyst", "macOS", "tvOS", "watchOS"])
        let iosAvailability = try XCTUnwrap(availabilities.first)
        XCTAssertEqual(iosAvailability.introduced, "16.0")
        XCTAssertFalse(iosAvailability.beta)
        // Ensure that the fallback platforms have the same version and beta status as iOS
        for availability in availabilities[1 ..< 3] {
            XCTAssertEqual(availability.introduced, iosAvailability.introduced)
            XCTAssertEqual(availability.beta, iosAvailability.beta)
        }
        // The in-source availability for the other platforms is retained
        XCTAssertEqual(availabilities.dropFirst(3).map(\.introduced), ["10.15", "13.0", "6.0"])
    }

    func testMultiplePlatformAvailabilityFromArticle() async throws {
        let (_, context) = try await testBundleAndContext(named: "AvailabilityBundle")
        let reference = ResolvedTopicReference(
            bundleID: context.inputs.id,
            path: "/documentation/AvailabilityBundle/ComplexAvailable",
            sourceLanguage: .swift
        )
        let article = try XCTUnwrap(context.entity(with: reference).semantic as? Article)
        var translator = RenderNodeTranslator(context: context, identifier: reference)
        let renderNode = try XCTUnwrap(translator.visitArticle(article) as? RenderNode)
        let availability = try XCTUnwrap(renderNode.metadata.platformsVariants.defaultValue)
        // iOS introduces iPadOS and Mac Catalyst as fallback platforms
        XCTAssertEqual(availability.count, 5)

        XCTAssert(availability.contains(where: { item in
            item.name == "iOS" && item.introduced == "15.0"
        }))
        XCTAssert(availability.contains(where: { item in
            item.name == "macOS" && item.introduced == "12.0"
        }))
        XCTAssert(availability.contains(where: { item in
            item.name == "watchOS" && item.introduced == "7.0"
        }))
        
        XCTAssert(availability.allSatisfy { item in
            !item.beta
        })
    }

    func testArbitraryPlatformAvailability() async throws {
        let (_, context) = try await testBundleAndContext(named: "AvailabilityBundle")
        let reference = ResolvedTopicReference(
            bundleID: context.inputs.id,
            path: "/documentation/AvailabilityBundle/ArbitraryPlatforms",
            sourceLanguage: .swift
        )
        let article = try XCTUnwrap(context.entity(with: reference).semantic as? Article)
        var translator = RenderNodeTranslator(context: context, identifier: reference)
        let renderNode = try XCTUnwrap(translator.visitArticle(article) as? RenderNode)
        let availability = try XCTUnwrap(renderNode.metadata.platformsVariants.defaultValue)
        XCTAssertEqual(availability.count, 2)

        XCTAssert(availability.contains(where: { item in
            item.name == "SomePackage" && item.introduced == "1.0"
        }))
        XCTAssert(availability.contains(where: { item in
            item.name == "My Package" && item.introduced == "2.0"
        }))
        XCTAssert(availability.allSatisfy { item in
            !item.beta
        })
    }
    
    // Test that the Info.plist default availability does not affect the deprecated/unavailable availabilities provided by the symbol graph.
    func testAvailabilityParserWithInfoPlistDefaultAvailability() async throws {
        let (_, context) = try await testBundleAndContext(named: "AvailabilityOverrideBundle")

        let reference = ResolvedTopicReference(
            bundleID: context.inputs.id,
            path: "/documentation/MyKit/MyClass",
            sourceLanguage: .swift
        )
        let symbol = try XCTUnwrap(context.entity(with: reference).semantic as? Symbol)
        var translator = RenderNodeTranslator(context: context, identifier: reference)
        let renderNode = try XCTUnwrap(translator.visitSymbol(symbol) as? RenderNode)
        let availability = try XCTUnwrap(renderNode.metadata.platformsVariants.defaultValue)
        XCTAssertEqual(availability.count, 5)
        XCTAssert(availability.contains(where: { platform in
            platform.name == "iOS" && platform.deprecated != nil
        }))
        XCTAssert(availability.contains(where: { platform in
            platform.name == "macOS" && platform.deprecated != nil
        }))
        XCTAssert(availability.contains(where: { platform in
            platform.name == "watchOS" && platform.deprecated != nil
        }))
        XCTAssert(availability.contains(where: { platform in
            platform.name == "Mac Catalyst" && platform.deprecated != nil
        }))
        XCTAssert(availability.contains(where: { platform in
            platform.name == "iPadOS" && platform.deprecated != nil
        }))
        XCTAssertFalse(availability.contains(where: { platform in
            platform.name == "tvOS"
        }))
        XCTAssert(availability.allSatisfy { item in
            !item.beta
        })
    }
    
    /// Ensure that adding `@Available` directives for platform versions marked as beta in an article causes the final RenderNode to contain the appropriate availability data.
    func testBetaPlatformAvailabilityFromArticle() async throws {
        let platformMetadata = [
            "iOS": PlatformVersion(VersionTriplet(16, 0, 0), beta: true),
        ]
        let (_, context) = try await testBundleWithConfiguredPlatforms(named: "AvailabilityBundle", platformMetadata: platformMetadata)
        let reference = ResolvedTopicReference(
            bundleID: context.inputs.id,
            path: "/documentation/AvailableArticle",
            sourceLanguage: .swift
        )
        let article = try XCTUnwrap(context.entity(with: reference).semantic as? Article)
        var translator = RenderNodeTranslator(context: context, identifier: reference)
        let renderNode = try XCTUnwrap(translator.visitArticle(article) as? RenderNode)
        let availabilities = try XCTUnwrap(renderNode.metadata.platformsVariants.defaultValue)
        // iOS introduces iPadOS and Mac Catalyst as fallback platforms
        XCTAssertEqual(availabilities.count, 3)
        let iosAvailability = try XCTUnwrap(availabilities.first)
        XCTAssertEqual(iosAvailability.name, "iOS")
        XCTAssertEqual(iosAvailability.introduced, "16.0")
        XCTAssert(iosAvailability.beta)
        // Ensure that fallback platforms are also marked as beta
        for availability in availabilities.dropFirst() {
            XCTAssert(availability.beta)
        }
    }

    func testMultipleBetaPlatformAvailabilityFromArticle() async throws {
        let platformMetadata = [
            "iOS": PlatformVersion(VersionTriplet(15, 0, 0), beta: true),
            "macOS": PlatformVersion(VersionTriplet(12, 0, 0), beta: true),
            "watchOS": PlatformVersion(VersionTriplet(7, 0, 0), beta: true),
        ]
        let (_, context) = try await testBundleWithConfiguredPlatforms(named: "AvailabilityBundle", platformMetadata: platformMetadata)
        let reference = ResolvedTopicReference(
            bundleID: context.inputs.id,
            path: "/documentation/AvailabilityBundle/ComplexAvailable",
            sourceLanguage: .swift
        )
        let article = try XCTUnwrap(context.entity(with: reference).semantic as? Article)
        var translator = RenderNodeTranslator(context: context, identifier: reference)
        let renderNode = try XCTUnwrap(translator.visitArticle(article) as? RenderNode)
        let availability = try XCTUnwrap(renderNode.metadata.platformsVariants.defaultValue)
        // iOS introduces iPadOS and Mac Catalyst as fallback platforms
        XCTAssertEqual(availability.count, 5)

        XCTAssert(availability.contains(where: { item in
            item.name == "iOS" && item.introduced == "15.0"
        }))
        XCTAssert(availability.contains(where: { item in
            item.name == "macOS" && item.introduced == "12.0"
        }))
        XCTAssert(availability.contains(where: { item in
            item.name == "watchOS" && item.introduced == "7.0"
        }))
        
        XCTAssert(availability.allSatisfy { item in
            item.beta
        })
    }
    
    /// Ensure that adding `@Available` directives in an extension file overrides the symbol's availability for those platforms.
    func testBetaPlatformAvailabilityFromExtension() async throws {
        let platformMetadata = [
            "iOS": PlatformVersion(VersionTriplet(16, 0, 0), beta: true),
        ]
        let (_, context) = try await testBundleWithConfiguredPlatforms(named: "AvailabilityBundle", platformMetadata: platformMetadata)
        let reference = ResolvedTopicReference(
            bundleID: context.inputs.id,
            path: "/documentation/MyKit/MyClass",
            sourceLanguage: .swift
        )
        let symbol = try XCTUnwrap(context.entity(with: reference).semantic as? Symbol)
        var translator = RenderNodeTranslator(context: context, identifier: reference)
        let renderNode = try XCTUnwrap(translator.visitSymbol(symbol) as? RenderNode)
        let availabilities = try XCTUnwrap(renderNode.metadata.platformsVariants.defaultValue)
        // iOS introduces iPadOS and Mac Catalyst as fallback platforms
        XCTAssertEqual(availabilities.count, 6)
        XCTAssertEqual(availabilities.compactMap(\.name), ["iOS", "iPadOS", "Mac Catalyst", "macOS", "tvOS", "watchOS"])
        let iosAvailability = try XCTUnwrap(availabilities.first)
        XCTAssertEqual(iosAvailability.introduced, "16.0")
        XCTAssert(iosAvailability.beta)
        // Ensure that fallback platforms are also marked as beta
        for availability in availabilities[1 ..< 3] {
            XCTAssert(availability.beta)
        }
        // The in-source availability for the other platforms isn't in beta
        XCTAssertEqual(availabilities.dropFirst(3).map(\.beta), [false, false, false])
    }

    
    func testBundleWithConfiguredPlatforms(named testBundleName: String, platformMetadata: [String : PlatformVersion]) async throws -> (DocumentationContext.Inputs, DocumentationContext) {
        let bundleURL = try XCTUnwrap(Bundle.module.url(forResource: testBundleName, withExtension: "docc", subdirectory: "Test Bundles"))
        var configuration = DocumentationContext.Configuration()
        configuration.externalMetadata.currentPlatforms = platformMetadata
        let (_, _, context) = try await loadBundle(from: bundleURL, configuration: configuration)
        return (context.inputs, context)
    }

}
