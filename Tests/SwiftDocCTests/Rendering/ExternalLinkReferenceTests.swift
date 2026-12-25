/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

@testable import SwiftDocC
import DocCTestUtilities
import Testing

struct ExternalLinkReferenceTests {
    @Test
    func includesReferencesForExternalLinksInTopicGroupAbstracts() async throws {
        let node = try await renderedArticle("""
        # Article

        An abstract.

        ## Topics

        ### My topic group

        Check out my [link](https://example.com).

        - <doc:Other>
        """)
        
        let group = try #require(node.topicSections.first)
        #expect(displayedLinkTitles(in: group.abstract ?? [], of: node) == ["link"])
    }
    
    @Test
    func keepsTitlesOfExternalLinksToTheSameURLInDiscussionAndTopicGroupAbstract() async throws {
        let node = try await renderedArticle("""
        # Article

        An abstract.

        ## Overview

        See the [title in the overview](https://example.com).

        ## Topics

        ### My topic group

        Check out the [title in the topic group](https://example.com).

        - <doc:Other>
        """)
        
        let overview = try #require(node.primaryContentSections.first as? ContentRenderSection)
        let paragraphs = overview.content.compactMap { block -> [RenderInlineContent]? in
            guard case .paragraph(let paragraph) = block else { return nil }
            return paragraph.inlineContent
        }
        #expect(displayedLinkTitles(in: paragraphs.flatMap { $0 }, of: node) == ["title in the overview"])
        
        let group = try #require(node.topicSections.first)
        #expect(displayedLinkTitles(in: group.abstract ?? [], of: node) == ["title in the topic group"])
    }
    
    @Test
    func includesReferencesForExternalLinksInPageAbstracts() async throws {
        let node = try await renderedArticle("""
        # Article

        An abstract with a [link](https://example.com).
        """)
        
        #expect(displayedLinkTitles(in: node.abstract ?? [], of: node) == ["link"])
    }
    
    /// The titles that a renderer displays for the links in the given content, or `nil` for each link without a reference, which a renderer skips.
    private func displayedLinkTitles(in content: [RenderInlineContent], of node: RenderNode) -> [String?] {
        content.compactMap { element -> String?? in
            guard case .reference(let identifier, _, let overridingTitle, _) = element else { return nil }
            guard let reference = node.references[identifier.identifier] as? LinkReference else { return .some(nil) }
            return overridingTitle ?? reference.title
        }
    }
    
    private func renderedArticle(_ markdown: String) async throws -> RenderNode {
        let context = try await load(catalog: Folder(name: "Something.docc", content: [
            TextFile(name: "Article.md", utf8Content: markdown),
            TextFile(name: "Other.md", utf8Content: """
            # Other

            Another article.
            """),
        ]))
        let reference = try #require(context.knownPages.first { $0.lastPathComponent == "Article" })
        let node = try context.entity(with: reference)
        var translator = RenderNodeTranslator(context: context, identifier: reference)
        return try #require(translator.visit(node.semantic) as? RenderNode)
    }
}
