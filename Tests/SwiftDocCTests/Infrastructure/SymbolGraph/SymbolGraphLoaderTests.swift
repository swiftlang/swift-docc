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

struct SymbolGraphLoaderTests {
    @Test
    func loadingDifferentMainSymbolGraphFiles() throws {
        var loader = try makeLoader {
            for moduleName in ["One", "Two", "Three"] {
                JSONFile(symbolGraph: makeSymbolGraph(moduleName: moduleName))
            }
        }
        #expect(loader.unifiedGraphs.isEmpty, "Has not loaded anything yet")
        
        try loader.loadAll()
        #expect(loader.unifiedGraphs.count == 3, "Loaded all 3 symbol graphs")
        
        var moduleNameFrequency = [String: Int]()
        for graph in loader.unifiedGraphs.values {
            moduleNameFrequency[graph.moduleName, default: 0] += 1
        }
        
        #expect(moduleNameFrequency == ["One": 1, "Two": 1, "Three": 1])
    }
    
    @Test
    func loadingDifferentExtensionSymbolGraphFiles() throws {
        var loader = try makeLoader {
            for moduleName in ["One", "Two", "Three"] {
                JSONFile(name: "Something@\(moduleName).symbols.json", content: makeSymbolGraph(moduleName: moduleName))
            }
        }
        #expect(loader.unifiedGraphs.isEmpty, "Has not loaded anything yet")
        
        try loader.loadAll()
        #expect(loader.unifiedGraphs.count == 3, "Loaded all 3 symbol graphs")
        
        var moduleNameFrequency = [String: Int]()
        for graph in loader.unifiedGraphs.values {
            moduleNameFrequency[graph.moduleName, default: 0] += 1
        }
        
        #expect(moduleNameFrequency == ["One": 1, "Two": 1, "Three": 1])
    }
    
    @Test
    func doesNotUnifyExtendedModulesWithTheExtendingModule() throws {
        var loader = try makeLoader {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "Main")) // This is the extend_ing_ module.
            
