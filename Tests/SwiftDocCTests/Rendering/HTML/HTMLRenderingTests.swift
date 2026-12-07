/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Testing
import Foundation
import DocCCommon
import DocCHTML
@testable import SwiftDocC
import DocCTestUtilities
import SymbolKit

struct HTMLRenderingTests {
    
    enum ImageSyntax: CaseIterable {
        case markdown, directive
    }
    
    @Test(arguments: ImageSyntax.allCases)
    func imageSourcesUseRelativePaths(_ imageSyntax: ImageSyntax) async throws {
        let catalog = Folder(name: "unit-test.docc") {
            TextFile(name: "Root.md") { """
                # Root
                
                A root page with an image.
                
                """
                switch imageSyntax {
                    case .markdown:  "![Some alt text](ImageName)"
                    case .directive: "@Image(source: ImageName, alt: \"Some alt text\")"
                }
            }
            
            DataFile(name: "ImageName@2x.png", data: Data())
            DataFile(name: "ImageName~dark@2x.png", data: Data())
        }
        
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Encountered unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let reference = try #require(context.soleRootModuleReference)
        let article = try #require(context.documentationCache[reference]?.semantic as? Article)
        
        var renderer = makeHTMLRenderer(for: reference, in: context)
        let pageInfo = renderer.renderArticle(article)
        
        let html = try #require(pageInfo.prettyHTMLString)
        #expect(html == """
        <article>
          <section id="hero" class="article">
            <nav id="breadcrumbs">
              <ul>
                <li>Root</li>
              </ul>
            </nav>
            <hgroup>
              <p>Article</p>
              <h1>Root</h1>
            </hgroup>
            <p>A root page with an image.</p>
          </section>
          <section id="Overview">
            <h2>
              <a href="#Overview">Overview</a>
            </h2>
            <picture>
              <source media="(prefers-color-scheme: light)" srcset="../../images/unit-test/ImageName@2x.png">
              <source media="(prefers-color-scheme: dark)" srcset="../../images/unit-test/ImageName~dark@2x.png">
              <img alt="Some alt text" decoding="async" loading="lazy">
            </picture>
          </section>
        </article>
        """)
    }
    
    @Test
    func includesConformsToAndConformingTypesRelationshipsSection() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            // public protocol SomeProtocol {}
            // public struct SomeStruct: SomeProtocol {}
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "protocol-id", kind: .protocol, pathComponents: ["SomeProtocol"]),
                makeSymbol(id: "struct-id",   kind: .struct,   pathComponents: ["SomeStruct"]),
            ], relationships: [
                .init("struct-id", .conformsTo, "protocol-id")
            ]))
        }
        
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Encountered unexpected problems: \(context.diagnostics.map(\.summary))")
        
        do {
            let reference = try #require(context.documentationCache.reference(symbolID: "struct-id"))
            let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)
            
            var renderer = makeHTMLRenderer(for: reference, in: context)
            let pageInfo = renderer.renderSymbol(symbol)
            
            let html = try #require(pageInfo.prettyHTMLString)
            #expect(html == """
            <article>
              <section>
                <nav id="breadcrumbs">
                  <ul>
                    <li>
                      <a href="../index.html">ModuleName</a>
                    </li>
                    <li>SomeStruct</li>
                  </ul>
                </nav>
                <hgroup>
                  <p>Structure</p>
                  <h1>
                    Some<wbr>Struct
                  </h1>
                </hgroup>
              </section>
              <section id="Relationships">
                <h2>
                  <a href="#Relationships">Relationships</a>
                </h2>
                <h3 id="Conforms-to">
                  <a href="#Conforms-to">Conforms to</a>
                </h3>
                <ul>
                  <li>
                    <a href="../someprotocol/index.html">
                      <code>
                        Some<wbr>Protocol
                      </code>
                    </a>
                  </li>
                </ul>
              </section>
            </article>
            """)
        }
        
        do {
            let reference = try #require(context.documentationCache.reference(symbolID: "protocol-id"))
            let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)
            
            var renderer = makeHTMLRenderer(for: reference, in: context)
            let pageInfo = renderer.renderSymbol(symbol)
            
            let html = try #require(pageInfo.prettyHTMLString)
            #expect(html == """
            <article>
              <section>
                <nav id="breadcrumbs">
                  <ul>
                    <li>
                      <a href="../index.html">ModuleName</a>
                    </li>
                    <li>SomeProtocol</li>
                  </ul>
                </nav>
                <hgroup>
                  <p>Protocol</p>
                  <h1>
                    Some<wbr>Protocol
                  </h1>
                </hgroup>
              </section>
              <section id="Relationships">
                <h2>
                  <a href="#Relationships">Relationships</a>
                </h2>
                <h3 id="Conforming-types">
                  <a href="#Conforming-types">Conforming types</a>
                </h3>
                <ul>
                  <li>
                    <a href="../somestruct/index.html">
                      <code>
                        Some<wbr>Struct
                      </code>
                    </a>
                  </li>
                </ul>
              </section>
            </article>
            """)
        }
    }
    
    @Test
    func includesInheritsFromAndInheritedByRelationshipsSection() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            // public class BaseClass {}
            // public class SubClass: BaseClass {}
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "base-class-id", kind: .class, pathComponents: ["BaseClass"]),
                makeSymbol(id: "sub-class-id",  kind: .class, pathComponents: ["SubClass"]),
            ], relationships: [
                .init("sub-class-id", .inheritsFrom, "base-class-id")
            ]))
        }
        
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Encountered unexpected problems: \(context.diagnostics.map(\.summary))")
        
        do {
            let reference = try #require(context.documentationCache.reference(symbolID: "sub-class-id"))
            let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)
            
            var renderer = makeHTMLRenderer(for: reference, in: context)
            let pageInfo = renderer.renderSymbol(symbol)
            
            let html = try #require(pageInfo.prettyHTMLString)
            #expect(html == """
            <article>
              <section>
                <nav id="breadcrumbs">
                  <ul>
                    <li>
                      <a href="../index.html">ModuleName</a>
                    </li>
                    <li>SubClass</li>
                  </ul>
                </nav>
                <hgroup>
                  <p>Class</p>
                  <h1>
                    Sub<wbr>Class
                  </h1>
                </hgroup>
              </section>
              <section id="Relationships">
                <h2>
                  <a href="#Relationships">Relationships</a>
                </h2>
                <h3 id="Inherits-from">
                  <a href="#Inherits-from">Inherits from</a>
                </h3>
                <ul>
                  <li>
                    <a href="../baseclass/index.html">
                      <code>
                        Base<wbr>Class
                      </code>
                    </a>
                  </li>
                </ul>
              </section>
            </article>
            """)
        }
        
        do {
            let reference = try #require(context.documentationCache.reference(symbolID: "base-class-id"))
            let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)
            
            var renderer = makeHTMLRenderer(for: reference, in: context)
            let pageInfo = renderer.renderSymbol(symbol)
            
            let html = try #require(pageInfo.prettyHTMLString)
            #expect(html == """
            <article>
              <section>
                <nav id="breadcrumbs">
                  <ul>
                    <li>
                      <a href="../index.html">ModuleName</a>
                    </li>
                    <li>BaseClass</li>
                  </ul>
                </nav>
                <hgroup>
                  <p>Class</p>
                  <h1>
                    Base<wbr>Class
                  </h1>
                </hgroup>
              </section>
              <section id="Relationships">
                <h2>
                  <a href="#Relationships">Relationships</a>
                </h2>
                <h3 id="Inherited-by">
                  <a href="#Inherited-by">Inherited by</a>
                </h3>
                <ul>
                  <li>
                    <a href="../subclass/index.html">
                      <code>
                        Sub<wbr>Class
                      </code>
                    </a>
                  </li>
                </ul>
              </section>
            </article>
            """)
        }
    }
    
    @Test
    func ordersRelationshipSubsections() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            // public protocol SomeProtocol {}
            // public class BaseClass {}
            // public class SubClass: BaseClass, SomeProtocol {}
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "protocol-id",   kind: .protocol, pathComponents: ["SomeProtocol"]),
                makeSymbol(id: "base-class-id", kind: .class,    pathComponents: ["BaseClass"]),
                makeSymbol(id: "sub-class-id",  kind: .class,    pathComponents: ["SubClass"]),
            ], relationships: [
                .init("sub-class-id", .inheritsFrom, "base-class-id"),
                .init("sub-class-id", .conformsTo,   "protocol-id"),
            ]))
        }
        
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Encountered unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let reference = try #require(context.documentationCache.reference(symbolID: "sub-class-id"))
        let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)
        
        var renderer = makeHTMLRenderer(for: reference, in: context)
        let pageInfo = renderer.renderSymbol(symbol)
        
        let html = try #require(pageInfo.prettyHTMLString)
        #expect(html == """
        <article>
          <section>
            <nav id="breadcrumbs">
              <ul>
                <li>
                  <a href="../index.html">ModuleName</a>
                </li>
                <li>SubClass</li>
              </ul>
            </nav>
            <hgroup>
              <p>Class</p>
              <h1>
                Sub<wbr>Class
              </h1>
            </hgroup>
          </section>
          <section id="Relationships">
            <h2>
              <a href="#Relationships">Relationships</a>
            </h2>
            <h3 id="Inherits-from">
              <a href="#Inherits-from">Inherits from</a>
            </h3>
            <ul>
              <li>
                <a href="../baseclass/index.html">
                  <code>
                    Base<wbr>Class
                  </code>
                </a>
              </li>
            </ul>
            <h3 id="Conforms-to">
              <a href="#Conforms-to">Conforms to</a>
            </h3>
            <ul>
              <li>
                <a href="../someprotocol/index.html">
                  <code>
                    Some<wbr>Protocol
                  </code>
                </a>
              </li>
            </ul>
          </section>
        </article>
        """)
    }
    
    @Test
    func ordersRelationshipsByTitle() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "alpha-id",   kind: .protocol, pathComponents: ["Alpha"]),
                makeSymbol(id: "bravo-id",   kind: .protocol, pathComponents: ["Bravo"]),
                makeSymbol(id: "charlie-id", kind: .protocol, pathComponents: ["Charlie"]),
                makeSymbol(id: "delta-id",   kind: .protocol, pathComponents: ["Delta"]),
                makeSymbol(id: "echo-id",    kind: .protocol, pathComponents: ["Echo"]),
                makeSymbol(id: "struct-id",  kind: .struct,   pathComponents: ["SomeStruct"]),
            ], relationships: [
                .init("struct-id", .conformsTo, "alpha-id"),
                .init("struct-id", .conformsTo, "bravo-id"),
                .init("struct-id", .conformsTo, "charlie-id"),
                .init("struct-id", .conformsTo, "delta-id"),
                .init("struct-id", .conformsTo, "echo-id"),
            ]))
        }
        
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Encountered unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let reference = try #require(context.documentationCache.reference(symbolID: "struct-id"))
        let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)
        
        var renderer = makeHTMLRenderer(for: reference, in: context)
        let pageInfo = renderer.renderSymbol(symbol)
        
        let html = try #require(pageInfo.prettyHTMLString)
        #expect(html == """
        <article>
          <section>
            <nav id="breadcrumbs">
              <ul>
                <li>
                  <a href="../index.html">ModuleName</a>
                </li>
                <li>SomeStruct</li>
              </ul>
            </nav>
            <hgroup>
              <p>Structure</p>
              <h1>
                Some<wbr>Struct
              </h1>
            </hgroup>
          </section>
          <section id="Relationships">
            <h2>
              <a href="#Relationships">Relationships</a>
            </h2>
            <h3 id="Conforms-to">
              <a href="#Conforms-to">Conforms to</a>
            </h3>
            <ul>
              <li>
                <a href="../alpha/index.html">
                  <code>Alpha</code>
                </a>
              </li>
              <li>
                <a href="../bravo/index.html">
                  <code>Bravo</code>
                </a>
              </li>
              <li>
                <a href="../charlie/index.html">
                  <code>Charlie</code>
                </a>
              </li>
              <li>
                <a href="../delta/index.html">
                  <code>Delta</code>
                </a>
              </li>
              <li>
                <a href="../echo/index.html">
                  <code>Echo</code>
                </a>
              </li>
            </ul>
          </section>
        </article>
        """)
    }
    
    @Test
    func ordersNestedTypesInRelationshipsByTheirFullTitle() async throws {
        // public protocol SomeProtocol {}
        // public struct Beta: SomeProtocol {}
        // public struct First { public struct Iterator: SomeProtocol {} }
        // public struct Second { public struct Iterator: SomeProtocol {} }
        // public struct Zoo { public struct Alpha: SomeProtocol {} }
        var symbols = [
            makeSymbol(id: "protocol-id",        kind: .protocol, pathComponents: ["SomeProtocol"]),
            makeSymbol(id: "beta-id",            kind: .struct,   pathComponents: ["Beta"]),
            makeSymbol(id: "first-id",           kind: .struct,   pathComponents: ["First"]),
            makeSymbol(id: "first-iterator-id",  kind: .struct,   pathComponents: ["First", "Iterator"]),
            makeSymbol(id: "second-id",          kind: .struct,   pathComponents: ["Second"]),
            makeSymbol(id: "second-iterator-id", kind: .struct,   pathComponents: ["Second", "Iterator"]),
            makeSymbol(id: "zoo-id",             kind: .struct,   pathComponents: ["Zoo"]),
            makeSymbol(id: "zoo-alpha-id",       kind: .struct,   pathComponents: ["Zoo", "Alpha"]),
        ]
        for index in symbols.indices {
            symbols[index].names.title = symbols[index].pathComponents.joined(separator: ".")
        }
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: symbols, relationships: [
                .init("first-iterator-id",  .memberOf,   "first-id"),
                .init("second-iterator-id", .memberOf,   "second-id"),
                .init("zoo-alpha-id",       .memberOf,   "zoo-id"),
                .init("beta-id",            .conformsTo, "protocol-id"),
                .init("first-iterator-id",  .conformsTo, "protocol-id"),
                .init("second-iterator-id", .conformsTo, "protocol-id"),
                .init("zoo-alpha-id",       .conformsTo, "protocol-id"),
            ]))
        }
        
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Encountered unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let reference = try #require(context.documentationCache.reference(symbolID: "protocol-id"))
        let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)
        
        var renderer = makeHTMLRenderer(for: reference, in: context)
        let pageInfo = renderer.renderSymbol(symbol)
        
        let html = try #require(pageInfo.prettyHTMLString)
        #expect(html == """
        <article>
          <section>
            <nav id="breadcrumbs">
              <ul>
                <li>
                  <a href="../index.html">ModuleName</a>
                </li>
                <li>SomeProtocol</li>
              </ul>
            </nav>
            <hgroup>
              <p>Protocol</p>
              <h1>
                Some<wbr>Protocol
              </h1>
            </hgroup>
          </section>
          <section id="Relationships">
            <h2>
              <a href="#Relationships">Relationships</a>
            </h2>
            <h3 id="Conforming-types">
              <a href="#Conforming-types">Conforming types</a>
            </h3>
            <ul>
              <li>
                <a href="../beta/index.html">
                  <code>Beta</code>
                </a>
              </li>
              <li>
                <a href="../first/iterator/index.html">
                  <code>First.Iterator</code>
                </a>
              </li>
              <li>
                <a href="../second/iterator/index.html">
                  <code>Second.Iterator</code>
                </a>
              </li>
              <li>
                <a href="../zoo/alpha/index.html">
                  <code>Zoo.Alpha</code>
                </a>
              </li>
            </ul>
          </section>
        </article>
        """)
    }
    
    @Test
    func listsRelationshipsOfObjectiveCOnlySymbols() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "alpha-id",  language: .objectiveC, kind: .protocol, pathComponents: ["Alpha"]),
                makeSymbol(id: "bravo-id",  language: .objectiveC, kind: .protocol, pathComponents: ["Bravo"]),
                makeSymbol(id: "struct-id", language: .objectiveC, kind: .struct,   pathComponents: ["SomeStruct"]),
            ], relationships: [
                .init("struct-id", .conformsTo, "alpha-id"),
                .init("struct-id", .conformsTo, "bravo-id"),
            ]))
        }
        
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Encountered unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let reference = try #require(context.documentationCache.reference(symbolID: "struct-id"))
        let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)
        
        var renderer = makeHTMLRenderer(for: reference, in: context)
        let pageInfo = renderer.renderSymbol(symbol)
        
        let html = try #require(pageInfo.prettyHTMLString)
        #expect(html == """
        <article>
          <section>
            <nav id="breadcrumbs">
              <ul>
                <li>
                  <a href="../index.html">ModuleName</a>
                </li>
                <li>SomeStruct</li>
              </ul>
            </nav>
            <hgroup>
              <p>Structure</p>
              <h1>
                Some<wbr>Struct
              </h1>
            </hgroup>
          </section>
          <section id="Relationships">
            <h2>
              <a href="#Relationships">Relationships</a>
            </h2>
            <h3 id="Conforms-to">
              <a href="#Conforms-to">Conforms to</a>
            </h3>
            <ul>
              <li>
                <a href="../alpha/index.html">
                  <code>Alpha</code>
                </a>
              </li>
              <li>
                <a href="../bravo/index.html">
                  <code>Bravo</code>
                </a>
              </li>
            </ul>
          </section>
        </article>
        """)
    }
    
    @Test
    func includesDefaultImplementationsSection() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "protocol-id",     kind: .protocol, pathComponents: ["SomeProtocol"]),
                makeSymbol(id: "requirement-id",  kind: .method,   pathComponents: ["SomeProtocol", "doSomething()"]),
                makeSymbol(id: "default-impl-id", kind: .method,   pathComponents: ["SomeProtocol", "doSomething()"], docComment: "Some documentation"),
            ], relationships: [
                .init("requirement-id",  .requirementOf,           "protocol-id"),
                .init("default-impl-id", .defaultImplementationOf, "requirement-id"),
            ]))
        }
        
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Encountered unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let reference = try #require(context.documentationCache.reference(symbolID: "requirement-id"))
        let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)
        
        var renderer = makeHTMLRenderer(for: reference, in: context)
        let pageInfo = renderer.renderSymbol(symbol)
        
        let html = try #require(pageInfo.prettyHTMLString)
        #expect(html == """
        <article>
          <section>
            <nav id="breadcrumbs">
              <ul>
                <li>
                  <a href="../../index.html">ModuleName</a>
                </li>
                <li>
                  <a href="../index.html">SomeProtocol</a>
                </li>
                <li>doSomething()</li>
              </ul>
            </nav>
            <hgroup>
              <p>Instance Method</p>
              <h1>
                do<wbr>Something()
              </h1>
            </hgroup>
          </section>
          <section id="Default-implementations">
            <h2>
              <a href="#Default-implementations">Default implementations</a>
            </h2>
            <h3 id="SomeProtocol-implementations">
              <a href="#SomeProtocol-implementations">SomeProtocol implementations</a>
            </h3>
            <ul>
              <li>
                <a href="../dosomething()-88gib/index.html">
                  <code>
                    <b>
                      do<wbr>Something()
                    </b>
                  </code>
                </a>
                <p>Some documentation</p>
              </li>
            </ul>
          </section>
        </article>
        """)
    }
    
    @Test
    func includesDefaultImplementationsAutomaticTopicsSection() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            // public protocol SomeProtocol {}
            // public extension SomeProtocol {
            //     func doSomething() {}
            // }
            // public struct SomeStruct: SomeProtocol {}
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "protocol-id",     kind: .protocol, pathComponents: ["SomeProtocol"]),
                makeSymbol(id: "default-impl-id", kind: .method,   pathComponents: ["SomeProtocol", "doSomething()"], otherMixins: [
                    SymbolGraph.Symbol.Swift.Extension(extendedModule: "ModuleName", typeKind: .protocol, constraints: [])
                ]),
                makeSymbol(id: "struct-id",       kind: .struct,   pathComponents: ["SomeStruct"]),
                makeSymbol(id: "synthesized-id",  kind: .method,   pathComponents: ["SomeStruct", "doSomething()"], otherMixins: [
                    SymbolGraph.Symbol.Swift.Extension(extendedModule: "ModuleName", typeKind: .protocol, constraints: [])
                ]),
            ], relationships: [
                .init("default-impl-id", .memberOf,   "protocol-id"),
                .init("struct-id",       .conformsTo, "protocol-id"),
                .init("synthesized-id",  .memberOf,   "struct-id", mixins: [
                    SymbolGraph.Relationship.SourceOrigin(identifier: "default-impl-id", displayName: "SomeProtocol.doSomething()")
                ])
            ]))
        }
        
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Encountered unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let reference = try #require(context.documentationCache.reference(symbolID: "struct-id"))
        let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)
        
        var renderer = makeHTMLRenderer(for: reference, in: context)
        let pageInfo = renderer.renderSymbol(symbol)
        
        let html = try #require(pageInfo.prettyHTMLString)
        #expect(html == """
        <article>
          <section>
            <nav id="breadcrumbs">
              <ul>
                <li>
                  <a href="../index.html">ModuleName</a>
                </li>
                <li>SomeStruct</li>
              </ul>
            </nav>
            <hgroup>
              <p>Structure</p>
              <h1>
                Some<wbr>Struct
              </h1>
            </hgroup>
          </section>
          <section id="Topics">
            <h2>
              <a href="#Topics">Topics</a>
            </h2>
            <h3 id="Default-implementations">
              <a href="#Default-implementations">Default implementations</a>
            </h3>
            <ul>
              <li>
                <a href="someprotocol-implementations/index.html">
                  <p class="api-collection">
                    SomeProtocol implementations
                  </p>
                </a>
              </li>
            </ul>
          </section>
          <section id="Relationships">
            <h2>
              <a href="#Relationships">Relationships</a>
            </h2>
            <h3 id="Conforms-to">
              <a href="#Conforms-to">Conforms to</a>
            </h3>
            <ul>
              <li>
                <a href="../someprotocol/index.html">
                  <code>
                    Some<wbr>Protocol
                  </code>
                </a>
              </li>
            </ul>
          </section>
        </article>
        """)
    }
    
    @Test
    func ordersArticlesBeforeSymbolsInAutomaticCuration() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "first-symbol-id",  kind: .class, pathComponents: ["FirstClass"]),
                makeSymbol(id: "second-symbol-id", kind: .class, pathComponents: ["SecondClass"]),
            ]))
            
            TextFile(name: "Article.md", utf8Content: """
            # Some article
            
            This article's automatic topic section should appear before the "classes" topic section on the module page.
            """)
            
            TextFile(name: "Module.md", utf8Content: """
            # ``ModuleName``
            
            Add some authored curation to verify that the automatic article topic section is after that.
            
            ## Topics
            ### Curated
            - ``SecondClass``
            """)
        }
        
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Encountered unexpected problems: \(context.diagnostics.map(\.summary))")
        
        let reference = try #require(context.soleRootModuleReference)
        let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)
        
        var renderer = makeHTMLRenderer(for: reference, in: context)
        let pageInfo = renderer.renderSymbol(symbol)
        
        let html = try #require(pageInfo.prettyHTMLString)
        #expect(html == """
        <article>
          <section id="hero" class="module">
            <hgroup>
              <p>Framework</p>
              <h1>
                Module<wbr>Name
              </h1>
            </hgroup>
            <p>Add some authored curation to verify that the automatic article topic section is after that.</p>
          </section>
          <section id="Topics">
            <h2>
              <a href="#Topics">Topics</a>
            </h2>
            <h3 id="Curated">
              <a href="#Curated">Curated</a>
            </h3>
            <ul>
              <li>
                <a href="secondclass/index.html">
                  <code>
                    <b>
                      Second<wbr>Class
                    </b>
                  </code>
                </a>
              </li>
            </ul>
            <h3 id="Articles">
              <a href="#Articles">Articles</a>
            </h3>
            <ul>
              <li>
                <a href="../unit-test/article/index.html">
                  <p class="api-collection">
                    Some article
                  </p>
                </a>
                <p>This article’s automatic topic section should appear before the “classes” topic section on the module page.</p>
              </li>
            </ul>
            <h3 id="Classes">
              <a href="#Classes">Classes</a>
            </h3>
            <ul>
              <li>
                <a href="firstclass/index.html">
                  <code>
                    <b>
                      First<wbr>Class
                    </b>
                  </code>
                </a>
              </li>
            </ul>
          </section>
        </article>
        """)
    }
    
    @Test
    func includesAutomaticSeeAlsoSectionsAfterAuthoredSeeAlsoSections() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "struct-id",   kind: .struct,   pathComponents: ["Something"], docComment: """
                A structure that curates its first two members and an article
                ## Topics
                ### Manually curated
                - ``first``
                - ``second``
                - <doc:Article>
                """),
                makeSymbol(id: "member-1-id", kind: .property, pathComponents: ["Something", "first"]),
                makeSymbol(id: "member-2-id", kind: .property, pathComponents: ["Something", "second"]),
                makeSymbol(id: "member-3-id", kind: .property, pathComponents: ["Something", "third"]),
            ], relationships: [
                .init("member-1-id", .memberOf, "struct-id"),
                .init("member-2-id", .memberOf, "struct-id"),
                .init("member-3-id", .memberOf, "struct-id"),
            ]))
            
            TextFile(name: "Article.md", utf8Content: """
            # Some article
            An article with an explicit "See Also" section.
            ## See Also
            - ``Something/third``
            """)
        }
        
        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Encountered unexpected problems: \(context.diagnostics.map(\.summary))")
        
        do {
            let reference = try #require(context.documentationCache.reference(symbolID: "member-1-id"))
            let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)
            
            var renderer = makeHTMLRenderer(for: reference, in: context)
            let pageInfo = renderer.renderSymbol(symbol)
            
            let html = try #require(pageInfo.prettyHTMLString)
            #expect(html == """
            <article>
              <section>
                <nav id="breadcrumbs">
                  <ul>
                    <li>
                      <a href="../../index.html">ModuleName</a>
                    </li>
                    <li>
                      <a href="../index.html">Something</a>
                    </li>
                    <li>first</li>
                  </ul>
                </nav>
                <hgroup>
                  <p>Instance Property</p>
                  <h1>first</h1>
                </hgroup>
              </section>
              <section id="See-also">
                <h2>
                  <a href="#See-also">See also</a>
                </h2>
                <h3 id="Manually-curated">
                  <a href="#Manually-curated">Manually curated</a>
                </h3>
                <ul>
                  <li>
                    <a href="../second/index.html">
                      <code>
                        <b>second</b>
                      </code>
                    </a>
                  </li>
                  <li>
                    <a href="../../../unit-test/article/index.html">
                      <p class="api-collection">
                        Some article
                      </p>
                    </a>
                    <p>An article with an explicit “See Also” section.</p>
                  </li>
                </ul>
              </section>
            </article>
            """)
        }
        
        do {
            let reference = try #require(context.documentationCache.allReferences.first(where: { $0.lastPathComponent == "Article" }))
            let article = try #require(context.documentationCache[reference]?.semantic as? Article)
            
            var renderer = makeHTMLRenderer(for: reference, in: context)
            let pageInfo = renderer.renderArticle(article)
            
            let html = try #require(pageInfo.prettyHTMLString)
            #expect(html == """
            <article>
              <section id="hero" class="article">
                <nav id="breadcrumbs">
                  <ul>
                    <li>
                      <a href="../../modulename/index.html">ModuleName</a>
                    </li>
                    <li>
                      <a href="../../modulename/something/index.html">Something</a>
                    </li>
                    <li>Some article</li>
                  </ul>
                </nav>
                <hgroup>
                  <p>Article</p>
                  <h1>Some article</h1>
                </hgroup>
                <p>An article with an explicit “See Also” section.</p>
              </section>
              <section id="See-also">
                <h2>
                  <a href="#See-also">See also</a>
                </h2>
                <h3 id="Related-documentation">
                  <a href="#Related-documentation">Related documentation</a>
                </h3>
                <ul>
                  <li>
                    <a href="../../modulename/something/third/index.html">
                      <code>
                        <b>third</b>
                      </code>
                    </a>
                  </li>
                </ul>
                <h3 id="Manually-curated">
                  <a href="#Manually-curated">Manually curated</a>
                </h3>
                <ul>
                  <li>
                    <a href="../../modulename/something/first/index.html">
                      <code>
                        <b>first</b>
                      </code>
                    </a>
                  </li>
                  <li>
                    <a href="../../modulename/something/second/index.html">
                      <code>
                        <b>second</b>
                      </code>
                    </a>
                  </li>
                </ul>
              </section>
            </article>
            """)
        }
    }
    
    @Test
    func rendersInheritedFromAbstractForSymbolInheritedFromAnotherModule() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "struct-id",      kind: .struct, pathComponents: ["SomeStruct"]),
                makeSymbol(id: "synthesized-id", kind: .method, pathComponents: ["SomeStruct", "doSomething()"], docComment: "Some documentation.", moduleName: "OtherModule"),
            ], relationships: [
                .init("synthesized-id", .memberOf, "struct-id", mixins: [
                    SymbolGraph.Relationship.SourceOrigin(identifier: "other-module-id", displayName: "SomeProtocol.doSomething()")
                ])
            ]))
        }

        let context = try await load(catalog: catalog)
        let reference = try #require(context.documentationCache.reference(symbolID: "synthesized-id"))
        let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)

        var renderer = makeHTMLRenderer(for: reference, in: context)
        let pageInfo = renderer.renderSymbol(symbol)
        let html = try #require(pageInfo.prettyHTMLString)
        #expect(html == """
        <article>
          <section>
            <nav id="breadcrumbs">
              <ul>
                <li>
                  <a href="../../index.html">ModuleName</a>
                </li>
                <li>
                  <a href="../index.html">SomeStruct</a>
                </li>
                <li>doSomething()</li>
              </ul>
            </nav>
            <hgroup>
              <p>Instance Method</p>
              <h1>
                do<wbr>Something()
              </h1>
            </hgroup>
            <p>
              Inherited from <code>SomeProtocol.doSomething()</code>.
            </p>
          </section>
        </article>
        """)
        // The same abstract is used for the page's `<meta name="description">`.
        #expect(pageInfo.metadata.plainDescription == "Inherited from `SomeProtocol.doSomething()`.")
    }

    @Test
    func listsRelatedModuleForSymbolDeclaredInExtensionOfAnotherModule() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "struct-id", kind: .struct, pathComponents: ["SomeStruct"]),
                makeSymbol(id: "extension-member-id", kind: .method, pathComponents: ["SomeStruct", "doSomething()"], otherMixins: [
                    SymbolGraph.Symbol.Swift.Extension(extendedModule: "OtherModule", typeKind: .struct, constraints: [])
                ]),
            ], relationships: [
                .init("extension-member-id", .memberOf, "struct-id")
            ]))
        }

        let context = try await load(catalog: catalog)
        let reference = try #require(context.documentationCache.reference(symbolID: "extension-member-id"))
        let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)

        var renderer = makeHTMLRenderer(for: reference, in: context)
        let html = try #require(renderer.renderSymbol(symbol).prettyHTMLString)
        #expect(html == """
        <article>
          <section>
            <nav id="breadcrumbs">
              <ul>
                <li>
                  <a href="../../index.html">ModuleName</a>
                </li>
                <li>
                  <a href="../index.html">SomeStruct</a>
                </li>
                <li>doSomething()</li>
              </ul>
            </nav>
            <hgroup>
              <p>Instance Method</p>
              <h1>
                do<wbr>Something()
              </h1>
            </hgroup>
            <ul id="availability">
              <li class="module">
                ModuleName
              </li>
              <li class="module">
                OtherModule
              </li>
            </ul>
          </section>
        </article>
        """)
    }

    @Test
    func tabNavigatorRendersInHTML() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            TextFile(name: "Root.md", utf8Content: """
            # Root

            A root page with a tab navigator.

            @TabNavigator {
                @Tab("First") {
                    Some _formatted_ content
                }
                @Tab("Second") {
                    Some content

                    Some more content
                }
            }

            @TabNavigator {
                @Tab("Other") {
                    Other content
                }
            }
            """)
        }

        let context = try await load(catalog: catalog)
        #expect(context.diagnostics.isEmpty, "Encountered unexpected problems: \(context.diagnostics.map(\.summary))")

        let reference = try #require(context.soleRootModuleReference)
        let article = try #require(context.documentationCache[reference]?.semantic as? Article)

        var renderer = makeHTMLRenderer(for: reference, in: context)
        let pageInfo = renderer.renderArticle(article)

        let html = try #require(pageInfo.prettyHTMLString)
        // Each tab navigator uses its own `name` so that the tabs of different navigators don't close each other.
        #expect(html.contains(#"<details name="tabnavigator-5" style="--index: 1" open>"#), "\(html)")
        #expect(html.contains(#"<details name="tabnavigator-16" style="--index: 1" open>"#), "\(html)")
        let expectedTabs = """
        <div class="tabnavigator" style="--count: 2">
              <details name="tabnavigator-5" style="--index: 1" open>
                <summary>First</summary>
                <p>
                  Some <em>formatted</em> content
                </p>
              </details>
              <details name="tabnavigator-5" style="--index: 2">
                <summary>Second</summary>
                <p>Some content</p>
                <p>Some more content</p>
              </details>
            </div>
        """
        #expect(html.contains(expectedTabs), "\(html)")
    }

    private func makeHTMLRenderer(for reference: ResolvedTopicReference, in context: DocumentationContext) -> HTMLRenderer {
        HTMLRenderer(reference: reference, context: context, jsonRenderContext: .init(documentationContext: context), goal: .richness, featureFlags: context.configuration.featureFlags)
    }
}

private extension HTMLRenderer.RenderedPageInfo {
    var prettyHTMLString: String? {
        content.map {
            let data = HTMLFormatter.format($0, options: .prettyPrint)
            return String(decoding: data, as: UTF8.self)
        }
    }
}
