/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2025-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Foundation
import Testing
import DocCHTML
import Markdown
import DocCCommon

struct MarkdownRendererTests {
    @Test
    func paragraphsSupportFormattedText() {
        assert(
            rendering: "This is a paragraph with _emphasized_ and **important** text.",
            prettyFormatted: false,
            matches: "<p>This is a paragraph with <em>emphasized</em> and <strong>important</strong> text.</p>"
        )
        
        assert(
            rendering: "This is a paragraph with ~strikethrough~ and `pre-formatted` text.",
            prettyFormatted: false,
            matches: "<p>This is a paragraph with <s>strikethrough</s> and <code>pre-formatted</code> text.</p>"
        )
        
        assert(
            rendering: #"This is a paragraph with "double" and 'single' quoted text."#,
            prettyFormatted: false,
            matches: "<p>This is a paragraph with “double” and ‘single’ quoted text.</p>"
        )
    }
    
    @Test
    func levelOneHeadingsOffsetThemselvesAndAllLaterHeadings() {
        assert(
            rendering: """
            ##  A
            ### B
            #   C
            ##  D 
            ### E
            #   F
            ##  G
            ### H
            """,
            matches: """
            <h2 id="A">
              <a href="#A">A</a>
            </h2>
            <h3 id="B">
              <a href="#B">B</a>
            </h3>
            <h2 id="C">
              <a href="#C">C</a>
            </h2>
            <h3 id="D">
              <a href="#D">D</a>
            </h3>
            <h4 id="E">
              <a href="#E">E</a>
            </h4>
            <h2 id="F">
              <a href="#F">F</a>
            </h2>
            <h3 id="G">
              <a href="#G">G</a>
            </h3>
            <h4 id="H">
              <a href="#H">H</a>
            </h4>
            """
        )
    }
    
    @Test
    func headingsLinkToThemselves() {
        assert(
            rendering: """
            # One
            
            ## Two
            
            ### Three
            """,
            matches: """
            <h2 id="One">
              <a href="#One">One</a>
            </h2>
            <h3 id="Two">
              <a href="#Two">Two</a>
            </h3>
            <h4 id="Three">
              <a href="#Three">Three</a>
            </h4>
            """
        )
        
        assert(
            rendering: """
            One
            ===
            
            Two
            ---
            """,
            matches: """
            <h2 id="One">
              <a href="#One">One</a>
            </h2>
            <h3 id="Two">
              <a href="#Two">Two</a>
            </h3>
            """
        )
    }
    
    @Test
    func headingsSupportFormattedText() {
        assert(
            rendering: """
            # _One_
            
            ## **Two**
            
            ### `Three`
            """,
            matches: """
            <h2 id="One">
              <a href="#One">
                <em>One</em>
              </a>
            </h2>
            <h3 id="Two">
              <a href="#Two">
                <strong>Two</strong>
              </a>
            </h3>
            <h4 id="Three">
              <a href="#Three">
                <code>Three</code>
              </a>
            </h4>
            """
        )
    }
    
    @Test
    func wordBreaksInlineCodeWithoutWhitespace() {
        assert(
            rendering: "`SomeClassName`",
            matches: """
            <p>
              <code>
                Some<wbr>Class<wbr>Name
              </code>
            </p>
            """
        )
        
        // Should not word break
        assert(
            rendering: "`command --flag --other-flag`",
            matches: """
            <p>
              <code>command --flag --other-flag</code>
            </p>
            """
        )
    }
    
    @Test
    func tablesSupportFormattedText() {
        assert(
            rendering: """
            First   | Second  | 
            ------- | ------- |
            **One** | _Two_   | 
            """,
            matches: """
            <table>
              <thead>
                <tr>
                  <th>First</th>
                  <th>Second</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <td>
                    <strong>One</strong>
                  </td>
                  <td>
                    <em>Two</em>
                  </td>
                </tr>
              </tbody>
            </table>
            """
        )
    }
    
    @Test
    func spanningCellsInTablesHaveColSpanAttributes() {
        assert(
            rendering: """
            First | Second | Third |
            ----- | ------ | ----- |
            One           || Two   |
            Three | Four          ||
            Five                 |||
            """,
            matches: """
            <table>
              <thead>
                <tr>
                  <th>First</th>
                  <th>Second</th>
                  <th>Third</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <td colspan="2">One</td>
                  <td>Two</td>
                </tr>
                <tr>
                  <td>Three</td>
                  <td colspan="2">Four</td>
                </tr>
                <tr>
                  <td colspan="3">Five</td>
                </tr>
              </tbody>
            </table>
            """
        )
    }
     
