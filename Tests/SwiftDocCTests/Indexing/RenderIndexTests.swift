/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2022-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import XCTest
import DocCTestUtilities

@testable import SwiftDocC
import SymbolKit

final class RenderIndexTests: XCTestCase {
    func testMergingCollidingImageReferences() throws {
        func node(_ title: String, icon: String?, children: [RenderIndex.Node]? = nil) -> RenderIndex.Node {
            RenderIndex.Node(title: title, path: "/documentation/\(title)", type: "article", children: children, isDeprecated: false, isExternal: false, isBeta: false, icon: icon.map { RenderReferenceIdentifier($0) })
        }
        func image(_ identifier: String, bundle: String) throws -> ImageReference {
            let url = try XCTUnwrap(URL(string: "/images/\(bundle)/\(identifier)"))
            return ImageReference(identifier: .init(identifier), altText: bundle, imageAsset: .init(variants: [.init(userInterfaceStyle: .light, displayScale: .standard): url], metadata: [:], context: .display))
        }

        let first = try image("icon.png", bundle: "first")
        let second = try image("icon.png", bundle: "second")
        let reserved = try image("icon.png-1", bundle: "second")
        var merged = RenderIndex(interfaceLanguages: ["swift": [node("first", icon: "icon.png")]], references: ["icon.png": first], includedArchiveIdentifiers: ["first"])
        let incoming = RenderIndex(interfaceLanguages: [
            "swift": [node("second", icon: "icon.png", children: [node("child", icon: "icon.png"), node("reserved", icon: "icon.png-1")])],
            "occ": [node("other-language", icon: "icon.png")],
        ], references: ["icon.png": second, "icon.png-1": reserved], includedArchiveIdentifiers: ["second"])

        try merged.merge(incoming)

        let swiftNodes = try XCTUnwrap(merged.interfaceLanguages["swift"])
        XCTAssertEqual(swiftNodes.first?.icon?.identifier, "icon.png")
        let replacement = try XCTUnwrap(swiftNodes.last?.icon?.identifier)
        XCTAssertNotEqual(replacement, "icon.png")
        XCTAssertNotEqual(replacement, "icon.png-1")
        XCTAssertEqual(swiftNodes.last?.children?.map(\.icon?.identifier), [replacement, "icon.png-1"])
        XCTAssertEqual(merged.interfaceLanguages["occ"]?.first?.icon?.identifier, replacement)
        XCTAssertEqual(merged.references["icon.png"], first)
        XCTAssertEqual(merged.references["icon.png-1"], reserved)
        var renamed = second
        renamed.identifier = .init(replacement)
        XCTAssertEqual(merged.references[replacement], renamed)
        XCTAssertEqual(merged.references.count, 3)
        XCTAssertEqual(merged.includedArchiveIdentifiers, ["first", "second"])
    }

    func testTestBundleRenderIndexGeneration() async throws {
        let expectedIndexURL = try XCTUnwrap(
            Bundle.module.url(
                forResource: "TestBundle-RenderIndex",
                withExtension: "json",
                subdirectory: "Test Resources"
            )
        )
        let renderIndex = try await generatedRenderIndex(for: "LegacyBundle_DoNotUseInNewTests", with: "org.swift.docc.example")
        try XCTAssertEqual(renderIndex, RenderIndex.fromURL(expectedIndexURL))
    }
    
