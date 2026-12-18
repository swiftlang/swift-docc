/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2021-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Testing
import SymbolKit
@testable import SwiftDocC
import DocCTestUtilities
import DocCCommon

struct AvailabilityTests {
    
    enum DirectiveLocation: CaseIterable {
        case extensionFile
        case inSourceComment
    }
    
    // MARK: Fallback availability
    
    @Test(arguments: ["8.0", nil])
    func fillsInFallbackAvailabilityFromDefaultAvailability(defaultIntroducedVersion: String?) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            // This symbol graph file is not for iOS and the symbol doesn't have iOS availability. This means that the iOS availability has to come from the Info.plist
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.tvOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"]) // No in-source availability attributes.
            ]))
            
            TextFile(name: "SomeArticle.md", utf8Content: """
            # Some article
            """)
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: defaultIntroducedVersion)
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        
        // Verify that the symbol has filled in iPadOS and Mac Catalyst from the iOS default availability.
        do {
            let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
            
            let renderPlatforms = try #require(renderNode.metadata.platforms)
            if defaultIntroducedVersion != nil {
                #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "tvOS"])
            } else {
                // ???: Why do we not want fallback platforms in when there's no introduced version? (rdar://171807245)
                #expect(renderPlatforms.compactMap(\.name) == ["iOS", "tvOS"])
            }
            #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == defaultIntroducedVersion)
            #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == defaultIntroducedVersion)
            #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == defaultIntroducedVersion)
            #expect(renderPlatforms.first(where: { $0.name == "tvOS"         })?.introduced == nil)
        }
        
        // Verify that the article has filled in iPadOS and Mac Catalyst from the iOS default availability.
        do {
            withKnownIssue("Articles don't display default availability (rdar://173688303)") {
                let articleReference = try #require(context.knownPages.first(where: { $0.lastPathComponent == "SomeArticle" }))
                let renderNode = try makeRenderNode(for: articleReference, in: context)
                
                let renderPlatforms = try #require(renderNode.metadata.platforms)
                if defaultIntroducedVersion != nil {
                    #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
                } else {
                    // ???: Why do we not want fallback platforms in when there's no introduced version? (rdar://171807245)
                    #expect(renderPlatforms.compactMap(\.name) == ["iOS"])
                }
                #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == defaultIntroducedVersion)
                #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == defaultIntroducedVersion)
                #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == defaultIntroducedVersion)
            }
        }
    }
    
    @Test
    func defaultAvailabilityDoesNotPropagateToVisionOS() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.catalyst, symbols: [
                makeSymbol( id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: "iOS",      introduced: nil, deprecated: "1.2.3"),
                    .init(domainName: "visionOS", introduced: nil, deprecated: "1.0"),
                ])
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: "1.2.3")
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        // The iOS default availability fills in the iPadOS and Mac Catalyst fallback platforms,
        // but it should not propagate to visionOS because visionOS is a distinct OS rather than an iOS variant.
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "visionOS"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "1.2.3")
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.deprecated == "1.2.3")
        
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "1.2.3")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.deprecated == "1.2.3")
        
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "1.2.3")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.deprecated == "1.2.3")
        
        #expect(renderPlatforms.first(where: { $0.name == "visionOS"     })?.introduced == nil)
        #expect(renderPlatforms.first(where: { $0.name == "visionOS"     })?.deprecated == "1.0")
    }
    
    @Test
    func fillsInFallbackAvailabilityFromInSourceAnnotations() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: "iOS", introduced: "12.0", deprecated: nil)
                ])
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "12.0")
    }
    
    @Test(arguments: DirectiveLocation.allCases)
    func fillsInFallbackAvailabilityFromDirectiveAnnotations(_ directiveLocation: DirectiveLocation) async throws {
        let availableDirective = """
        @Metadata {
          @Available(iOS, introduced: "9.2")
        }
        """
        
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], docComment: """
                    Some in-source documentation for this class.
                    
                    \(directiveLocation == .inSourceComment ? availableDirective : "")
                    """, availability: []) // No availability _attributes_ for this symbol
            ]))
            
            TextFile(name: "SomeClass.md", utf8Content: """
            # ``SomeClass``
            
            Some additional documentation for this class.
            \(directiveLocation == .extensionFile ? availableDirective : "")
            """)
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let node = try #require(context.documentationCache["some-symbol-id"])
        #expect(node.metadata?.availability.count == 1)
        let directiveAvailability = node.metadata?.availability.first
        #expect(directiveAvailability?.platform.rawValue      == "iOS")
        #expect(directiveAvailability?.introduced.description == "9.2.0")
        
        let converter = DocumentationContextConverter(context: context, renderContext: .init(documentationContext: context))
        let renderNode = try #require(converter.renderNode(for: node))
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "9.2")
    }

    @Test(arguments: DirectiveLocation.allCases)
    func directiveAvailabilityDoesNotAddDefaultAvailabilityForUnavailablePlatforms(_ directiveLocation: DirectiveLocation) async throws {
        let availableDirective = """
        @Metadata {
          @Available(macOS, introduced: "10.7", deprecated: "13.0")
        }
        """

        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(name: "ModuleName-macos.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.macOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], docComment: directiveLocation == .inSourceComment ? availableDirective : nil, availability: []),
            ]))
            JSONFile(name: "ModuleName-watchos.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.watchOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], docComment: directiveLocation == .inSourceComment ? availableDirective : nil, availability: []),
            ]))
            // The symbol is excluded from the iOS and tvOS symbol graphs
            for (index, platform) in [Self.iOS, Self.tvOS].enumerated() {
                JSONFile(name: "ModuleName-\(index).symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: []))
            }

            TextFile(name: "SomeClass.md", utf8Content: """
            # ``SomeClass``

            \(directiveLocation == .extensionFile ? availableDirective : "")
            """)

            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: "2.0"),
                .init(platformName: .macOS, platformVersion: "10.0"),
                .init(platformName: .watchOS, platformVersion: "9.0"),
                .init(platformName: .tvOS, platformVersion: "8.0"),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        #expect(renderNode.platformNamesAndIntroducedVersions() == ["macOS 10.7", "watchOS 9.0"])
    }
    
    enum UnavailableDefaultPlatform: Equatable, CaseIterable {
        case iPadOS, catalyst
        
        var platformName: PlatformName {
            switch self {
                case .iPadOS:   .iPadOS
                case .catalyst: .catalyst
            }
        }
        
        var availablePlatformsDisplayName: String {
            switch self {
                case .iPadOS:   "Mac Catalyst"
                case .catalyst: "iPadOS"
            }
        }
    }
    
    @Test(arguments: UnavailableDefaultPlatform.allCases)
    func doesNotFillInFallbackAvailabilityForPlatformsMarkedUnavailableFromDefaultAvailability(_ unavailableDefaultPlatform: UnavailableDefaultPlatform) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            // This symbol graph file is not for iOS and the symbol doesn't have iOS availability. This means that the iOS availability has to come from the Info.plist
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.tvOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"]) // No in-source availability attributes.
            ]))
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: "8.0"),
                // One of the two fallback platforms, but not both, is marked unavailable here so its fallback availability won't be added.
                .init(unavailablePlatformName: unavailableDefaultPlatform.platformName),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", unavailableDefaultPlatform.availablePlatformsDisplayName, "tvOS"])
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "8.0")
        switch unavailableDefaultPlatform {
        case .iPadOS:
            #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       }) == nil)
            #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "8.0")
        case .catalyst:
            #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "8.0")
            #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" }) == nil)
        }
        #expect(renderPlatforms.first(where: { $0.name == "tvOS"         })?.introduced == nil)
    }
    
    @Test(arguments: UnavailableDefaultPlatform.allCases)
    func doesNotFillInFallbackAvailabilityForPlatformsMarkedUnavailableFromInSourceAvailability(_ unavailableDefaultPlatform: UnavailableDefaultPlatform) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: "iOS", introduced: "11.2", deprecated: nil)
                ])
            ]))
            
            InfoPlist(defaultAvailability: [
                // One of the two fallback platforms, but not both, is marked unavailable here so its fallback availability won't be added.
                .init(unavailablePlatformName: unavailableDefaultPlatform.platformName),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", unavailableDefaultPlatform.availablePlatformsDisplayName])
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "11.2")
        switch unavailableDefaultPlatform {
        case .iPadOS:
            #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       }) == nil)
            #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "11.2")
        case .catalyst:
            #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "11.2")
            #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" }) == nil)
        }
    }
    
    @Test(arguments: DirectiveLocation.allCases, UnavailableDefaultPlatform.allCases)
    func doesNotFillInFallbackAvailabilityForPlatformsMarkedUnavailableFromDirectiveAvailability(_ directiveLocation: DirectiveLocation, _ unavailableDefaultPlatform: UnavailableDefaultPlatform) async throws {
        let availableDirective = """
        @Metadata {
          @Available(iOS, introduced: "9.3")
        }
        """
        
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], docComment: """
                    Some in-source documentation for this class.
                    
                    \(directiveLocation == .inSourceComment ? availableDirective : "")
                    """, availability: []) // No availability _attributes_ for this symbol
            ]))
            
            TextFile(name: "SomeClass.md", utf8Content: """
            # ``SomeClass``
            
            Some additional documentation for this class.
            \(directiveLocation == .extensionFile ? availableDirective : "")
            """)
            
            InfoPlist(defaultAvailability: [
                // One of the two fallback platforms, but not both, is marked unavailable here so its fallback availability won't be added.
                .init(unavailablePlatformName: unavailableDefaultPlatform.platformName),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let node = try #require(context.documentationCache["some-symbol-id"])
        #expect(node.metadata?.availability.count == 1)
        let directiveAvailability = node.metadata?.availability.first
        #expect(directiveAvailability?.platform.rawValue      == "iOS")
        #expect(directiveAvailability?.introduced.description == "9.3.0")
        
        let converter = DocumentationContextConverter(context: context, renderContext: .init(documentationContext: context))
        let renderNode = try #require(converter.renderNode(for: node))
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", unavailableDefaultPlatform.availablePlatformsDisplayName])
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "9.3")
        switch unavailableDefaultPlatform {
        case .iPadOS:
            #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       }) == nil)
            #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "9.3")
        case .catalyst:
            #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "9.3")
            #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" }) == nil)
        }
    }
    
    @Test(arguments: ["swift", "SWIFT", "SwIfT"])
    func capitalizesRecognizedPlatformNamesInDirectiveAvailability(_ swiftPlatformSpelling: String) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "symbol-id", kind: .class, pathComponents: ["SomeClass"]),
            ]))
            
            TextFile(name: "SomeClass.md", utf8Content: """
            # ``SomeClass``
            
            @Metadata {
              @Available(\(swiftPlatformSpelling), introduced: "1.2.3")
            }
            """)
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let renderNode = try makeRenderNode(symbolID: "symbol-id", in: context)
        #expect(renderNode.platformNamesAndIntroducedVersions() == ["Swift 1.2.3"])
    }
    
    // This verifies determinism in previously non-deterministic behavior that cannot be reproduced reliably in a test.
    // If you suspect that your changes might affect this test,
    // you need to run it repeatedly (and relaunch for each repetition) to verify that the behavior remains deterministic.
    @Test
    func mergedAvailabilityResolvesConflictDeterministically() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            for (osName, iOSIntroducedVersion) in [
                ("ios",      "17.0"),
                ("visionos", "13.0"),
            ] {
                JSONFile(name: "ModuleName-\(osName).symbols.json", content: makeSymbolGraph(
                    moduleName: "ModuleName",
                    platform: .init(operatingSystem: .init(name: osName), environment: nil),
                    symbols: [
                        makeSymbol(
                            id: "some-symbol-id",
                            kind: .class,
                            pathComponents: ["SomeClass"],
                            availability: [
                                .init(domainName: "iOS", introduced: iOSIntroducedVersion, deprecated: nil)
                            ]
                        )
                    ]
                ))
            }
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)

        let iOSAvailability = try #require(
            renderNode.metadata.platforms?.first { $0.name == "iOS" }
        )
        #expect(iOSAvailability.introduced == "17.0")
    }

    @Test
    func fallbackAvailabilityDoesNotOverrideInSourceAvailability() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            // This catalog contains two symbol graph files. One with iOS availability and one with Mac Catalyst availability for the same symbol.
            for (domainName, platform, introducedVersion) in [
                ("iOS",         Self.iOS,     "12.0"),
                ("macCatalyst", Self.catalyst, "6.5"), // This explicit Mac Catalyst annotation takes precedence over the "fallback" information derived from the iOS availability.
            ] {
                JSONFile(name: "ModuleName-\(domainName).symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                    makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                        .init(domainName: domainName, introduced: introducedVersion, deprecated: nil)
                    ])
                ]))
            }
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced ==  "6.5")
    }
    
    @Test
    func defaultAvailabilityDoesNotOverrideInSourceAvailability() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            // This catalog contains two symbol graph files. One with iOS availability and one with Mac Catalyst availability for the same symbol.
            for (domainName, platform, introducedVersion) in [
                ("iOS",         Self.iOS,      "12.0"),
                ("macCatalyst", Self.catalyst, "6.5")
            ] {
                JSONFile(name: "ModuleName-\(domainName).symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                    makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                        .init(domainName: domainName, introduced: introducedVersion, deprecated: nil)
                    ])
                ]))
            }
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS,      platformVersion: "8.0"),
                .init(platformName: .iPadOS,   platformVersion: "8.0"),
                .init(platformName: .catalyst, platformVersion: "8.0"),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced ==  "6.5")
    }
    
    @Test
    func catalystInheritsAvailabilityIfDefaultAvailabilityIsVersionless() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            for (domainName, platform, introducedVersion) in [
                ("iOS",         Self.iOS,     "12.0"),
                ("macCatalyst", Self.catalyst, nil),
            ] {
                JSONFile(name: "ModuleName-\(domainName).symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                    makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                        .init(domainName: domainName, introduced: introducedVersion, deprecated: nil)
                    ])
                ]))
            }
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: nil),
                .init(platformName: .iPadOS, platformVersion: nil),
                .init(platformName: .catalyst, platformVersion: nil)
            ])
        }
        let context = try await load(catalog: catalog)
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "12.0")
    }
    
    @Test
    func catalystDoesNotInheritsAvailabilityIfItsNotVersionless() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            for (domainName, platform, introducedVersion) in [
                ("iOS",         Self.iOS,     "12.0"),
                ("macCatalyst", Self.catalyst, "1.2.3")
            ] {
                JSONFile(name: "ModuleName-\(domainName).symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                    makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                        .init(domainName: domainName, introduced: introducedVersion, deprecated: nil)
                    ])
                ]))
            }
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: nil),
                .init(platformName: .iPadOS, platformVersion: nil),
                .init(platformName: .catalyst, platformVersion: nil)
            ])
        }
        let context = try await load(catalog: catalog)
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced ==  "1.2.3")
    }
    
    @Test
    func catalystDoesNotInheritsAvailabilityIfItHasDefaultAvailability() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            for (domainName, platform, introducedVersion) in [
                ("iOS",         Self.iOS,     "12.0"),
                ("macCatalyst", Self.catalyst, nil),
            ] {
                JSONFile(name: "ModuleName-\(domainName).symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                    makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                        .init(domainName: domainName, introduced: introducedVersion, deprecated: nil)
                    ])
                ]))
            }
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: nil),
                .init(platformName: .iPadOS, platformVersion: nil),
                .init(platformName: .catalyst, platformVersion: "1.2.3")
            ])
        }
        let context = try await load(catalog: catalog)
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced ==  "1.2.3")
    }
    
    @Test
    func catalystInheritsAvailabilityIfITheresNoCatalystSGF() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(name: "ModuleName-ios.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: .init(operatingSystem: .init(name: "ios"), environment: nil), symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: "ios", introduced: "12.0", deprecated: nil)
                ])
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: nil),
                .init(platformName: .iPadOS, platformVersion: nil),
                .init(platformName: .catalyst, platformVersion: nil)
            ])
        }
        let context = try await load(catalog: catalog)
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced ==  "12.0")
    }
    
    @Test
    func catalystDoesNotInheritsAvailabilityIfItDoesntExistsInCatalystSGF() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(name: "ModuleName-Catalyst.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.catalyst, symbols: []))
            JSONFile(name: "ModuleName-ios.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: .init(operatingSystem: .init(name: "ios"), environment: nil), symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: "ios", introduced: "12.0", deprecated: nil)
                ])
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: nil),
                .init(platformName: .iPadOS, platformVersion: nil),
                .init(platformName: .catalyst, platformVersion: nil)
            ])
        }
        let context = try await load(catalog: catalog)
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS"])
    }
    
    @Test
    func catalystInheritsWhenTheresNoInSourceCatalystAvailabilityButSymbolInCatalystSGF() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(name: "ModuleName-Catalyst.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.catalyst, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: "ios", introduced: "12.0", deprecated: nil)
                ])
            ]))
        }
        let context = try await load(catalog: catalog)
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced ==  "12.0")
    }
    
    // MARK: Default Availability
    
    @Test
    func defaultAvailabilityFillMissingSourceAvailability() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            // This symbol graph file is not for iOS and the symbol doesn't have iOS availability. This means that the iOS availability has to come from the Info.plist
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.tvOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: "tvOS", introduced: "10.0", deprecated: nil),
                ])
            ]))
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS,      platformVersion: "8.0"),
                .init(platformName: .catalyst, platformVersion: "7.0"),
                .init(platformName: .iPadOS,   platformVersion: "6.0"),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "tvOS"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced ==  "8.0")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced ==  "7.0")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced ==  "6.0")
        #expect(renderPlatforms.first(where: { $0.name == "tvOS"         })?.introduced == "10.0")
    }
    
    @Test
    func unavailableDefaultPlatformsDoNotRemovePlatformsWithSourceAvailability() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            // This catalog contains two symbol graph files. One with iOS availability and one with Mac Catalyst availability for the same symbol.
            for (domainName, environment, introducedVersion) in [
                ("iOS",         nil,      "10.0"),
                ("macCatalyst", "macabi", "12.0")
            ] {
                JSONFile(name: "ModuleName-\(domainName).symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: .init(operatingSystem: .init(name: "ios"), environment: environment), symbols: [
                    makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                        .init(domainName: domainName, introduced: introducedVersion, deprecated: nil)
                    ])
                ]))
            }
            
            InfoPlist(defaultAvailability: [
                .init(unavailablePlatformName: .iOS),      // This configuration doesn't remove the in-source "iOS" availability from above
                .init(unavailablePlatformName: .iPadOS),
                .init(unavailablePlatformName: .catalyst), // This configuration doesn't remove the in-source "macCatalyst" availability from above
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "Mac Catalyst"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "10.0")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       }) == nil)
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "12.0")
    }
    
    @Test
    func platformSpecificSymbolWithoutInSourceAvailabilityDoesNotDisplayDefaultAvailabilityForOtherPlatforms() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(name: "ModuleName-tvos.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.tvOS, symbols: [
                makeSymbol(id: "first-symbol-id", kind: .class, pathComponents: ["First"]) // No in-source availability attributes.
            ]))
            
            JSONFile(name: "ModuleName-catalyst.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.catalyst, symbols: [
                makeSymbol(id: "first-symbol-id",  kind: .class, pathComponents: ["First"]),  // No in-source availability attributes.
                makeSymbol(id: "second-symbol-id", kind: .class, pathComponents: ["Second"]), // No in-source availability attributes.
            ]))
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .tvOS, platformVersion: nil),
                .init(platformName: .iOS,  platformVersion: nil),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let firstNode  = try #require(context.documentationCache["first-symbol-id"])
        let secondNode = try #require(context.documentationCache["second-symbol-id"])
        let converter = DocumentationContextConverter(context: context, renderContext: .init(documentationContext: context))
        
        let firstRenderPlatforms  = try #require(converter.renderNode(for: firstNode )?.metadata.platforms)
        let secondRenderPlatforms = try #require(converter.renderNode(for: secondNode)?.metadata.platforms)
        #expect(firstRenderPlatforms.compactMap(\.name)  == ["iOS", "Mac Catalyst", "tvOS"])
        #expect(secondRenderPlatforms.compactMap(\.name) == ["iOS", "Mac Catalyst"],
                "The 'Second' symbol is not present in the tvOS symbol graph, so it shouldn't have any tvOS availability")
    }
    
    @Test
    func platformSpecificSymbolWithInSourceAvailabilityDoesNotDisplayDefaultAvailabilityForOtherPlatforms() async throws {
        let macOSOnlySymbol = makeSymbol(id: "macOS-only-symbol", kind: .class, pathComponents: ["MacOSOnlyClass"], availability: [
            makeAvailabilityItem(domainName: "macOS", introduced: .init(major: 14, minor: 0, patch: 0))
        ])

        let catalog = Folder(name: "unit-test.docc") {
            for (platformName, symbols) in [
                ("macos",   [macOSOnlySymbol]),
                ("ios",     []),
                ("watchos", [])
            ] {
                JSONFile(name: "ModuleName-\(platformName).symbols.json", content: makeSymbolGraph(
                    moduleName: "ModuleName",
                    platform: .init(operatingSystem: .init(name: platformName)),
                    symbols: symbols
                ))
            }
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .macOS,   platformVersion: "10.0"),
                .init(platformName: .iOS,     platformVersion: "10.0"),
                .init(platformName: .watchOS, platformVersion: "10.0"),
            ])
        }

        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "macOS-only-symbol", in: context)
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.map(\.name) == ["macOS"])
        #expect(renderPlatforms.map(\.introduced) == ["14.0"])
    }
    
    @Test
    func fillsVersionFromDefaultAvailability() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.macOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"]) // No explicit availability
            ]))
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .macOS, platformVersion: "10.0")
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["macOS"])
        #expect(renderPlatforms.first(where: { $0.name == "macOS" })?.introduced == "10.0")
    }
    
    @Test
    func prefersMoreSpecificDefaultAvailabilityWhenThereIsNoSourceAvailability() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.catalyst, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"]) // No in-source availability attributes.
            ]))
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS,      platformVersion: "2.3"),
                .init(platformName: .catalyst, platformVersion: "4.5"),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "2.3")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "2.3")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "4.5",
                "The Mac Catalyst 'default' availability from the Info.plist is more specific than the 'fallback' from the 'default' iOS availability (also from the Info.plist)")
    }
    
    @Test(arguments: ["swift", "SWIFT", "SwIfT"])
    func capitalizesRecognizedPlatformNamesInDefaultAvailability(_ swiftPlatformSpelling: String) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "symbol-id", kind: .class, pathComponents: ["SomeClass"]),
            ]))
            
            InfoPlist(defaultAvailability: [
                .init(platformName: PlatformName(rawValue: swiftPlatformSpelling), platformVersion: "1.2.3")
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let renderNode = try makeRenderNode(symbolID: "symbol-id", in: context)
        #expect(renderNode.platformNamesAndIntroducedVersions() == ["Swift 1.2.3"])
    }
    
    @Test(arguments: [
        // iOS behaves differently from other platforms and is tested separately below
        (PlatformName.catalyst, Self.catalyst),
        (PlatformName.macOS,    Self.macOS),
        (PlatformName.watchOS,  Self.watchOS),
        (PlatformName.tvOS,     Self.tvOS),
        (PlatformName.visionOS, Self.visionOS),
    ], [
        "1.2.3", nil
    ])
    func symbolsDisplayDefaultAvailability(platformInfo: (name: PlatformName, platform: SymbolGraph.Platform), defaultVersion: String?) async throws {
        let platformName = platformInfo.name
        let platform     = platformInfo.platform
        
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                makeSymbol(id: "symbol-id", kind: .struct, pathComponents: ["SomeStruct"]),
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: platformName, platformVersion: defaultVersion),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let expectedVersionString = defaultVersion ?? "<no-version>"
        
        let moduleReference = try #require(context.soleRootModuleReference)
        let moduleRenderNode = try makeRenderNode(for: moduleReference, in: context)
        #expect(moduleRenderNode.platformNamesAndIntroducedVersions() == ["\(platformName.displayName) \(expectedVersionString)"])
        
        let renderNode = try makeRenderNode(symbolID: "symbol-id", in: context)
        #expect(renderNode.platformNamesAndIntroducedVersions() == ["\(platformName.displayName) \(expectedVersionString)"])
    }
    
    @Test
    func symbolsFallbackForVersionlessDefaultAvailabilityWheniOSSymbolGraphIsPresent() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                makeSymbol(id: "symbol-id", kind: .struct, pathComponents: ["SomeStruct"]),
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: nil),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let moduleReference = try #require(context.soleRootModuleReference)
        let moduleRenderNode = try makeRenderNode(for: moduleReference, in: context)
        
        // Module availability does not list fallbacks for versionless default availability (rdar://194172311)
        #expect(moduleRenderNode.metadata.platforms?.map(\.name) == ["iOS"])
        
        let reference = try #require(context.documentationCache.reference(symbolID: "symbol-id"))
        let renderNode = try makeRenderNode(for: reference, in: context)
        
        #expect(renderNode.metadata.platforms?.map(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
    }
    
    @Test
    func symbolsApplyFallbacksForVersionedDefaultAvailability() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                makeSymbol(id: "symbol-id", kind: .struct, pathComponents: ["SomeStruct"]),
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: "1.2.3"),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let moduleReference = try #require(context.soleRootModuleReference)
        let moduleRenderNode = try makeRenderNode(for: moduleReference, in: context)
        
        #expect(moduleRenderNode.platformNamesAndIntroducedVersions() == ["iOS 1.2.3", "iPadOS 1.2.3", "Mac Catalyst 1.2.3"])
        
        let renderNode = try makeRenderNode(symbolID: "symbol-id", in: context)
        #expect(renderNode.platformNamesAndIntroducedVersions() == ["iOS 1.2.3", "iPadOS 1.2.3", "Mac Catalyst 1.2.3"])
    }
    
    @Test(arguments: ["1.2.3", nil])
    func symbolsDoesNotDisplayDefaultAvailabilityForPlatformWhereItIsUnavailable(defaultVersion: String?) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(name: "ModuleName-1.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.macOS, symbols: [
                makeSymbol(id: "mac-only-symbol-id", kind: .struct, pathComponents: ["SomeStruct"]),
            ]))
            JSONFile(name: "ModuleName-2.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                // symbol is not present in this iOS symbol graph
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: defaultVersion),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let renderNode = try makeRenderNode(symbolID: "mac-only-symbol-id", in: context)
        #expect(renderNode.platformNamesAndIntroducedVersions() == nil)
    }
    
    @Test
    func symbolsDoesNotFallbackForVersionlessDefaultAvailability() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.macOS, symbols: [
                makeSymbol(id: "symbol-id", kind: .struct, pathComponents: ["SomeStruct"]),
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS,   platformVersion: nil),
                .init(platformName: .macOS, platformVersion: nil),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let moduleReference = try #require(context.soleRootModuleReference)
        let moduleRenderNode = try makeRenderNode(for: moduleReference, in: context)
        
        #expect(moduleRenderNode.metadata.platforms?.map(\.name) == ["iOS", "macOS"])
        
        let reference = try #require(context.documentationCache.reference(symbolID: "symbol-id"))
        let renderNode = try makeRenderNode(for: reference, in: context)
        
        #expect(renderNode.metadata.platforms?.map(\.name) == ["iOS", "macOS"])
    }
    
    @Test
    func symbolsFallbackForVersionedDefaultAvailability() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.macOS, symbols: [
                makeSymbol(id: "symbol-id", kind: .struct, pathComponents: ["SomeStruct"]),
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS,   platformVersion: "1.1"),
                .init(platformName: .macOS, platformVersion: "2.2"),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let moduleReference = try #require(context.soleRootModuleReference)
        let moduleRenderNode = try makeRenderNode(for: moduleReference, in: context)
        
        #expect(moduleRenderNode.metadata.platforms?.map(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS"])
        #expect(moduleRenderNode.metadata.platforms?.map(\.introduced)  == ["1.1", "1.1", "1.1", "2.2", ])
        
        let reference = try #require(context.documentationCache.reference(symbolID: "symbol-id"))
        let renderNode = try makeRenderNode(for: reference, in: context)
        
        #expect(renderNode.metadata.platforms?.map(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS"])
        #expect(renderNode.metadata.platforms?.map(\.introduced)  == ["1.1", "1.1", "1.1", "2.2", ])
    }
    
    @Test(arguments: Self.allMainPlatforms)
    func symbolsDoesNotDisplayFoundInSymbolGraphAvailabilityWithoutOtherAvailabilityInformation(platform: SymbolGraph.Platform) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                makeSymbol(id: "symbol-id", kind: .struct, pathComponents: ["SomeStruct"]),
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let moduleReference = try #require(context.soleRootModuleReference)
        let moduleRenderNode = try makeRenderNode(for: moduleReference, in: context)
        
        #expect(moduleRenderNode.metadata.platforms?.map(\.name) == nil)
        
        let reference = try #require(context.documentationCache.reference(symbolID: "symbol-id"))
        let renderNode = try makeRenderNode(for: reference, in: context)
        
        #expect(renderNode.metadata.platforms?.map(\.name) == nil)
    }
    
    @Test(arguments: ["1.2.3", nil])
    func symbolsDisplayFoundInSymbolGraphAvailabilityWhenThereIsDefaultAvailability(defaultVersion: String?) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            for (index, platform) in [Self.iOS, Self.tvOS].enumerated() {
                JSONFile(name: "ModuleName-\(index).symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                    makeSymbol(id: "symbol-id", kind: .struct, pathComponents: ["SomeStruct"]),
                ]))
            }
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS,   platformVersion: defaultVersion),
                .init(platformName: .macOS, platformVersion: defaultVersion),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let moduleReference = try #require(context.soleRootModuleReference)
        let moduleRenderNode = try makeRenderNode(for: moduleReference, in: context)
        
        // Module availability does not display any found-in-symbol-graph information (rdar://194192740).
        if defaultVersion == nil {
            // Module availability does not list fallbacks for versionless default availability (rdar://194172311)
            #expect(moduleRenderNode.metadata.platforms?.map(\.name) == ["iOS", "macOS"])
        } else {
            #expect(moduleRenderNode.metadata.platforms?.map(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS"])
        }
        
        let reference = try #require(context.documentationCache.reference(symbolID: "symbol-id"))
        let renderNode = try makeRenderNode(for: reference, in: context)
        
        #expect(renderNode.metadata.platforms?.map(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS", "tvOS"])
    }
    
    @Test(arguments: [
        // iOS behaves differently from other platforms and is tested separately below
        (PlatformName.catalyst, Self.catalyst),
        (PlatformName.macOS,    Self.macOS),
        (PlatformName.watchOS,  Self.watchOS),
        (PlatformName.tvOS,     Self.tvOS),
        (PlatformName.visionOS, Self.visionOS),
    ], [
        "1.2.3", nil
    ])
    func symbolWithWildcardUnconditionalDeprecationDisplayDefaultAvailability(platformInfo: (name: PlatformName, platform: SymbolGraph.Platform), defaultVersion: String?) async throws {
        let platformName = platformInfo.name
        let platform     = platformInfo.platform
        
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                makeSymbol(id: "symbol-id", kind: .struct, pathComponents: ["SomeStruct"], availability: [
                    .init(domainName: nil, introduced: nil, deprecated: nil, isUnconditionallyDeprecated: true),
                ]),
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: platformName, platformVersion: defaultVersion),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let expectedVersionString = defaultVersion ?? "<no-version>"
        
        let moduleReference = try #require(context.soleRootModuleReference)
        let moduleRenderNode = try makeRenderNode(for: moduleReference, in: context)
        #expect(moduleRenderNode.platformNamesAndIntroducedVersions() == ["\(platformName.displayName) \(expectedVersionString)"])
        
        let renderNode = try makeRenderNode(symbolID: "symbol-id", in: context)
        #expect(renderNode.platformNamesAndIntroducedVersions() == ["\(platformName.displayName) \(expectedVersionString)"])
    }
    
    // MARK: In-Source Availability
    
    @Test(arguments: Self.allMainPlatforms)
    func symbolWithoutAvailabilityAttributesDoesNotDisplayAnyPlatforms(_ platform: SymbolGraph.Platform) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [])
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        #expect(renderNode.metadata.platforms == nil)
    }
    
    @Test(arguments: Self.allMainPlatforms)
    func displaysInSourceAvailabilityForAllPlatformsWhenThereIsOnlyOneSymbolGraph(_ platform: SymbolGraph.Platform) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    // In-source availability attributes for many platforms
                    .init(domainName: "iOS",         introduced: "1.1", deprecated: nil),
                    .init(domainName: "macCatalyst", introduced: "2.2", deprecated: nil),
                    .init(domainName: "macOS",       introduced: "3.3", deprecated: nil),
                    .init(domainName: "tvOS",        introduced: "4.4", deprecated: nil),
                    .init(domainName: "visionOS",    introduced: "5.5", deprecated: nil),
                    .init(domainName: "watchOS",     introduced: "6.6", deprecated: nil),
                ])
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS", "tvOS", "visionOS", "watchOS"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "1.1")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "1.1")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "2.2")
        #expect(renderPlatforms.first(where: { $0.name == "macOS"        })?.introduced == "3.3")
        #expect(renderPlatforms.first(where: { $0.name == "tvOS"         })?.introduced == "4.4")
        #expect(renderPlatforms.first(where: { $0.name == "visionOS"     })?.introduced == "5.5")
        #expect(renderPlatforms.first(where: { $0.name == "watchOS"      })?.introduced == "6.6")
    }
    
    @Test(arguments: [
        SymbolGraph.Platform(operatingSystem: .init(name: "ios")),
        SymbolGraph.Platform(operatingSystem: .init(name: "ios"), environment: "macabi"), // Mac Catalyst
        SymbolGraph.Platform(operatingSystem: .init(name: "macosx")),
        SymbolGraph.Platform(operatingSystem: .init(name: "macos")),
        SymbolGraph.Platform(operatingSystem: .init(name: "watchos")),
        // tvOS and visionOS have custom symbol graphs in this test
    ])
    func symbolsMissingFromSpecificPlatformsDoNotDisplayInSourceAvailabilityForThosePlatforms(_ platform: SymbolGraph.Platform) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(name: "ModuleName-\(platform.operatingSystem!.name).symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    // In-source availability attributes for many platforms
                    .init(domainName: "iOS",         introduced: "1.1", deprecated: nil),
                    .init(domainName: "macCatalyst", introduced: "2.2", deprecated: nil),
                    .init(domainName: "macOS",       introduced: "3.3", deprecated: nil),
                    .init(domainName: "tvOS",        introduced: "4.4", deprecated: nil),
                    .init(domainName: "visionOS",    introduced: "5.5", deprecated: nil),
                    .init(domainName: "watchOS",     introduced: "6.6", deprecated: nil),
                ])
            ]))
            
            // The symbol from above doesn't exist in the symbol graphs for tvOS and visionOS.
            for name in ["tvos", "visionos"] {
                JSONFile(name: "ModuleName-\(name).symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: .init(operatingSystem: .init(name: name)), symbols: [
                    // no symbols
                ]))
            }
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        #expect(context.inputs.symbolGraphURLs.count == 3)
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        withKnownIssue("Platform specific symbols shouldn't display 'default' availability for other platforms (rdar://173691006)") {
            #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS", "watchOS"])
        }
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "1.1")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "1.1")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "2.2")
        #expect(renderPlatforms.first(where: { $0.name == "macOS"        })?.introduced == "3.3")
        withKnownIssue("Platform specific symbols shouldn't display 'default' availability for other platforms (rdar://173691006)") {
            #expect(renderPlatforms.first(where: { $0.name == "tvOS"         }) == nil)
            #expect(renderPlatforms.first(where: { $0.name == "visionOS"     }) == nil)
        }
        #expect(renderPlatforms.first(where: { $0.name == "watchOS"      })?.introduced == "6.6")
    }
    
    @Test(arguments: [true, false])
    func platformSpecificSymbolOnlyDisplaysItsOwnAvailability(withUnavailablePlatformsInInfoPlist: Bool) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(name: "ModuleName-ios.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: .init(operatingSystem: .init(name: "ios"), environment: nil), symbols: [
                makeSymbol(id: "first-symbol-id", kind: .class, pathComponents: ["First"], availability: [
                    .init(domainName: "iOS", introduced: "10.0", deprecated: nil)
                ])
            ]))
            
            JSONFile(name: "ModuleName-catalyst.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.catalyst, symbols: [
                makeSymbol(id: "first-symbol-id", kind: .class, pathComponents: ["First"], availability: [
                    .init(domainName: "macCatalyst", introduced: "12.0", deprecated: nil)
                ]),
                makeSymbol(id: "second-symbol-id", kind: .class, pathComponents: ["Second"], availability: [
                    .init(domainName: "macCatalyst", introduced: "12.0", deprecated: nil)
                ]),
            ]))
            
            if withUnavailablePlatformsInInfoPlist {
                InfoPlist(defaultAvailability: [
                    .init(unavailablePlatformName: .iOS),
                    .init(unavailablePlatformName: .iPadOS),
                    .init(unavailablePlatformName: .catalyst),
                ])
            }
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let firstNode  = try #require(context.documentationCache["first-symbol-id"])
        let secondNode = try #require(context.documentationCache["second-symbol-id"])
        
        let converter = DocumentationContextConverter(context: context, renderContext: .init(documentationContext: context))
        let firstRenderNode  = try #require(converter.renderNode(for: firstNode))
        let secondRenderNode = try #require(converter.renderNode(for: secondNode))
        
        let firstRenderPlatforms  = try #require(firstRenderNode.metadata.platforms)
        let secondRenderPlatforms = try #require(secondRenderNode.metadata.platforms)
        
        if withUnavailablePlatformsInInfoPlist {
            #expect(firstRenderPlatforms.compactMap(\.name) == ["iOS", "Mac Catalyst"])
            
            #expect(firstRenderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "10.0")
            #expect(firstRenderPlatforms.first(where: { $0.name == "iPadOS"       }) == nil)
            #expect(firstRenderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "12.0")
            
        } else {
            #expect(firstRenderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
            
            #expect(firstRenderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "10.0")
            #expect(firstRenderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "10.0")
            #expect(firstRenderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "12.0")
        }
        #expect(secondRenderPlatforms.compactMap(\.name) == ["Mac Catalyst"])
        #expect(secondRenderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "12.0")
    }
    
    @Test
    func unifiesCatalystAvailabilityWithDifferentSpellingFromDifferentSources() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(name: "ModuleName-tvos.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.tvOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: "tvOS", introduced: "12.0", deprecated: nil)
                ])
            ]))
            
            JSONFile(name: "ModuleName-catalyst.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.catalyst, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    // Even when the domain name is lowercased in the in-source availability attribute, DocC should unify it with the Info.plist information
                    .init(domainName: "maccatalyst", introduced: "15.2", deprecated: nil)
                ]),
            ]))
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .catalyst, platformVersion: "1.0")
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["Mac Catalyst", "tvOS"])
        
        #expect(renderPlatforms.first(where: { $0.name == "tvOS"         })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "15.2")
    }
    
    @Test
    func fallbackFromSourceAvailabilityTakesPrecedenceOverDefaultAvailability() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(name: "ModuleName-catalyst.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.catalyst, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    // In the Mac Catalyst symbol graph file, the symbol only has iOS availability
                    .init(domainName: "iOS", introduced: "12.0", deprecated: nil)
                ]),
            ]))
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .catalyst, platformVersion: "5.5")
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "12.0")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "12.0")
    }
    
    enum FakeExtensionGraph: Equatable, CaseIterable {
        case iOS, catalyst
    }
    
    @Test(arguments: FakeExtensionGraph.allCases)
    func mergingAvailabilityInformationFromDifferentPlatforms(_ fakeExtensionGraph: FakeExtensionGraph) async throws {
        // This test (which is rewritten based on a rather old test) tries to enforce a loading order by pretending that a main symbol graph file is an extension symbol graph file.
        // There could be unforeseen side effects and consequences of this behavior and future loading correctness changes _could_ break this test.
        // If this test break because of an intentional loading correctness change (but all other tests are fine) then we should likely remove this specific test.
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(name: "\(fakeExtensionGraph == .iOS ? "FakeExtension@" : "")ModuleName.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: .init(operatingSystem: .init(name: "ios"), environment: nil), symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: "iOS",     introduced: nil,     deprecated: "13.0"),
                    .init(domainName: "macOS",   introduced: "10.15", deprecated: nil),
                    .init(domainName: "tvOS",    introduced: "13.0",  deprecated: nil),
                    .init(domainName: "watchOS", introduced:  "6.0",  deprecated: nil),
                ]),
            ]))
            
            JSONFile(name: "\(fakeExtensionGraph == .catalyst ? "FakeExtension@" : "")ModuleName.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.catalyst, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    // Change the symbol's availability to have some differing data to verify
                    .init(domainName: "iOS",         introduced: "7.0", deprecated: nil),
                    .init(domainName: "macCatalyst", introduced: "1.0", deprecated: nil),
                ]),
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS", "tvOS", "watchOS"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"    })?.deprecated == "13.0")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS" })?.deprecated == "13.0")
        
        #expect(renderPlatforms.first(where: { $0.name == "macOS"        })?.introduced == "10.15")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced ==  "1.0")
        #expect(renderPlatforms.first(where: { $0.name == "tvOS"         })?.introduced == "13.0")
        #expect(renderPlatforms.first(where: { $0.name == "watchOS"      })?.introduced ==  "6.0")
    }
    
    @Test(arguments: [
        SymbolGraph.Platform(operatingSystem: .init(name: "ios")),
        SymbolGraph.Platform(operatingSystem: .init(name: "ios"), environment: "macabi"), // Mac Catalyst
        SymbolGraph.Platform(operatingSystem: .init(name: "macos")),
    ])
    func filtersOutUnconditionallyUnavailablePlatforms(_ unavailablePlatform: SymbolGraph.Platform) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    // In-source availability attributes for many platforms
                    .init(domainName: "iOS",         introduced: "1.1", deprecated: nil, isUnconditionallyUnavailable: unavailablePlatform.name == "iOS"),
                    .init(domainName: "macCatalyst", introduced: "2.2", deprecated: nil, isUnconditionallyUnavailable: unavailablePlatform.name == "macCatalyst"),
                    .init(domainName: "macOS",       introduced: "3.3", deprecated: nil, isUnconditionallyUnavailable: unavailablePlatform.name == "macOS"),
                ])
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        switch unavailablePlatform.name {
        case "iOS":
            #expect(renderPlatforms.compactMap(\.name) == [/*no iOS & iPadOS*/ "Mac Catalyst", "macOS"], "Both iOS and iPadOS should be filtered out when iOS is unconditionally unavailable")
            
            #expect(renderPlatforms.first(where: { $0.name == "iOS"          }) == nil)
            #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       }) == nil)
            #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "2.2")
            #expect(renderPlatforms.first(where: { $0.name == "macOS"        })?.introduced == "3.3")
            
        case "macCatalyst":
            #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", /*no Catalyst*/ "macOS"], "Mac Catalyst should be filtered out when it's unconditionally unavailable")
            
            #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "1.1")
            #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "1.1")
            #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" }) == nil)
            #expect(renderPlatforms.first(where: { $0.name == "macOS"        })?.introduced == "3.3")
            
        case "macOS":
            #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst" /*no macOS*/], "macOS should be filtered out when it's unconditionally unavailable")
            
            #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "1.1")
            #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "1.1")
            #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "2.2")
            #expect(renderPlatforms.first(where: { $0.name == "macOS"        }) == nil)
            
        case let other:
            Issue.record("Unexpected platform name \(other)")
        }
    }
    
    @Test
    func doesNotRenderObsoleteAvailability() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    makeAvailabilityItem(domainName: "iOS", obsoleted: .init(major: 1, minor: 2, patch: 3))
                ])
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        // Availability items that are obsolete are not rendered in the final documentation.
        // So the symbol has no platforms to display at all.
        #expect(renderNode.metadata.platforms == nil)
    }
    
    @Test(arguments: Self.allMainPlatforms)
    func symbolDisplaysAppExtensionsInterspersedAmongPlatforms(_ platform: SymbolGraph.Platform) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability:
                    // In-source availability attributes for many platforms and their respective app extensions
                    zip(1..., ["iOS", "macCatalyst", "macOS", "tvOS", "watchOS", "visionOS"]).flatMap { (version: Int, name: String) in
                    [
                        .init(domainName: name,                  introduced: "\(version).\(version)", deprecated: nil),
                        .init(domainName: "\(name)AppExtension", introduced: "\(version).\(version)", deprecated: nil),
                    ]
                })
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == [
            "iOS",          "iOS App Extension",
            "iPadOS",
            "Mac Catalyst", "Mac Catalyst App Extension",
            "macOS",        "macOS App Extension",
            "tvOS",         "tvOS App Extension",
            "visionOS",     "visionOS App Extension",
            "watchOS",      "watchOS App Extension",
        ])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"                        })?.introduced == "1.1")
        #expect(renderPlatforms.first(where: { $0.name == "iOS App Extension"          })?.introduced == "1.1")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst"               })?.introduced == "2.2")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst App Extension" })?.introduced == "2.2")
        #expect(renderPlatforms.first(where: { $0.name == "macOS"                      })?.introduced == "3.3")
        #expect(renderPlatforms.first(where: { $0.name == "macOS App Extension"        })?.introduced == "3.3")
        #expect(renderPlatforms.first(where: { $0.name == "tvOS"                       })?.introduced == "4.4")
        #expect(renderPlatforms.first(where: { $0.name == "tvOS App Extension"         })?.introduced == "4.4")
        #expect(renderPlatforms.first(where: { $0.name == "watchOS"                    })?.introduced == "5.5")
        #expect(renderPlatforms.first(where: { $0.name == "watchOS App Extension"      })?.introduced == "5.5")
        #expect(renderPlatforms.first(where: { $0.name == "visionOS"                   })?.introduced == "6.6")
        #expect(renderPlatforms.first(where: { $0.name == "visionOS App Extension"     })?.introduced == "6.6")
    }
    
    @Test(arguments: ["swift", "SWIFT", "SwIfT"])
    func capitalizesRecognizedPlatformNamesForInSourceAvailabilityAttribute(_ swiftPlatformSpelling: String) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: swiftPlatformSpelling, introduced: "6.4.1", deprecated: nil),
                ]),
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let renderNode = try makeRenderNode(symbolID: "symbol-id", in: context)
        #expect(renderNode.platformNamesAndIntroducedVersions() == ["Swift 6.4.1"])
    }
    
    // MARK: Deprecations
    
    @Test(arguments: Self.allMainPlatforms)
    func symbolIsConsideredDeprecatedWhenAllPlatformsHaveDeprecatedVersion(_ platform: SymbolGraph.Platform) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    // In-source availability attributes for many platforms
                    .init(domainName: "iOS",         introduced: nil, deprecated: "1.1"),
                    .init(domainName: "macCatalyst", introduced: nil, deprecated: "2.2"),
                    .init(domainName: "macOS",       introduced: nil, deprecated: "3.3"),
                    .init(domainName: "tvOS",        introduced: nil, deprecated: "4.4"),
                    .init(domainName: "visionOS",    introduced: nil, deprecated: "5.5"),
                    .init(domainName: "watchOS",     introduced: nil, deprecated: "6.6"),
                ])
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        if platform == Self.iOS {
            #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS", "tvOS", "visionOS", "watchOS"])
        } else {
            // ???: Why do we only fill "iPadOS" availability from the iOS symbol graph? (rdar://172280267)
            #expect(renderPlatforms.compactMap(\.name) == ["iOS", "Mac Catalyst", "macOS", "tvOS", "visionOS", "watchOS"])
        }
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.deprecated == "1.1")
        if platform == Self.iOS {
            #expect(renderPlatforms.first(where: { $0.name == "iPadOS"   })?.deprecated == "1.1")
        } else {
            #expect(renderPlatforms.first(where: { $0.name == "iPadOS"   }) == nil)
        }
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.deprecated == "2.2")
        #expect(renderPlatforms.first(where: { $0.name == "macOS"        })?.deprecated == "3.3")
        #expect(renderPlatforms.first(where: { $0.name == "tvOS"         })?.deprecated == "4.4")
        #expect(renderPlatforms.first(where: { $0.name == "visionOS"     })?.deprecated == "5.5")
        #expect(renderPlatforms.first(where: { $0.name == "watchOS"      })?.deprecated == "6.6")
        
        #expect(renderReference.isDeprecated)
    }
    
    @Test
    func symbolAvailableOnOnePlatformIsNotConsideredDeprecated() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: "iOS",   introduced:  "9.2", deprecated: nil),
                    .init(domainName: "macOS", introduced: "10.7", deprecated: "10.9.2"),
                ]),
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced ==  "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced ==  "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced ==  "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "macOS"        })?.introduced == "10.7")
        #expect(renderPlatforms.first(where: { $0.name == "macOS"        })?.deprecated == "10.9.2")
        
        #expect(renderReference.isDeprecated == false)
    }

    @Test
    func symbolObsoletedOnAllPlatformsIsConsideredDeprecated() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    makeAvailabilityItem(domainName: "iOS", introduced: .init(major: 4, minor: 0, patch: 0), deprecated: nil, obsoleted: .init(major: 26, minor: 0, patch: 0)),
                    makeAvailabilityItem(domainName: "macOS", introduced: .init(major: 4, minor: 0, patch: 0), deprecated: nil, obsoleted: .init(major: 26, minor: 0, patch: 0)),
                ]),
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        #expect(renderNode.metadata.platforms == nil)
        #expect(renderReference.isDeprecated)
    }

    @Test
    func symbolObsoletedOnOnePlatformIsNotConsideredDeprecated() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    makeAvailabilityItem(domainName: "iOS", introduced: .init(major: 4, minor: 0, patch: 0), obsoleted: .init(major: 26, minor: 0, patch: 0)),
                    makeAvailabilityItem(domainName: "macOS", introduced: .init(major: 10, minor: 7, patch: 0)),
                ]),
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        #expect(renderNode.metadata.platforms?.compactMap(\.name) == ["macOS"])
        #expect(renderReference.isDeprecated == false)
    }

    // MARK: Module availability
    
    @Test(arguments: Self.allMainPlatforms)
    func moduleWithoutAvailabilityInformationIsNotConsideredDeprecated(_ platform: SymbolGraph.Platform) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"]),
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let moduleReference = try #require(context.soleRootModuleReference)
        let symbolReference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        for reference in [moduleReference, symbolReference] {
            let (renderNode, topicReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
            #expect(renderNode.isDeprecated == false)
            #expect(topicReference.isDeprecated == false)
            #expect(renderNode.metadata.platforms == nil)
        }
    }
    
    @Test
    func moduleFillsInFallbackAvailabilityFromVersionedDefaultAvailability() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"]),
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: "8.0")
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let moduleReference = try #require(context.soleRootModuleReference)
        let symbolReference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        for reference in [moduleReference, symbolReference] {
            let renderNode = try makeRenderNode(for: reference, in: context)
            let renderPlatforms = try #require(renderNode.metadata.platforms)
            #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
            for platform in renderPlatforms {
                #expect(platform.introduced == "8.0", "\(platform.name ?? "")")
            }
            #expect(renderNode.isDeprecated == false)
        }
    }
    
    @Test(arguments: [true, false])
    func moduleDisplaysDirectiveAvailability(alsoHasDefaultAvailability: Bool) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"]),
            ]))
            if alsoHasDefaultAvailability {
                InfoPlist(defaultAvailability: [
                    .init(platformName: .iOS,   platformVersion: nil),
                    .init(platformName: .macOS, platformVersion: "1.2.3"),
                ])
            }
            TextFile(name: "ModuleName.md", utf8Content: """
            # ``ModuleName``
            
            @Metadata {
                @Available(CustomPlatform, introduced: "1.2.4")
                @Available(iOS, introduced: "4.5.6")
                @Available(iPadOS, introduced: "4.5")
                @Available(macOS, introduced: "6.7.8")
            }
            """)
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let moduleReference = try #require(context.soleRootModuleReference)
        let moduleRenderNode = try makeRenderNode(for: moduleReference, in: context)
        #expect(moduleRenderNode.platformNamesAndIntroducedVersions() == [
            "iOS 4.5.6",
            "iPadOS 4.5", // Specifies its own availability in a directive
            "Mac Catalyst 4.5.6", // Derived from iOS
            "macOS 6.7.8",
            "CustomPlatform 1.2.4",
        ])
    }
    
    @Test(arguments: ["9.2", nil])
    func symbolAvailableOnOnePlatformIsNotConsideredDeprecatedWhenDefaultAvailable(defaultIntroducedVersion: String?) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: "macOS", introduced: "10.7", deprecated: "10.9.2"),
                ]),
            ]))
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: defaultIntroducedVersion)
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        if defaultIntroducedVersion != nil {
            #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS"])
        } else {
            // ???: Why do we not want fallback platforms in when there's no introduced version? (rdar://171807245)
            #expect(renderPlatforms.compactMap(\.name) == ["iOS", "macOS"])
        }
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == defaultIntroducedVersion)
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == defaultIntroducedVersion)
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == defaultIntroducedVersion)
        #expect(renderPlatforms.first(where: { $0.name == "macOS"        })?.introduced == "10.7")
        #expect(renderPlatforms.first(where: { $0.name == "macOS"        })?.deprecated == "10.9.2")
        
        #expect(renderReference.isDeprecated == false)
    }

    @Test(arguments: DirectiveLocation.allCases)
    func symbolIsConsideredDeprecatedWhenOnlyAvailableDirectiveHasDeprecatedVersion(_ directiveLocation: DirectiveLocation) async throws {
        let availableDirective = """
        @Metadata {
          @Available(iOS, introduced: "9.2", deprecated: "13.0")
        }
        """
        
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], docComment: """
                    Some in-source documentation for this class.
                    
                    \(directiveLocation == .inSourceComment ? availableDirective : "")
                    """, availability: []) // No availability _attributes_ for this symbol
            ]))
            
            TextFile(name: "SomeClass.md", utf8Content: """
            # ``SomeClass``
            
            Some additional documentation for this class.
            \(directiveLocation == .extensionFile ? availableDirective : "")
            """)
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let node = try #require(context.documentationCache["some-symbol-id"])
        #expect(node.metadata?.availability.count == 1)
        let directiveAvailability = node.metadata?.availability.first
        #expect(directiveAvailability?.platform.rawValue       == "iOS")
        #expect(directiveAvailability?.introduced.description  ==  "9.2.0")
        #expect(directiveAvailability?.deprecated?.description == "13.0.0")
        
        let converter = DocumentationContextConverter(context: context, renderContext: .init(documentationContext: context))
        let renderNode = try #require(converter.renderNode(for: node))
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced ==  "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced ==  "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced ==  "9.2")
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.deprecated == "13.0")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.deprecated == "13.0")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.deprecated == "13.0")
        
        let renderReference = try #require(converter.renderContext.store.content(for: node.reference)?.renderReference as? TopicRenderReference)
        #expect(renderReference.isDeprecated)
    }
    
    @Test
    func articleIsConsideredDeprecatedWhenOnlyAvailableDirectiveHasDeprecatedVersion() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: []))
            
            TextFile(name: "SomeArticle.md", utf8Content: """
            # Some article 
            
            @Metadata {
              @Available(iOS, introduced: "9.2", deprecated: "13.0")
            }
            """)
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.knownPages.first(where: { $0.lastPathComponent == "SomeArticle" }))
        let node = try #require(context.documentationCache[reference])
        #expect(node.metadata?.availability.count == 1)
        let directiveAvailability = node.metadata?.availability.first
        #expect(directiveAvailability?.platform.rawValue       == "iOS")
        #expect(directiveAvailability?.introduced.description  ==  "9.2.0")
        #expect(directiveAvailability?.deprecated?.description == "13.0.0")
        
        let converter = DocumentationContextConverter(context: context, renderContext: .init(documentationContext: context))
        let renderNode = try #require(converter.renderNode(for: node))
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced ==  "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced ==  "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced ==  "9.2")
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.deprecated == "13.0")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.deprecated == "13.0")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.deprecated == "13.0")
        
        let renderReference = try #require(converter.renderContext.store.content(for: node.reference)?.renderReference as? TopicRenderReference)
        #expect(renderReference.isDeprecated)
    }
    
    @Test(arguments: DirectiveLocation.allCases)
    func symbolIsNotConsideredDeprecatedWhenOnlySomeAvailableDirectivesHaveDeprecatedVersion(_ directiveLocation: DirectiveLocation) async throws {
        let availableDirective = """
        @Metadata {
          @Available(iOS,   introduced: "9.2",  deprecated: "13.0")
          @Available(macOS, introduced: "10.14")
        }
        """
        
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], docComment: """
                    Some in-source documentation for this class.
                    
                    \(directiveLocation == .inSourceComment ? availableDirective : "")
                    """, availability: []) // No availability _attributes_ for this symbol
            ]))
            
            TextFile(name: "SomeClass.md", utf8Content: """
            # ``SomeClass``
            
            Some additional documentation for this class.
            \(directiveLocation == .extensionFile ? availableDirective : "")
            """)
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let node = try #require(context.documentationCache["some-symbol-id"])
        #expect(node.metadata?.availability.count == 2)
        let iOSDirectiveAvailability = node.metadata?.availability.first
        #expect(iOSDirectiveAvailability?.platform.rawValue       == "iOS")
        #expect(iOSDirectiveAvailability?.introduced.description  ==  "9.2.0")
        #expect(iOSDirectiveAvailability?.deprecated?.description == "13.0.0")
        
        let macOSDirectiveAvailability = node.metadata?.availability.last
        #expect(macOSDirectiveAvailability?.platform.rawValue      == "macOS")
        #expect(macOSDirectiveAvailability?.introduced.description == "10.14.0")
        #expect(macOSDirectiveAvailability?.deprecated             == nil)
        
        let converter = DocumentationContextConverter(context: context, renderContext: .init(documentationContext: context))
        let renderNode = try #require(converter.renderNode(for: node))
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS"])
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced ==  "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced ==  "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced ==  "9.2")
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.deprecated == "13.0")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.deprecated == "13.0")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.deprecated == "13.0")
        
        #expect(renderPlatforms.first(where: { $0.name == "macOS" })?.introduced == "10.14")
        #expect(renderPlatforms.first(where: { $0.name == "macOS" })?.deprecated == nil)
        
        let renderReference = try #require(converter.renderContext.store.content(for: node.reference)?.renderReference as? TopicRenderReference)
        #expect(renderReference.isDeprecated == false)
    }
    
    @Test
    func articleIsNotConsideredDeprecatedWhenOnlySomeAvailableDirectivesHaveDeprecatedVersion() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: []))
            
            TextFile(name: "SomeArticle.md", utf8Content: """
            # Some article 
               
            @Metadata {
              @Available(iOS,   introduced: "9.2",  deprecated: "13.0")
              @Available(macOS, introduced: "10.14")
            }    
            """)
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.knownPages.first(where: { $0.lastPathComponent == "SomeArticle" }))
        let node = try #require(context.documentationCache[reference])
        #expect(node.metadata?.availability.count == 2)
        let iOSDirectiveAvailability = node.metadata?.availability.first
        #expect(iOSDirectiveAvailability?.platform.rawValue       == "iOS")
        #expect(iOSDirectiveAvailability?.introduced.description  ==  "9.2.0")
        #expect(iOSDirectiveAvailability?.deprecated?.description == "13.0.0")
        
        let macOSDirectiveAvailability = node.metadata?.availability.last
        #expect(macOSDirectiveAvailability?.platform.rawValue      == "macOS")
        #expect(macOSDirectiveAvailability?.introduced.description == "10.14.0")
        #expect(macOSDirectiveAvailability?.deprecated             == nil)
        
        let converter = DocumentationContextConverter(context: context, renderContext: .init(documentationContext: context))
        let renderNode = try #require(converter.renderNode(for: node))
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS"])
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced ==  "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced ==  "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced ==  "9.2")
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.deprecated == "13.0")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.deprecated == "13.0")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.deprecated == "13.0")
        #expect(renderPlatforms.first(where: { $0.name == "macOS" })?.introduced == "10.14")
        #expect(renderPlatforms.first(where: { $0.name == "macOS" })?.deprecated == nil)
        
        let renderReference = try #require(converter.renderContext.store.content(for: node.reference)?.renderReference as? TopicRenderReference)
        #expect(renderReference.isDeprecated == false)
    }
    
    enum AvailabilitySource: Equatable, CaseIterable {
        case infoPlist
        case inSourceAttribute
        case directiveInDocComment
        case directiveInExtensionFile
    }
    
    @Test(arguments: DirectiveLocation.allCases, AvailabilitySource.allCases)
    func symbolIsConsideredDeprecatedWithWarningWhenAvailableWithDeprecationSummaryDirective(_ deprecationSummaryLocation: DirectiveLocation, _ availabilitySource: AvailabilitySource) async throws {
        let availableDirective = """
        @Metadata {
          @Available(macOS, introduced: "10.14")
        }
        """
        
        let deprecationSummaryDirective = """
        @DeprecationSummary {
          Some message that describes why this symbol is deprecated
        }
        """
        
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(
                    id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"],
                    docComment: """
                    Some in-source documentation for this class.
                    
                    \(availabilitySource == .directiveInDocComment ? availableDirective : "")
                    \(deprecationSummaryLocation == .inSourceComment ? deprecationSummaryDirective : "")
                    """,
                    availability: availabilitySource == .inSourceAttribute ? [
                        .init(domainName: "macOS", introduced: "10.14", deprecated: nil)
                    ] : [])
            ]))
            
            TextFile(name: "SomeClass.md", utf8Content: """
            # ``SomeClass``
            
            Some additional documentation for this class.
            \(availabilitySource == .directiveInExtensionFile ? availableDirective : "")
            \(deprecationSummaryLocation == .extensionFile ? deprecationSummaryDirective : "")
            """)
            
            if availabilitySource == .infoPlist {
                InfoPlist(defaultAvailability: [
                    .init(platformName: .macOS, platformVersion: "10.14")
                ])
            }
        }
        let context = try await load(catalog: catalog)
        withKnownIssue("The DeprecationSummary validation doesn't know about default availability from the Info.plist", {
            #expect(context.diagnostics.map(\.identifier) == ["DeprecationSummaryForAvailableSymbol"], "Unexpected problems: \(context.diagnostics.map(\.summary))")
        }, when: { availabilitySource == .infoPlist })
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        
        #expect(renderNode.deprecationSummary == [.paragraph(.init(inlineContent: [
            .text("Some message that describes why this symbol is deprecated")
        ]))])
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["macOS"])
        #expect(renderPlatforms.first(where: { $0.name == "macOS" })?.introduced == "10.14")
        #expect(renderPlatforms.first(where: { $0.name == "macOS" })?.deprecated == nil)
        #expect(renderPlatforms.first(where: { $0.name == "macOS" })?.isUnconditionallyDeprecated != true)
        
        #expect(renderReference.isDeprecated)
    }
    
    @Test(arguments: [false, true])
    func symbolIsConsideredDeprecatedWhenWildcardIsUnconditionallyDeprecated(withDirectiveAvailability: Bool) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: nil,     introduced: nil,     deprecated: nil, isUnconditionallyDeprecated: true),
                    .init(domainName: "macOS", introduced: "1.2.3", deprecated: nil),
                    .init(domainName: "iOS",   introduced: "3.4.5", deprecated: nil),
                ])
            ]))
            
            if withDirectiveAvailability {
                TextFile(name: "SomeClass.md", utf8Content: """
                # ``SomeClass``
                
                @Metadata {
                  @Available(macOS, introduced: "10.14")
                }
                """)
            }
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        
        let (renderNode, topicReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        // The page as a whole is considered deprecated ...
        #expect(topicReference.isDeprecated)
        #expect(renderNode.isDeprecated == false) // This matches the old implementation
        
        // ... but none of the per-platform information has any deprecation information
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.map(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS"])
        for platform in renderPlatforms {
            #expect(platform.isUnconditionallyDeprecated == false)
            #expect(platform.deprecated == nil)
        }
    }
    
    @Test(arguments: [AvailabilitySource.directiveInDocComment])
    func symbolIsConsideredDeprecatedWhenCustomPlatformIsDeprecated(_ source: AvailabilitySource) async throws {
        let directiveAvailability = """
        @Metadata {
          @Available("CustomPlatform", introduced: "1.2.3", deprecated: "4.5.6")
        }
        """
        
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(
                    id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"],
                    docComment: source == .directiveInDocComment ? directiveAvailability : "",
                    availability: source == .inSourceAttribute ? [
                        .init(domainName: "CustomPlatform", introduced: "1.2.3", deprecated: "4.5.6"),
                    ] : []
                )
            ]))
            
            if source == .directiveInExtensionFile {
                TextFile(name: "SomeClass.md", utf8Content: """
                # ``SomeClass``
                
                \(directiveAvailability)
                """)
            }
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        
        let (renderNode, topicReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        #expect(renderNode.isDeprecated)
        
        // The page as a whole is considered deprecated
        #expect(topicReference.isDeprecated)

        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.map(\.name) == ["CustomPlatform"], "Fail for \(source)")
        let renderPlatform = try #require(renderPlatforms.first)
        #expect(renderPlatform.introduced == "1.2.3", "Fail for \(source)")
        #expect(renderPlatform.deprecated == "4.5.6", "Fail for \(source)")
    }
    
    @Test
    func symbolDisplaysInSourceDeprecationMessage() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: "macOS", introduced: nil, deprecated: "10.14", message: "Some message that describes why this symbol is deprecated")
                ])
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        
        #expect(renderNode.deprecationSummary == [.paragraph(.init(inlineContent: [
            .text("Some message that describes why this symbol is deprecated")
        ]))])
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["macOS"])
        #expect(renderPlatforms.first(where: { $0.name == "macOS" })?.introduced == nil)
        #expect(renderPlatforms.first(where: { $0.name == "macOS" })?.deprecated == "10.14")
        #expect(renderPlatforms.first(where: { $0.name == "macOS" })?.isUnconditionallyDeprecated != true)
        
        #expect(renderReference.isDeprecated)
    }
    
    // FIXME: Articles don't display or consider DeprecationSummary information (rdar://173763060)
    @Test(.bug("rdar://173763060"), arguments: [AvailabilitySource.directiveInExtensionFile])
    func articleIsConsideredDeprecatedWhenAvailableWithDeprecationSummaryDirective(_ availabilitySource: AvailabilitySource) async throws {
        let availableDirective = """
        @Metadata {
          @Available(macOS, introduced: "10.14")
        }
        """
        
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: []))
            
            TextFile(name: "SomeArticle.md", utf8Content: """
            # Some Article
            
            This is a deprecated article that's also still available one one platform.
            
            \(availabilitySource == .directiveInExtensionFile ? availableDirective : "")
            
            @DeprecationSummary {
              Some message that describes why this article is deprecated
            }
            """)
            
            if availabilitySource == .infoPlist {
                InfoPlist(defaultAvailability: [
                    .init(platformName: .macOS, platformVersion: "10.14")
                ])
            }
        }
        let context = try await load(catalog: catalog)
        withKnownIssue("Articles don't display or consider DeprecationSummary information (rdar://173763060)") {
            #expect(context.diagnostics.map(\.identifier) == ["DeprecationSummaryForAvailableSymbol"], "Unexpected problems: \(context.diagnostics.map(\.summary))")
        }
        let reference = try #require(context.knownPages.first(where: { $0.lastPathComponent == "SomeArticle" }))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        
        withKnownIssue("Articles don't display or consider DeprecationSummary information (rdar://173763060)") {
            #expect(renderNode.deprecationSummary == [.paragraph(.init(inlineContent: [
                .text("Some message that describes why this article is deprecated")
            ]))])
        }
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["macOS"])
        #expect(renderPlatforms.first(where: { $0.name == "macOS" })?.introduced == "10.14")
        #expect(renderPlatforms.first(where: { $0.name == "macOS" })?.deprecated == nil)
        
        withKnownIssue("Articles don't display or consider DeprecationSummary information (rdar://173763060)") {
            #expect(renderReference.isDeprecated)
        }
    }
    
    // FIXME: Articles won't display default availability (rdar://173688303)
    @Test(.bug("rdar://173688303"))
    func articleDoesNotDisplayOnlyCustomDefaultPlatforms() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: []))
            TextFile(name: "SomeArticle.md", utf8Content: """
            # Some article
            """)
            InfoPlist(defaultAvailability: [
                .init(platformName: .init(rawValue: "Something"), platformVersion: "1.2.3"),
                .init(platformName: .iOS, platformVersion: "9.2"),
            ])
        }
        
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.knownPages.first(where: { $0.lastPathComponent == "SomeArticle" }))
        let renderNode = try makeRenderNode(for: reference, in: context)

        // Until articles display default availability, they shouldn't display any of it.
        // Displaying the custom "Something" platform without the known "iOS" platform (and its fallbacks) is inconsistent.
        #expect(renderNode.metadata.platforms == nil,
            "Unexpected article platforms: \(renderNode.metadata.platforms?.compactMap(\.name) ?? [])"
        )
    }
    
    @Test
    func unconditionallyDeprecatedSymbolIsConsideredDeprecated() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: "iOS", introduced: nil, deprecated: nil, isUnconditionallyDeprecated: true)
                ]),
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.isUnconditionallyDeprecated == true)
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.isUnconditionallyDeprecated == true)
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.isUnconditionallyDeprecated == true)
        
        #expect(renderReference.isDeprecated)
    }
    
    @Test
    func unconditionallyDeprecatedSymbolWithoutSpecificPlatformAvailabilityIsConsideredDeprecated() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: nil /* not specific to any platform */, introduced: nil, deprecated: nil, isUnconditionallyDeprecated: true)
                ]),
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        #expect(renderNode.metadata.platforms == nil)
        
        #expect(renderReference.isDeprecated)
    }
    
    @Test
    func unconditionallyDeprecatedSymbolDisplaysPlatformsFromSymbolGraphs() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.macOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: nil, introduced: nil, deprecated: nil, isUnconditionallyDeprecated: true)
                ]),
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: nil),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        #expect(renderNode.metadata.platforms?.compactMap(\.name) == ["iOS", "macOS"])
        #expect(renderReference.isDeprecated)
    }

    @Test(arguments: Self.platformIndependentDomains, [false, true])
    func symbolDeprecatedOrObsoletedInPlatformIndependentDomainIsConsideredDeprecated(_ domainName: String, isObsoleted: Bool) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            for (index, platform) in [Self.iOS, Self.macOS].enumerated() {
                JSONFile(name: "ModuleName-\(index).symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                    makeSymbol(id: "some-symbol-id", kind: .func, pathComponents: ["someFunction()"], availability: [
                        isObsoleted
                            ? makeAvailabilityItem(domainName: domainName, obsoleted: .init(major: 4, minor: 0, patch: 0))
                            : makeAvailabilityItem(domainName: domainName, deprecated: .init(major: 4, minor: 0, patch: 0))
                    ]),
                ]))
            }
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (_, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        #expect(renderReference.isDeprecated)
    }

    @Test(arguments: Self.platformIndependentDomains)
    func symbolObsoletedInPlatformIndependentDomainDisplaysOtherPlatforms(_ domainName: String) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            for platform in [Self.iOS, Self.macOS] {
                JSONFile(name: "ModuleName-\(platform.operatingSystem!.name).symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                    makeSymbol(id: "some-symbol-id", kind: .func, pathComponents: ["someFunction()"], availability: [
                        makeAvailabilityItem(domainName: domainName, obsoleted: .init(major: 5, minor: 3, patch: 0)),
                        makeAvailabilityItem(domainName: "iOS", introduced: .init(major: 13, minor: 0, patch: 0)),
                    ]),
                ]))
            }
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        #expect(renderNode.platformNamesAndIntroducedVersions() == ["iOS 13.0", "iPadOS 13.0", "Mac Catalyst 13.0", "macOS <no-version>"])
        #expect(renderReference.isDeprecated)
    }

    @Test(arguments: Self.platformIndependentDomains)
    func platformIndependentDomainIsNotReasonToDisplaySymbolGraphPlatforms(_ domainName: String) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            for platform in [Self.iOS, Self.macOS] {
                JSONFile(name: "ModuleName-\(platform.operatingSystem!.name).symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                    makeSymbol(id: "some-symbol-id", kind: .func, pathComponents: ["someFunction()"], availability: [
                        makeAvailabilityItem(domainName: domainName, introduced: .init(major: 5, minor: 6, patch: 0))
                    ]),
                ]))
            }
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        #expect(renderNode.platformNamesAndIntroducedVersions() == ["\(domainName) 5.6"])
    }

    @Test
    func platformsWithInformationAreDisplayedAlongsidePlatformIndependentDomains() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            for platform in [Self.iOS, Self.macOS] {
                JSONFile(name: "ModuleName-\(platform.operatingSystem!.name).symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                    makeSymbol(id: "some-symbol-id", kind: .func, pathComponents: ["someFunction()"], availability: [
                        makeAvailabilityItem(domainName: "Swift", introduced: .init(major: 5, minor: 6, patch: 0)),
                        makeAvailabilityItem(domainName: "iOS", introduced: .init(major: 13, minor: 0, patch: 0)),
                    ]),
                ]))
            }
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        #expect(renderNode.platformNamesAndIntroducedVersions() == ["iOS 13.0", "iPadOS 13.0", "Mac Catalyst 13.0", "macOS <no-version>", "Swift 5.6"])
    }

    @Test
    func symbolWithoutAnyPlatformAvailabilityIsNotConsideredDeprecated() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [ /* No specific availability info */ ]),
            ]))
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        #expect(renderNode.metadata.platforms == nil)
        
        #expect(renderReference.isDeprecated == false)
    }
    
    @Test
    func articleWithoutAnyPlatformAvailabilityIsNotConsideredDeprecated() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            // Add an empty module so that DocC doesn't transform the lone article into a root page
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: []))
            
            TextFile(name: "SomeArticle.md", utf8Content: """
            # Some Article
            
            This article has no availability information and isn't considered deprecated.
            """)
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.knownPages.first(where: { $0.lastPathComponent == "SomeArticle" }))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        #expect(renderNode.metadata.platforms == nil)
        
        #expect(renderReference.isDeprecated == false)
    }
    
    // MARK: Beta
    
    @Test(arguments: AvailabilitySource.allCases)
    func symbolIsConsideredInBetaWhenOnlyPlatformIsCurrentlyInBeta(_ availabilitySource: AvailabilitySource) async throws {
        let availableDirective = """
        @Metadata {
          @Available(macOS, introduced: "10.14")
        }
        """
        
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(
                    id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"],
                    docComment: """
                    Some in-source documentation for this class.
                    
                    \(availabilitySource == .directiveInDocComment ? availableDirective : "")
                    """,
                    availability: availabilitySource == .inSourceAttribute ? [
                        .init(domainName: "macOS", introduced: "10.14", deprecated: nil)
                    ] : [])
            ]))
            
            TextFile(name: "SomeClass.md", utf8Content: """
            # ``SomeClass``
            
            Some additional documentation for this class.
            \(availabilitySource == .directiveInExtensionFile ? availableDirective : "")
            """)
            
            if availabilitySource == .infoPlist {
                InfoPlist(defaultAvailability: [
                    .init(platformName: .macOS, platformVersion: "10.14")
                ])
            }
        }
        
        var configuration = DocumentationContext.Configuration()
        configuration.externalMetadata.currentPlatforms = [
            "macOS": .init(.init(10, 14, 0), beta: true),
        ]
        let context = try await load(catalog: catalog, configuration: configuration)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)

        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["macOS"])
        #expect(renderPlatforms.first?.introduced == "10.14")
        #expect(renderPlatforms.first?.beta       == true)
        
        #expect(renderNode.metadata.isBeta)
        
        #expect(renderReference.isBeta)
    }
    
    @Test(arguments: [true, false])
    func symbolIsConsideredInBetaWhenCustomPlatformIsCurrentlyInBeta(isInBeta: Bool) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: "CustomOS", introduced: "2.0", deprecated: nil)
                ])
            ]))
        }

        var configuration = DocumentationContext.Configuration()
        configuration.externalMetadata.currentPlatforms = [
            "CustomOS": .init(.init(2, 0, 0), beta: isInBeta),
        ]
        let context = try await load(catalog: catalog, configuration: configuration)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (_, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)

        #expect(renderReference.isBeta == isInBeta)
    }

    // FIXME: Articles don't display default availability (rdar://173688303)
    // FIXME: Articles are not considered in-beta for any source of availability (rdar://189415274)
    @Test(.bug("rdar://189415274&173688303"), arguments: [AvailabilitySource.infoPlist, .directiveInExtensionFile])
    func articleIsConsideredInBetaWhenOnlyPlatformIsCurrentlyInBeta(_ availabilitySource: AvailabilitySource) async throws {
        let availableDirective = """
        @Metadata {
          @Available(macOS, introduced: "10.14")
        }
        """
        
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: []))
            
            TextFile(name: "SomeArticle.md", utf8Content: """
            # Some Article
            
            Some additional documentation for this class.
            \(availabilitySource == .directiveInExtensionFile ? availableDirective : "")
            """)
            
            if availabilitySource == .infoPlist {
                InfoPlist(defaultAvailability: [
                    .init(platformName: .macOS, platformVersion: "10.14")
                ])
            }
        }
        
        var configuration = DocumentationContext.Configuration()
        configuration.externalMetadata.currentPlatforms = [
            "macOS": .init(.init(10, 14, 0), beta: true),
        ]
        let context = try await load(catalog: catalog, configuration: configuration)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.knownPages.first(where: { $0.lastPathComponent == "SomeArticle" }))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        
        withKnownIssue("Articles don't display default availability (rdar://173688303) and don't consider in-beta from any source of availability (rdar://189415274)") {
            let renderPlatforms = try #require(renderNode.metadata.platforms)
            
            #expect(renderPlatforms.compactMap(\.name) == ["macOS"])
            #expect(renderPlatforms.first?.introduced == "10.14")
            #expect(renderPlatforms.first?.beta       == true)
            
            #expect(renderNode.metadata.isBeta)
            
            #expect(renderReference.isBeta)
        }
    }
    
    @Test(arguments: AvailabilitySource.allCases)
    func symbolIsNotConsideredInBetaWhenIntroducedBeforeCurrentVersion(_ availabilitySource: AvailabilitySource) async throws {
        let availableDirective = """
        @Metadata {
          @Available(macOS, introduced: "10.14")
        }
        """
        
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(
                    id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"],
                    docComment: """
                    Some in-source documentation for this class.
                    
                    \(availabilitySource == .directiveInDocComment ? availableDirective : "")
                    """,
                    availability: availabilitySource == .inSourceAttribute ? [
                        .init(domainName: "macOS", introduced: "10.14", deprecated: nil)
                    ] : [])
            ]))
            
            TextFile(name: "SomeClass.md", utf8Content: """
            # ``SomeClass``
            
            Some additional documentation for this class.
            \(availabilitySource == .directiveInExtensionFile ? availableDirective : "")
            """)
            
            if availabilitySource == .infoPlist {
                InfoPlist(defaultAvailability: [
                    .init(platformName: .macOS, platformVersion: "10.14")
                ])
            }
        }
        
        var configuration = DocumentationContext.Configuration()
        configuration.externalMetadata.currentPlatforms = [
            "macOS": .init(.init(11, 2, 0), beta: true),
        ]
        let context = try await load(catalog: catalog, configuration: configuration)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)

        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["macOS"])
        #expect(renderPlatforms.first?.introduced == "10.14")
        #expect(renderPlatforms.first?.beta       == false)
        
        #expect(renderNode.metadata.isBeta == false)
        
        #expect(renderReference.isBeta == false)
    }
    
    // FIXME: Articles don't display default availability (rdar://173688303)
    @Test(.bug("rdar://173688303"), arguments: [AvailabilitySource.infoPlist, .directiveInExtensionFile])
    func articleIsNotConsideredInBetaWhenIntroducedBeforeCurrentVersion(_ availabilitySource: AvailabilitySource) async throws {
        let availableDirective = """
        @Metadata {
          @Available(macOS, introduced: "10.14")
        }
        """
        
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: []))
            
            TextFile(name: "SomeArticle.md", utf8Content: """
            # Some Article
            
            Some additional documentation for this class.
            \(availabilitySource == .directiveInExtensionFile ? availableDirective : "")
            """)
            
            if availabilitySource == .infoPlist {
                InfoPlist(defaultAvailability: [
                    .init(platformName: .macOS, platformVersion: "10.14")
                ])
            }
        }
        
        var configuration = DocumentationContext.Configuration()
        configuration.externalMetadata.currentPlatforms = [
            "macOS": .init(.init(11, 2, 0), beta: true),
        ]
        let context = try await load(catalog: catalog, configuration: configuration)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.knownPages.first(where: { $0.lastPathComponent == "SomeArticle" }))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        
        try withKnownIssue("Articles don't display default availability (rdar://173688303)", {
            let renderPlatforms = try #require(renderNode.metadata.platforms)
            
            #expect(renderPlatforms.compactMap(\.name) == ["macOS"])
            #expect(renderPlatforms.first?.introduced == "10.14")
            #expect(renderPlatforms.first?.beta       == false)
            
            #expect(renderNode.metadata.isBeta == false)
            
            #expect(renderReference.isBeta == false)
        }, when: { availabilitySource == .infoPlist })
    }
    
    @Test(arguments: AvailabilitySource.allCases)
    func symbolIsNotConsideredInBetaWhenOnlySomePlatformsAreCurrentlyInBeta(_ availabilitySource: AvailabilitySource) async throws {
        let availableDirective = """
        @Metadata {
          @Available(macOS, introduced: "10.14")
          @Available(iOS,   introduced: "9.2")
        }
        """
        
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(
                    id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"],
                    docComment: """
                    Some in-source documentation for this class.
                    
                    \(availabilitySource == .directiveInDocComment ? availableDirective : "")
                    """,
                    availability: availabilitySource == .inSourceAttribute ? [
                        .init(domainName: "macOS", introduced: "10.14", deprecated: nil),
                        .init(domainName: "iOS",   introduced:  "9.2",  deprecated: nil),
                    ] : [])
            ]))
            
            TextFile(name: "SomeClass.md", utf8Content: """
            # ``SomeClass``
            
            Some additional documentation for this class.
            \(availabilitySource == .directiveInExtensionFile ? availableDirective : "")
            """)
            
            if availabilitySource == .infoPlist {
                InfoPlist(defaultAvailability: [
                    .init(platformName: .macOS, platformVersion: "10.14"),
                    .init(platformName: .iOS,   platformVersion:  "9.2"),
                ])
            }
        }
        
        var configuration = DocumentationContext.Configuration()
        configuration.externalMetadata.currentPlatforms = [
            "macOS": .init(.init(10, 14, 0), beta: true),
        ]
        let context = try await load(catalog: catalog, configuration: configuration)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (renderNode, renderReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS"])
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.beta       == false)
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.beta       == false)
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.beta       == false)
        
        #expect(renderPlatforms.first(where: { $0.name == "macOS"        })?.introduced == "10.14")
        #expect(renderPlatforms.first(where: { $0.name == "macOS"        })?.beta       == true)
        
        #expect(renderNode.metadata.isBeta == false)
        
        #expect(renderReference.isBeta == false)
    }
    
    // MARK: Custom platforms
    
    @Test(arguments: [true, false])
    func symbolDisplaysCustomDefaultPlatformAfterKnownPlatforms(customPlatformIsBeta: Bool) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], docComment: """
                    Some in-source documentation for this class.
                    
                    """, availability: [
                        .init(domainName: "iOS", introduced: "9.2", deprecated: nil)
                    ])
            ]))
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .init(rawValue: "Something"), platformVersion: "1.2.3"),
                .init(platformName: .iOS, platformVersion: "9.2"),
            ])
        }
        
        var configuration = DocumentationContext.Configuration()
        configuration.externalMetadata.currentPlatforms = [
            "Something": .init(.init(1, 2, 3), beta: customPlatformIsBeta),
        ]
        let context = try await load(catalog: catalog, configuration: configuration)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "Something"])
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "Something"    })?.introduced == "1.2.3")
        
        #expect(renderPlatforms.first(where: { $0.name == "Something"    })?.beta == customPlatformIsBeta)
        
        #expect(renderNode.metadata.isBeta == false)
    }
    
    @Test(arguments: DirectiveLocation.allCases, [true, false])
    func symbolDisplaysCustomDirectivePlatformAfterKnownPlatforms(_ directiveLocation: DirectiveLocation, customPlatformIsBeta: Bool) async throws {
        let availableDirective = """
        @Metadata {
          @Available("Something", introduced: "1.2.3")
          @Available(iOS, introduced: "9.2")
        }
        """
        
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], docComment: """
                    Some in-source documentation for this class.
                    
                    \(directiveLocation == .inSourceComment ? availableDirective : "")
                    """, availability: [
                        .init(domainName: "iOS", introduced: "9.2", deprecated: nil)
                    ])
            ]))
            
            TextFile(name: "SomeClass.md", utf8Content: """
            # ``SomeClass``
            
            Some additional documentation for this class.
            \(directiveLocation == .extensionFile ? availableDirective : "")
            """)
        }
        
        var configuration = DocumentationContext.Configuration()
        configuration.externalMetadata.currentPlatforms = [
            "Something": .init(.init(1, 2, 3), beta: customPlatformIsBeta),
        ]
        let context = try await load(catalog: catalog, configuration: configuration)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let node = try #require(context.documentationCache["some-symbol-id"])
        #expect(node.metadata?.availability.count == 2)
        do {
            let directiveAvailability = node.metadata?.availability.first
            #expect(directiveAvailability?.platform.rawValue      == "Something")
            #expect(directiveAvailability?.introduced.description ==  "1.2.3")
        }
        do {
            let directiveAvailability = node.metadata?.availability.last
            #expect(directiveAvailability?.platform.rawValue       == "iOS")
            #expect(directiveAvailability?.introduced.description  == "9.2.0")
        }
        
        let converter = DocumentationContextConverter(context: context, renderContext: .init(documentationContext: context))
        let renderNode = try #require(converter.renderNode(for: node))
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "Something"])
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "Something"    })?.introduced == "1.2.3")
        
        #expect(renderPlatforms.first(where: { $0.name == "Something"    })?.beta == customPlatformIsBeta)
        
        #expect(renderNode.metadata.isBeta == false)
    }
    
    // FIXME: Articles don't display default availability (rdar://173688303)
    @Test(.bug("rdar://173688303"), arguments: [true, false])
    func articleDisplaysCustomDefaultPlatformAfterKnownPlatforms(customPlatformIsBeta: Bool) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: []))
            
            TextFile(name: "SomeArticle.md", utf8Content: """
            # Some article    
            """)
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .init(rawValue: "Something"), platformVersion: "1.2.3"),
                .init(platformName: .iOS, platformVersion: "9.2"),
            ])
        }
        
        var configuration = DocumentationContext.Configuration()
        configuration.externalMetadata.currentPlatforms = [
            "Something": .init(.init(1, 2, 3), beta: customPlatformIsBeta),
        ]
        let context = try await load(catalog: catalog, configuration: configuration)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.knownPages.first(where: { $0.lastPathComponent == "SomeArticle" }))
        let renderNode = try makeRenderNode(for: reference, in: context)
        
        withKnownIssue("Articles don't display default availability (rdar://173688303)") {
            let renderPlatforms = try #require(renderNode.metadata.platforms)
            
            #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "Something"])
            #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "9.2")
            #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "9.2")
            #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "9.2")
            #expect(renderPlatforms.first(where: { $0.name == "Something"    })?.introduced == "1.2.3")
            
            #expect(renderPlatforms.first(where: { $0.name == "Something"    })?.beta == customPlatformIsBeta)
            
            #expect(renderNode.metadata.isBeta == false)
        }
    }
    
    @Test(arguments: [true, false])
    func articleDisplaysCustomDirectivePlatformAfterKnownPlatforms(customPlatformIsBeta: Bool) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: []))
            
            TextFile(name: "SomeArticle.md", utf8Content: """
            # Some article   
            
            @Metadata {
              @Available("Something", introduced: "1.2.3")
              @Available(iOS, introduced: "9.2")
            }
            """)
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .init(rawValue: "Something"), platformVersion: "1.2.3"),
                .init(platformName: .iOS, platformVersion: "9.2"),
            ])
        }
        
        var configuration = DocumentationContext.Configuration()
        configuration.externalMetadata.currentPlatforms = [
            "Something": .init(.init(1, 2, 3), beta: customPlatformIsBeta),
        ]
        let context = try await load(catalog: catalog, configuration: configuration)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let reference = try #require(context.knownPages.first(where: { $0.lastPathComponent == "SomeArticle" }))
        let renderNode = try makeRenderNode(for: reference, in: context)
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "Something"])
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "Something"    })?.introduced == "1.2.3")
        
        #expect(renderPlatforms.first(where: { $0.name == "Something"    })?.beta == customPlatformIsBeta)
        
        #expect(renderNode.metadata.isBeta == false)
    }
    
    @Test
    func displaysCustomDefaultPlatformsInAlphabeticalOrder() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"])
            ]))
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .init(rawValue: "CCC"), platformVersion: "1.2.3"),
                .init(platformName: .init(rawValue: "AAA"), platformVersion: "1.2.3"),
                .init(platformName: .init(rawValue: "BBB"), platformVersion: "1.2.3"),
                .init(platformName: .iOS,   platformVersion:  "9.2"),
                .init(platformName: .macOS, platformVersion: "10.14"),
            ])
            
            TextFile(name: "SomeArticle.md", utf8Content: "# Some article")
        }
        
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        
        // Verify the symbol
        do {
            let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
            let renderPlatforms = try #require(renderNode.metadata.platforms)
            
            #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS", "AAA", "BBB", "CCC"])
        }
        
        // Verify the article
        do {
            let reference = try #require(context.knownPages.first(where: { $0.lastPathComponent == "SomeArticle" }))
            let renderNode = try makeRenderNode(for: reference, in: context)
            withKnownIssue("Articles don't display default availability (rdar://173688303)") {
                let renderPlatforms = try #require(renderNode.metadata.platforms)
                
                #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS", "AAA", "BBB", "CCC"])
            }
        }
    }
    
    // MARK: Multiple language representations
    
    @Test(arguments: ["7.3", nil])
    func symbolVariantDisplaysTheirOwnInSourceAvailability(defaultIntroducedVersion: String?) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            Folder(name: "swift") {
                JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                    makeSymbol(id: "some-symbol-id", language: .swift, kind: .class, pathComponents: ["SomeClass"], availability: [
                        .init(domainName: "iOS",   introduced:  "9.2", deprecated: nil),
                        .init(domainName: "macOS", introduced: "10.7", deprecated: nil),
                    ])
                ]))
            }
            Folder(name: "clang") {
                JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.macOS, symbols: [
                    makeSymbol(id: "some-symbol-id", language: .objectiveC, kind: .class, pathComponents: ["SomeClass"], availability: [
                        .init(domainName: "macOS", introduced: "12.1", deprecated: nil)
                    ])
                ]))
            }
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: defaultIntroducedVersion),
            ])
        }
        
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        let swiftRenderPlatforms = try #require(renderNode.metadata.platformsVariants.value(for: .swift))
        
        #expect(swiftRenderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS"])
        #expect(swiftRenderPlatforms.first(where: { $0.name == "iOS"          })?.introduced ==  "9.2")
        #expect(swiftRenderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced ==  "9.2")
        #expect(swiftRenderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced ==  "9.2")
        #expect(swiftRenderPlatforms.first(where: { $0.name == "macOS"        })?.introduced == "10.7")
        
        let objcRenderPlatforms = try #require(renderNode.metadata.platformsVariants.value(for: .objectiveC))
        #expect(objcRenderPlatforms.first(where: { $0.name == "macOS" })?.introduced == "12.1")

        withKnownIssue("Language specific availability isn't reflected on the rendered page (rdar://174818876)") {
            if defaultIntroducedVersion != nil {
                #expect(objcRenderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS"])
            } else {
                // ???: Why do we not want fallback platforms in when there's no introduced version? (rdar://171807245)
                #expect(objcRenderPlatforms.compactMap(\.name) == ["iOS", "macOS"])
            }
            #expect(objcRenderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == defaultIntroducedVersion)
            #expect(objcRenderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == defaultIntroducedVersion)
            #expect(objcRenderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == defaultIntroducedVersion)
        }
    }
    
    @Test
    func combinesInSourceAvailabilityFromDifferentSpellingsOfTheSameLanguage() async throws {
        var macOSSymbol = makeSymbol(id: "some-symbol-id", language: .objectiveC, kind: .class, pathComponents: ["SomeClass"], availability: [
            .init(domainName: "macOS", introduced: "12.1", deprecated: nil)
        ])
        macOSSymbol.identifier.interfaceLanguage = "objective-c"

        var iOSSymbol = makeSymbol(id: "some-symbol-id", language: .objectiveC, kind: .class, pathComponents: ["SomeClass"], availability: [
            .init(domainName: "iOS", introduced: "15.0", deprecated: nil)
        ])
        iOSSymbol.identifier.interfaceLanguage = "occ"

        let catalog = Folder(name: "unit-test.docc") {
            Folder(name: "macos") {
                JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.macOS, symbols: [macOSSymbol]))
            }
            Folder(name: "ios") {
                JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [iOSSymbol]))
            }
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        let renderPlatforms = try #require(renderNode.metadata.platforms)

        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS"])
        #expect(renderPlatforms.first(where: { $0.name == "iOS"   })?.introduced == "15.0")
        #expect(renderPlatforms.first(where: { $0.name == "macOS" })?.introduced == "12.1")
    }

    // MARK: Mixed sources
    
    @Test(arguments: DirectiveLocation.allCases)
    func combinesAvailabilityFromMultipleSources(_ directiveLocation: DirectiveLocation) async throws {
        // This symbol has macOS availability for different platforms from all 3 sources; Info.plist, in-source attributes, @Available directives.
        let availableDirective = """
        @Metadata {
          @Available(tvOS, introduced: "7.1")
        }
        """
        
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(
                    id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"],
                    docComment: """
                    Some in-source documentation for this class.
                    
                    \(directiveLocation == .inSourceComment ? availableDirective : "")
                    """,
                    availability: [
                        .init(domainName: "macOS", introduced: "10.14", deprecated: nil),
                    ]
                )
            ]))
            
            TextFile(name: "SomeClass.md", utf8Content: """
            # ``SomeClass``
            
            Some additional documentation for this class.
            \(directiveLocation == .extensionFile ? availableDirective : "")
            """)
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion:  "9.2"),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst", "macOS", "tvOS"])
        #expect(renderPlatforms.first(where: { $0.name == "macOS"        })?.introduced == "10.14")
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced ==  "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced ==  "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced ==  "9.2")
        #expect(renderPlatforms.first(where: { $0.name == "tvOS"         })?.introduced ==  "7.1")
    }
    
    @Test(arguments: [true, false])
    func symbolMissingFromSpecificPlatformWithDefaultAvailabilityForThatPlatformDoesNotImpactDeprecation(isAlsoInMacOSSymbolGraph: Bool) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            // The symbol is deprecated for all the platforms that it's available for.
            JSONFile(name: "ModuleName-ios.symbols.json", symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: "iOS", introduced: "7.0", deprecated: "13.0"),
                ])
            ]))
            // The macOS symbol graph either includes this symbol without any availability annotations (so it's available on macOS)
            // or it excludes this symbol so the symbol isn't available on macOS.
            JSONFile(name: "ModuleName-macos.symbols.json", symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.macOS, symbols: [
                isAlsoInMacOSSymbolGraph
                    ? makeSymbol(id: "some-symbol-id",  kind: .class, pathComponents: ["SomeClass"])
                    : makeSymbol(id: "other-symbol-id", kind: .class, pathComponents: ["OtherClass"])
            ]))
            
            // The Info.plist specifies default availability for both platforms.
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS,   platformVersion:  "2.0"),
                .init(platformName: .macOS, platformVersion: "10.0"),
            ])
        }
        let context = try await load(catalog: catalog)
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (renderNode, topicReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name).contains("macOS") == isAlsoInMacOSSymbolGraph)
        
        // A page that's referenced from other pages is only considered deprecated if it's deprecated for all the platforms that it's available for.
        // Platforms that the symbol was excluded from in the symbol graph, don't count against the page's deprecation status.
        #expect(topicReference.isDeprecated == !isAlsoInMacOSSymbolGraph)
    }
    
    @Test(arguments: DirectiveLocation.allCases)
    func prefersDefaultAvailabilityOverFallbackAvailabilityWhenDirectiveAnnotationsArePresent(_ directiveLocation: DirectiveLocation) async throws {
        let availableDirective = """
        @Metadata {
          @Available(iOS, introduced: "1.2.3")
        }
        """
        
        let catalog = Folder(name: "unit-test.docc") {
            for (name, platform) in [
                ("ios",      Self.iOS),
                ("catalyst", Self.catalyst),
            ] {
                JSONFile(name: "ModuleName-\(name).symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: [
                    makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], docComment: """
                    Some in-source documentation for this class.
                    
                    \(directiveLocation == .inSourceComment ? availableDirective : "")
                    """) // No availability _attributes_ for this symbol
                ]))
            }
            
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS,      platformVersion: "3.2.1"), // The directive version is preferred over this value
                .init(platformName: .iPadOS,   platformVersion: "4.5.6"),
                .init(platformName: .catalyst, platformVersion: "7.8.9"),
            ])
            
            TextFile(name: "SomeClass.md", utf8Content: """
            # ``SomeClass``
            
            Some additional documentation for this class.
            \(directiveLocation == .extensionFile ? availableDirective : "")
            """)
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let node = try #require(context.documentationCache["some-symbol-id"])
        #expect(node.metadata?.availability.count == 1)
        let directiveAvailability = node.metadata?.availability.first
        #expect(directiveAvailability?.platform.rawValue      == "iOS")
        #expect(directiveAvailability?.introduced.description == "1.2.3")
        
        let converter = DocumentationContextConverter(context: context, renderContext: .init(documentationContext: context))
        let renderNode = try #require(converter.renderNode(for: node))
        
        let renderPlatforms = try #require(renderNode.metadata.platforms)
        #expect(renderPlatforms.compactMap(\.name) == ["iOS", "iPadOS", "Mac Catalyst"])
        
        #expect(renderPlatforms.first(where: { $0.name == "iOS"          })?.introduced == "1.2.3")
        #expect(renderPlatforms.first(where: { $0.name == "iPadOS"       })?.introduced == "4.5.6")
        #expect(renderPlatforms.first(where: { $0.name == "Mac Catalyst" })?.introduced == "7.8.9")
    }

    @Test
    func doesNotFillInDefaultAvailabilityForFallbackPlatformsWhenUnavailableOnMainPlatform() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(name: "ModuleName-ios.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                makeSymbol(id: "unavailable-on-ios-symbol-id", kind: .class, pathComponents: ["UnavailableOnIOS"], availability: [
                    .init(domainName: "iOS", introduced: nil, deprecated: nil, isUnconditionallyUnavailable: true)
                ]),
            ]))
            JSONFile(name: "ModuleName-visionos.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.visionOS, symbols: [
                makeSymbol(id: "unavailable-on-ios-symbol-id", kind: .class, pathComponents: ["UnavailableOnIOS"], availability: [
                    .init(domainName: "iOS",      introduced: nil,   deprecated: nil, isUnconditionallyUnavailable: true),
                    .init(domainName: "visionOS", introduced: "1.0", deprecated: nil),
                ]),
                makeSymbol(id: "missing-from-ios-symbol-id", kind: .class, pathComponents: ["MissingFromIOS"], availability: [
                    .init(domainName: "visionOS", introduced: "26.0", deprecated: nil)
                ]),
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: nil),
                .init(platformName: .iPadOS, platformVersion: nil),
                .init(platformName: .catalyst, platformVersion: nil),
                .init(platformName: .visionOS, platformVersion: nil),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")

        let unavailableOnIOS = try makeRenderNode(symbolID: "unavailable-on-ios-symbol-id", in: context)
        #expect(unavailableOnIOS.platformNamesAndIntroducedVersions() == ["visionOS 1.0"])

        let missingFromIOS = try makeRenderNode(symbolID: "missing-from-ios-symbol-id", in: context)
        #expect(missingFromIOS.platformNamesAndIntroducedVersions() == ["visionOS 26.0"])
    }
    
    @Test
    func catalystUsesVersionedFallbackFromDefaultAvailabilityWhenItIsOnlyVersionlessFoundInSymbolGraph() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.catalyst, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"]),
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: "1.1"),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        #expect(renderNode.platformNamesAndIntroducedVersions() == ["iOS 1.1", "iPadOS 1.1", "Mac Catalyst 1.1"])
    }
    
    @Test
    func fallbackPlatformsPrefersMainPlatformsDirectiveAvailabilityOverDefaultAvailability() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.catalyst, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], docComment: """
                @Metadata {
                    @Available(iOS, introduced: "2.2")
                }
                """),
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: "1.1"),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        #expect(renderNode.platformNamesAndIntroducedVersions() == ["iOS 2.2", "iPadOS 2.2", "Mac Catalyst 2.2"])
    }
    
    @Test
    func fallbackPlatformsPrefersMainPlatformsInSourceAvailabilityOverDefaultAvailability() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", platform: Self.catalyst, symbols: [
                makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], availability: [
                    .init(domainName: "iOS", introduced: "2.2", deprecated: nil),
                ]),
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: "1.1"),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "some-symbol-id", in: context)
        
        #expect(renderNode.platformNamesAndIntroducedVersions() == ["iOS 2.2", "iPadOS 2.2", "Mac Catalyst 2.2"])
    }
    
    @Test
    func symbolDoesNotFillFallbackFromPlatformWhereSymbolIsMissingFromSymbolGraphFile() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(name: "ModuleName-1.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.catalyst, symbols: [
                makeSymbol(id: "catalyst-only-symbol-id", kind: .class, pathComponents: ["SomeClass"]),
            ]))
            JSONFile(name: "ModuleName-2.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                // symbol is not present in this iOS symbol graph
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS, platformVersion: "1.1"),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "catalyst-only-symbol-id", in: context)
        
        #expect(renderNode.platformNamesAndIntroducedVersions() == nil)
    }
    
    @Test
    func symbolDisplayVersionlessFoundInSymbolGraphAvailabiltyIfThereIsAlsoDefaultAvailability() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(name: "ModuleName-1.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.catalyst, symbols: [
                makeSymbol(id: "catalyst-only-symbol-id", kind: .class, pathComponents: ["SomeClass"]),
            ]))
            JSONFile(name: "ModuleName-2.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.iOS, symbols: [
                // symbol is not present in this iOS symbol graph
            ]))
            InfoPlist(defaultAvailability: [
                .init(platformName: .iOS,   platformVersion: "1.1"),
                .init(platformName: .macOS, platformVersion: "2.2"),
            ])
        }
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")
        let renderNode = try makeRenderNode(symbolID: "catalyst-only-symbol-id", in: context)
        
        #expect(renderNode.platformNamesAndIntroducedVersions() == ["Mac Catalyst <no-version>", "macOS 2.2"])
    }
    
    @Test(arguments: [true, false])
    func marksTopicReferenceAsDeprecatedOnlyInDeprecatedLanguage(isDeprecatedInSwift: Bool) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            for language in [DocCCommon.SourceLanguage.swift, .objectiveC] {
                JSONFile(name: "ModuleName-\(language.id).symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: Self.macOS, symbols: [
                    makeSymbol(id: "some-symbol-id", language: language, kind: .class, pathComponents: ["SomeClass"], availability: [
                        .init(domainName: "macOS", introduced: "10.3", deprecated: (language == .swift) == isDeprecatedInSwift ? "10.14" : nil)
                    ])
                ]))
            }
        }
        let context = try await load(catalog: catalog)
        let reference = try #require(context.documentationCache.reference(symbolID: "some-symbol-id"))
        let (_, topicReference) = try makeRenderNodeAndRenderReference(for: reference, in: context)

        #expect(topicReference.isDeprecatedVariants.defaultValue == isDeprecatedInSwift)
        let objCVariant = try #require(topicReference.isDeprecatedVariants.variants.first)
        #expect(objCVariant.traits == [.interfaceLanguage("occ")])
        #expect(objCVariant.patch == [.replace(value: !isDeprecatedInSwift)])
    }

    // MARK: Test helpers
    
    private func makeRenderNode(symbolID: String, in context: DocumentationContext, sourceLocation: SourceLocation = #_sourceLocation) throws -> RenderNode {
        let reference = try #require(context.documentationCache.reference(symbolID: symbolID), sourceLocation: sourceLocation)
        return try makeRenderNodeAndRenderReference(for: reference, in: context, sourceLocation: sourceLocation).renderNode
    }
    
    private func makeRenderNode(for reference: ResolvedTopicReference, in context: DocumentationContext, sourceLocation: SourceLocation = #_sourceLocation) throws -> RenderNode {
        try makeRenderNodeAndRenderReference(for: reference, in: context, sourceLocation: sourceLocation).renderNode
    }
    
    private func makeRenderNodeAndRenderReference(for reference: ResolvedTopicReference, in context: DocumentationContext, sourceLocation: SourceLocation = #_sourceLocation) throws -> (renderNode: RenderNode, topicReference: TopicRenderReference) {
        let converter = DocumentationContextConverter(context: context, renderContext: .init(documentationContext: context))
        let node = try #require(context.documentationCache[reference], sourceLocation: sourceLocation)
        let renderNode = try #require(converter.renderNode(for: node), sourceLocation: sourceLocation)
        let topicReference = try #require(converter.renderContext.store.content(for: reference)?.renderReference as? TopicRenderReference, sourceLocation: sourceLocation)
        return (renderNode, topicReference)
    }
    
    private static let iOS      = SymbolGraph.Platform(operatingSystem: .init(name: "ios"))
    private static let catalyst = SymbolGraph.Platform(operatingSystem: .init(name: "ios"), environment: "macabi")
    private static let macOS    = SymbolGraph.Platform(operatingSystem: .init(name: "macosx"))
    private static let watchOS  = SymbolGraph.Platform(operatingSystem: .init(name: "watchos"))
    private static let tvOS     = SymbolGraph.Platform(operatingSystem: .init(name: "tvos"))
    private static let visionOS = SymbolGraph.Platform(operatingSystem: .init(name: "visionos"))
    
    private static let allMainPlatforms: [SymbolGraph.Platform] = [
        Self.iOS,
        Self.catalyst,
        Self.macOS,
        .init(operatingSystem: .init(name: "macos")), // an alternate spelling of the OS name
        Self.watchOS,
        Self.tvOS,
        Self.visionOS,
    ]

    private static let platformIndependentDomains = ["Swift", "SwiftPM"]
}

private extension RenderNode {
    func platformNamesAndIntroducedVersions() -> [String]? {
        metadata.platforms?.map { "\($0.name ?? "<no-name>") \($0.introduced ?? "<no-version>")" }
    }
}