    @Test
    func spanningCellsInTablesHaveRowSpanAttributes() {
        assert(
            rendering: """
            First | Second | Third | Fourth 
            ----- | ------ | ----- | ------
            One   | Two    | Three | Four
            ^     | Five   | ^     | Six
            Seven | ^      | ^     | Eight
            """,
            matches: """
            <table>
              <thead>
                <tr>
                  <th>First</th>
                  <th>Second</th>
                  <th>Third</th>
                  <th>Fourth</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <td rowspan="2">One</td>
                  <td>Two</td>
                  <td rowspan="3">Three</td>
                  <td>Four</td>
                </tr>
                <tr>
                  <td rowspan="2">Five</td>
                  <td>Six</td>
                </tr>
                <tr>
                  <td>Seven</td>
                  <td>Eight</td>
                </tr>
              </tbody>
            </table>
            """
        )
    }
    
    @Test
    func tablesRepresentColumnAlignmentAsClassNames() {
        assert(
            rendering: """
            Leading  | Center   | Trailing 
            :------- | :------: | --------: |
            First    | Second   | Third
            """,
            matches: """
            <table>
              <thead>
                <tr>
                  <th class="left">Leading</th>
                  <th class="center">Center</th>
                  <th class="right">Trailing</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <td class="left">First</td>
                  <td class="center">Second</td>
                  <td class="right">Third</td>
                </tr>
              </tbody>
            </table>
            """
        )
    }
    
    @Test
    func nestedOrderedAndUnorderedListsRenderAsSemanticElements() {
        assert(
            rendering: """
            - First
            - Second
              + A
              + B
            - Third
              1. One
              2. Two
                 * Inner
            """,
            matches: """
            <ul>
              <li>First</li>
              <li>
                <p>Second</p>
                <ul>
                  <li>A</li>
                  <li>B</li>
                </ul>
              </li>
              <li>
                <p>Third</p>
                <ol>
                  <li>One</li>
                  <li>
                    <p>Two</p>
                    <ul>
                      <li>Inner</li>
                    </ul>
                  </li>
                </ol>
              </li>
            </ul>
            """
        )
    }
    
    @Test
    func termListsRenderAsDescriptionLists() {
        assert(
            rendering: """
            - term First term: Definition of the first term.
            - term `Second`: Definition with more content.

              A second paragraph in the same definition.
            """,
            matches: """
            <dl>
              <dt>First term</dt>
              <dd>Definition of the first term.</dd>
              <dt>
                <code>Second</code>
              </dt>
              <dd>
                <p>Definition with more content.</p>
                <p>A second paragraph in the same definition.</p>
              </dd>
            </dl>
            """
        )
    }
    
    @Test
    func listsThatMixTermListItemsAndOtherItemsRenderAsSiblingLists() {
        assert(
            rendering: """
            - term Ice: Thrives below freezing.
            - A normal bullet.
            - term Fire: Thrives at boiling.
            """,
            matches: """
            <dl>
              <dt>Ice</dt>
              <dd>Thrives below freezing.</dd>
            </dl>
            <ul>
              <li>A normal bullet.</li>
            </ul>
            <dl>
              <dt>Fire</dt>
              <dd>Thrives at boiling.</dd>
            </dl>
            """
        )
    }
    
    @Test
    func orderedListsAreNeverTermLists() {
        assert(
            rendering: "1. term Ordered term: Ordered description.",
            prettyFormatted: false,
            matches: "<ol><li>term Ordered term: Ordered description.</li></ol>"
        )
    }
    
    @Test
    func termListsNestedInDefinitionsRenderAsNestedDescriptionLists() {
        assert(
            rendering: """
            - term Outer term: Outer description.
              - term Inner term: Inner description.
            """,
            matches: """
            <dl>
              <dt>Outer term</dt>
              <dd>
                <p>Outer description.</p>
                <dl>
                  <dt>Inner term</dt>
                  <dd>Inner description.</dd>
                </dl>
              </dd>
            </dl>
            """
        )
    }
    