            for moduleName in ["One", "Two", "Three"] { // These are all extend_ed_ modules.
                JSONFile(name: "Main@\(moduleName).symbols.json", content: makeSymbolGraph(moduleName: moduleName))
            }
        }
        #expect(loader.unifiedGraphs.isEmpty, "Has not loaded anything yet")
        
        try loader.loadAll()
        #expect(loader.unifiedGraphs.count == 4, "Loaded all 4 symbol graphs")
        
        var moduleNameFrequency = [String: Int]()
        for graph in loader.unifiedGraphs.values {
            moduleNameFrequency[graph.moduleName, default: 0] += 1
        }
        
        #expect(moduleNameFrequency == ["Main": 1, "One": 1, "Two": 1, "Three": 1])
    }
    
    // This test calls ``SymbolGraph.relationships`` which is deprecated.
    // Deprecating the test silences the deprecation warning when running the tests. It doesn't skip the test.
    @available(*, deprecated) // `SymbolGraph.relationships` doesn't specify when it will be removed
    @Test
    func loadingHighNumberOfSymbolGraphFilesConcurrently() throws {
        let symbols = (0..<20).map { id in
            makeSymbol(id: "symbol-\(id)", kind: .class, pathComponents: ["SomeClass\(id)"])
        }
        let symbolGraph = makeSymbolGraph(moduleName: "Something", symbols: symbols)
        
        var loader = try makeLoader {
            for number in 0 ..< 100 {
                JSONFile(symbolGraph: makeSymbolGraph(moduleName: "Something\(number)", symbols: symbols))
            }
        }
        #expect(loader.unifiedGraphs.isEmpty, "Has not loaded anything yet")
        
        try loader.loadAll()
        #expect(loader.unifiedGraphs.count == 100, "Loaded all 100 symbol graphs")
        
        var loadedGraphs = 0
        for graph in loader.unifiedGraphs.values {
            loadedGraphs += 1
            #expect(graph.symbols.count       == symbolGraph.symbols.count)
            #expect(graph.relationships.count == symbolGraph.relationships.count)
        }
        #expect(loadedGraphs == 100)
    }
    
    @Test
    func bystanderExtensionsAreCombinedWithTheExtendedModule() async throws {
        var loader = try makeLoader {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "Main"))
            
            JSONFile(name: "Main@Extending@_Main_Extending.symbols.json", content: SymbolGraph(
                metadata: makeMetadata(),
                module: .init(name: "Main", platform: .init(), bystanders: ["Extending"]),
                symbols: [],
                relationships: []
            ))
        }
        #expect(loader.unifiedGraphs.isEmpty, "Has not loaded anything yet")
        
        try loader.loadAll()
        #expect(loader.unifiedGraphs.count == 1, "The extension symbol graph is combined with the extended module")
        
        let graph = try #require(loader.unifiedGraphs.values.first)
        #expect(graph.moduleName == "Main")
        
        #expect(graph.moduleData.values.contains(where: { $0.bystanders == ["Extending"] }))
    }
    
    @Test(arguments: [
        "WithCompletionHandler": false,
        "WithAsyncKeyword": true,
        "DuplicateSymbolAsyncVariants": false,
        "DuplicateSymbolAsyncVariantsReverseOrder": false,
    ])
    func loadingAsyncSymbolsAsOnlySymbolGraphFile(symbolGraphFileName: String, shouldContainAsyncVariant: Bool) throws {
        let symbolGraphURL = try #require(Bundle.module.url(forResource: "\(symbolGraphFileName).symbols", withExtension: "json", subdirectory: "Test Resources"))
        var loader = try makeLoader {
            CopyOfFile(original: symbolGraphURL)
        }
        try loader.loadAll()
        
        let symbolGraph = try #require(loader.unifiedGraphs.values.first)
        
        #expect(symbolGraph.moduleName == "AsyncMethods")
        
        #expect(symbolGraph.symbols.count == 1, "Only one of the symbols should be decoded")
        let symbol = try #require(symbolGraph.symbols.values.first)
        let declaration = try #require(symbol.mixins.values.first?[SymbolGraph.Symbol.DeclarationFragments.mixinKey] as? SymbolGraph.Symbol.DeclarationFragments)
        
        #expect(shouldContainAsyncVariant == declaration.declarationFragments.contains(where: { fragment in
            fragment.kind == .keyword && fragment.spelling == "async"
        }), "\(symbolGraphFileName).symbols.json should\(shouldContainAsyncVariant ? "" : " not") contain an async keyword declaration fragment")
        
        #expect(!shouldContainAsyncVariant == declaration.declarationFragments.contains(where: { fragment in
            fragment.kind == .externalParameter && fragment.spelling == "completionHandler"
        }), "\(symbolGraphFileName).symbols.json should\(!shouldContainAsyncVariant ? "" : " not") contain a completionHandler parameter declaration fragment")
    }
    
    @Test(arguments: [
        "WithCompletionHandler": false,
        "WithAsyncKeyword": true,
        "DuplicateSymbolAsyncVariants": false,
        "DuplicateSymbolAsyncVariantsReverseOrder": false,
    ])
    func loadingAsyncSymbolsAlongsideAnotherSymbolGraphFile(symbolGraphFileName: String, shouldContainAsyncVariant: Bool) throws {
        // This tests the decoding behavior when the symbol graph loader is decoding more than one file
        
        let extraSymbolGraphFile = try #require(Bundle.module.url(forResource: "Asides.symbols", withExtension: "json", subdirectory: "Test Resources"))
        let symbolGraphURL       = try #require(Bundle.module.url(forResource: "\(symbolGraphFileName).symbols", withExtension: "json", subdirectory: "Test Resources"))
        var loader = try makeLoader {
            CopyOfFile(original: extraSymbolGraphFile)
            CopyOfFile(original: symbolGraphURL)
        }
        try loader.loadAll()
        
        #expect(loader.unifiedGraphs.values.contains(where: { $0.moduleName == "AsyncMethods" }))
        for symbolGraph in loader.unifiedGraphs.values where symbolGraph.moduleName == "AsyncMethods" {
            #expect(symbolGraph.symbols.count ==  1, "Only one of the symbols should be decoded")
            let symbol = try #require(symbolGraph.symbols.values.first)
            let declaration = try #require(symbol.mixins.values.first?[SymbolGraph.Symbol.DeclarationFragments.mixinKey] as? SymbolGraph.Symbol.DeclarationFragments)
            
            #expect(shouldContainAsyncVariant == declaration.declarationFragments.contains(where: { fragment in
                fragment.kind == .keyword && fragment.spelling == "async"
            }), "\(symbolGraphFileName).symbols.json should\(shouldContainAsyncVariant ? "" : " not") contain an async keyword declaration fragment")
            
            #expect(!shouldContainAsyncVariant == declaration.declarationFragments.contains(where: { fragment in
                fragment.kind == .externalParameter && fragment.spelling == "completionHandler"
            }), "\(symbolGraphFileName).symbols.json should\(!shouldContainAsyncVariant ? "" : " not") contain a completionHandler parameter declaration fragment")
        }
    }
    
    @Test
    func appliesTransformationToLoadedSymbolGraph() throws {
        // This test manually creates the loader so that it can pass the transformation parameter to the initializer
        let (fileSystem, folderURL) = try makeTestFileSystemWith {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName"))
        }
        
        let (inputs, dataProvider) = try DocumentationContext.InputsProvider(fileManager: fileSystem)
            .inputsAndDataProvider(startingPoint: folderURL, allowArbitraryCatalogDirectories: true, options: .init())
        
        var loader = SymbolGraphLoader(inputs: inputs, dataProvider: dataProvider, shouldCreateOverloadGroups: false) { symbolGraph in
            // Make any verifiable change to the symbol graph
            symbolGraph.metadata.formatVersion = .init(major: 9, minor: 9, patch: 9)
        }
        try loader.loadAll()
        
        #expect(loader.unifiedGraphs.first?.value.metadata.first?.value.formatVersion.description == "9.9.9")
    }
    
    @Test
    func dropsSymbolsWithEmptyPathComponents() throws {
        let validParent = makeSymbol(id: "valid-parent-id", kind: .class, pathComponents: ["ClassName"])
        let validChild = makeSymbol(id: "valid-child-id", kind: .func, pathComponents: ["methodName"])
        let anonParent = makeSymbol(id: "anon-parent-id", kind: .struct, pathComponents: [""])
        let anonChild = makeSymbol(id: "anon-child-id", kind: .property, pathComponents: ["", "fieldName"])

        let validRelationship = SymbolGraph.Relationship(
            source: "valid-child-id", target: "valid-parent-id", kind: .memberOf, targetFallback: nil
        )
        let invalidRelationship = SymbolGraph.Relationship(
            source: "anon-child-id", target: "anon-parent-id", kind: .memberOf, targetFallback: nil
        )

        var loader = try makeLoader {
            JSONFile(symbolGraph: makeSymbolGraph(
                moduleName: "TestModule",
                symbols: [validParent, validChild, anonParent, anonChild],
                relationships: [validRelationship, invalidRelationship]
            ))
        }
        try loader.loadAll()

        let graph = try #require(loader.symbolGraphs.values.first)
        #expect(Set(graph.symbols.keys) == ["valid-parent-id", "valid-child-id"], "Symbols with empty path component segments should be dropped")
        #expect(graph.relationships.map(\.source) == ["valid-child-id"], "Relationships referencing dropped symbols should be removed")
    }

    @Test
    func loadsShortenedSymbolGraphFilesUsingModuleMap() throws {
        let moduleA = String(repeating: "A", count: 140)
        let moduleB = String(repeating: "B", count: 140)

        let extendedSymbol = makeSymbol(id: "extended-type-id", kind: .struct, pathComponents: ["Foo"])
        let extensionMethod = makeSymbol(
            id: "extension-method-id",
            kind: .method,
            pathComponents: ["Foo", "extMethod()"],
            otherMixins: [SymbolGraph.Symbol.Swift.Extension(extendedModule: moduleA, typeKind: .struct, constraints: [])]
        )
        let mainGraphA = makeSymbolGraph(moduleName: moduleA, symbols: [extendedSymbol])
        let mainGraphB = makeSymbolGraph(moduleName: moduleB)
        let extensionGraph = makeSymbolGraph(
            moduleName: moduleB,
            symbols: [extensionMethod],
            relationships: [
                SymbolGraph.Relationship(
                    source: "extension-method-id",
                    target: "extended-type-id",
                    kind: .memberOf,
                    targetFallback: "\(moduleA).Foo"
                )
            ]
        )

        let moduleMapJSON = """
        {
          "modules": {
            "\(moduleA)": "hashA.symbols.json",
            "\(moduleB)": "hashB.symbols.json",
            "\(moduleB)@\(moduleA)": "hashExt.symbols.json"
          }
        }
        """

        var loader = try makeLoader {
            JSONFile(name: "hashA.symbols.json", content: mainGraphA)
            JSONFile(name: "hashB.symbols.json", content: mainGraphB)
            JSONFile(name: "hashExt.symbols.json", content: extensionGraph)
            TextFile(name: "symbol_modules.json", utf8Content: moduleMapJSON)
        }
        try loader.loadAll()

        #expect(Set(loader.unifiedGraphs.keys) == [moduleA, moduleB])
        #expect(loader.hasPrimaryURL(moduleName: moduleA))
        #expect(loader.hasPrimaryURL(moduleName: moduleB))
        #expect(loader.unifiedGraphs[moduleA]?.symbols["extension-method-id"] != nil)
        #expect(loader.unifiedGraphs[moduleB]?.symbols["extension-method-id"] == nil)
    }

    @Test
    func loadsShortenedBystanderCrossImportAndMultipleDirectories() throws {
        let overlayGraph = SymbolGraph(
            metadata: makeMetadata(),
            module: SymbolGraph.Module(name: "Main", platform: .init(), bystanders: ["Extended"]),
            symbols: [
                makeSymbol(
                    id: "bystander-id",
                    kind: .func,
                    pathComponents: ["overlayFunc()"],
                    otherMixins: [SymbolGraph.Symbol.Swift.Extension(extendedModule: "Main", typeKind: .struct, constraints: [])]
                )
            ],
            relationships: []
        )

        var loader = try makeLoader {
            Folder(name: "Overlay", content: [
                JSONFile(name: "mainHash.symbols.json", content: makeSymbolGraph(moduleName: "Main")),
                JSONFile(name: "overlayHash.symbols.json", content: overlayGraph),
                TextFile(
                    name: "symbol_modules.json",
                    utf8Content: #"{"modules":{"Main":"mainHash.symbols.json","Main@Extended@_Main_Extended":"overlayHash.symbols.json"}}"#
                ),
            ])
            Folder(name: "Unshortened", content: [
                JSONFile(name: "Extended.symbols.json", content: makeSymbolGraph(moduleName: "Extended")),
            ])
        }
        try loader.loadAll()

        #expect(Set(loader.unifiedGraphs.keys) == ["Main", "Extended"])
        #expect(loader.unifiedGraphs["Main"]?.symbols["bystander-id"] != nil)
        #expect(loader.unifiedGraphs["Extended"]?.symbols["bystander-id"] == nil)
        #expect(Set(loader.symbolGraphs.keys.map(\.lastPathComponent)) == [
            "Main.symbols.json",
            "Main@Extended@_Main_Extended.symbols.json",
            "Extended.symbols.json",
        ])
    }

    private func makeLoader(@FileBuilder content: () -> [any File]) throws -> SymbolGraphLoader {
        let (fileSystem, folderURL) = try makeTestFileSystemWith(content: content)
        
        let (inputs, dataProvider) = try DocumentationContext.InputsProvider(fileManager: fileSystem)
            .inputsAndDataProvider(startingPoint: folderURL, allowArbitraryCatalogDirectories: true, options: .init())
        
        return SymbolGraphLoader(inputs: inputs, dataProvider: dataProvider, shouldCreateOverloadGroups: false)
    }
}
