/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2021-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import XCTest
import Testing
import SymbolKit
@testable import SwiftDocC
import Markdown
import DocCCommon
import DocCTestUtilities

class ExternalLinkTitleTests: XCTestCase {
    private func getTranslatorAndBlockContentForMarkup(_ markupSource: String) async throws -> (translator: RenderNodeTranslator, content: [RenderBlockContent]) {
        let document = Document(parsing: markupSource, options: [.parseBlockDirectives, .parseSymbolLinks])
        let testReference = ResolvedTopicReference(bundleID: "org.swift.docc", path: "/test", sourceLanguage: .swift)
        let node = DocumentationNode(reference: testReference,
                                     kind: .article,
                                     sourceLanguage: .swift,
                                     name: .conceptual(title: "Title"),
                                     markup: document,
                                     semantic: Semantic())
        
        
        let (_, context) = try await testBundleAndContext()
        var translator = RenderNodeTranslator(context: context, identifier: node.reference)
        let result = translator.visit(MarkupContainer(document.children)) as! [RenderBlockContent]
        
        return (translator, result)
    }
    
    func testPlainTextExternalLinkTitle() async throws {
        let markupSource = """
        # Test

        This is a plain text link: [Example](https://www.example.com).
        """
        
        let (translator, content) = try await getTranslatorAndBlockContentForMarkup(markupSource)
        
        guard case let .paragraph(firstParagraph) = content[1] else {
            XCTFail("Unexpected render tree.")
            return
        }
        
        let expectedReferenceIdentifier = RenderReferenceIdentifier.init(forExternalLink: "https://www.example.com")
        XCTAssertEqual(firstParagraph.inlineContent[1], RenderInlineContent.reference(identifier: expectedReferenceIdentifier, isActive: true, overridingTitle: nil, overridingTitleInlineContent: nil))
        
        let linkReference = translator.linkReferences[expectedReferenceIdentifier.identifier]
        XCTAssertNotNil(linkReference, "Link reference should have been collected by translator.")
        
        let expectedLinkTitle: [RenderInlineContent] = [
            .text("Example"),
        ]
        XCTAssertEqual(linkReference?.title, "Example")
        XCTAssertEqual(linkReference?.titleInlineContent, expectedLinkTitle, "Plain text title should have been rendered.")
    }
    
    func testEmphasisExternalLinkTitle() async throws {
        let markupSource = """
        # Test

        This is an emphasized text link: [*Apple*](https://www.example.com).
        """
        
        let (translator, content) = try await getTranslatorAndBlockContentForMarkup(markupSource)
        
        guard case let .paragraph(firstParagraph) = content[1] else {
            XCTFail("Unexpected render tree.")
            return
        }
        
        let expectedReferenceIdentifier = RenderReferenceIdentifier.init(forExternalLink: "https://www.example.com")
        XCTAssertEqual(firstParagraph.inlineContent[1], RenderInlineContent.reference(identifier: expectedReferenceIdentifier, isActive: true, overridingTitle: nil, overridingTitleInlineContent: nil))
        
        let linkReference = translator.linkReferences[expectedReferenceIdentifier.identifier]
        XCTAssertNotNil(linkReference, "Link reference should have been collected by translator.")
        
        let expectedLinkTitle: [RenderInlineContent] = [
            .emphasis(inlineContent: [.text("Apple")]),
        ]
        XCTAssertEqual(linkReference?.title, "Apple")
        XCTAssertEqual(linkReference?.titleInlineContent, expectedLinkTitle, "Emphasized text title should have been rendered.")
    }
    
    func testStrongExternalLinkTitle() async throws {
        let markupSource = """
        # Test

        This is a strong text link: [**Apple**](https://www.example.com).
        """
        
        let (translator, content) = try await getTranslatorAndBlockContentForMarkup(markupSource)
        
        guard case let .paragraph(firstParagraph) = content[1] else {
            XCTFail("Unexpected render tree.")
            return
        }
        
        let expectedReferenceIdentifier = RenderReferenceIdentifier.init(forExternalLink: "https://www.example.com")
        XCTAssertEqual(firstParagraph.inlineContent[1], RenderInlineContent.reference(identifier: expectedReferenceIdentifier, isActive: true, overridingTitle: nil, overridingTitleInlineContent: nil))
        
        let linkReference = translator.linkReferences[expectedReferenceIdentifier.identifier]
        XCTAssertNotNil(linkReference, "Link reference should have been collected by translator.")
        
        let expectedLinkTitle: [RenderInlineContent] = [
            .strong(inlineContent: [.text("Apple")]),
        ]
        XCTAssertEqual(linkReference?.title, "Apple")
        XCTAssertEqual(linkReference?.titleInlineContent, expectedLinkTitle, "Strong text title should have been rendered.")
    }
    