    @Test
    func nestedAsidesRenderAsSemanticElements() {
        assert(
            rendering: """
            > Note: Something noteworthy
            >
            > > Important: Something important
            """,
            matches: """
            <aside class="note">
              <p class="label">
                Note
              </p>
              <p>Something noteworthy</p>
              <aside class="important">
                <p class="label">
                  Important
                </p>
                <p>Something important</p>
              </aside>
            </aside>
            """
        )
    }
    
    @Test
    func smallDirectiveCorrectsTheDirectivesSemanticMismatch() {
        assert(
            // Because `@Small` is a defined as a block directive with blocks of content
            // its Markdown representation is a Paragraph inside the Small directive ...
            rendering: """
            @Small {
                Licensed under Apache License v2.0
            }
            """,
            directiveToReturn: .small,
            // .. however, in HTML `<small>` is phrasing content that should exist within the `<p>`
            matches: """
            <p>
              <small>Licensed under Apache License v2.0</small>
            </p>
            """
        )
    }
    
    @Test
    func renderingTabNavigatorDirective() {
        assert(
            rendering: """
            @TabNavigator {
                @Tab("First") {
                    Some _formatted_ content
                }
                @Tab("Second") {
                    Some content

                    Some more content
                }
                @Tab("Third") {
                    Even more content
                }
            }
            """,
            directiveToReturn: .tabNavigator(tabs: [
                (title: "First",  content: parseMarkup(string: "Some _formatted_ content")),
                (title: "Second", content: parseMarkup(string: "Some content\n\nSome more content")),
                (title: "Third",  content: parseMarkup(string: "Even more content")),
            ]),
            matches: """
            <div class="tabnavigator" style="--count: 3">
              <details name="tabnavigator-1" style="--index: 1" open>
                <summary>First</summary>
                <p>
                  Some <em>formatted</em> content
                </p>
              </details>
              <details name="tabnavigator-1" style="--index: 2">
                <summary>Second</summary>
                <p>Some content</p>
                <p>Some more content</p>
              </details>
              <details name="tabnavigator-1" style="--index: 3">
                <summary>Third</summary>
                <p>Even more content</p>
              </details>
            </div>
            """
        )
    }
    
    @Test
    func eachTabNavigatorDirectiveHasUniqueNameAttribute() {
        assert(
            rendering: """
            @TabNavigator {
                @Tab("First") {}
            }
            @TabNavigator {
                @Tab("First") {}
            }
            @TabNavigator {
                @Tab("First") {}
            }
            """,
            directiveToReturn: .tabNavigator(tabs: [
                (title: "First",  content: []),
            ]),
            matches: """
            <div class="tabnavigator" style="--count: 1">
              <details name="tabnavigator-1" style="--index: 1" open>
                <summary>First</summary>
              </details>
            </div>
            <div class="tabnavigator" style="--count: 1">
              <details name="tabnavigator-4" style="--index: 1" open>
                <summary>First</summary>
              </details>
            </div>
            <div class="tabnavigator" style="--count: 1">
              <details name="tabnavigator-7" style="--index: 1" open>
                <summary>First</summary>
              </details>
            </div>
            """
        )
    }

    @Test
    func renderingImageDirective() {
        let linkedAsset = LinkedAsset(files: [
            .light : [2 : "test_source@2x.png"],
            .dark : [2 : "test_source~dark@2x.png"],
        ])
        let renderableDirectiveWithCaption = RenderableDirective.image(source: "test_source", alt: "This is some alt text", caption: [ Text("This is the "), Strong([Text("caption")]), Text(".")])
        assert(
            rendering: """
            @Image(source: test_source, alt: "This is some alt text") {
                This is the **caption**.
            }
            """,
            assetToReturn: linkedAsset,
            directiveToReturn: renderableDirectiveWithCaption,
            matches: """
            <figure>
              <picture>
                <source media="(prefers-color-scheme: dark)" srcset="../../../test_source~dark@2x.png 2x">
                <img alt="This is some alt text" decoding="async" loading="lazy" srcset="../../../test_source@2x.png 2x">
              </picture>
              <figcaption>
                This is the <strong>caption</strong>.
              </figcaption>
            </figure>
            """)
        
        assert(
            rendering: """
            @Image(source: test_source, alt: "This is some alt text")
            """,
            assetToReturn: linkedAsset,
            directiveToReturn: RenderableDirective.image(source: "test_source", alt: "This is some alt text", caption: []),
            matches: """
            <picture>
              <source media="(prefers-color-scheme: dark)" srcset="../../../test_source~dark@2x.png 2x">
              <img alt="This is some alt text" decoding="async" loading="lazy" srcset="../../../test_source@2x.png 2x">
            </picture>
            """)
        
        assert(
            rendering: """
            @Image(source: test_source, alt: "This is some alt text") { }
            """,
            assetToReturn: linkedAsset,
            directiveToReturn: .image(source: "test_source", alt: "This is some alt text", caption: [Paragraph([])]),
            matches: """
            <picture>
              <source media="(prefers-color-scheme: dark)" srcset="../../../test_source~dark@2x.png 2x">
              <img alt="This is some alt text" decoding="async" loading="lazy" srcset="../../../test_source@2x.png 2x">
            </picture>
            """)
    }
    
