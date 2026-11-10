/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Markdown
@testable import SwiftDocC
import DocCCommon
import Testing

struct TermListRenderingTests {
    @Test
    func termListsRenderInsideDefinitions() async throws {
        let content = try await renderedContent("""
        - term A: x
          - term B: y
        """)
        #expect(content == [
            .termList(.init(items: [
                termItem([.text("A")], [
                    paragraph([.text("x")]),
                    .termList(.init(items: [
                        termItem([.text("B")], [paragraph([.text("y")])]),
                    ])),
                ]),
            ])),
        ])
    }
    
    @Test
    func orderedListsAreNeverTermLists() async throws {
        let content = try await renderedContent("1. term Foo: Bar.")
        #expect(content == [
            .orderedList(.init(items: [
                .init(content: [paragraph([.text("term Foo: Bar.")])]),
            ])),
        ])
    }
    
    @Test
    func htmlCommentsInTermsRenderAsNothing() async throws {
        let content = try await renderedContent("- term <!-- c -->Foo: Bar.")
        #expect(content == [
            .termList(.init(items: [
                termItem([.text("Foo")], [paragraph([.text("Bar.")])]),
            ])),
        ])
    }
    
    @Test
    func termsThatRenderNothingRenderAsOneEmptyTextElement() async throws {
        let content = try await renderedContent("- term <!-- c -->: Bar.")
        #expect(content == [
            .termList(.init(items: [
                termItem([.text("")], [paragraph([.text("Bar.")])]),
            ])),
        ])
    }
    
    private func renderedContent(_ markdown: String, sourceLocation: Testing.SourceLocation = #_sourceLocation) async throws -> [RenderBlockContent] {
        let context = try await makeEmptyContext()
        var compiler = RenderContentCompiler(
            context: context,
            identifier: ResolvedTopicReference(
                bundleID: context.inputs.id,
                path: "/path",
                sourceLanguage: .swift
            )
        )
        let list = try #require(Document(parsing: markdown).child(at: 0), sourceLocation: sourceLocation)
        return try #require(compiler.visit(list) as? [RenderBlockContent], sourceLocation: sourceLocation)
    }
    
    private func termItem(
        _ term: [RenderInlineContent],
        _ definition: [RenderBlockContent]
    ) -> RenderBlockContent.TermListItem {
        .init(term: .init(inlineContent: term), definition: .init(content: definition))
    }
    
    private func paragraph(_ inlineContent: [RenderInlineContent]) -> RenderBlockContent {
        .paragraph(.init(inlineContent: inlineContent))
    }
}