    func testCodeVoiceExternalLinkTitle() async throws {
        let markupSource = """
        # Test

        This is a code voice text link: [`Apple`](https://www.example.com).
        """
        
        let (translator, content) = try await getTranslatorAndBlockContentForMarkup(markupSource)
        
        guard case let .paragraph(firstParagraph) = content[1] else {
            XCTFail("Unexpected render tree.")
            return
        }
        
        let expectedReferenceIdentifier = RenderReferenceIdentifier.init(forExternalLink: "https://www.example.com")
        XCTAssertEqual(firstParagraph.inlineContent[1], RenderInlineContent.reference(identifier: expectedReferenceIdentifier, isActive: true, overridingTitle: nil, overridingTitleInlineContent: nil))
        
        let linkReference = translator.linkReferences[expectedReferenceIdentifier.identifier]
        XCTAssertNotNil(linkReference, "Link reference should have been collected by translator.")
        
        let expectedLinkTitle: [RenderInlineContent] = [
            .codeVoice(code: "Apple"),
        ]
        XCTAssertEqual(linkReference?.title, "Apple")
        XCTAssertEqual(linkReference?.titleInlineContent, expectedLinkTitle, "Code voice text title should have been rendered.")
    }
    
    func testMixedExternalLinkTitle() async throws {
        let markupSource = """
        # Test

        This is a mixed text link: [**This** *is* a `fancy` _link_ title.](https://www.example.com).
        """
        
        let (translator, content) = try await getTranslatorAndBlockContentForMarkup(markupSource)
        
        guard case let .paragraph(firstParagraph) = content[1] else {
            XCTFail("Unexpected render tree.")
            return
        }
        
        let expectedReferenceIdentifier = RenderReferenceIdentifier.init(forExternalLink: "https://www.example.com")
        XCTAssertEqual(firstParagraph.inlineContent[1], RenderInlineContent.reference(identifier: expectedReferenceIdentifier, isActive: true, overridingTitle: nil, overridingTitleInlineContent: nil))
        
        let linkReference = translator.linkReferences[expectedReferenceIdentifier.identifier]
        XCTAssertNotNil(linkReference, "Link reference should have been collected by translator.")
        
        let expectedLinkTitle: [RenderInlineContent] = [
            .strong(inlineContent: [.text("This")]),
            .text(" "),
            .emphasis(inlineContent: [.text("is")]),
            .text(" a "),
            .codeVoice(code: "fancy"),
            .text(" "),
            .emphasis(inlineContent: [.text("link")]),
            .text(" title."),
        ]
        XCTAssertEqual(linkReference?.title, "This is a fancy link title.")
        XCTAssertEqual(linkReference?.titleInlineContent, expectedLinkTitle, "Mixed text title should have been rendered.")
    }
    
    
    func testMultipleLinksWithEqualURL() async throws {
        let markupSource = """
        # Test

        This is a strong text link: [**Apple**](https://www.example.com).
        This is an emphasized text link: [*Apple*](https://www.example.com).
        """
        
        let (translator, content) = try await getTranslatorAndBlockContentForMarkup(markupSource)
        
        guard case let .paragraph(firstParagraph) = content[1] else {
            XCTFail("Unexpected render tree.")
            return
        }
        let paragraphContent = firstParagraph.inlineContent
        
        let expectedReferenceIdentifier = RenderReferenceIdentifier.init(forExternalLink: "https://www.example.com")
        XCTAssertEqual(paragraphContent[1], RenderInlineContent.reference(identifier: expectedReferenceIdentifier, isActive: true, overridingTitle: nil, overridingTitleInlineContent: nil))
        
        let linkReference = translator.linkReferences[expectedReferenceIdentifier.identifier]
        XCTAssertNotNil(linkReference, "Link reference should have been collected by translator.")
        
        let firstExpectedLinkTitle: [RenderInlineContent] = [
            .strong(inlineContent: [.text("Apple")]),
        ]
        XCTAssertEqual(linkReference?.title, "Apple")
        XCTAssertEqual(linkReference?.titleInlineContent, firstExpectedLinkTitle, "Stronge text title should have been rendered.")
        
        
        let secondExpectedLinkTitle: [RenderInlineContent] = [
            .emphasis(inlineContent: [.text("Apple")]),
        ]
        XCTAssertEqual(paragraphContent[5],
                       RenderInlineContent.reference(identifier: expectedReferenceIdentifier, isActive: true, overridingTitle: "Apple", overridingTitleInlineContent: secondExpectedLinkTitle),
                       "Second reference to same link should have overriden link title.")
    }
}

struct ExternalLinkTitleTests_new {
    private let linkIdentifier = RenderReferenceIdentifier(forExternalLink: "https://www.example.com")