    @Test
    func columnDirectivesRepresentSizeAndAlignmentAsCustomStyleVariables() {
        let renderableDirectiveWithCaption = RenderableDirective.row(columns: [
            (size: 2, alignment: .leading, content: [Text("This is the first column.")]),
            (size: 1, alignment: .center, content: [Text("This is the second column.")]),
            (size: 1, alignment: .trailing, content: [Text("This is the third column.")]),
        ])
        assert(
            rendering: """
            @Row {
                @Column(size: 2, alignment: "leading") {
                    This is the first column.
                }
                @Column(size: 1, alignment: "center") {
                    This is the second column.
                }
                @Column(size: 1, alignment: "trailing") {
                    This is the third column.
                }
            }
            """,
            directiveToReturn: renderableDirectiveWithCaption,
            matches: """
            <div class="row">
              <div style="--column-size: 2; --alignment: start">
                This is the first column.
              </div>
              <div style="--column-size: 1; --alignment: center">
                This is the second column.
              </div>
              <div style="--column-size: 1; --alignment: end">
                This is the third column.
              </div>
            </div>
            """)
    }
    
    @Test
    func unknownDirectiveRendersNothing() {
        assert(
            rendering: """
            @SomethingUnknown {
                Some inner markup that's part of the unknown directive
            }
            """,
            directiveToReturn: nil,
            matches: "")
    }
    
    @Test
    func codeBlocksRenderAsSemanticElements() {
        var renderer = assert(
            rendering: """
            ~~~
            Some block of code
            ~~~
            """,
            matches: """
            <pre><code>Some block of code
            </code></pre>
            """
        )
        #expect(renderer.encounteredCodeBlockLanguages.isEmpty)
        
        renderer = assert(
            rendering: """
                Some block of code
            """,
            matches: """
            <pre><code>Some block of code
            </code></pre>
            """
        )
        #expect(renderer.encounteredCodeBlockLanguages.isEmpty)
    }
    
    @Test
    func codeBlockRepresentSyntaxHighlightingAsClassName() {
        var renderer = assert(
            rendering: """
            ```swift
            Some block of code
            ```
            """,
            matches: """
            <pre class="swift"><code>Some block of code
            </code></pre>
            """
        )
        #expect(renderer.encounteredCodeBlockLanguages == [.swift])
        
        renderer = assert(
            rendering: """
            ```
            Some block of code
            ```
            """,
            prettyFormatted: true,
            defaultCodeListingLanguage: "json",
            matches: """
            <pre class="json"><code>Some block of code
            </code></pre>
            """
        )
        #expect(renderer.encounteredCodeBlockLanguages == [.json])
    }
    
    @Test
    func renderingMiscellaneousElements() {
        assert(
            rendering: "First\nSecond", // new lines usually have no special meaning in markdown...
            prettyFormatted: false,
            matches: "<p>First Second</p>"
        )
        
        assert(
            rendering: "First  \nSecond", // ... but with two trailing spaces they are treated as line breaks
            prettyFormatted: false,
            matches: "<p>First<br>Second</p>"
        )
        
        assert(
            rendering: """
            -------
            """,
            matches: "<hr>"
        )
    }
    
    @Test
    func emptyLinkRendersNothing() {
        assert(
            rendering: "[]()",
            matches: """
            <p></p>
            """
        )
    }
    
