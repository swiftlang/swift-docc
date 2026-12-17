/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Foundation
import Testing
import SymbolKit
@testable import SwiftDocC
import DocCTestUtilities

// These tests pass the file name configuration explicitly, rather than modifying `NodeURLGenerator.usesPortableFileNames`,
// so that they don't affect other tests that run in parallel.
struct PortableFileNamesTests {
    @Test
    func isOnlyEnabledByDefaultOnWindows() {
        #if os(Windows)
        #expect(NodeURLGenerator.usesPortableFileNamesByDefault)
        #else
        #expect(NodeURLGenerator.usesPortableFileNamesByDefault == false)
        #endif
    }

    // DocC already replaces most characters that aren't valid in Windows file names—like "<", "|", and "/"—in symbol paths.
    // Only ":" and "*" remain in the paths of symbols.
    @Test(arguments: [
        "/documentation/ModuleName/globalFunction(_:considering:)": "/documentation/ModuleName/globalFunction(__considering_)",
        "/documentation/ModuleName/SomeType/*=(_:_:)":              "/documentation/ModuleName/SomeType/_=(____)",
        "/documentation/ModuleName/PlayingCard/newWithRank:ofSuit:": "/documentation/ModuleName/PlayingCard/newWithRank_ofSuit_",
        "/documentation/ModuleName/SomeType/someProperty":          "/documentation/ModuleName/SomeType/someProperty",
    ])
    func replacesCharactersThatArentValidInWindowsFileNames(path: String, expectedPortablePath: String) throws {
        let url = try #require(URL(string: "doc://com.example\(path)"))

        #expect(NodeURLGenerator.fileSafeURL(url, usesPortableFileNames: false) == url, "Without portable file names, the URL is unchanged")
        #expect(NodeURLGenerator.fileSafeURL(url, usesPortableFileNames: true).path == expectedPortablePath)
    }

    @Test
    func appliesOtherFileNameAdjustments() throws {
        let url = try #require(URL(string: "doc://com.example/documentation/ModuleName/SomeType/...(_:_:)"))
        #expect(NodeURLGenerator.fileSafeURL(url, usesPortableFileNames: true).path == "/documentation/ModuleName/SomeType/'...(____)")
    }

    @Test
    func disambiguatesSymbolsWithTheSameFileName() async throws {
        let catalog = Folder(name: "ModuleName.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-type-id",       kind: .struct,   pathComponents: ["SomeType"]),
                makeSymbol(id: "multiply-assign-id", kind: .operator, pathComponents: ["SomeType", "*=(_:_:)"]),
                makeSymbol(id: "divide-assign-id",   kind: .operator, pathComponents: ["SomeType", "/=(_:_:)"]),
                makeSymbol(id: "add-assign-id",      kind: .operator, pathComponents: ["SomeType", "+=(_:_:)"]),
            ]))
        }
        let context = try await load(catalog: catalog)
        let tree = context.linkResolver.localResolver.pathHierarchy

        func disambiguatedPaths(usesPortableFileNames: Bool) -> [String: String] {
            // Use the same configuration as `PathHierarchyBasedLinkResolver.referencesForSymbols(in:context:)`.
            tree.caseInsensitiveDisambiguatedPaths(includeDisambiguationForUnambiguousChildren: true, includeLanguage: true, allowAdvancedDisambiguation: false, usesPortableFileNames: usesPortableFileNames)
        }

        // Without portable file names, DocC replaces the "/" in "/=(_:_:)" but the file names are already unique.
        #expect(disambiguatedPaths(usesPortableFileNames: false) == [
            "ModuleName":         "/ModuleName",
            "some-type-id":       "/ModuleName/SomeType",
            "multiply-assign-id": "/ModuleName/SomeType/*=(_:_:)",
            "divide-assign-id":   "/ModuleName/SomeType/_=(_:_:)",
            "add-assign-id":      "/ModuleName/SomeType/+=(_:_:)",
        ])

        // With portable file names, both "*=(_:_:)" and "_=(_:_:)" would have the file name "_=(____)", so DocC disambiguates them.
        // Symbols whose file names remain unique aren't affected.
        let portablePaths = disambiguatedPaths(usesPortableFileNames: true)
        #expect(portablePaths == [
            "ModuleName":         "/ModuleName",
            "some-type-id":       "/ModuleName/SomeType",
            "multiply-assign-id": "/ModuleName/SomeType/*=(_:_:)-8rscf",
            "divide-assign-id":   "/ModuleName/SomeType/_=(_:_:)-5wrbr",
            "add-assign-id":      "/ModuleName/SomeType/+=(_:_:)",
        ])

        let fileNames = try portablePaths.values.map { path in
            let url = try #require(URL(string: "doc://com.example/documentation\(path)"))
            return NodeURLGenerator.fileSafeURL(url, usesPortableFileNames: true).path.lowercased()
        }
        #expect(Set(fileNames).count == fileNames.count, "Every symbol has a unique file name: \(fileNames.sorted())")
    }
}
