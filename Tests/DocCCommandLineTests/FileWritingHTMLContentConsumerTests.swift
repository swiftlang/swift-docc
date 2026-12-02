/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2025-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Foundation
@testable import DocCCommandLine
import SwiftDocC
import SymbolKit
import Testing
import DocCTestUtilities

struct FileWritingHTMLContentConsumerTests {
    @Test
    func writesContentInsideHTMLTemplate() async throws {
        let catalog = Folder(name: "ModuleName.docc") {
            TextFile(name: "SomeArticle.md", utf8Content: """
            # Some article
            
            This is a _formatted_ article.
            
            @DeprecationSummary {
              Description of why this _article_ is deprecated.
            }
            
            ## Custom discussion
            
            It explains how a developer can perform some task using ``SomeClass`` in this module.
            
            ### Details
            
            This subsection describes something more detailed.
            
            ## See Also
            
            - ``SomeClass``
            """)
            
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-class-id", kind: .class, pathComponents: ["SomeClass"], docComment: """
                Some in-source description of this class.
                """, declaration: [
                    .init(kind: .keyword,    spelling: "class",     preciseIdentifier: nil),
                    .init(kind: .text,       spelling: " ",         preciseIdentifier: nil),
                    .init(kind: .identifier, spelling: "SomeClass", preciseIdentifier: nil),
                ]),
                makeSymbol(id: "some-protocol-id", kind: .protocol, pathComponents: ["SomeProtocol"], docComment: """
                Some in-source description of this protocol.
                """, declaration: [
                    .init(kind: .keyword,    spelling: "protocol",     preciseIdentifier: nil),
                    .init(kind: .text,       spelling: " ",            preciseIdentifier: nil),
                    .init(kind: .identifier, spelling: "SomeProtocol", preciseIdentifier: nil),
                ]),
                makeSymbol(
                    id: "some-method-id", kind: .method, pathComponents: ["SomeClass", "someMethod(with:and:)"],
                    docComment: """
                    Some in-source description of this method.
                    
                    Further description of this method and how to use it.
                    
                    @DeprecationSummary {
                      Some **formatted** description of why this method is deprecated.
                    }
                    
                    - Parameters: 
                      - first:  Description of the `first` parameter.
                      - second: Description of the `second` parameter.
                    - Returns:  Description of the return value.
                    
                    ## See Also
                    
                    - <doc:SomeArticle>
                    """,
                    signature: .init(
                        parameters: [
                            .init(name: "first", externalName: "with", declarationFragments: [
                                .init(kind: .identifier,     spelling: "first",  preciseIdentifier: nil),
                                .init(kind: .text,           spelling: ": ",     preciseIdentifier: nil),
                                .init(kind: .typeIdentifier, spelling: "Int",    preciseIdentifier: "s:Si"),
                            ], children: []),
                            .init(name: "second", externalName: "and", declarationFragments: [
                                .init(kind: .identifier,     spelling: "first",  preciseIdentifier: nil),
                                .init(kind: .text,           spelling: ": ",     preciseIdentifier: nil),
                                .init(kind: .typeIdentifier, spelling: "String", preciseIdentifier: "s:Ss"),
                            ], children: [])
                        ],
                        returns: [
                            .init(kind: .typeIdentifier,     spelling: "Bool",    preciseIdentifier: "s:Sb"),
                        ]
                    ),
                    availability: [
                        .init(domainName: nil, introduced: nil, deprecated: nil, isUnconditionallyDeprecated: true)
                    ],
                    declaration: [
                        .init(kind: .keyword,           spelling: "func",       preciseIdentifier: nil),
                        .init(kind: .text,              spelling: " ",          preciseIdentifier: nil),
                        .init(kind: .identifier,        spelling: "someMethod", preciseIdentifier: nil),
                        .init(kind: .text,              spelling: "(",          preciseIdentifier: nil),
                        .init(kind: .externalParameter, spelling: "with",       preciseIdentifier: nil),
                        .init(kind: .text,              spelling: " ",          preciseIdentifier: nil),
                        .init(kind: .internalParameter, spelling: "first",      preciseIdentifier: nil),
                        .init(kind: .text,              spelling: ": ",         preciseIdentifier: nil),
                        .init(kind: .typeIdentifier,    spelling: "Int",        preciseIdentifier: "s:Si"),
                        .init(kind: .text,              spelling: ", ",         preciseIdentifier: nil),
                        .init(kind: .externalParameter, spelling: "and",        preciseIdentifier: nil),
                        .init(kind: .text,              spelling: " ",          preciseIdentifier: nil),
                        .init(kind: .internalParameter, spelling: "second",     preciseIdentifier: nil),
                        .init(kind: .text,              spelling: ": ",         preciseIdentifier: nil),
                        .init(kind: .typeIdentifier,    spelling: "String",     preciseIdentifier: "s:SS"),
                        .init(kind: .text,              spelling: ") -> ",      preciseIdentifier: nil),
                        .init(kind: .typeIdentifier,    spelling: "Bool",       preciseIdentifier: "s:Sb"),
                    ]
                )
            ], relationships: [
                .init(source: "some-method-id", target: "some-class-id",    kind: .memberOf,   targetFallback: nil),
                .init(source: "some-class-id",  target: "some-protocol-id", kind: .conformsTo, targetFallback: nil)
            ]))
            
            TextFile(name: "ModuleName.md", utf8Content: """
            # ``ModuleName``
            
            Some **formatted** description of this module
            
            ## Topics
            
            ### Something custom
            
            A custom _formatted_ description of this topic section
            
            - <doc:SomeArticle>
            - ``SomeClass``
            """)
        }
        
        let htmlTemplate = TextFile(name: "index.html", utf8Content: """
        <html>
          <head>
            <meta charset="utf-8" />
            <link rel="icon" href="/favicon.ico" />
            <title>Documentation</title>
            <script>var baseUrl = "/"</script>
          </head>
          <body>
            <noscript>
              <p>Some existing information inside the no script tag</p>
            </noscript>
            <div id="app"></div>
          </body>
        </html>
        """)
        
        let fileSystem = try TestFileSystem {
            Folder(name: "path") {
                Folder(name: "to") {
                    catalog
                }
            }
            Folder(name: "template") {
                htmlTemplate
            }
            Folder(name: "output-dir") {}
        }
        
        let (inputs, dataProvider) = try DocumentationContext.InputsProvider(fileManager: fileSystem)
            .inputsAndDataProvider(startingPoint: URL(fileURLWithPath: "/path/to/\(catalog.name)"), options: .init())
        
        let context = try await DocumentationContext(inputs: inputs, dataProvider: dataProvider, configuration: .init())
        
        let htmlConsumer = try FileWritingHTMLContentConsumer(
            targetFolder: URL(fileURLWithPath: "/output-dir"),
            inputFileManager: fileSystem,
            outputFileManager: fileSystem,
            htmlTemplate: URL(fileURLWithPath: "/template/index.html"),
            customHeader: nil,
            customFooter: nil,
            prettyPrintOutput: true
        )
        
        try await ConvertActionConverter.convert(
            context: context,
            outputConsumer: TestOutputConsumer(),
            htmlContentConsumer: htmlConsumer,
            sourceRepository: nil,
            emitDigest: false,
            documentationCoverageOptions: .noCoverage
        )
        
        // Because the TestOutputConsumer below, doesn't create any files, we only expect the HTML files in the output directory
        #expect(fileSystem.dump(subHierarchyFrom: "/output-dir") == """
        output-dir/
        ╰─ documentation/
           ╰─ modulename/
              ├─ index.html
              ├─ somearticle/
              │  ╰─ index.html
              ├─ someclass/
              │  ├─ index.html
              │  ╰─ somemethod(with:and:)/
              │     ╰─ index.html
              ╰─ someprotocol/
                 ╰─ index.html
        """)
        
        try assert(readHTML: fileSystem.contents(of: URL(fileURLWithPath: "/output-dir/documentation/modulename/index.html")), matches: """
        <html>
          <head>
            <meta charset="utf-8" />
            <link rel="icon" href="/favicon.ico" />
            <title>ModuleName</title>
            <script>var baseUrl = "/"</script>
          <meta content="Some formatted description of this module" name="description"></head>
          <body>
            <noscript><article>
          <section>
            <hgroup>
              <p>Framework</p>
              <h1>ModuleName</h1>
            </hgroup>
            <p>
              Some <strong>formatted</strong> description of this module
            </p>
          </section>
          <h2>Topics</h2>
          <h3>Something custom</h3>
          <p>
            A custom <em>formatted</em> description of this topic section
          </p>
          <ul>
            <li>
              <a href="somearticle/index.html">
                <p>Some article</p>
              </a>
              <p>
                This is a <em>formatted</em> article.
              </p>
            </li>
            <li>
              <a href="someclass/index.html">
                <code>class SomeClass</code>
              </a>
              <p>Some in-source description of this class.</p>
            </li>
          </ul>
          <h3>Protocols</h3>
          <ul>
            <li>
              <a href="someprotocol/index.html">
                <code>protocol SomeProtocol</code>
              </a>
              <p>Some in-source description of this protocol.</p>
            </li>
          </ul>
        </article></noscript>
            <div id="app"></div>
          </body>
        </html>
        """)
        
        try assert(readHTML: fileSystem.contents(of: URL(fileURLWithPath: "/output-dir/documentation/modulename/someclass/index.html")), matches: """
        <html>
          <head>
            <meta charset="utf-8" />
            <link rel="icon" href="/favicon.ico" />
            <title>SomeClass</title>
            <script>var baseUrl = "/"</script>
          <meta content="Some in-source description of this class." name="description"></head>
          <body>
            <noscript><article>
          <section>
            <ul>
              <li>
                <a href="../index.html">ModuleName</a>
              </li>
              <li>SomeClass</li>
            </ul>
            <hgroup>
              <p>Class</p>
              <h1>SomeClass</h1>
            </hgroup>
            <p>Some in-source description of this class.</p>
            <pre><code>class SomeClass</code></pre>
          </section>
          <h2>Mentioned in</h2>
          <ul>
            <li>
              <a href="../somearticle/index.html">Some article</a>
            </li>
          </ul>
          <h2>Topics</h2>
          <h3>Instance methods</h3>
          <ul>
            <li class="deprecated-badge">
              <a href="somemethod(with:and:)/index.html">
                <code>func someMethod(with first: Int, and second: String) -> Bool</code>
              </a>
              <p>Some in-source description of this method.</p>
            </li>
          </ul>
          <h2>Relationships</h2>
          <h3>Conforms to</h3>
          <ul>
            <li>
              <a href="../someprotocol/index.html">
                <code>SomeProtocol</code>
              </a>
            </li>
          </ul>
          <h2>See also</h2>
          <h3>Something custom</h3>
          <ul>
            <li>
              <a href="../somearticle/index.html">
                <p>Some article</p>
              </a>
              <p>
                This is a <em>formatted</em> article.
              </p>
            </li>
          </ul>
        </article></noscript>
            <div id="app"></div>
          </body>
        </html>
        """)
        
        try assert(readHTML: fileSystem.contents(of: URL(fileURLWithPath: "/output-dir/documentation/modulename/someclass/somemethod(with:and:)/index.html")), matches: """
        <html>
          <head>
            <meta charset="utf-8" />
            <link rel="icon" href="/favicon.ico" />
            <title>someMethod(with:and:)</title>
            <script>var baseUrl = "/"</script>
          <meta content="Some in-source description of this method." name="description"></head>
          <body>
            <noscript><article>
          <section>
            <ul>
              <li>
                <a href="../../index.html">ModuleName</a>
              </li>
              <li>
                <a href="../index.html">SomeClass</a>
              </li>
              <li class="deprecated-badge">
                someMethod(with:and:)
              </li>
            </ul>
            <hgroup>
              <p>Instance Method</p>
              <h1>
                someMethod(with:and:)
                <small class="deprecated-tag">
                  Deprecated
                </small>
              </h1>
            </hgroup>
            <p>Some in-source description of this method.</p>
            <pre><code>func someMethod(with first: Int, and second: String) -> Bool</code></pre>
            <aside class="deprecated">
              <p class="label">
                Deprecated
              </p>
              <p>
                Some <strong>formatted</strong> description of why this method is deprecated.
              </p>
            </aside>
          </section>
          <h2>Parameters</h2>
          <dl>
            <dt>first</dt>
            <dd>
              <p>
                Description of the <code>first</code> parameter.
              </p>
            </dd>
            <dt>second</dt>
            <dd>
              <p>
                Description of the <code>second</code> parameter.
              </p>
            </dd>
          </dl>
          <h2>Return value</h2>
          <p>Description of the return value.</p>
          <h2>Discussion</h2>
          <p>Further description of this method and how to use it.</p>
          <h2>See also</h2>
          <h3>Related documentation</h3>
          <ul>
            <li>
              <a href="../../somearticle/index.html">
                <p>Some article</p>
              </a>
              <p>
                This is a <em>formatted</em> article.
              </p>
            </li>
          </ul>
        </article></noscript>
            <div id="app"></div>
          </body>
        </html>
        """)
        
        // BUG: The article is deprecated by a deprecation summary, but neither this page nor the links to the article in the pages above display it as deprecated.
        try assert(readHTML: fileSystem.contents(of: URL(fileURLWithPath: "/output-dir/documentation/modulename/somearticle/index.html")), matches: """
        <html>
          <head>
            <meta charset="utf-8" />
            <link rel="icon" href="/favicon.ico" />
            <title>Some article</title>
            <script>var baseUrl = "/"</script>
          <meta content="This is a formatted article." name="description"></head>
          <body>
            <noscript><article>
          <section>
            <ul>
              <li>
                <a href="../index.html">ModuleName</a>
              </li>
              <li>Some article</li>
            </ul>
            <hgroup>
              <p>Article</p>
              <h1>Some article</h1>
            </hgroup>
            <p>
              This is a <em>formatted</em> article.
            </p>
            <aside class="deprecated">
              <p class="label">
                Deprecated
              </p>
              <p>
                Description of why this <em>article</em> is deprecated.
              </p>
            </aside>
          </section>
          <h2>Custom discussion</h2>
          <p>
            It explains how a developer can perform some task using 
            <a href="../someclass/index.html">
              <code>SomeClass</code>
            </a>
             in this module.
          </p>
          <h3>Details</h3>
          <p>This subsection describes something more detailed.</p>
          <h2>See also</h2>
          <h3>Related documentation</h3>
          <ul>
            <li>
              <a href="../someclass/index.html">
                <code>class SomeClass</code>
              </a>
              <p>Some in-source description of this class.</p>
            </li>
          </ul>
          <h3>Something custom</h3>
          <ul>
            <li>
              <a href="../someclass/index.html">
                <code>class SomeClass</code>
              </a>
              <p>Some in-source description of this class.</p>
            </li>
          </ul>
        </article></noscript>
            <div id="app"></div>
          </body>
        </html>
        """)
        
        try assert(readHTML: fileSystem.contents(of: URL(fileURLWithPath: "/output-dir/documentation/modulename/someprotocol/index.html")), matches: """
        <html>
          <head>
            <meta charset="utf-8" />
            <link rel="icon" href="/favicon.ico" />
            <title>SomeProtocol</title>
            <script>var baseUrl = "/"</script>
          <meta content="Some in-source description of this protocol." name="description"></head>
          <body>
            <noscript><article>
          <section>
            <ul>
              <li>
                <a href="../index.html">ModuleName</a>
              </li>
              <li>SomeProtocol</li>
            </ul>
            <hgroup>
              <p>Protocol</p>
              <h1>SomeProtocol</h1>
            </hgroup>
            <p>Some in-source description of this protocol.</p>
            <pre><code>protocol SomeProtocol</code></pre>
          </section>
          <h2>Relationships</h2>
          <h3>Conforming types</h3>
          <ul>
            <li>
              <a href="../someclass/index.html">
                <code>SomeClass</code>
              </a>
            </li>
          </ul>
        </article></noscript>
            <div id="app"></div>
          </body>
        </html>
        """)
    }

    @Test(arguments: [true, false], [true, false])
    func addsTagsToTemplateIfMissing(templateHasTitleTag: Bool, templateHasNoScriptTag: Bool) async throws {
        let catalog = Folder(name: "Something.docc", content: [
            TextFile(name: "RootArticle.md", utf8Content: """
            # A single article
            
            This is a _formatted_ article that becomes the root page (because there is only one page).
            """)
        ])
        
        let maybeTitleTag = templateHasTitleTag ? "\n  <title>Documentation</title>" : ""
        let maybeNoScriptTag = templateHasNoScriptTag ? """
        
          <noscript>
            <p>Some existing information inside the no script tag</p>
          </noscript>
        """ : ""
        
        let htmlTemplate = TextFile(name: "index.html", utf8Content: """
        <html>
          <head>
            <meta charset="utf-8" />
            <link rel="icon" href="/favicon.ico" />\(maybeTitleTag)
          </head>
          <body>\(maybeNoScriptTag)
            <div id="app"></div>
          </body>
        </html>
        """)
        
        let fileSystem = try TestFileSystem {
            Folder(name: "path") {
                Folder(name: "to") {
                    catalog
                }
            }
            Folder(name: "template") {
                htmlTemplate
            }
            Folder(name: "output-dir") {}
        }
        
        let (inputs, dataProvider) = try DocumentationContext.InputsProvider(fileManager: fileSystem)
            .inputsAndDataProvider(startingPoint: URL(fileURLWithPath: "/path/to/\(catalog.name)"), options: .init())
        
        let context = try await DocumentationContext(inputs: inputs, dataProvider: dataProvider, configuration: .init())
        
        let htmlConsumer = try FileWritingHTMLContentConsumer(
            targetFolder: URL(fileURLWithPath: "/output-dir"),
            inputFileManager: fileSystem,
            outputFileManager: fileSystem,
            htmlTemplate: URL(fileURLWithPath: "/template/index.html"),
            customHeader: nil,
            customFooter: nil,
            prettyPrintOutput: true
        )
        
        try await ConvertActionConverter.convert(
            context: context,
            outputConsumer: TestOutputConsumer(),
            htmlContentConsumer: htmlConsumer,
            sourceRepository: nil,
            emitDigest: false,
            documentationCoverageOptions: .noCoverage
        )
        
        // Because the TestOutputConsumer below doesn't create any files, we only expect the HTML files in the output directory
        #expect(fileSystem.dump(subHierarchyFrom: "/output-dir") == """
        output-dir/
        ╰─ documentation/
           ╰─ rootarticle/
              ╰─ index.html
        """)
        
        // In the current state, the whitespace around the metadata depends on how the text replacements were done
        let expectedMetadata: String = if templateHasTitleTag {
            """
              <title>A single article</title>
              <meta content="This is a formatted article that becomes the root page (because there is only one page)." name="description">
            """
        } else {
            """
              <title>A single article</title>
            <meta content="This is a formatted article that becomes the root page (because there is only one page)." name="description">
            """
        }
        
        try assert(readHTML: fileSystem.contents(of: URL(fileURLWithPath: "/output-dir/documentation/rootarticle/index.html")), matches: """
        <html>
          <head>
            <meta charset="utf-8" />
            <link rel="icon" href="/favicon.ico" />
        \(expectedMetadata)</head>
          <body>\(templateHasNoScriptTag ? "\n  " : "")<noscript><article>
          <section>
            <ul>
              <li>RootArticle</li>
            </ul>
            <hgroup>
              <p>Article</p>
              <h1>RootArticle</h1>
            </hgroup>
            <p>
              This is a <em>formatted</em> article that becomes the root page (because there is only one page).
            </p>
          </section>
        </article></noscript>\(templateHasNoScriptTag ? "" : "\n")
            <div id="app"></div>
          </body>
        </html>
        """)
    }
    
    @Test
    func preservesNoScriptTagForTutorials() async throws {
        // Once we add support for emitting a static HTML representation of tutorials, this test will fail.
        // That is expected, and the `<noscript>`-preserving behavior for tutorials is no longer necessary at that point. 
        // When this happens we should update/rewrite this test to reflect the expected static HTML tutorial content instead. 
        
        let catalog = Folder(name: "Something.docc") {
            DataFile(name: "intro.png", data: Data())
            DataFile(name: "project.zip", data: Data())
            
            TextFile(name: "TableOfContents.tutorial", utf8Content: """
            @Tutorials(name: "Some subject for these tutorials") {
                @Intro(title: "Title of the table of contents page") {
                    One or more paragraphs that introduce this collection of tutorials.
                }
                @Chapter(name: "Chapter Name") {
                    @Image(source: "intro.png", alt: "Some accessible description of the image")

                    @TutorialReference(tutorial: "doc:First")
                }
            }
            """)
            
            TextFile(name: "First.tutorial", utf8Content: """
            @Tutorial(time: 20, projectFiles: project.zip) {
                @Intro(title: "Title of the first tutorial") {
                    One or more paragraphs that introduce this specific tutorial.
                }
                @Section(title: "First section") {
                    @ContentAndMedia {
                        Some tutorial content
                    }
                    @Steps {}
                }
                @Assessments {
                    @MultipleChoice {
                        Some question.
                                          
                        @Choice(isCorrect: true) {
                            The correct answer.

                            @Justification {
                                An explanation of why this is the correct answer.
                            }
                        }
                        @Choice(isCorrect: false) {
                            An incorrect answer.

                            @Justification {
                                An explanation of why this is not the correct answer.
                            }
                        }
                    }
                }
            }
            """)
        }
        
        let htmlTemplate = TextFile(name: "index.html", utf8Content: """
        <html>
          <head>
            <meta charset="utf-8" />
            <link rel="icon" href="/favicon.ico" />
            <title>Documentation</title>
            <script>var baseUrl = "/"</script>
          </head>
          <body>
            <noscript>
              <p>Some existing information inside the no script tag</p>
            </noscript>
            <div id="app"></div>
          </body>
        </html>
        """)
        
        let fileSystem = try TestFileSystem {
            Folder(name: "path") {
                Folder(name: "to") {
                    catalog
                }
            }
            Folder(name: "template") {
                htmlTemplate
            }
            Folder(name: "output-dir") {}
        }
        
        let (inputs, dataProvider) = try DocumentationContext.InputsProvider(fileManager: fileSystem)
            .inputsAndDataProvider(startingPoint: URL(fileURLWithPath: "/path/to/\(catalog.name)"), options: .init())
        
        let context = try await DocumentationContext(inputs: inputs, dataProvider: dataProvider, configuration: .init())
        #expect(context.diagnostics.isEmpty, "Encountered unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let htmlConsumer = try FileWritingHTMLContentConsumer(
            targetFolder: URL(fileURLWithPath: "/output-dir"),
            inputFileManager: fileSystem,
            outputFileManager: fileSystem,
            htmlTemplate: URL(fileURLWithPath: "/template/index.html"),
            customHeader: nil,
            customFooter: nil,
            prettyPrintOutput: true
        )
        
        try await ConvertActionConverter.convert(
            context: context,
            outputConsumer: TestOutputConsumer(),
            htmlContentConsumer: htmlConsumer,
            sourceRepository: nil,
            emitDigest: false,
            documentationCoverageOptions: .noCoverage
        )
        
        try assert(readHTML: fileSystem.contents(of: URL(fileURLWithPath: "/output-dir/tutorials/tableofcontents/index.html")), matches: """
        <html>
          <head>
            <meta charset="utf-8" />
            <link rel="icon" href="/favicon.ico" />
            <title>Title of the table of contents page</title>
            <script>var baseUrl = "/"</script>
          <meta content="One or more paragraphs that introduce this collection of tutorials." name="description"></head>
          <body>
            <noscript>
              <p>Some existing information inside the no script tag</p>
            </noscript>
            <div id="app"></div>
          </body>
        </html>
        """)
        
        try assert(readHTML: fileSystem.contents(of: URL(fileURLWithPath: "/output-dir/tutorials/something/first/index.html")), matches: """
        <html>
          <head>
            <meta charset="utf-8" />
            <link rel="icon" href="/favicon.ico" />
            <title>Title of the first tutorial</title>
            <script>var baseUrl = "/"</script>
          <meta content="One or more paragraphs that introduce this specific tutorial." name="description"></head>
          <body>
            <noscript>
              <p>Some existing information inside the no script tag</p>
            </noscript>
            <div id="app"></div>
          </body>
        </html>
        """)
    }
}

// MARK: Helpers

private class TestOutputConsumer: _WillBeMadeNonPublicConvertOutputConsumer, ExternalNodeConsumer {
    func consume(renderNode: RenderNode) throws { }
    func consume(assetsInInputs _: DocumentationContext.Inputs) throws { }
    func consume(linkableElementSummaries: [LinkDestinationSummary]) throws { }
    func consume(indexingRecords: [IndexingRecord]) throws { }
    func consume(assets: [RenderReferenceType: [any RenderReference]]) throws { }
    func consume(benchmarks: Benchmark) throws { }
    func consume(documentationCoverageInfo: [CoverageDataEntry]) throws { }
    func consume(renderReferenceStore: RenderReferenceStore) throws { }
    func consume(buildMetadata: BuildMetadata) throws { }
    func consume(linkResolutionInformation: SerializableLinkResolutionInformation) throws { }
    func consume(externalRenderNode: ExternalRenderNode) throws { }
}

func assert(readHTML: Data, matches expectedHTML: String, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(String(decoding: readHTML, as: UTF8.self) == expectedHTML, sourceLocation: sourceLocation)
}
