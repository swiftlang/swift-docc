/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Testing
import Foundation
@testable import SwiftDocC
import Markdown
import SymbolKit
import DocCTestUtilities

struct MissingAbstractInDocumentationExtensionTests {
    @Test
    func doesNotWarnWhenInSourceDocumentationHasAbstract() async throws {
        let diagnostics = try await missingAbstractDiagnostics(
            docComment: "An abstract from the in-source documentation.",
            extensionContent: """
            # ``SomeClass``

            ## Topics

            ### Some group

            - ``SomeClass/someMethod()``
            """
        )
        #expect(diagnostics.isEmpty, "Unexpected diagnostics: \(diagnostics.map(\.summary))")
    }

    @Test(arguments: [
        nil, // The symbol has no in-source documentation
        "- A list, which can't be an abstract.",
    ])
    func warnsWhenNeitherSourceNorExtensionHasAbstract(docComment: String?) async throws {
        let diagnostics = try await missingAbstractDiagnostics(
            docComment: docComment,
            extensionContent: """
            # ``SomeClass``

            ## Overview

            Additional documentation for this class.
            """
        )
        #expect(diagnostics.count == 1)
        let diagnostic = try #require(diagnostics.first)
        #expect(diagnostic.source?.lastPathComponent == "Extension.md")
        #expect(diagnostic.range?.lowerBound.line == 1, "The diagnostic should highlight the title of the extension file")
    }

    @Test
    func warnsWhenExtensionWithoutAbstractOverridesInSourceDocumentation() async throws {
        let diagnostics = try await missingAbstractDiagnostics(
            docComment: "An abstract that the extension file discards.",
            extensionContent: """
            # ``SomeClass``

            @Metadata {
              @DocumentationExtension(mergeBehavior: override)
            }

            ## Overview

            Replacement documentation for this class.
            """
        )
        #expect(diagnostics.map { $0.source?.lastPathComponent } == ["Extension.md"])
    }

    @Test
    func warnsOnceWhenMultipleExtensionsMatchTheSameSymbol() async throws {
        let extensionContent = """
        # ``SomeClass``

        ## Overview

        Additional documentation for this class.
        """
        let diagnostics = try await missingAbstractDiagnostics(
            docComment: nil,
            extensionContent: extensionContent,
            otherFiles: [TextFile(name: "OtherExtension.md", utf8Content: extensionContent)]
        )
        // DocC only uses the first extension file, and warns separately about the other file.
        #expect(diagnostics.map { $0.source?.lastPathComponent } == ["Extension.md"])
    }

    @Test(arguments: ["``ModuleName``", "Some article"])
    func warnsAboutModulePagesAndArticlesWithoutAbstract(title: String) async throws {
        let diagnostics = try await missingAbstractDiagnostics(
            docComment: "An abstract for an unrelated symbol.",
            extensionContent: """
            # \(title)

            ## Overview

            Some documentation.
            """
        )
        #expect(diagnostics.map { $0.source?.lastPathComponent } == ["Extension.md"])
    }

    /// Loads a catalog with one class, an "Extension.md" file, and any other files, and returns only the diagnostics about missing abstracts.
    private func missingAbstractDiagnostics(
        docComment: String?,
        extensionContent: String,
        otherFiles: [any File] = []
    ) async throws -> [Diagnostic] {
        let catalog = Folder(name: "Something.docc", content: [
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-class-id", kind: .class, pathComponents: ["SomeClass"], docComment: docComment),
                makeSymbol(id: "some-method-id", kind: .method, pathComponents: ["SomeClass", "someMethod()"]),
            ])),
            TextFile(name: "Extension.md", utf8Content: extensionContent),
        ] + otherFiles)
        // The missing abstract diagnostic is informational, so it's filtered out by default.
        let context = try await load(catalog: catalog, diagnosticFilterLevel: .information)
        return context.diagnostics.filter { $0.identifier == "org.swift.docc.DocumentHasNoAbstract" }
    }
}