    @Test
    func linkWithoutDestinationRendersItsLinkText() {
        assert(
            rendering: "[link text]()",
            matches: """
            <p>link text</p>
            """
        )
        
        assert(
            rendering: "[some _emphasized_ text]()",
            matches: """
            <p>
              some <em>emphasized</em> text
            </p>
            """
        )
    }
    
    @Test
    func renderingRelativeLinksToOtherPages() {
        // Link to article
        assert(
            rendering: "<doc://com.example.test/documentation/Something/SomeArticle>", // Simulate a link that's been locally resolved already
            elementToReturn: .init(
                path: "documentation/Something/SomeArticle/".lowercased(),
                names: .single(.conceptual("Some Article Title")),
                subheadings: .single(.conceptual("Some Article Title")), // Not relevant for inline links
                abstract: nil // Not relevant for inline links
            ),
            matches: """
            <p>
              <a href="../somearticle/">Some Article Title</a>
            </p>
            """
        )
        
        // Link to single-language symbol
        assert(
            rendering: "<doc://com.example.test/documentation/Something/SomeClass/someMethod(_:_:)>", // Simulate a link that's been locally resolved already
            elementToReturn: .init(
                path: "documentation/Something/SomeClass/someMethod(_:_:)/".lowercased(),
                names: .single(.symbol("someMethod(_:_:)")),
                subheadings: .single(.symbol([ // Not relevant for inline links
                    .init(text: "func ", kind: .decorator),
                    .init(text: "someMethod", kind: .identifier),
                    .init(text: "(_:_:)", kind: .decorator),
                ])),
                abstract: nil // Not relevant for inline links
            ),
            matches: """
            <p>
              <a href="../someclass/somemethod(_:_:)/">
                <code>
                  some<wbr>Method(<wbr>_:<wbr>_:)
                </code>
              </a>
            </p>
            """
        )
        
        // Link to symbol with multiple language representation
        assert(
            rendering: "<doc://com.example.test/documentation/Something/SomeClass/someMethod(_:_:)>", // Simulate a link that's been locally resolved already
            elementToReturn: makeExampleMethodWithDifferentLanguageRepresentations(),
            matches: """
            <p>
              <a href="../someclass/somemethod(_:_:)/">
                <code class="swift-only">
                  do<wbr>Something(<wbr>with:<wbr>and:)
                </code>
                <code class="occ-only">
                  do<wbr>Something<wbr>With<wbr>First:<wbr>and<wbr>Second:
                </code>
              </a>
            </p>
            """
        )
        
        // Link with custom title
        assert(
            rendering: "[Custom _formatted_ title](doc://com.example.test/documentation/Something/SomeClass/someMethod(_:_:))", // Simulate a link that's been locally resolved already
            elementToReturn: makeExampleMethodWithDifferentLanguageRepresentations(),
            matches: """
            <p>
              <a href="../someclass/somemethod(_:_:)/">
                Custom <em>formatted</em> title
              </a>
            </p>
            """
        )
        
        // Link with custom symbol-like title
        assert(
            rendering: "[Some `CustomSymbolName` title](doc://com.example.test/documentation/Something/SomeClass/someMethod(_:_:))", // Simulate a link that's been locally resolved already
            elementToReturn: makeExampleMethodWithDifferentLanguageRepresentations(),
            prettyFormatted: false,
            matches: #"<p><a href="../someclass/somemethod(_:_:)/">Some <code>Custom<wbr>Symbol<wbr>Name</code> title</a></p>"#
        )
        
        // Unresolved documentation link with fallback link text
        assert(
            rendering: "<doc://com.example.test/documentation/Something/NotFound>", // Simulate a link that's unresolved
            elementToReturn: nil,
            fallbackLinkTextToReturn: "Some fallback link text",
            matches: """
            <p>Some fallback link text</p>
            """
        )
        // Unresolved _symbol_ link with fallback link text
        assert(
            rendering: "``ModuleName/NotFoundClass/someMethod(_:)-h1a2s3h``", // Simulate a symbol link that's unresolved
            elementToReturn: nil,
            fallbackLinkTextToReturn: "Some fallback link text",
            matches: """
            <p>
              <code>Some fallback link text</code>
            </p>
            """
        )
    }
    
