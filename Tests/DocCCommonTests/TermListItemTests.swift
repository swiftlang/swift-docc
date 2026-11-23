/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

@testable import DocCCommon
import Markdown
import Testing

struct TermListItemTests {
    @Test(arguments: [
        ("- term Term name: Some description.", "Term name", "Some description."),
        ("- term Term: Literal : in the description.", "Term", "Literal : in the description."),
        ("- term **Bold** term with `code:colon`: Description with *emphasis*.", "**Bold** term with `code:colon`", "Description with *emphasis*."),
        ("- term [Link: text](https://example.com) term: Description.", "[Link: text](https://example.com) term", "Description."),
        ("- term <doc:SomeArticle>: Description.", "<doc:SomeArticle>", "Description."),
    ])
    func splitsAtFirstColonInText(markdown: String, expectedTerm: String, expectedDefinition: String) throws {
        let termListItem = try #require(TermListItem(firstListItem(in: markdown)))
        #expect(Paragraph(termListItem.term).format() == expectedTerm)
        #expect(Document(termListItem.definition).format() == expectedDefinition)
    }
    
    @Test(arguments: [
        ("- term : A", [String]()),
        ("- TERM : B", [String]()),
        ("- Term  `c`: C", ["InlineCode `c`"]),
    ])
    func removesKeywordAndFollowingWhitespaceRegardlessOfCase(markdown: String, expectedTerm: [String]) throws {
        let termListItem = try #require(TermListItem(firstListItem(in: markdown)))
        #expect(termListItem.term.map { $0.detachedFromParent.debugDescription() } == expectedTerm)
    }
    
    @Test(arguments: [
        "- **term** Foo: Bar.",
        "- [term](https://example.com) Foo: Bar.",
        "- <span>term</span> Foo: Bar.",
        "- term<!-- comment --> Foo: Bar.",
        "- A term: not at the start",
        "- term without a colon",
        "- term <doc:Missing>",
        """
        - ```
          term Foo: in a code block
          ```
        """,
    ])
    func doesNotDefineTermUnlessTextStartsWithKeywordAndHasColon(markdown: String) throws {
        #expect(TermListItem(try firstListItem(in: markdown)) == nil)
    }
    
    @Test
    func splitsUnorderedListIntoRunsOfTermListItemsAndOtherItems() throws {
        let list = try #require(Document(parsing: """
        - First
        - Second
        - term Third: 3
        - term Fourth: 4
        - Fifth
        """).child(at: 0) as? UnorderedList)
        
        #expect(list.termListRuns().map(Run.init) == [
            .otherItems(["First", "Second"]),
            .termItems(["Third", "Fourth"]),
            .otherItems(["Fifth"]),
        ])
    }
    
    private func firstListItem(in markdown: String, sourceLocation: Testing.SourceLocation = #_sourceLocation) throws -> ListItem {
        let list = try #require(Document(parsing: markdown).child(at: 0) as? UnorderedList, sourceLocation: sourceLocation)
        return try #require(list.child(at: 0) as? ListItem, sourceLocation: sourceLocation)
    }
    
    private enum Run: Equatable {
        case otherItems([String])
        case termItems([String])
        
        init(_ run: TermListRun) {
            switch run {
            case .otherItems(let listItems):
                self = .otherItems(listItems.map { Document(Array($0.blockChildren)).format() })
            case .termItems(let termListItems):
                self = .termItems(termListItems.map { Paragraph($0.term).format() })
            }
        }
    }
}
