/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2021-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Foundation
import Testing
import SymbolKit
@testable import SwiftDocC
import DocCTestUtilities

struct ExtendedTypesFormatTransformationTests {
    @Test
    func transformsExtensionBlocksToExtendedTypes() throws {
        let extensions = [
            makeExtensionBlock(extending: ["A"], id: "s:AAone", member: "one"),
            makeExtensionBlock(extending: ["A"], id: "s:AAtwo", member: "two"),
            makeExtensionBlock(extending: ["ATwo"], id: "s:AATwoone", member: "one"),
            makeExtensionBlock(extending: ["ATwo"], id: "s:AATwotwo", member: "two"),
        ]
        var graph = makeSymbolGraph(moduleName: "Module", symbols: extensions.flatMap(\.symbols), relationships: extensions.flatMap(\.relationships))
        #expect(try ExtendedTypeFormatTransformation.transformExtensionBlockFormatToExtendedTypeFormat(&graph, moduleName: "A"))

        #expect(symbolKindsByPath(in: graph) == [
            "A": .extendedModule,
            "A/A": .extendedStructure,
            "A/A/one": .property,
            "A/A/two": .property,
            "A/ATwo": .extendedStructure,
            "A/ATwo/one": .property,
            "A/ATwo/two": .property,
        ])
        #expect(relationshipDescriptions(in: graph) == [
            "A/A declaredIn A",
            "A/A/one memberOf A/A",
            "A/A/two memberOf A/A",
            "A/ATwo declaredIn A",
            "A/ATwo/one memberOf A/ATwo",
            "A/ATwo/two memberOf A/ATwo",
        ])
    }

    @Test
    func synthesizesAncestorsOfNestedExtendedTypes() throws {
        let extensions = [
            makeExtensionBlock(extending: ["Unextended", "Extended", "UnextendedInner", "A"], id: "s:inner"),
            makeExtensionBlock(extending: ["Unextended", "Extended"], id: "s:extended"),
        ]
        var graph = makeSymbolGraph(moduleName: "Module", symbols: extensions.flatMap(\.symbols), relationships: extensions.flatMap(\.relationships))
        #expect(try ExtendedTypeFormatTransformation.transformExtensionBlockFormatToExtendedTypeFormat(&graph, moduleName: "A"))

        #expect(symbolKindsByPath(in: graph) == [
            "A": .extendedModule,
            "A/Unextended": .unknownExtendedType,
            "A/Unextended/Extended": .extendedStructure,
            "A/Unextended/Extended/UnextendedInner": .unknownExtendedType,
            "A/Unextended/Extended/UnextendedInner/A": .extendedStructure,
        ])
        #expect(relationshipDescriptions(in: graph) == [
            "A/Unextended declaredIn A",
            "A/Unextended/Extended inContextOf A/Unextended",
            "A/Unextended/Extended/UnextendedInner inContextOf A/Unextended/Extended",
            "A/Unextended/Extended/UnextendedInner/A inContextOf A/Unextended/Extended/UnextendedInner",
        ])
    }

    @Test(arguments: [
        ("two", ["one line"]),
        ("two\nlines", ["two", "lines"]),
    ])
    func extendedTypeUsesLongestDocComment(secondDocComment: String, expectedDocComment: [String]) throws {
        let extensions = [
            makeExtensionBlock(extending: ["A"], id: "s:AAone", docComment: "one line"),
            makeExtensionBlock(extending: ["A"], id: "s:AAtwo", docComment: secondDocComment),
        ]
        let orderedRelationships = extensions.flatMap(\.relationships)
        for relationships in [orderedRelationships, orderedRelationships.reversed()] {
            var graph = makeSymbolGraph(moduleName: "Module", symbols: extensions.flatMap(\.symbols), relationships: relationships)
            _ = try ExtendedTypeFormatTransformation.transformExtensionBlockFormatToExtendedTypeFormat(&graph, moduleName: "A")

            let extendedTypeSymbol = try #require(graph.symbols.values.first(where: { symbol in symbol.kind.identifier == .extendedStructure }))
            #expect(extendedTypeSymbol.docComment?.lines.map(\.text) == expectedDocComment)
        }
    }

    @Test
    func extendedSymbolIdentifiersAreStable() throws {
        let extensions = [
            makeExtensionBlock(extending: ["A"], id: "s:AAone"),
            makeExtensionBlock(extending: ["A"], id: "s:AAtwo"),
        ]
        let orderedRelationships = extensions.flatMap(\.relationships)
        for relationships in [orderedRelationships, orderedRelationships.reversed()] {
            var graph = makeSymbolGraph(moduleName: "Module", symbols: extensions.flatMap(\.symbols), relationships: relationships)
            _ = try ExtendedTypeFormatTransformation.transformExtensionBlockFormatToExtendedTypeFormat(&graph, moduleName: "A")

            let extendedTypeSymbol = try #require(graph.symbols.values.first(where: { symbol in symbol.kind.identifier == .extendedStructure }))
            #expect(extendedTypeSymbol.identifier.precise == "s:e:Module@A.A")
            let extendedModuleSymbol = try #require(graph.symbols.values.first(where: { symbol in symbol.kind.identifier == .extendedModule }))
            #expect(extendedModuleSymbol.identifier.precise == "s:m:Module@A")
        }
    }

    @Test
    func collapsesExtendedModuleRelationships() {
        func relationship(_ source: String, _ target: String, _ kind: SymbolGraph.Relationship.Kind) -> SymbolGraph.Relationship {
            .init(source: source, target: target, kind: kind, targetFallback: "Swift")
        }
        let relationships: Set<SymbolGraph.Relationship> = [
            relationship("usr1", "usr2", .declaredIn),
            relationship("usr3", "usr4", .memberOf),
            relationship("usr5", "usr6", .conformsTo),
            // Targets the declaredIn relationship's source
            relationship("usr7", "usr1", .inContextOf),
            // Targets the inContextOf relationship's source just above
            relationship("usr8", "usr7", .inContextOf),
            // Invalid/missing target
            relationship("usr9", "missing", .inContextOf),
            // Invalid/introduces a cycle
            relationship("usr9", "usr10", .inContextOf),
            relationship("usr10", "usr9", .inContextOf),
        ]
        #expect(ExtendedTypeFormatTransformation.collapsedExtendedModuleRelationships(from: relationships) == [
            "usr1" : "usr2",
            "usr7" : "usr2",
            "usr8" : "usr2"
        ])
    }

    @Test(arguments: [
        // Type extended only on one platform
        (["AClass.a()", "BClass.b()"], ["BClass.b()"]),
        // Extension block only on one platform
        (["SomeClass.a()", "SomeClass.b()"], ["SomeClass.b()"]),
        // Different nested type extended on each platform
        (["Outer.A.a()"], ["Outer.B.b()"]),
    ])
    func mergesExtendedSymbolsAcrossPlatforms(iOSExtensions: [String], watchOSExtensions: [String]) async throws {
        func memberID(_ path: String) -> String {
            "s:" + path.replacingOccurrences(of: ".", with: "")
        }

        func makePlatformFolder(_ platformName: String, extensions: [String]) -> Folder {
            let platform = SymbolGraph.Platform(operatingSystem: .init(name: platformName))
            let mixin = SymbolGraph.Symbol.Swift.Extension(extendedModule: "ExtendedModule", typeKind: .class, constraints: [])
            var symbols: [SymbolGraph.Symbol] = []
            var relationships: [SymbolGraph.Relationship] = []
            for path in extensions {
                let pathComponents = path.components(separatedBy: ".")
                let typePath = Array(pathComponents.dropLast())
                let extensionID = "s:e:" + memberID(path)
                symbols += [
                    makeSymbol(id: extensionID, kind: .extension, pathComponents: typePath, otherMixins: [mixin]),
                    makeSymbol(id: memberID(path), kind: .method, pathComponents: pathComponents, otherMixins: [mixin]),
                ]
                relationships += [
                    .init(source: memberID(path), target: extensionID, kind: .memberOf, targetFallback: nil),
                    .init(source: extensionID, target: "s:" + typePath.joined(), kind: .extensionTo, targetFallback: nil),
                ]
            }
            return Folder(name: platformName, content: [
                JSONFile(name: "ModuleName.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: platform)),
                JSONFile(name: "ModuleName@ExtendedModule.symbols.json", content: makeSymbolGraph(moduleName: "ModuleName", platform: platform, symbols: symbols, relationships: relationships)),
            ])
        }

        let catalog = Folder(name: "unit-test.docc", content: [
            makePlatformFolder("ios", extensions: iOSExtensions),
            makePlatformFolder("watchos", extensions: watchOSExtensions),
        ])

        let context = try await load(catalog: catalog)
        let paths = context.linkResolver.localResolver.pathHierarchy.caseInsensitiveDisambiguatedPaths()
        for path in iOSExtensions + watchOSExtensions {
            #expect(paths[memberID(path)] == "/ModuleName/ExtendedModule/" + path.replacingOccurrences(of: ".", with: "/"))
        }
    }

    // MARK: Helpers

    private func makeExtensionBlock(extending typePath: [String], id: String, docComment: String? = nil, member: String? = nil) -> (symbols: [SymbolGraph.Symbol], relationships: [SymbolGraph.Relationship]) {
        let extensionID = "s:e:\(id)"
        let mixin = SymbolGraph.Symbol.Swift.Extension(extendedModule: "A", typeKind: .struct, constraints: [])
        var symbols = [makeSymbol(id: extensionID, kind: .extension, pathComponents: typePath, docComment: docComment, otherMixins: [mixin])]
        var relationships = [SymbolGraph.Relationship(source: extensionID, target: "s:" + typePath.joined(), kind: .extensionTo, targetFallback: nil)]
        if let member {
            symbols.append(makeSymbol(id: id, kind: .property, pathComponents: typePath + [member], otherMixins: [mixin]))
            relationships.append(.init(source: id, target: extensionID, kind: .memberOf, targetFallback: nil))
        }
        return (symbols, relationships)
    }

    private func symbolKindsByPath(in graph: SymbolGraph, sourceLocation: SourceLocation = #_sourceLocation) -> [String: SymbolGraph.Symbol.KindIdentifier] {
        Dictionary(graph.symbols.values.map { ($0.pathComponents.joined(separator: "/"), $0.kind.identifier) }, uniquingKeysWith: { first, _ in
            Issue.record("Multiple symbols have the same path", sourceLocation: sourceLocation)
            return first
        })
    }

    private func relationshipDescriptions(in graph: SymbolGraph) -> [String] {
        func path(_ id: String) -> String {
            graph.symbols[id]?.pathComponents.joined(separator: "/") ?? id
        }
        return graph.relationships.map { "\(path($0.source)) \($0.kind.rawValue) \(path($0.target))" }.sorted()
    }
}