    @Test(arguments: [
        "<doc:SomeArticleName>",
        "<doc://com.example/SomeArticleName>",
        "<doc://com.example/documentation/ModuleName/SomeClass>",
    ])
    func renderingFallbackLinkTextForUnresolvedDocumentationLinks(_ markup: String) {
        assert(
            rendering: markup,
            fallbackLinkTextToReturn: "FallbackLinkText",
            matches: "<p>FallbackLinkText</p>"
        )
    }
    
    @Test(arguments: [
        "http://example.com/",
        "http://example.com/path/to/something",
        "http://example.com/path/to/something#fragment",
        "http://example.com/path/to/something?query=value",
    ])
    func autolinkWithAbsoluteWebDestinationRendersThatDestinationAsTheLinkText(destination: String) {
        assert(
            rendering: "<\(destination)>",
            matches: """
            <p>
              <a href="\(destination)">\(destination)</a>
            </p>
            """
        )
    }
    
    @Test
    func renderingFallbackLinkTextForUnresolvedSymbolLinks() {
        assert(
            rendering: "``ModuleName/SomeClass``",
            fallbackLinkTextToReturn: "FallbackLinkText",
            prettyFormatted: false,
            matches: "<p><code>FallbackLinkText</code></p>"
        )
    }
    
    @Test
    func renderingRelativeLinksToLocalImages() {
        // Only a single image representation
        assert(
            rendering: "![Some alt text](some-image.png)",
            assetToReturn: .init(files: [
                .light: [1: "images/com.test.example/some-image.png"]
            ]),
            matches: """
            <picture>
              <img alt="Some alt text" decoding="async" loading="lazy" src="../../../images/com.test.example/some-image.png">
            </picture>
            """
        )
        
        // Only light mode image representations
        assert(
            rendering: "![Some alt text](some-image.png)",
            assetToReturn: .init(files: [
                .light: [
                    1: "images/com.test.example/some-image.png",
                    2: "images/com.test.example/some-image@2x.png",
                ]
            ]),
            matches: """
            <picture>
              <img alt="Some alt text" decoding="async" loading="lazy" srcset="../../../images/com.test.example/some-image@2x.png 2x, ../../../images/com.test.example/some-image.png 1x">
            </picture>
            """
        )
        
        // Only a single scale factor
        assert(
            rendering: "![Some alt text](some-image.png)",
            assetToReturn: .init(files: [
                .light: [1: "images/com.test.example/some-image.png"],
                .dark:  [1: "images/com.test.example/some-image~dark.png"],
            ]),
            matches: """
            <picture>
              <source media="(prefers-color-scheme: dark)" srcset="../../../images/com.test.example/some-image~dark.png">
              <img alt="Some alt text" decoding="async" loading="lazy" src="../../../images/com.test.example/some-image.png">
            </picture>
            """
        )
        
        // Only a single scale factor that isn't 1x
        assert(
            rendering: "![Some alt text](some-image.png)",
            assetToReturn: .init(files: [
                .light: [2: "images/com.test.example/some-image@2x.png"],
                .dark:  [3: "images/com.test.example/some-image~dark@3x.png"],
            ]),
            matches: """
            <picture>
              <source media="(prefers-color-scheme: dark)" srcset="../../../images/com.test.example/some-image~dark@3x.png 3x">
              <img alt="Some alt text" decoding="async" loading="lazy" srcset="../../../images/com.test.example/some-image@2x.png 2x">
            </picture>
            """
        )
        
        // Multiple styles and scale factors
        assert(
            rendering: "![Some alt text](some-image.png)",
            assetToReturn: .init(files: [
                .light: [
                    1: "images/com.test.example/some-image.png",
                    2: "images/com.test.example/some-image@2x.png",
                ],
                .dark: [
                    1: "images/com.test.example/some-image~dark.png",
                    2: "images/com.test.example/some-image~dark@2x.png",
                ],
            ]),
            matches: """
            <picture>
              <source media="(prefers-color-scheme: dark)" srcset="../../../images/com.test.example/some-image~dark@2x.png 2x, ../../../images/com.test.example/some-image~dark.png 1x">
              <img alt="Some alt text" decoding="async" loading="lazy" srcset="../../../images/com.test.example/some-image@2x.png 2x, ../../../images/com.test.example/some-image.png 1x">
            </picture>
            """
        )
    }
    