    func testRenderIndexGenerationForBundleWithTechnologyRoot() async throws {
        let renderIndex = try await generatedRenderIndex(for: "BundleWithTechnologyRoot", with: "org.swift.docc.example")
        try XCTAssertEqual(
            renderIndex,
            RenderIndex.fromString(#"""
                {
                  "interfaceLanguages": {
                    "swift": [
                      {
                        "title": "Articles",
                        "type": "groupMarker"
                      },
                      {
                        "path": "\/documentation\/technologyx\/article",
                        "title": "My Article",
                        "type": "article"
                      }
                    ]
                  },
                  "includedArchiveIdentifiers": [
                    "org.swift.docc.example"
                  ],
                  "schemaVersion": {
                    "major": 0,
                    "minor": 1,
                    "patch": 2
                  }
                }
                """#
            )
            
        )
    }
    
    func testRenderIndexGenerationForMixedLanguageFramework() async throws {
        let renderIndex = try await generatedRenderIndex(for: "MixedLanguageFramework", with: "org.swift.MixedLanguageFramework")

        XCTAssertEqual(
            renderIndex,
            try RenderIndex.fromString(#"""
                {
                  "interfaceLanguages": {
                    "occ": [
                      {
                        "title": "Objective-C–only APIs",
                        "type": "groupMarker"
                      },
                      {
                        "path": "\/documentation\/mixedlanguageframework\/_mixedlanguageframeworkversionnumber",
                        "title": "_MixedLanguageFrameworkVersionNumber",
                        "type": "var"
                      },
                      {
                        "title": "Some Swift-only APIs, some Objective-C–only APIs, some mixed",
                        "type": "groupMarker"
                      },
                      {
                        "path": "\/documentation\/mixedlanguageframework\/_mixedlanguageframeworkversionstring",
                        "title": "_MixedLanguageFrameworkVersionString",
                        "type": "var"
                      },
                      {
                        "path": "/documentation/mixedlanguageframework/bar",
                        "title": "Bar (objective c)",
                        "type": "class",
                        "children": [
                          {
                            "title": "Type methods",
                            "type": "groupMarker"
                          },
                          {
                            "path": "/documentation/mixedlanguageframework/bar/mystringfunction(_:)",
                            "title": "myStringFunction:error: (navigator title)",
                            "type": "method",
                            "children": [
                              {
                                "title": "Custom",
                                "type": "groupMarker"
                              },
                              {
                                "title": "Foo",
                                "path": "/documentation/mixedlanguageframework/foo-c.typealias",
                                "type": "typealias"
                              }
                            ]
                          }
                        ]
                      },
                      {
                        "title": "Article",
                        "path": "/documentation/mixedlanguageframework/article",
                        "type": "article"
                      },
                      {
                        "title": "Tutorials",
                        "type": "groupMarker"
                      },
                      {
                        "path": "/tutorials/tutorialoverview",
                        "title": "MixedLanguageFramework Tutorials",
                        "type": "overview",
                        "children": [
                          {
                            "title": "Chapter",
                            "type": "groupMarker"
                          },
                          {
                            "title": "Tutorial",
                            "path": "/tutorials/mixedlanguageframework/tutorial",
                            "type": "project"
                          },
                          {
                            "title": "Tutorial Article",
                            "path": "/tutorials/mixedlanguageframework/tutorialarticle",
                            "type": "article"
                          }
                        ]
                      },
                      {
                        "title": "Tutorial Article",
                        "path": "/tutorials/mixedlanguageframework/tutorialarticle",
                        "type": "article"
                      },
                      {
                        "title": "Tutorial",
                        "path": "/tutorials/mixedlanguageframework/tutorial",
                        "type": "project"
                      },
                      {
                        "title": "Articles",
                        "type": "groupMarker"
                      },
                      {
                        "title": "Article",
                        "path": "/documentation/mixedlanguageframework/article",
                        "type": "article"
                      },
                      {
                        "title": "APICollection",
                        "path": "/documentation/mixedlanguageframework/apicollection",
                        "type": "collection",
                        "children": [
                            {
                              "title": "Objective-C–only APIs",
                              "type": "groupMarker"
                            },
                            {
                              "title": "_MixedLanguageFrameworkVersionNumber",
                              "path": "/documentation/mixedlanguageframework/_mixedlanguageframeworkversionnumber",
                              "type": "var"
                            }
                        ]
                      },
                      {
                        "title": "Classes",
                        "type": "groupMarker"
                      },
                      {
                        "path": "/documentation/mixedlanguageframework/mixedlanguageclassconformingtoprotocol",
                        "title": "MixedLanguageClassConformingToProtocol",
                        "type": "class",
                        "children": [
                          {
                            "title": "Instance methods",
                            "type": "groupMarker"
                          },
                          {
                            "title": "init",
                            "path": "/documentation/mixedlanguageframework/mixedlanguageclassconformingtoprotocol/init()",
                            "type": "method"
                          },
                          {
                            "title": "Default implementations",
                            "type": "groupMarker"
                          },
                          {
                            "path": "/documentation/mixedlanguageframework/mixedlanguageclassconformingtoprotocol/mixedlanguageprotocol-implementations",
                            "title": "MixedLanguageProtocol implementations",
                            "type": "collection",
                            "children": [
                              {
                                "title": "Instance methods",
                                "type": "groupMarker"
                              },
                              {
                                "title": "mixedLanguageMethod",
                                "path": "/documentation/mixedlanguageframework/mixedlanguageclassconformingtoprotocol/mixedlanguagemethod()",
                                "type": "method"
                              }
                            ]
                          }
                        ]
                      },
                      {
                        "title": "Protocols",
                        "type": "groupMarker"
                      },
                      {
                        "path": "/documentation/mixedlanguageframework/mixedlanguageprotocol",
                        "title": "MixedLanguageProtocol",
                        "type": "protocol",
                        "children": [
                          {
                            "title": "Instance methods",
                            "type": "groupMarker"
                          },
                          {
                            "title": "mixedLanguageMethod",
                            "path": "/documentation/mixedlanguageframework/mixedlanguageprotocol/mixedlanguagemethod()",
                            "type": "method"
                          }
                        ]
                      },
                      {
                        "title": "Type aliases",
                        "type": "groupMarker"
                      },
                      {
                        "path": "/documentation/mixedlanguageframework/foo-c.typealias",
                        "title": "Foo",
                        "type": "typealias"
                      },
                      {
                        "title": "Enumerations",
                        "type": "groupMarker"
                      },
                      {
                        "children": [
                          {
                            "title": "Enumeration cases",
                            "type": "groupMarker"
                          },
                          {
                            "path": "\/documentation\/mixedlanguageframework\/foo-swift.struct\/first",
                            "title": "first",
                            "type": "case"
                          },
                          {
                            "path": "\/documentation\/mixedlanguageframework\/foo-swift.struct\/fourth",
                            "title": "fourth",
                            "type": "case"
                          },
                          {
                            "path": "\/documentation\/mixedlanguageframework\/foo-swift.struct\/second",
                            "title": "second",
                            "type": "case"
                          },
                          {
                            "path": "\/documentation\/mixedlanguageframework\/foo-swift.struct\/third",
                            "title": "third",
                            "type": "case"
                          }
                        ],
                        "path": "\/documentation\/mixedlanguageframework\/foo-swift.struct",
                        "title": "Foo",
                        "type": "enum"
                      }
                    ],
                    "swift": [
                      {
                        "title": "Swift-only APIs",
                        "type": "groupMarker"
                      },
                      {
                        "children": [
                          {
                            "title": "Multi-language pages",
                            "type": "groupMarker"
                          },
                          {
                            "path": "\/documentation\/mixedlanguageframework\/articlecuratedinasinglelanguagepage",
                            "title": "Article curated in a single-language page",
                            "type": "article"
                          },
                          {
                            "title": "Instance methods",
                            "type": "groupMarker"
                          },
                          {
                            "path": "\/documentation\/mixedlanguageframework\/swiftonlystruct\/tada()",
                            "title": "func tada()",
                            "type": "method"
                          }
                        ],
                        "path": "\/documentation\/mixedlanguageframework\/swiftonlystruct",
                        "title": "SwiftOnlyStruct",
                        "type": "struct"
                      },
                      {
                        "title": "Some Swift-only APIs, some Objective-C–only APIs, some mixed",
                        "type": "groupMarker"
                      },
                      {
                        "title": "SwiftOnlyClass",
                        "path": "/documentation/mixedlanguageframework/swiftonlyclass",
                        "type": "class"
                      },
                      {
                        "path": "/documentation/mixedlanguageframework/bar",
                        "title": "Bar",
                        "type": "class",
                        "children": [
                          {
                            "title": "Type methods",
                            "type": "groupMarker"
                          },
                          {
                            "title": "class func myStringFunction(String) throws -> String",
                            "path": "/documentation/mixedlanguageframework/bar/mystringfunction(_:)",
                            "type": "method"
                          }
                        ]
                      },
                      {
                        "title": "Article",
                        "path": "/documentation/mixedlanguageframework/article",
                        "type": "article"
                      },
                      {
                        "title": "Tutorials",
                        "type": "groupMarker"
                      },
                      {
                        "path": "/tutorials/tutorialoverview",
                        "title": "MixedLanguageFramework Tutorials",
                        "type": "overview",
                        "children": [
                          {
                            "title": "Chapter",
                            "type": "groupMarker"
                          },
                          {
                            "title": "Tutorial",
                            "path": "/tutorials/mixedlanguageframework/tutorial",
                            "type": "project"
                          },
                          {
                            "title": "Tutorial Article",
                            "path": "/tutorials/mixedlanguageframework/tutorialarticle",
                            "type": "article"
                          }
                        ]
                      },
                      {
                        "title": "Tutorial Article",
                        "path": "/tutorials/mixedlanguageframework/tutorialarticle",
                        "type": "article"
                      },
                      {
                        "title": "Tutorial",
                        "path": "/tutorials/mixedlanguageframework/tutorial",
                        "type": "project"
                      },
                      {
                        "title": "Articles",
                        "type": "groupMarker"
                      },
                      {
                        "title": "Article",
                        "path": "/documentation/mixedlanguageframework/article",
                        "type": "article"
                      },
                      {
                        "path": "/documentation/mixedlanguageframework/apicollection",
                        "title": "APICollection",
                        "type": "collection",
                        "children": [
                          {
                            "title": "Swift-only APIs",
                            "type": "groupMarker"
                          },
                          {
                            "path": "/documentation/mixedlanguageframework/swiftonlystruct",
                            "title": "SwiftOnlyStruct",
                            "type": "struct",
                            "children": [
                              {
                                "title": "Multi-language pages",
                                "type": "groupMarker"
                              },
                              {
                                "path": "\/documentation\/mixedlanguageframework\/articlecuratedinasinglelanguagepage",
                                "title": "Article curated in a single-language page",
                                "type": "article"
                              },
                              {
                                "title": "Instance methods",
                                "type": "groupMarker"
                              },
                              {
                                "title": "func tada()",
                                "path": "/documentation/mixedlanguageframework/swiftonlystruct/tada()",
                                "type": "method"
                              }
                            ]
                          }
                        ]
                      },
                      {
                        "title": "Classes",
                        "type": "groupMarker"
                      },
                      {
                        "path": "/documentation/mixedlanguageframework/mixedlanguageclassconformingtoprotocol",
                        "title": "MixedLanguageClassConformingToProtocol",
                        "type": "class",
                        "children": [
                          {
                            "title": "Initializers",
                            "type": "groupMarker"
                          },
                          {
                            "title": "init()",
                            "path": "/documentation/mixedlanguageframework/mixedlanguageclassconformingtoprotocol/init()",
                            "type": "init"
                          },
                          {
                            "title": "Default implementations",
                            "type": "groupMarker"
                          },
                          {
                            "path": "/documentation/mixedlanguageframework/mixedlanguageclassconformingtoprotocol/mixedlanguageprotocol-implementations",
                            "title": "MixedLanguageProtocol implementations",
                            "type": "collection",
                            "children": [
                              {
                                "title": "Instance methods",
                                "type": "groupMarker"
                              },
                              {
                                "title": "func mixedLanguageMethod()",
                                "path": "/documentation/mixedlanguageframework/mixedlanguageclassconformingtoprotocol/mixedlanguagemethod()",
                                "type": "method"
                              }
                            ]
                          }
                        ]
                      },
                      {
                        "title": "Protocols",
                        "type": "groupMarker"
                      },
                      {
                        "path": "/documentation/mixedlanguageframework/mixedlanguageprotocol",
                        "title": "MixedLanguageProtocol",
                        "type": "protocol",
                        "children": [
                          {
                            "title": "Instance methods",
                            "type": "groupMarker"
                          },
                          {
                            "title": "func mixedLanguageMethod()",
                            "path": "/documentation/mixedlanguageframework/mixedlanguageprotocol/mixedlanguagemethod()",
                            "type": "method"
                          }
                        ]
                      },
                      {
                        "title": "Structures",
                        "type": "groupMarker"
                      },
                      {
                        "children": [
                          {
                            "title": "Initializers",
                            "type": "groupMarker"
                          },
                          {
                            "path": "\/documentation\/mixedlanguageframework\/foo-swift.struct\/init(rawvalue:)",
                            "title": "init(rawValue: UInt)",
                            "type": "init"
                          },
                          {
                            "title": "Type properties",
                            "type": "groupMarker"
                          },
                          {
                            "path": "\/documentation\/mixedlanguageframework\/foo-swift.struct\/first",
                            "title": "static var first: Foo",
                            "type": "property"
                          },
                          {
                            "path": "\/documentation\/mixedlanguageframework\/foo-swift.struct\/fourth",
                            "title": "static var fourth: Foo",
                            "type": "property"
                          },
                          {
                            "path": "\/documentation\/mixedlanguageframework\/foo-swift.struct\/second",
                            "title": "static var second: Foo",
                            "type": "property"
                          },
                          {
                            "path": "\/documentation\/mixedlanguageframework\/foo-swift.struct\/third",
                            "title": "static var third: Foo",
                            "type": "property"
                          }
                        ],
                        "path": "\/documentation\/mixedlanguageframework\/foo-swift.struct",
                        "title": "Foo",
                        "type": "struct"
                      }
                    ]
                  },
                  "includedArchiveIdentifiers": [
                    "org.swift.MixedLanguageFramework"
                  ],
                  "schemaVersion": {
                    "major": 0,
                    "minor": 1,
                    "patch": 2
                  }
                }
                """#
            ),
            """
            Generated render index does not match expected index. Actual index was: \
            \(String(data: (try? JSONEncoder().encode(renderIndex)) ?? Data(), encoding: .utf8) ?? "")
            """
        )
    }
    
    func testRenderIndexGenerationWithExternalNode() throws {
        try testRenderIndexGenerationFromJSON(
            makeRenderIndexJSONSingleNode(withOptionalProperty: "external")
        ) { renderIndex in
            // Let's check that the "external" key is correctly parsed into the isExternal field of RenderIndex.Node.
            XCTAssertTrue(try XCTUnwrap(renderIndex.interfaceLanguages["swift"])[0].isExternal)
        }
    }
    
    func testRenderIndexGenerationWithDeprecatedNode() throws {
        try testRenderIndexGenerationFromJSON(
            makeRenderIndexJSONSingleNode(withOptionalProperty: "deprecated")
        ) { renderIndex in
            // Let's check that the "deprecated" key is correctly parsed into the isDeprecated field of RenderIndex.Node.
            XCTAssertTrue(try XCTUnwrap(renderIndex.interfaceLanguages["swift"])[0].isDeprecated)
        }
    }
    
    func testRenderIndexGenerationWithBetaNode() throws {
        try testRenderIndexGenerationFromJSON(
            makeRenderIndexJSONSingleNode(withOptionalProperty: "beta")
        ) { renderIndex in
            // Let's check that the "deprecated" key is correctly parsed into the isDeprecated field of RenderIndex.Node.
            XCTAssertTrue(try XCTUnwrap(renderIndex.interfaceLanguages["swift"])[0].isBeta)
        }
    }

    func testRenderIndexGenerationWithNamespaceNode() throws {
        try testRenderIndexGenerationFromJSON("""
        {
            "interfaceLanguages": {
                "occ": [
                    {
                        "path": "/documentation/framework/foo",
                        "title": "Foo",
                        "type": "namespace"
                    }
                ]
            },
            "schemaVersion": {
                "major": 0,
                "minor": 1,
                "patch": 0
            }
        }
        """) { renderIndex in
            XCTAssertTrue(try XCTUnwrap(renderIndex.interfaceLanguages["occ"])[0].type == "namespace")
        }
    }
    
    func makeRenderIndexJSONSingleNode(withOptionalProperty property: String) -> String {
        return """
    {
      "interfaceLanguages": {
        "swift": [
          {
            "path": "/documentation/framework/foo-swift.struct",
            "title": "Foo",
            "type": "struct",
            "\(property)": true
          }
        ]
      },
      "schemaVersion": {
        "major": 0,
        "minor": 1,
        "patch": 0
      }
    }
"""
    }
    
    func testRenderIndexGenerationFromJSON(_ json: String, check: (RenderIndex) throws -> Void) throws {
        let renderIndexFromJSON = try RenderIndex.fromString(json)
        
        try check(renderIndexFromJSON)
        try assertRoundTripCoding(renderIndexFromJSON)
    }
    
    func testRenderIndexGenerationWithDeprecatedSymbol() async throws {
        let swiftWithDeprecatedSymbolGraphFile = Bundle.module.url(
                forResource: "Deprecated",
                withExtension: "symbols.json",
                subdirectory: "Test Resources"
            )!

        let catalog = Folder(name: "unit-test-swift.docc", content: [
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
            CopyOfFile(original: swiftWithDeprecatedSymbolGraphFile)
        ])

        // The navigator index needs to test with the real File Manager
        let testTemporaryDirectory = try createTemporaryDirectory()

        let bundleDirectory = testTemporaryDirectory.appendingPathComponent(
           catalog.name,
           isDirectory: true
        )
        try catalog.write(to: bundleDirectory)

        let (_, _, context) = try await loadBundle(from: bundleDirectory)

        XCTAssertEqual(
            try generatedRenderIndex(forIdentifier: "com.test.example", inContext: context),
            try RenderIndex.fromString(#"""
            {
                "interfaceLanguages": {
                    "swift": [
                        {
                            "title": "Functions",
                            "type": "groupMarker"
                        },
                        {
                            "deprecated": true,
                            "path": "/documentation/mylibrary/foo()",
                            "title": "func foo() -> Int",
                            "type": "func"
                        }
                    ]
                },
                "includedArchiveIdentifiers": [
                  "com.test.example"
                ],
                "schemaVersion": {
                    "major": 0,
                    "minor": 1,
                    "patch": 2
                }
            }
            """#))
    }
    
    func testRenderIndexGenerationWithDeprecationSummaryOnly() async throws {
        let catalog = Folder(name: "unit-test.docc", content: [
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
            JSONFile(name: "SomeModule.symbols.json", content: makeSymbolGraph(
                moduleName: "SomeModule",
                symbols: [
                    makeSymbol(
                        id: "some-symbol-id",
                        kind: .typealias,
                        pathComponents: ["SomeTypeAlias"]
                    )
                ]
            )),
            TextFile(name: "SomeTypeAlias.md", utf8Content: """
            # ``SomeTypeAlias``
            
            @DeprecationSummary {
              Use SomeOtherTypeAlias instead.
            }
            """),
        ])

        let (_, context) = try await loadBundle(catalog: catalog)
        let renderIndex = try generatedRenderIndex(
            forIdentifier: "com.test.example",
            inContext: context
        )

        let swiftNodes = try XCTUnwrap(renderIndex.interfaceLanguages["swift"])
        let symbolNode = try XCTUnwrap(
            findNode(titled: "SomeTypeAlias", in: swiftNodes)
        )
        XCTAssertTrue(
            symbolNode.isDeprecated,
            "A symbol with @DeprecationSummary but no platform deprecation should appear deprecated in the navigator index."
        )
    }

    func testRenderIndexGenerationWithPerPlatformUnconditionalDeprecation() async throws {
        let catalog = Folder(name: "unit-test.docc", content: [
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
            JSONFile(name: "SomeModule.symbols.json", content: makeSymbolGraph(
                moduleName: "SomeModule",
                symbols: [
                    makeSymbol(
                        id: "some-symbol-id",
                        kind: .typealias,
                        pathComponents: ["SomeTypeAlias"],
                        availability: [
                            makeAvailabilityItem(
                                domainName: "macOS",
                                introduced: .init(major: 10, minor: 15, patch: 0),
                                renamed: "SomeOtherTypeAlias",
                                unconditionallyDeprecated: true
                            ),
                            makeAvailabilityItem(
                                domainName: "iOS",
                                introduced: .init(major: 13, minor: 0, patch: 0),
                                renamed: "SomeOtherTypeAlias",
                                unconditionallyDeprecated: true
                            ),
                        ]
                    )
                ]
            )),
        ])

        let (_, context) = try await loadBundle(catalog: catalog)
        let renderIndex = try generatedRenderIndex(
            forIdentifier: "com.test.example",
            inContext: context
        )

        let swiftNodes = try XCTUnwrap(renderIndex.interfaceLanguages["swift"])
        let symbolNode = try XCTUnwrap(
            findNode(titled: "SomeTypeAlias", in: swiftNodes)
        )
        XCTAssertTrue(
            symbolNode.isDeprecated,
            "Should be unconditionally deprecated"
        )
    }

    private func findNode(titled title: String, in nodes: [RenderIndex.Node]) -> RenderIndex.Node? {
        for node in nodes {
            if node.title == title {
                return node
            }
            if let children = node.children, let found = findNode(titled: title, in: children) {
                return found
            }
        }
        return nil
    }

    func testRenderIndexGenerationWithCustomIcon() async throws {
        let renderIndex = try await generatedRenderIndex(for: "BookLikeContent", with: "org.swift.docc.Book")
        try XCTAssertEqual(
            renderIndex,
            RenderIndex.fromString(#"""
                {
                  "interfaceLanguages" : {
                    "swift" : [
                      {
                        "title" : "Articles",
                        "type" : "groupMarker"
                      },
                      {
                        "path" : "\/documentation\/bestbook\/myarticle",
                        "title" : "My Article",
                        "icon" : "plus.svg",
                        "type" : "article"
                      },
                      {
                        "path" : "\/documentation\/bestbook\/tabnavigatorarticle",
                        "title" : "Tab Navigator Article",
                        "type" : "article"
                      }
                    ]
                  },
                  "references" : {
                    "plus.svg" : {
                      "alt" : "A plus icon.",
                      "type" : "image",
                      "identifier" : "plus.svg",
                      "variants" : [
                        {
                          "url" : "\/images\/org.swift.docc.Book\/plus.svg",
                          "traits" : [
                            "1x",
                            "light"
                          ],
                          "svgID" : "plus-id"
                        }
                      ]
                    }
                  },
                  "includedArchiveIdentifiers": [
                    "org.swift.docc.Book"
                  ],
                  "schemaVersion" : {
                    "major" : 0,
                    "minor" : 1,
                    "patch" : 2
                  }
                }
                """#
            )
        )
    }
    
    func generatedRenderIndex(for testBundleName: String, with bundleIdentifier: String) async throws -> RenderIndex {
        let (_, context) = try await testBundleAndContext(named: testBundleName)
        return try generatedRenderIndex(forIdentifier: bundleIdentifier, inContext: context)
    }
    
    func generatedRenderIndex(forIdentifier bundleIdentifier: String, inContext context: DocumentationContext) throws -> RenderIndex {
        let renderContext = RenderContext(documentationContext: context)
        let converter = DocumentationContextConverter(context: context, renderContext: renderContext)
        let indexDirectory = try createTemporaryDirectory()
        let builder = NavigatorIndex.Builder(
            outputURL: indexDirectory,
            fileManager: FileManager.default,
            bundleIdentifier: context.inputs.id.rawValue,
            sortRootChildrenByName: true
        )

        builder.setup()
        
        for identifier in context.knownPages {
            let entity = try context.entity(with: identifier)
            let renderNode = try XCTUnwrap(converter.renderNode(for: entity))
            try builder.index(renderNode: renderNode)
        }
        
        builder.finalize(emitJSONRepresentation: true, emitLMDBRepresentation: false)
        
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(at: indexDirectory, includingPropertiesForKeys: nil).count,
            1,
            "More than one file was emitted while finalizing the index builder and only requesting the JSON representation."
        )
        
        return try RenderIndex.fromURL(indexDirectory.appendingPathComponent("index.json"))
    }
    
}

extension RenderIndex {
    static func fromString(_ string: String) throws -> RenderIndex {
        let decoder = JSONDecoder()
        return try decoder.decode(RenderIndex.self, from: Data(string.utf8))
    }
    
    static func fromURL(_ url: URL) throws -> RenderIndex {
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(RenderIndex.self, from: data)
    }
}