    @Test
    func linksToTheSameURLInSeparateTutorialSectionsKeepTheirTitles() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            TextFile(name: "TableOfContents.tutorial", utf8Content: """
            @Tutorials(name: "Something") {
               @Intro(title: "Some introductory title") {
                  Some description.
               }
               @Chapter(name: "Chapter 1") {
                  Some description of what this chapter teaches.
                  @Image(source: chapter-1.png)
                  @TutorialReference(tutorial: SomeTutorial)
               }
            }
            """)

            TextFile(name: "SomeTutorial.tutorial", utf8Content: """
            @Tutorial {
               @Intro(title: "Some tutorial title") {
                  Some introductory description.
               }

               @Section(title: "First section") {
                  @ContentAndMedia {
                     A link to [the first title](https://www.example.com).
                  }
                  @Steps {}
               }

               @Section(title: "Second section") {
                  @ContentAndMedia {
                     A link to [the second title](https://www.example.com).
                  }
                  @Steps {}
               }
            }
            """)

            DataFile(name: "chapter-1.png", data: Data())
        }

        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")

        let reference = try #require(context.knownPages.first(where: { $0.lastPathComponent == "SomeTutorial" }))
        let renderNode = DocumentationNodeConverter(context: context).convert(try context.entity(with: reference))

        let tasks = try #require(renderNode.sections.lazy.compactMap { $0 as? TutorialSectionsRenderSection }.first).tasks
        let paragraphs = tasks.flatMap(\.contentSection).flatMap { layout -> [RenderBlockContent] in
            guard case .contentAndMedia(let section) = layout else { return [] }
            return section.content
        }.compactMap { block -> [RenderInlineContent]? in
            guard case .paragraph(let paragraph) = block else { return nil }
            return paragraph.inlineContent
        }

        #expect(paragraphs == [
            [.text("A link to "), .reference(identifier: linkIdentifier, isActive: true, overridingTitle: nil, overridingTitleInlineContent: nil), .text(".")],
            [.text("A link to "), .reference(identifier: linkIdentifier, isActive: true, overridingTitle: "the second title", overridingTitleInlineContent: [.text("the second title")]), .text(".")],
        ])

        let linkReference = try #require(renderNode.references[linkIdentifier.identifier] as? LinkReference)
        #expect(linkReference.title == "the first title")
    }

    @Test
    func linksToTheSameURLInASymbolsAbstractAndDiscussionKeepTheirTitles() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(name: "ModuleName.symbols.json", content: makeSymbolGraph(
                moduleName: "ModuleName",
                symbols: [
                    makeSymbol(id: "some-symbol-id", kind: .class, pathComponents: ["SomeClass"], docComment: """
                    A link to [the abstract title](https://www.example.com).

                    A link to [the discussion title](https://www.example.com).
                    """),
                ]
            ))
        }

        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")

        let reference = try #require(context.knownPages.first(where: { $0.lastPathComponent == "SomeClass" }))
        let renderNode = DocumentationNodeConverter(context: context).convert(try context.entity(with: reference))

        #expect(renderNode.abstract == [
            .text("A link to "), .reference(identifier: linkIdentifier, isActive: true, overridingTitle: nil, overridingTitleInlineContent: nil), .text("."),
        ])

        let discussion = try #require(renderNode.primaryContentSections.first as? ContentRenderSection)
        let discussionParagraphs = discussion.content.compactMap { block -> [RenderInlineContent]? in
            guard case .paragraph(let paragraph) = block else { return nil }
            return paragraph.inlineContent
        }
        #expect(discussionParagraphs == [
            [.text("A link to "), .reference(identifier: linkIdentifier, isActive: true, overridingTitle: "the discussion title", overridingTitleInlineContent: [.text("the discussion title")]), .text(".")],
        ])

        let linkReference = try #require(renderNode.references[linkIdentifier.identifier] as? LinkReference)
        #expect(linkReference.title == "the abstract title")
    }

    @Test
    func externalLinkInAnAbstractHasALinkReference() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            TextFile(name: "Root.md", utf8Content: """
            # Root

            @Metadata {
              @TechnologyRoot
            }

            An abstract with a link to [the abstract title](https://www.example.com).
            """)
        }

        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Unexpected problems: \(context.diagnostics.map(\.summary))")

        let reference = try #require(context.soleRootModuleReference)
        let renderNode = DocumentationNodeConverter(context: context).convert(try context.entity(with: reference))

        #expect(renderNode.abstract == [
            .text("An abstract with a link to "), .reference(identifier: linkIdentifier, isActive: true, overridingTitle: nil, overridingTitleInlineContent: nil), .text("."),
        ])

        let linkReference = try #require(renderNode.references[linkIdentifier.identifier] as? LinkReference)
        #expect(linkReference.title == "the abstract title")
        #expect(linkReference.url == "https://www.example.com")
    }
}