    @Test(arguments: ["http", "https", "HTTP", "hTtPs"])
    func renderingAbsoluteWebLinksToImages(scheme: String) {
        // Absolute web URL
        assert(
            rendering: "![Some alt text](\(scheme)://example.com/path/to/some-image.png)",
            matches: """
            <picture>
              <img alt="Some alt text" decoding="async" loading="lazy" src="\(scheme)://example.com/path/to/some-image.png">
            </picture>
            """
        )
    }
    
    @Test
    func parsesAndPreservesHTMLExceptComments() {
        assert(
            rendering: "This is a <!-- inline comment --><strong>formatted</strong> paragraph.",
            prettyFormatted: false,
            matches: "<p>This is a <strong>formatted</strong> paragraph.</p>"
        )
        
        assert(
            rendering: "This<br/> is a <em><!-- multi\n line\n comment-->formatted</em> paragraph.",
            prettyFormatted: false,
            matches: "<p>This<br> is a <em>formatted</em> paragraph.</p>"
        )
        
        assert(
            rendering: "This is a <span style=\"color: red\"><!-- before -->custom formatted<!-- after --></span> paragraph.",
            prettyFormatted: false,
            matches: "<p>This is a <span style=\"color: red\">custom formatted</span> paragraph.</p>"
        )
        
        // This markup doesn't properly close the `<strong>` tag (it uses an `</em>` tag.
        // In this case we drop both tags but not their content in between. This matches what DocC does for inline HTML with regards to the Render JSON output.
        assert(
            rendering: "This is a <strong>custom formatted</em> paragraph.",
            prettyFormatted: false,
            matches: "<p>This is a custom formatted paragraph.</p>"
        )
        
        // Any content _within_ HTML tags in the markdown isn't parsed as markdown content.
        assert(
            rendering: "This is a <span>custom **not** formatted</span> paragraph.",
            prettyFormatted: false,
            matches: "<p>This is a <span>custom **not** formatted</span> paragraph.</p>"
        )
        
        assert(
            rendering: """
            <details>
                <summary>Some summary<!-- comment in summary--></summary>
                <!-- comment between elements -->
                <p><!-- comment before -->Some longer<!-- comment between words --> description<!-- comment after --></p>
            </details>
            <!-- comment after block element -->
            """,
            prettyFormatted: false,
            matches: """
            <details><summary>Some summary</summary><p>Some longer description</p></details>
            """
        )
        
        assert(
            rendering: """
            @Small {
              This is a <!-- inline comment --><strong>formatted</strong> paragraph.
            }
            """,
            directiveToReturn: .small,
            matches: """
            <p>
              <small>
                This is a <strong>formatted</strong> paragraph.
              </small>
            </p>
            """
        )
        
        assert(
            rendering: "~This is a <!-- inline comment --><strong>formatted</strong> paragraph.~",
            directiveToReturn: .small,
            matches: """
            <p>
              <s>
                This is a <strong>formatted</strong> paragraph.
              </s>
            </p>
            """
        )
        
        assert(
            rendering: "*This is a <!-- inline comment --><strong>formatted</strong> paragraph.*",
            directiveToReturn: .small,
            matches: """
            <p>
              <em>
                This is a <strong>formatted</strong> paragraph.
              </em>
            </p>
            """
        )
        
        assert(
            rendering: "**This is a <!-- inline comment --><em>formatted</em> paragraph.**",
            directiveToReturn: .small,
            matches: """
            <p>
              <strong>
                This is a <em>formatted</em> paragraph.
              </strong>
            </p>
            """
        )
    }
    
    @discardableResult
    private func assert(
        rendering markdownContent: String,
        elementToReturn: LinkedElement? = nil,
        assetToReturn: LinkedAsset? = nil,
        fallbackLinkTextToReturn: String? = nil,
        prettyFormatted: Bool = true,
        directiveToReturn: RenderableDirective? = nil,
        defaultCodeListingLanguage: String? = nil,
        matches expectedHTML: String,
        sourceLocation: Testing.SourceLocation = #_sourceLocation
    ) -> MarkdownRenderer<SingleValueLinkProvider, SingleValueDirectiveParser> {
        var renderer = MarkdownRenderer(
            path: "documentation/Something/ThisPage/".lowercased(),
            goal: .richness,
            linkProvider: SingleValueLinkProvider(
                elementToReturn: elementToReturn,
                assetToReturn: assetToReturn,
                fallbackLinkTextToReturn: fallbackLinkTextToReturn
            ),
            renderableDirectiveParser: SingleValueDirectiveParser(directiveToReturn: directiveToReturn),
            defaultCodeListingLanguage: defaultCodeListingLanguage
        )
        var htmlNodes = [HTMLNode]()
        for markup in Document(parsing: markdownContent, options: [.parseSymbolLinks, .parseBlockDirectives]).children {
            renderer.visit(markup, into: &htmlNodes)
        }
        htmlNodes.assertMatches(prettyFormatted: prettyFormatted, expected: expectedHTML, sourceLocation: sourceLocation)
        
        return renderer
    }
    
    private func makeExampleMethodWithDifferentLanguageRepresentations() -> LinkedElement {
        LinkedElement(
            path: "documentation/Something/SomeClass/someMethod(_:_:)/".lowercased(),
            names: .languageSpecificSymbol([
                .swift:      "doSomething(with:and:)",
                .objectiveC: "doSomethingWithFirst:andSecond:",
            ]),
            subheadings: .languageSpecificSymbol([ // Not relevant for inline links
                .swift: [
                    .init(text: "func ", kind: .decorator),
                    .init(text: "doSomething", kind: .identifier),
                    .init(text: "(", kind: .decorator),
                    .init(text: "with", kind: .identifier),
                    .init(text: ":", kind: .decorator),
                    .init(text: "and", kind: .identifier),
                    .init(text: ")", kind: .decorator),
                ],
                .objectiveC: [
                    .init(text: "doSomethingWithFirst", kind: .identifier),
                    .init(text: ":", kind: .decorator),
                    .init(text: "andSecond", kind: .identifier),
                    .init(text: ":", kind: .decorator),
                ]
            ]),
            abstract: nil // Not relevant for inline links
        )
    }
    
    private func parseMarkup(string: String) -> [any Markup] {
        let document = Document(parsing: string, options: [.parseBlockDirectives, .parseSymbolLinks])
        return Array(document.children)
    }
}

// MARK: Helpers

extension HTMLNode {
    func assertMatches(prettyFormatted: Bool, expected: String, sourceLocation: Testing.SourceLocation = #_sourceLocation) {
        #expect(rendered(prettyFormatted: prettyFormatted, sourceLocation: sourceLocation) == expected, sourceLocation: sourceLocation)
    }
    
    fileprivate func rendered(prettyFormatted: Bool, sourceLocation: Testing.SourceLocation = #_sourceLocation) -> String {
        String(decoding: HTMLFormatter.format(self, options: prettyFormatted ? .prettyPrint : []), as: UTF8.self)
    }
}

extension Sequence<HTMLNode> {
    func assertMatches(prettyFormatted: Bool, expected: String, sourceLocation: Testing.SourceLocation = #_sourceLocation) {
        #expect(rendered(prettyFormatted: prettyFormatted, sourceLocation: sourceLocation) == expected, sourceLocation: sourceLocation)
    }
    
    private func rendered(prettyFormatted: Bool, sourceLocation: Testing.SourceLocation = #_sourceLocation) -> String {
        map { $0.rendered(prettyFormatted: prettyFormatted, sourceLocation: sourceLocation) }
            .joined(separator: prettyFormatted ? "\n" : "")
    }
}

struct SingleValueLinkProvider: LinkProvider {
    var elementToReturn: LinkedElement?
    func element(for path: String) -> LinkedElement? {
        elementToReturn
    }
    
    var pathToReturn: String?
    func pathForSymbolID(_ usr: String) -> String? {
        pathToReturn
    }
    
    var assetToReturn: LinkedAsset?
    func assetNamed(_ assetName: String) -> LinkedAsset? {
        assetToReturn
    }
    
    var fallbackLinkTextToReturn: String?
    func fallbackLinkText(linkString: String) -> String {
        fallbackLinkTextToReturn ?? linkString
    }
}

struct SingleValueDirectiveParser: RenderableDirectiveParser {
    var directiveToReturn: RenderableDirective?
    func parse(blockDirective: BlockDirective) -> RenderableDirective? {
        directiveToReturn
    }
}
