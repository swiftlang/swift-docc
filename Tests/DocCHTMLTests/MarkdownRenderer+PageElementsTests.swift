/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2025-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import struct Foundation.URL

import Testing
@testable import DocCHTML
import Markdown
import DocCCommon
import SymbolKit

struct MarkdownRenderer_PageElementsTests {
    @Test(arguments: RenderGoal.allCases)
    func renderingBreadcrumbs(goal: RenderGoal) {
        let elements = [
            LinkedElement(
                path: "documentation/ModuleName/".lowercased(),
                names: .single(.symbol("ModuleName")),
                subheadings: .single(.symbol([.init(text: "ModuleName", kind: .identifier)])),
                abstract: nil
            ),
            LinkedElement(
                path: "documentation/ModuleName/Something/".lowercased(),
                names: .languageSpecificSymbol([
                    .swift:      "Something",
                    .objectiveC: "TLASomething",
                ]),
                subheadings: .languageSpecificSymbol([
                    .swift: [
                        .init(text: "class ", kind: .decorator),
                        .init(text: "Something", kind: .identifier),
                    ],
                    .objectiveC: [
                        .init(text: "@interface ",  kind: .decorator),
                        .init(text: "TLASomething", kind: .identifier),
                    ],
                ]),
                abstract: nil
            ),
        ]
        let breadcrumbs = makeRenderer(goal: goal, elementsToReturn: elements).breadcrumbs(references: elements.map(\.path), currentPageNames: .single(.conceptual("ThisPage")))
        switch goal {
        case .richness:
            breadcrumbs.assertMatches(prettyFormatted: true, expected: """
            <nav id="breadcrumbs">
              <ul>
                <li>
                  <a href="../../">ModuleName</a>
                </li>
                <li>
                  <a href="../">
                    <span class="swift-only">Something</span>
                    <span class="occ-only">TLASomething</span>
                  </a>
                </li>
                <li>ThisPage</li>
              </ul>
            </nav>
            """)
        case .conciseness:
            breadcrumbs.assertMatches(prettyFormatted: true, expected: """
            <ul>
              <li>
                <a href="../../">ModuleName</a>
              </li>
              <li>
                <a href="../">Something</a>
              </li>
              <li>ThisPage</li>
            </ul>
            """)
        }
        
        let currentPageDeprecatedBreadcrumbs = makeRenderer(goal: goal, elementsToReturn: elements).breadcrumbs(references: elements.map(\.path), currentPageNames: .single(.conceptual("ThisPage")), isDeprecated: true)
        switch goal {
        case .richness:
            currentPageDeprecatedBreadcrumbs.assertMatches(prettyFormatted: true, expected: """
            <nav id="breadcrumbs">
              <ul>
                <li>
                  <a href="../../">ModuleName</a>
                </li>
                <li>
                  <a href="../">
                    <span class="swift-only">Something</span>
                    <span class="occ-only">TLASomething</span>
                  </a>
                </li>
                <li>
                  ThisPage 
                  <strong class="deprecated">
                    Deprecated
                  </strong>
                </li>
              </ul>
            </nav>
            """)
        case .conciseness:
            currentPageDeprecatedBreadcrumbs.assertMatches(prettyFormatted: true, expected: """
            <ul>
              <li>
                <a href="../../">ModuleName</a>
              </li>
              <li>
                <a href="../">Something</a>
              </li>
              <li>
                ThisPage <strong>Deprecated</strong>
              </li>
            </ul>
            """)
        }
        
        let currentPageBetaBreadcrumbs = makeRenderer(goal: goal, elementsToReturn: elements).breadcrumbs(references: elements.map(\.path), currentPageNames: .single(.conceptual("ThisPage")), isBeta: true)
        switch goal {
        case .richness:
            currentPageBetaBreadcrumbs.assertMatches(prettyFormatted: true, expected: """
            <nav id="breadcrumbs">
              <ul>
                <li>
                  <a href="../../">ModuleName</a>
                </li>
                <li>
                  <a href="../">
                    <span class="swift-only">Something</span>
                    <span class="occ-only">TLASomething</span>
                  </a>
                </li>
                <li>
                  ThisPage 
                  <strong class="beta">
                    Beta
                  </strong>
                </li>
              </ul>
            </nav>
            """)
        case .conciseness:
            currentPageBetaBreadcrumbs.assertMatches(prettyFormatted: true, expected: """
            <ul>
              <li>
                <a href="../../">ModuleName</a>
              </li>
              <li>
                <a href="../">Something</a>
              </li>
              <li>
                ThisPage <strong>Beta</strong>
              </li>
            </ul>
            """)
        }
    }
    
    @Test(arguments: RenderGoal.allCases)
    func renderingAvailability(goal: RenderGoal) {
        let availability = makeRenderer(goal: goal).availability([
            .init(name: "First",  introduced: "1.2", deprecated: "3.4", isUnconditionallyDeprecated: false, isBeta: false),
            .init(name: "Second", introduced: "1.2.3",                  isUnconditionallyDeprecated: false, isBeta: false),
            .init(name: "Third",  introduced: "4.5",                    isUnconditionallyDeprecated: false, isBeta: true),
            .init(name: "Fourth", introduced: "5.6",                    isUnconditionallyDeprecated: true,  isBeta: false),
            .init(name: "Fifth",  introduced: nil,                      isUnconditionallyDeprecated: true,  isBeta: false),
        ])
        switch goal {
        case .richness:
            availability.assertMatches(prettyFormatted: true, expected: """
            <ul id="availability">
              <li aria-label="First 1.2–3.4, Introduced in First 1.2 and deprecated in First 3.4" title="Introduced in First 1.2 and deprecated in First 3.4">
                First 1.2–3.4 
                <strong class="deprecated">
                  Deprecated
                </strong>
              </li>
              <li aria-label="Second 1.2.3+, Available on Second 1.2.3 and later" title="Available on Second 1.2.3 and later">
                Second 1.2.3+
              </li>
              <li aria-label="Third 4.5+, Available on Third 4.5 as beta" title="Available on Third 4.5 as beta">
                Third 4.5+ 
                <strong class="beta">
                  Beta
                </strong>
              </li>
              <li aria-label="Fourth 5.6+, Unconditionally deprecated on Fourth 5.6 and later" title="Unconditionally deprecated on Fourth 5.6 and later">
                Fourth 5.6+ 
                <strong class="deprecated">
                  Deprecated
                </strong>
              </li>
              <li aria-label="Fifth, Unconditionally deprecated on Fifth" title="Unconditionally deprecated on Fifth">
                Fifth 
                <strong class="deprecated">
                  Deprecated
                </strong>
              </li>
            </ul>
            """)
        case .conciseness:
            availability.assertMatches(prettyFormatted: true, expected: """
            <ul id="availability">
              <li>
                First 1.2–3.4 <strong>Deprecated</strong>
              </li>
              <li>Second 1.2.3+</li>
              <li>
                Third 4.5+ <strong>Beta</strong>
              </li>
              <li>
                Fourth 5.6+ <strong>Deprecated</strong>
              </li>
              <li>
                Fifth <strong>Deprecated</strong>
              </li>
            </ul>
            """)
        }
    }

    @Test(arguments: RenderGoal.allCases)
    func renderingAvailabilityWithModules(goal: RenderGoal) {
        // The modules are listed before the platforms, in the same list.
        let availability = makeRenderer(goal: goal).availability([
            .init(name: "First", introduced: "1.2", isUnconditionallyDeprecated: false, isBeta: false),
        ], moduleNames: ["ModuleName", "OtherModule"])
        switch goal {
        case .richness:
            availability.assertMatches(prettyFormatted: true, expected: """
            <ul id="availability">
              <li class="module">
                ModuleName
              </li>
              <li class="module">
                OtherModule
              </li>
              <li aria-label="First 1.2+, Available on First 1.2 and later" title="Available on First 1.2 and later">
                First 1.2+
              </li>
            </ul>
            """)
        case .conciseness:
            availability.assertMatches(prettyFormatted: true, expected: """
            <ul id="availability">
              <li>ModuleName</li>
              <li>OtherModule</li>
              <li>First 1.2+</li>
            </ul>
            """)
        }
    }

    @Test(arguments: RenderGoal.allCases)
    func renderingAvailabilityWithDeprecatedAndBetaPlatforms(goal: RenderGoal) {
        // Deprecated takes precedence over beta, both in the badge and in the concise text.
        let availability = makeRenderer(goal: goal).availability([
            .init(name: "First",  introduced: "1.2", deprecated: "3.4", isUnconditionallyDeprecated: false, isBeta: true),
            .init(name: "Second", introduced: "4.5",                    isUnconditionallyDeprecated: true,  isBeta: true),
            .init(name: "Third",  introduced: "5.6",                    isUnconditionallyDeprecated: false, isBeta: true),
        ])
        switch goal {
        case .richness:
            availability.assertMatches(prettyFormatted: true, expected: """
            <ul id="availability">
              <li aria-label="First 1.2–3.4, Introduced in First 1.2 and deprecated in First 3.4" title="Introduced in First 1.2 and deprecated in First 3.4">
                First 1.2–3.4 
                <strong class="deprecated">
                  Deprecated
                </strong>
              </li>
              <li aria-label="Second 4.5+, Unconditionally deprecated on Second 4.5 as beta" title="Unconditionally deprecated on Second 4.5 as beta">
                Second 4.5+ 
                <strong class="deprecated">
                  Deprecated
                </strong>
              </li>
              <li aria-label="Third 5.6+, Available on Third 5.6 as beta" title="Available on Third 5.6 as beta">
                Third 5.6+ 
                <strong class="beta">
                  Beta
                </strong>
              </li>
            </ul>
            """)
        case .conciseness:
            availability.assertMatches(prettyFormatted: true, expected: """
            <ul id="availability">
              <li>
                First 1.2–3.4 <strong>Deprecated</strong>
              </li>
              <li>
                Second 4.5+ <strong>Deprecated</strong>
              </li>
              <li>
                Third 5.6+ <strong>Beta</strong>
              </li>
            </ul>
            """)
        }
    }

    @Test(arguments: RenderGoal.allCases)
    func renderingGroupedSectionWithDeprecatedAndBetaItems(goal: RenderGoal) {
        let elements = [
            LinkedElement(
                path: "documentation/ModuleName/Deprecated/".lowercased(),
                names: .single(.symbol("Deprecated")),
                subheadings: .single(.symbol([.init(text: "Deprecated", kind: .identifier)])),
                abstract: nil,
                isDeprecated: true
            ),
            LinkedElement(
                path: "documentation/ModuleName/Beta/".lowercased(),
                names: .single(.symbol("Beta")),
                subheadings: .single(.symbol([.init(text: "Beta", kind: .identifier)])),
                abstract: nil,
                isBeta: true
            ),
            LinkedElement(
                path: "documentation/ModuleName/Both/".lowercased(),
                names: .single(.symbol("Both")),
                subheadings: .single(.symbol([.init(text: "Both", kind: .identifier)])),
                abstract: Paragraph([Text("When a symbol is both deprecated and in beta the deprecation takes precedence")]),
                // Deprecated takes precedence over beta, both in the badge and in the concise text.
                isDeprecated: true,
                isBeta: true
            ),
            LinkedElement(
                path: "documentation/ModuleName/Neither/".lowercased(),
                names: .single(.symbol("Neither")),
                subheadings: .single(.symbol([.init(text: "Neither", kind: .identifier)])),
                abstract: Paragraph([Text("This symbol is neither deprecated not in beta")])
            ),
        ]
        
        do {
            var renderer = makeRenderer(goal: goal, elementsToReturn: elements)
            let group = renderer.groupedSection(named: "Section name", groups: [.swift: [
                .init(title: "Group name", content: [Paragraph([Text("Some group content")])], references: [
                    "documentation/modulename/deprecated/",
                    "documentation/modulename/beta/",
                    "documentation/modulename/both/",
                    "documentation/modulename/neither/",
                ])
            ]])
            switch goal {
            case .richness:
                group.assertMatches(prettyFormatted: true, expected: """
                <section id="Section-name">
                  <h2>
                    <a href="#Section-name">Section name</a>
                  </h2>
                  <h3 id="Group-name">
                    <a href="#Group-name">Group name</a>
                  </h3>
                  <p>Some group content</p>
                  <ul>
                    <li>
                      <a href="../../deprecated/">
                        <code>
                          <b>Deprecated</b>
                        </code>
                      </a>
                      <strong class="deprecated">
                        Deprecated
                      </strong>
                    </li>
                    <li>
                      <a href="../../beta/">
                        <code>
                          <b>Beta</b>
                        </code>
                      </a>
                      <strong class="beta">
                        Beta
                      </strong>
                    </li>
                    <li>
                      <a href="../../both/">
                        <code>
                          <b>Both</b>
                        </code>
                      </a>
                      <p>When a symbol is both deprecated and in beta the deprecation takes precedence</p>
                      <strong class="deprecated">
                        Deprecated
                      </strong>
                    </li>
                    <li>
                      <a href="../../neither/">
                        <code>
                          <b>Neither</b>
                        </code>
                      </a>
                      <p>This symbol is neither deprecated not in beta</p>
                    </li>
                  </ul>
                </section>
                """)
            case .conciseness:
                group.assertMatches(prettyFormatted: true, expected: """
                <h2>Section name</h2>
                <h3>Group name</h3>
                <p>Some group content</p>
                <ul>
                  <li>
                    <a href="../../deprecated/">
                      <code>Deprecated</code>
                    </a>
                    <strong>Deprecated</strong>
                  </li>
                  <li>
                    <a href="../../beta/">
                      <code>Beta</code>
                    </a>
                    <strong>Beta</strong>
                  </li>
                  <li>
                    <a href="../../both/">
                      <code>Both</code>
                    </a>
                    <p>When a symbol is both deprecated and in beta the deprecation takes precedence</p>
                    <strong>Deprecated</strong>
                  </li>
                  <li>
                    <a href="../../neither/">
                      <code>Neither</code>
                    </a>
                    <p>This symbol is neither deprecated not in beta</p>
                  </li>
                </ul>
                """)
            }
        }
    }
    
    @Test(arguments: RenderGoal.allCases)
    func renderingGroupedSectionWithDifferentIconIdentifiers(goal: RenderGoal) {
        let elements = [
            LinkedElement(
                path: "documentation/ModuleName/Article/index.html".lowercased(),
                names: .single(.conceptual("Some article")),
                subheadings: .single(.conceptual("Some article")),
                abstract: nil,
                icon: .article
            ),
            LinkedElement(
                path: "documentation/ModuleName/Collection/index.html".lowercased(),
                names: .single(.conceptual("Some API collection")),
                subheadings: .single(.conceptual("Some API collection")),
                abstract: nil,
                icon: .collection
            ),
            LinkedElement(
                path: "documentation/OtherModuleName/index.html".lowercased(),
                names: .single(.conceptual("OtherModuleName")),
                subheadings: .single(.conceptual("OtherModuleName")),
                abstract: nil,
                icon: .module
            ),
        ]
        
        do {
            var renderer = makeRenderer(goal: goal, elementsToReturn: elements)
            let group = renderer.groupedSection(named: "Section name", groups: [.swift: [
                .init(title: "Group name", content: [Paragraph([Text("Some group content")])], references: [
                    "documentation/modulename/article/index.html",
                    "documentation/modulename/collection/index.html",
                    "documentation/othermodulename/index.html",
                ])
            ]])
            switch goal {
            case .richness:
                group.assertMatches(prettyFormatted: true, expected: """
                <section id="Section-name">
                  <h2>
                    <a href="#Section-name">Section name</a>
                  </h2>
                  <h3 id="Group-name">
                    <a href="#Group-name">Group name</a>
                  </h3>
                  <p>Some group content</p>
                  <ul>
                    <li>
                      <a href="../../article/index.html">
                        <p class="article">
                          Some article
                        </p>
                      </a>
                    </li>
                    <li>
                      <a href="../../collection/index.html">
                        <p class="api-collection">
                          Some API collection
                        </p>
                      </a>
                    </li>
                    <li>
                      <a href="../../../othermodulename/index.html">
                        <p class="module">
                          OtherModuleName
                        </p>
                      </a>
                    </li>
                  </ul>
                </section>
                """)
            case .conciseness:
                group.assertMatches(prettyFormatted: true, expected: """
                <h2>Section name</h2>
                <h3>Group name</h3>
                <p>Some group content</p>
                <ul>
                  <li>
                    <a href="../../article/index.html">
                      <p>Some article</p>
                    </a>
                  </li>
                  <li>
                    <a href="../../collection/index.html">
                      <p>Some API collection</p>
                    </a>
                  </li>
                  <li>
                    <a href="../../../othermodulename/index.html">
                      <p>OtherModuleName</p>
                    </a>
                  </li>
                </ul>
                """)
            }
        }
    }
    
    @Test(arguments: RenderGoal.allCases)
    func renderingSingleLanguageParameters(goal: RenderGoal) {
        var renderer = makeRenderer(goal: goal)
        let parameters = renderer.parameters([
            .swift: [
                .init(name: "First", content: parseMarkup(string: "Some _formatted_ description with `code`")),
                .init(name: "Second", content: parseMarkup(string: """
                Some **other** _formatted_ description

                That spans two paragraphs
                """)),
            ]
        ])
        
        switch goal {
        case .richness:
            parameters.assertMatches(prettyFormatted: true, expected: """
            <section id="Parameters">
              <h2>
                <a href="#Parameters">Parameters</a>
              </h2>
              <dl>
                <dt>First</dt>
                <dd>
                  Some <em>formatted</em> description with <code>code</code>
                </dd>
                <dt>Second</dt>
                <dd>
                  <p>
                    Some <strong>other</strong> <em>formatted</em> description
                  </p>
                  <p>That spans two paragraphs</p>
                </dd>
              </dl>
            </section>
            """)
        case .conciseness:
            parameters.assertMatches(prettyFormatted: true, expected: """
            <h2>Parameters</h2>
            <dl>
              <dt>First</dt>
              <dd>
                Some <em>formatted</em> description with <code>code</code>
              </dd>
              <dt>Second</dt>
              <dd>
                <p>
                  Some <strong>other</strong> <em>formatted</em> description
                </p>
                <p>That spans two paragraphs</p>
              </dd>
            </dl>
            """)
        }
    }
    
    @Test
    func renderingLanguageSpecificParameters() {
        var renderer = makeRenderer(goal: .richness)
        let parameters = renderer.parameters([
            .swift: [
                .init(name: "FirstCommon", content: parseMarkup(string: "Available in both languages")),
                .init(name: "SwiftOnly", content: parseMarkup(string: "Only available in Swift")),
                .init(name: "SecondCommon", content: parseMarkup(string: "Also available in both languages")),
            ],
            .objectiveC: [
                .init(name: "FirstCommon", content: parseMarkup(string: "Available in both languages")),
                .init(name: "SecondCommon", content: parseMarkup(string: "Also available in both languages")),
                .init(name: "ObjectiveCOnly", content: parseMarkup(string: "Only available in Objective-C")),
            ],
        ])
        parameters.assertMatches(prettyFormatted: true, expected: """
        <section id="Parameters">
          <h2>
            <a href="#Parameters">Parameters</a>
          </h2>
          <dl>
            <dt>FirstCommon</dt>
            <dd>Available in both languages</dd>
            <dt class="swift-only">SwiftOnly</dt>
            <dd class="swift-only">
              Only available in Swift
            </dd>
            <dt>SecondCommon</dt>
            <dd>Also available in both languages</dd>
            <dt class="occ-only">ObjectiveCOnly</dt>
            <dd class="occ-only">
              Only available in Objective-C
            </dd>
          </dl>
        </section>
        """)
    }
    
    @Test
    func renderingManyLanguageSpecificParameters() {
        var renderer = makeRenderer(goal: .richness)
        let parameters = renderer.parameters([
            .swift: [
                .init(name: "First", content: parseMarkup(string: "Some description")),
            ],
            .objectiveC: [
                .init(name: "Second", content: parseMarkup(string: "Some description")),
            ],
            .data: [
                .init(name: "Third", content: parseMarkup(string: "Some description")),
            ],
        ])
        parameters.assertMatches(prettyFormatted: true, expected: """
        <section id="Parameters">
          <h2>
            <a href="#Parameters">Parameters</a>
          </h2>
          <dl class="swift-only">
            <dt>First</dt>
            <dd>Some description</dd>
          </dl>
          <dl class="data-only">
            <dt>Third</dt>
            <dd>Some description</dd>
          </dl>
          <dl class="occ-only">
            <dt>Second</dt>
            <dd>Some description</dd>
          </dl>
        </section>
        """)
    }
    
    @Test(arguments: RenderGoal.allCases)
    func renderingSingleLanguageReturnSections(goal: RenderGoal) {
        var renderer = makeRenderer(goal: goal)
        let returns = renderer.returns([
            .swift: parseMarkup(string: "First paragraph\n\nSecond paragraph")
        ])
        
        let commonHTML = """
        <p>First paragraph</p>
        <p>Second paragraph</p>
        """
        
        switch goal {
        case .richness:
            returns.assertMatches(prettyFormatted: true, expected: """
            <section id="Return-value">
              <h2>
                <a href="#Return-value">Return value</a>
              </h2>
            \(commonHTML.indenting(depth: 1))
            </section>
            """)
        case .conciseness:
            returns.assertMatches(prettyFormatted: true, expected: """
            <h2>Return value</h2>
            \(commonHTML)
            """)
        }
    }
    
    @Test(arguments: RenderGoal.allCases)
    func renderingLanguageSpecificReturnSections(goal: RenderGoal) {
        var renderer = makeRenderer(goal: goal)
        let returns = renderer.returns([
            .swift:      parseMarkup(string: "First paragraph\n\nSecond paragraph"),
            .objectiveC: parseMarkup(string: "Other language's paragraph"),
        ])
        
        let commonHTML = """
        <p class="swift-only">
          First paragraph
        </p>
        <p class="swift-only">
          Second paragraph
        </p>
        <p class="occ-only">
          Other language’s paragraph
        </p>
        """
        
        switch goal {
        case .richness:
            returns.assertMatches(prettyFormatted: true, expected: """
            <section id="Return-value">
              <h2>
                <a href="#Return-value">Return value</a>
              </h2>
            \(commonHTML.indenting(depth: 1))
            </section>
            """)
        case .conciseness:
            returns.assertMatches(prettyFormatted: true, expected: """
            <h2>Return value</h2>
            \(commonHTML)
            """)
        }
    }

    @Test(arguments: RenderGoal.allCases)
    func renderingSwiftDeclaration(goal: RenderGoal) {
        let symbolPaths = [
            "first-parameter-symbol-id":  "documentation/ModuleName/FirstParameterValue/".lowercased(),
            "second-parameter-symbol-id": "documentation/ModuleName/SecondParameterValue/".lowercased(),
            "return-value-symbol-id":     "documentation/ModuleName/ReturnValue/".lowercased(),
        ]
        
        let declaration = makeRenderer(goal: goal, pathsToReturn: symbolPaths).declaration([
            .swift:  [
                .init(kind: .keyword,           spelling: "func",        preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",           preciseIdentifier: nil),
                .init(kind: .identifier,        spelling: "doSomething", preciseIdentifier: nil),
                .init(kind: .text,              spelling: "(",           preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "with",        preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",           preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "first",       preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": ",          preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "FirstParameterValue", preciseIdentifier: "first-parameter-symbol-id"),
                .init(kind: .text,              spelling: ", ",          preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "and",         preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",           preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "second",      preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": ",          preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "SecondParameterValue", preciseIdentifier: "second-parameter-symbol-id"),
                .init(kind: .text,              spelling: ") ",          preciseIdentifier: nil),
                .init(kind: .keyword,           spelling: "throws",      preciseIdentifier: nil),
                .init(kind: .text,              spelling: " -> ",        preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "ReturnValue", preciseIdentifier: "return-value-symbol-id"),
            ]
        ])
        switch goal {
        case .richness:
            #expect(declaration.plainTextForTesting == """
            func doSomething(
                with first: FirstParameterValue,
                and second: SecondParameterValue
            ) throws -> ReturnValue
            """)
            declaration.assertMatches(prettyFormatted: true, expected: """
            <pre id="declaration"><code><span class="keyword">func</span> doSomething(
                with <span class="internalParameter">first</span>: <a class="typeIdentifier" href="../../firstparametervalue/">FirstParameterValue</a>,
                and <span class="internalParameter">second</span>: <a class="typeIdentifier" href="../../secondparametervalue/">SecondParameterValue</a>
            ) <span class="keyword">throws</span> -> <a class="typeIdentifier" href="../../returnvalue/">ReturnValue</a></code></pre>
            """)
        case .conciseness:
            declaration.assertMatches(prettyFormatted: true, expected: """
            <pre><code>func doSomething(with first: FirstParameterValue, and second: SecondParameterValue) throws -> ReturnValue</code></pre>
            """)
        }
    }
    
    @Test
    func prettyPrintsSwiftDeclarations() {
        let symbolPaths = [
            "first-parameter-symbol-id":  "documentation/ModuleName/FirstParameterValue/".lowercased(),
            "second-parameter-symbol-id": "documentation/ModuleName/SecondParameterValue/".lowercased(),
            "return-value-symbol-id":     "documentation/ModuleName/ReturnValue/".lowercased(),
        ]
        
        // func withUnsafeTemporaryAllocation<T, R, E>(of type: T.Type, capacity: Int, _ body: (UnsafeMutableBufferPointer<T>) throws(E) -> R) throws(E) -> R where E : Error, T : ~Copyable, R : ~Copyable
        let functionDeclaration = makeRenderer(goal: .richness, pathsToReturn: symbolPaths).declaration([
            .swift:  [
                .init(kind: .keyword,           spelling: "func",           preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",              preciseIdentifier: nil),
                .init(kind: .identifier,        spelling: "withUnsafeTemporaryAllocation", preciseIdentifier: nil),
                .init(kind: .text,              spelling: "<",              preciseIdentifier: nil),
                .init(kind: .genericParameter,  spelling: "T",              preciseIdentifier: nil),
                .init(kind: .text,              spelling: ", ",             preciseIdentifier: nil),
                .init(kind: .genericParameter,  spelling: "R",              preciseIdentifier: nil),
                .init(kind: .text,              spelling: ", ",             preciseIdentifier: nil),
                .init(kind: .genericParameter,  spelling: "E",              preciseIdentifier: nil),
                .init(kind: .text,              spelling: ">(",             preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "of",             preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",              preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "type",           preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": ",             preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "T",              preciseIdentifier: nil),
                .init(kind: .text,              spelling: ".Type, ",        preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "capacity",       preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": ",             preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Int",            preciseIdentifier: "s:Si"),
                .init(kind: .text,              spelling: ", ",             preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "_",              preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",              preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "body",           preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": (",            preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "UnsafeMutableBufferPointer", preciseIdentifier: "s:Sr"),
                .init(kind: .text,              spelling: "<",              preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "T",              preciseIdentifier: nil),
                .init(kind: .text,              spelling: ">) ",            preciseIdentifier: nil),
                .init(kind: .keyword,           spelling: "throws",         preciseIdentifier: nil),
                .init(kind: .text,              spelling: "(",              preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "E",              preciseIdentifier: nil),
                .init(kind: .text,              spelling: ") -> ",          preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "R",              preciseIdentifier: nil),
                .init(kind: .text,              spelling: ") ",             preciseIdentifier: nil),
                .init(kind: .keyword,           spelling: "throws",         preciseIdentifier: nil),
                .init(kind: .text,              spelling: "(",              preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "E",              preciseIdentifier: nil),
                .init(kind: .text,              spelling: ") -> ",          preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "R",              preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",              preciseIdentifier: nil),
                .init(kind: .keyword,           spelling: "where",          preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",              preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "E",              preciseIdentifier: nil),
                .init(kind: .text,              spelling: " : ",            preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Error",          preciseIdentifier: "s:s5ErrorP"),
                .init(kind: .text,              spelling: ", ",             preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "T",              preciseIdentifier: nil),
                .init(kind: .text,              spelling: " : ~Copyable, ", preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "R",              preciseIdentifier: nil),
                .init(kind: .text,              spelling: " : ~Copyable",   preciseIdentifier: nil),
            ]
        ])
        
        #expect(functionDeclaration.plainTextForTesting == """
        func withUnsafeTemporaryAllocation<T, R, E>(
            of type: T.Type,
            capacity: Int,
            _ body: (UnsafeMutableBufferPointer<T>) throws(E) -> R
        ) throws(E) -> R where E : Error, T : ~Copyable, R : ~Copyable
        """)
        functionDeclaration.assertMatches(prettyFormatted: true, expected: """
        <pre id="declaration"><code><span class="keyword">func</span> withUnsafeTemporaryAllocation&lt;T, R, E>(
            of <span class="internalParameter">type</span>: <span class="typeIdentifier">T</span>.Type,
            capacity: <span class="typeIdentifier">Int</span>,
            _ <span class="internalParameter">body</span>: (<span class="typeIdentifier">UnsafeMutableBufferPointer</span>&lt;<span class="typeIdentifier">T</span>>) <span class="keyword">throws</span>(<span class="typeIdentifier">E</span>) -> <span class="typeIdentifier">R</span>
        ) <span class="keyword">throws</span>(<span class="typeIdentifier">E</span>) -> <span class="typeIdentifier">R</span> <span class="keyword">where</span> <span class="typeIdentifier">E</span> : <span class="typeIdentifier">Error</span>, <span class="typeIdentifier">T</span> : ~Copyable, <span class="typeIdentifier">R</span> : ~Copyable</code></pre>
        """)
        
        // @attached(accessor) @attached(peer, names: prefixed(`$`)) macro TaskLocal()
        let macroDeclaration = makeRenderer(goal: .richness, pathsToReturn: symbolPaths).declaration([
            .swift:  [
                .init(kind: .attribute,  spelling: "@attached",    preciseIdentifier: nil),
                .init(kind: .text,       spelling: "(accessor) ",  preciseIdentifier: nil),
                .init(kind: .attribute,  spelling: "@attached",    preciseIdentifier: nil),
                .init(kind: .text,       spelling: "(peer, names: prefixed(`$`)) ", preciseIdentifier: nil),
                .init(kind: .keyword,    spelling: "macro",        preciseIdentifier: nil),
                .init(kind: .text,       spelling: " ",            preciseIdentifier: nil),
                .init(kind: .identifier, spelling: "TaskLocal",    preciseIdentifier: nil),
                .init(kind: .text,       spelling: "()",           preciseIdentifier: nil),
            ]
        ])
        
        #expect(macroDeclaration.plainTextForTesting == """
        @attached(accessor) @attached(peer, names: prefixed(`$`))
        macro TaskLocal()
        """)
        macroDeclaration.assertMatches(prettyFormatted: true, expected: """
        <pre id="declaration"><code><span class="attribute">@attached</span>(accessor) <span class="attribute">@attached</span>(peer, names: prefixed(`$`))
        <span class="keyword">macro</span> TaskLocal()</code></pre>
        """)

        // @freestanding(declaration) macro warning(_ message: String)
        let macroDeclaration2 = makeRenderer(goal: .richness, pathsToReturn: symbolPaths).declaration([
            .swift:  [
                .init(kind: .attribute,         spelling: "@freestanding",  preciseIdentifier: nil),
                .init(kind: .text,              spelling: "(declaration) ", preciseIdentifier: nil),
                .init(kind: .keyword,           spelling: "macro",          preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",              preciseIdentifier: nil),
                .init(kind: .identifier,        spelling: "warning",        preciseIdentifier: nil),
                .init(kind: .text,              spelling: "(",              preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "_",              preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",              preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "message",        preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": ",             preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "String",         preciseIdentifier: "s:preciseIdentifierS"),
                .init(kind: .text,              spelling: ")",              preciseIdentifier: nil),
            ]
        ])
        
        #expect(macroDeclaration2.plainTextForTesting == """
        @freestanding(declaration)
        macro warning(_ message: String)
        """)
        macroDeclaration2.assertMatches(prettyFormatted: true, expected: """
        <pre id="declaration"><code><span class="attribute">@freestanding</span>(declaration)
        <span class="keyword">macro</span> warning(_ <span class="internalParameter">message</span>: <span class="typeIdentifier">String</span>)</code></pre>
        """)
        
        // func withUnsafeContinuation<T>(isolation: isolated (any Actor)?, _ fn: (UnsafeContinuation<T, Never>) -> Void) async -> sending T
        let functionDeclaration2 = makeRenderer(goal: .richness, pathsToReturn: symbolPaths).declaration([
            .swift:  [
                .init(kind: .keyword,           spelling: "func",                   preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",                      preciseIdentifier: nil),
                .init(kind: .identifier,        spelling: "withUnsafeContinuation", preciseIdentifier: nil),
                .init(kind: .text,              spelling: "<",                      preciseIdentifier: nil),
                .init(kind: .genericParameter,  spelling: "T",                      preciseIdentifier: nil),
                .init(kind: .text,              spelling: ">(",                     preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "isolation",              preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": ",                     preciseIdentifier: nil),
                .init(kind: .keyword,           spelling: "isolated",               preciseIdentifier: nil),
                .init(kind: .text,              spelling: " (any ",                 preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Actor",                  preciseIdentifier: "s:ScA"),
                .init(kind: .text,              spelling: ")?, ",                   preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "_",                      preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",                      preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "fn",                     preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": (",                    preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "UnsafeContinuation",     preciseIdentifier: "s:Scc"),
                .init(kind: .text,              spelling: "<",                      preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "T",                      preciseIdentifier: nil),
                .init(kind: .text,              spelling: ", ",                     preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Never",                  preciseIdentifier: "s:s5NeverO"),
                .init(kind: .text,              spelling: ">) -> ",                 preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Void",                   preciseIdentifier: "s:s4Voida"),
                .init(kind: .text,              spelling: ") ",                     preciseIdentifier: nil),
                .init(kind: .keyword,           spelling: "async",                  preciseIdentifier: nil),
                .init(kind: .text,              spelling: " -> sending ",           preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "T",                      preciseIdentifier: nil),
            ]
        ])
        
        #expect(functionDeclaration2.plainTextForTesting == """
        func withUnsafeContinuation<T>(
            isolation: isolated (any Actor)?,
            _ fn: (UnsafeContinuation<T, Never>) -> Void
        ) async -> sending T
        """)
        functionDeclaration2.assertMatches(prettyFormatted: true, expected: """
        <pre id="declaration"><code><span class="keyword">func</span> withUnsafeContinuation&lt;T>(
            isolation: <span class="keyword">isolated</span> (any <span class="typeIdentifier">Actor</span>)?,
            _ <span class="internalParameter">fn</span>: (<span class="typeIdentifier">UnsafeContinuation</span>&lt;<span class="typeIdentifier">T</span>, <span class="typeIdentifier">Never</span>>) -> <span class="typeIdentifier">Void</span>
        ) <span class="keyword">async</span> -> sending <span class="typeIdentifier">T</span></code></pre>
        """)
        
        let functionDeclaration3 = makeRenderer(goal: .richness, pathsToReturn: symbolPaths).declaration([
            .swift:  [
                .init(kind: .keyword,           spelling: "func",         preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",            preciseIdentifier: nil),
                .init(kind: .identifier,        spelling: "functionName", preciseIdentifier: nil),
                .init(kind: .text,              spelling: "(",            preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "first",        preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": (",          preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Bool",         preciseIdentifier: "s:Sb"),
                .init(kind: .text,              spelling: ", ",           preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Bool",         preciseIdentifier: "s:Sb"),
                .init(kind: .text,              spelling: "), ",          preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "second",       preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": ",           preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Result",       preciseIdentifier: "s:s6ResultO"),
                .init(kind: .text,              spelling: "<",            preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Int",          preciseIdentifier: "s:Si"),
                .init(kind: .text,              spelling: ", ",           preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Never",        preciseIdentifier: "s:s5NeverO"),
                .init(kind: .text,              spelling: ">, ",          preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "third",        preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": ",           preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "InlineArray",  preciseIdentifier: "s:s11InlineArrayV"),
                .init(kind: .text,              spelling: "<5, ",         preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Int",          preciseIdentifier: "s:Si"),
                .init(kind: .text,              spelling: ">)",           preciseIdentifier: nil),
            ]
        ])
        
        #expect(functionDeclaration3.plainTextForTesting == """
        func functionName(
            first: (Bool, Bool),
            second: Result<Int, Never>,
            third: InlineArray<5, Int>
        )
        """)
        functionDeclaration3.assertMatches(prettyFormatted: true, expected: """
        <pre id="declaration"><code><span class="keyword">func</span> functionName(
            first: (<span class="typeIdentifier">Bool</span>, <span class="typeIdentifier">Bool</span>),
            second: <span class="typeIdentifier">Result</span>&lt;<span class="typeIdentifier">Int</span>, <span class="typeIdentifier">Never</span>>,
            third: <span class="typeIdentifier">InlineArray</span>&lt;5, <span class="typeIdentifier">Int</span>>
        )</code></pre>
        """)
        
        let functionDeclaration4 = makeRenderer(goal: .richness, pathsToReturn: symbolPaths).declaration([
            .swift:  [
                .init(kind: .keyword,           spelling: "func",        preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",           preciseIdentifier: nil),
                .init(kind: .identifier,        spelling: "doSomething", preciseIdentifier: nil),
                .init(kind: .text,              spelling: "(",           preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "first",       preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": (",         preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Int",         preciseIdentifier: "s:Si"),
                .init(kind: .text,              spelling: ") -> (), ",   preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "second",      preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": (",         preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "String",      preciseIdentifier: "s:SS"),
                .init(kind: .text,              spelling: ", ",          preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Bool",        preciseIdentifier: "s:Sb"),
                .init(kind: .text,              spelling: ") -> ",       preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Int",         preciseIdentifier: "s:Si"),
                .init(kind: .text,              spelling: ", ",          preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "third",       preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": () -> (",   preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Double",      preciseIdentifier: "s:Sd"),
                .init(kind: .text,              spelling: ", ",          preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Bool",        preciseIdentifier: "s:Sb"),
                .init(kind: .text,              spelling: ")) -> ",      preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "String",      preciseIdentifier: "s:SS"),
            ]
        ])
        
        #expect(functionDeclaration4.plainTextForTesting == """
        func doSomething(
            first: (Int) -> (),
            second: (String, Bool) -> Int,
            third: () -> (Double, Bool)
        ) -> String
        """)
        functionDeclaration4.assertMatches(prettyFormatted: true, expected: """
        <pre id="declaration"><code><span class="keyword">func</span> doSomething(
            first: (<span class="typeIdentifier">Int</span>) -> (),
            second: (<span class="typeIdentifier">String</span>, <span class="typeIdentifier">Bool</span>) -> <span class="typeIdentifier">Int</span>,
            third: () -> (<span class="typeIdentifier">Double</span>, <span class="typeIdentifier">Bool</span>)
        ) -> <span class="typeIdentifier">String</span></code></pre>
        """)
    }
        
    @Test
    func makesLinksForAttributesWithPreciseIDsInDeclarations() {
        let symbolPaths = [
            "s:12RegexBuilder0a9ComponentB0O":                   "documentation/RegexBuilder/RegexComponentBuilder/".lowercased(),
            "s:17_StringProcessing14RegexComponentP0C6OutputQa": "documentation/RegexBuilder/RegexComponent/RegexOutput/".lowercased(),
            "s:17_StringProcessing14RegexComponentP":            "documentation/RegexBuilder/RegexComponent/".lowercased(),
        ]
        // init<R>(@RegexComponentBuilder _ component: () -> R) where Output == R.RegexOutput, R : RegexComponent
        let initDeclaration = makeRenderer(goal: .richness, pathsToReturn: symbolPaths).declaration([
            .swift:  [
                .init(kind: .keyword,           spelling: "init",                  preciseIdentifier: nil),
                .init(kind: .text,              spelling: "<",                     preciseIdentifier: nil),
                .init(kind: .genericParameter,  spelling: "R",                     preciseIdentifier: nil),
                .init(kind: .text,              spelling: ">(",                    preciseIdentifier: nil),
                .init(kind: .attribute,         spelling: "@",                     preciseIdentifier: nil),
                .init(kind: .attribute,         spelling: "RegexComponentBuilder", preciseIdentifier: "s:12RegexBuilder0a9ComponentB0O"),
                .init(kind: .text,              spelling: " ",                     preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "_",                     preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",                     preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "component",             preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": () -> ",              preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "R",                     preciseIdentifier: nil),
                .init(kind: .text,              spelling: ") ",                    preciseIdentifier: nil),
                .init(kind: .keyword,           spelling: "where",                 preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",                     preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "Output",                preciseIdentifier: nil),
                .init(kind: .text,              spelling: " == ",                  preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "R",                     preciseIdentifier: nil),
                .init(kind: .text,              spelling: ".",                     preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "RegexOutput",           preciseIdentifier: "s:17_StringProcessing14RegexComponentP0C6OutputQa"),
                .init(kind: .text,              spelling: ", ",                    preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "R",                     preciseIdentifier: nil),
                .init(kind: .text,              spelling: " : ",                   preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "RegexComponent",        preciseIdentifier: "s:17_StringProcessing14RegexComponentP"),
            ]
        ])
        
        #expect(initDeclaration.plainTextForTesting == """
        init<R>(@RegexComponentBuilder _ component: () -> R) where Output == R.RegexOutput, R : RegexComponent
        """)
        initDeclaration.assertMatches(prettyFormatted: true, expected: """
        <pre id="declaration"><code><span class="keyword">init</span>&lt;R>(<a class="attribute" href="../../../regexbuilder/regexcomponentbuilder/">@RegexComponentBuilder</a> _ <span class="internalParameter">component</span>: () -> <span class="typeIdentifier">R</span>) <span class="keyword">where</span> <span class="typeIdentifier">Output</span> == <span class="typeIdentifier">R</span>.<a class="typeIdentifier" href="../../../regexbuilder/regexcomponent/regexoutput/">RegexOutput</a>, <span class="typeIdentifier">R</span> : <a class="typeIdentifier" href="../../../regexbuilder/regexcomponent/">RegexComponent</a></code></pre>
        """)
    }
    
    @Test(arguments: RenderGoal.allCases)
    func prettyPrintsCDeclarations(goal: RenderGoal) {
        let symbolPaths = [
            "first-parameter-symbol-id":  "documentation/ModuleName/FirstParameterValue/".lowercased(),
            "second-parameter-symbol-id": "documentation/ModuleName/SecondParameterValue/".lowercased(),
            "third-parameter-symbol-id":  "documentation/ModuleName/ThirdParameterValue/".lowercased(),
            "return-value-symbol-id":     "documentation/ModuleName/ReturnValue/".lowercased(),
        ]
        
        let singleParameterFunction = makeRenderer(goal: goal, pathsToReturn: symbolPaths).declaration([
            .objectiveC: [
                .init(kind: .keyword,           spelling: "extern",              preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",                   preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "ReturnValue",         preciseIdentifier: "return-value-symbol-id"),
                .init(kind: .text,              spelling: " ",                   preciseIdentifier: nil),
                .init(kind: .identifier,        spelling: "functionName",        preciseIdentifier: nil),
                .init(kind: .text,              spelling: "(",                   preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "FirstParameterValue", preciseIdentifier: "first-parameter-symbol-id"),
                .init(kind: .text,              spelling: " ",                   preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "first",               preciseIdentifier: nil),
                .init(kind: .text,              spelling: ");",                  preciseIdentifier: nil),
            ]
        ])
        
        switch goal {
        case .richness:
            #expect(singleParameterFunction.childCountForTesting == 1)
            #expect(singleParameterFunction.childrenForTesting.first?.plainTextForTesting == """
            extern ReturnValue functionName(FirstParameterValue first);
            """)
            singleParameterFunction.assertMatches(prettyFormatted: true, expected: """
            <pre id="declaration"><code><span class="keyword">extern</span> <a class="typeIdentifier" href="../../returnvalue/">ReturnValue</a> functionName(<a class="typeIdentifier" href="../../firstparametervalue/">FirstParameterValue</a> <span class="internalParameter">first</span>);</code></pre>
            """)
            
        case .conciseness:
            singleParameterFunction.assertMatches(prettyFormatted: true, expected: """
            <pre><code>extern ReturnValue functionName(FirstParameterValue first);</code></pre>
            """)
        }
        
        let multiParameterFunction = makeRenderer(goal: goal, pathsToReturn: symbolPaths).declaration([
            .objectiveC: [
                .init(kind: .keyword,           spelling: "extern",               preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",                    preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "ReturnValue",          preciseIdentifier: "return-value-symbol-id"),
                .init(kind: .text,              spelling: " ",                    preciseIdentifier: nil),
                .init(kind: .identifier,        spelling: "functionName",         preciseIdentifier: nil),
                .init(kind: .text,              spelling: "(",                    preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "FirstParameterValue",  preciseIdentifier: "first-parameter-symbol-id"),
                .init(kind: .text,              spelling: " ",                    preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "first",                preciseIdentifier: nil),
                .init(kind: .text,              spelling: ", ",                   preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "SecondParameterValue", preciseIdentifier: "second-parameter-symbol-id"),
                .init(kind: .text,              spelling: " ",                    preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "second",               preciseIdentifier: nil),
                .init(kind: .text,              spelling: ", ",                   preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "ThirdParameterValue",  preciseIdentifier: "third-parameter-symbol-id"),
                .init(kind: .text,              spelling: " ",                    preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "third",                preciseIdentifier: nil),
                .init(kind: .text,              spelling: ");",                   preciseIdentifier: nil),
            ]
        ])
        
        switch goal {
        case .richness:
            #expect(multiParameterFunction.childCountForTesting == 1)
            #expect(multiParameterFunction.childrenForTesting.first?.plainTextForTesting == """
            extern ReturnValue functionName(
                FirstParameterValue first,
                SecondParameterValue second,
                ThirdParameterValue third
            );
            """)
            multiParameterFunction.assertMatches(prettyFormatted: true, expected: """
            <pre id="declaration"><code><span class="keyword">extern</span> <a class="typeIdentifier" href="../../returnvalue/">ReturnValue</a> functionName(
                <a class="typeIdentifier" href="../../firstparametervalue/">FirstParameterValue</a> <span class="internalParameter">first</span>,
                <a class="typeIdentifier" href="../../secondparametervalue/">SecondParameterValue</a> <span class="internalParameter">second</span>,
                <a class="typeIdentifier" href="../../thirdparametervalue/">ThirdParameterValue</a> <span class="internalParameter">third</span>
            );</code></pre>
            """)
            
        case .conciseness:
            multiParameterFunction.assertMatches(prettyFormatted: true, expected: """
            <pre><code>extern ReturnValue functionName(FirstParameterValue first, SecondParameterValue second, ThirdParameterValue third);</code></pre>
            """)
        }
        
        let blockParameterFunction = makeRenderer(goal: goal, pathsToReturn: symbolPaths).declaration([
            .objectiveC: [
                .init(kind: .keyword,           spelling: "extern",       preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",            preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "ReturnValue",  preciseIdentifier: "return-value-symbol-id"),
                .init(kind: .text,              spelling: " ",            preciseIdentifier: nil),
                .init(kind: .identifier,        spelling: "functionName", preciseIdentifier: nil),
                .init(kind: .text,              spelling: "(",            preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "void",         preciseIdentifier: "c:v"),
                .init(kind: .text,              spelling: " *",           preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "info",         preciseIdentifier: nil),
                .init(kind: .text,              spelling: ", ",           preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "size_t",       preciseIdentifier: "c:@T@size_t"),
                .init(kind: .text,              spelling: " ",            preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "size",         preciseIdentifier: nil),
                .init(kind: .text,              spelling: ", ",           preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "void",         preciseIdentifier: "c:v"),
                .init(kind: .text,              spelling: " * (^",        preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "lockPointer",  preciseIdentifier: nil),
                .init(kind: .text,              spelling: ")(",           preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "void",         preciseIdentifier: "c:v"),
                .init(kind: .text,              spelling: " *",           preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "info",         preciseIdentifier: nil),
                .init(kind: .text,              spelling: "), ",          preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "void",         preciseIdentifier: "c:v"),
                .init(kind: .text,              spelling: " (^",          preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "unlockPointer",preciseIdentifier: nil),
                .init(kind: .text,              spelling: ")(",           preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "void",         preciseIdentifier: "c:v"),
                .init(kind: .text,              spelling: " *",           preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "info",         preciseIdentifier: nil),
                .init(kind: .text,              spelling: ", ",           preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "void",         preciseIdentifier: "c:v"),
                .init(kind: .text,              spelling: " *",           preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "pointer",      preciseIdentifier: nil),
                .init(kind: .text,              spelling: "), ",          preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "void",         preciseIdentifier: "c:v"),
                .init(kind: .text,              spelling: " (^",          preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "releaseInfo",  preciseIdentifier: nil),
                .init(kind: .text,              spelling: ")(",           preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "void",         preciseIdentifier: "c:v"),
                .init(kind: .text,              spelling: " *",           preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "info",         preciseIdentifier: nil),
                .init(kind: .text,              spelling: "));",          preciseIdentifier: nil),
            ]
        ])
        
        switch goal {
        case .richness:
            #expect(blockParameterFunction.childCountForTesting == 1)
            #expect(blockParameterFunction.childrenForTesting.first?.plainTextForTesting == """
            extern ReturnValue functionName(
                void *info,
                size_t size,
                void * (^lockPointer)(void *info),
                void (^unlockPointer)(void *info, void *pointer),
                void (^releaseInfo)(void *info)
            );
            """)
            blockParameterFunction.assertMatches(prettyFormatted: true, expected: """
            <pre id="declaration"><code><span class="keyword">extern</span> <a class="typeIdentifier" href="../../returnvalue/">ReturnValue</a> functionName(
                <span class="typeIdentifier">void</span> *<span class="internalParameter">info</span>,
                <span class="typeIdentifier">size_t</span> <span class="internalParameter">size</span>,
                <span class="typeIdentifier">void</span> * (^<span class="internalParameter">lockPointer</span>)(<span class="typeIdentifier">void</span> *<span class="internalParameter">info</span>),
                <span class="typeIdentifier">void</span> (^<span class="internalParameter">unlockPointer</span>)(<span class="typeIdentifier">void</span> *<span class="internalParameter">info</span>, <span class="typeIdentifier">void</span> *<span class="internalParameter">pointer</span>),
                <span class="typeIdentifier">void</span> (^<span class="internalParameter">releaseInfo</span>)(<span class="typeIdentifier">void</span> *<span class="internalParameter">info</span>)
            );</code></pre>
            """)
            
        case .conciseness:
            blockParameterFunction.assertMatches(prettyFormatted: true, expected: """
            <pre><code>extern ReturnValue functionName(void *info, size_t size, void * (^lockPointer)(void *info), void (^unlockPointer)(void *info, void *pointer), void (^releaseInfo)(void *info));</code></pre>
            """)
        }
    }
    
    @Test(arguments: RenderGoal.allCases)
    func renderingLanguageSpecificDeclarations(goal: RenderGoal) {
        let symbolPaths = [
            "first-parameter-symbol-id":  "documentation/ModuleName/FirstParameterValue/".lowercased(),
            "second-parameter-symbol-id": "documentation/ModuleName/SecondParameterValue/".lowercased(),
            "return-value-symbol-id":     "documentation/ModuleName/ReturnValue/".lowercased(),
            "error-parameter-symbol-id":  "documentation/Foundation/NSError/".lowercased(),
        ]
        
        let declaration = makeRenderer(goal: goal, pathsToReturn: symbolPaths).declaration([
            .swift:  [
                .init(kind: .keyword,           spelling: "func",        preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",           preciseIdentifier: nil),
                .init(kind: .identifier,        spelling: "doSomething", preciseIdentifier: nil),
                .init(kind: .text,              spelling: "(",           preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "with",        preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",           preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "first",       preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": ",          preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "FirstParameterValue", preciseIdentifier: "first-parameter-symbol-id"),
                .init(kind: .text,              spelling: ", ",          preciseIdentifier: nil),
                .init(kind: .externalParameter, spelling: "and",         preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",           preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "second",      preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": ",          preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "SecondParameterValue", preciseIdentifier: "second-parameter-symbol-id"),
                .init(kind: .text,              spelling: ") ",          preciseIdentifier: nil),
                .init(kind: .keyword,           spelling: "throws",      preciseIdentifier: nil),
                .init(kind: .text,              spelling: " -> ",        preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "ReturnValue", preciseIdentifier: "return-value-symbol-id"),
            ],
            
            .objectiveC:  [
                .init(kind: .text,              spelling: "- (",         preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "ReturnValue", preciseIdentifier: "return-value-symbol-id"),
                .init(kind: .text,              spelling: ") ",          preciseIdentifier: nil),
                .init(kind: .identifier,        spelling: "doSomethingWithFirst", preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": (",         preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "FirstParameterValue", preciseIdentifier: "first-parameter-symbol-id"),
                .init(kind: .text,              spelling: ") ",          preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "first",       preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",           preciseIdentifier: nil),
                .init(kind: .identifier,        spelling: "andSecond",   preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": (",         preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "SecondParameterValue", preciseIdentifier: "second-parameter-symbol-id"),
                .init(kind: .text,              spelling: ") ",          preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "second",      preciseIdentifier: nil),
                .init(kind: .text,              spelling: " ",           preciseIdentifier: nil),
                .init(kind: .identifier,        spelling: "error",       preciseIdentifier: nil),
                .init(kind: .text,              spelling: ": (",         preciseIdentifier: nil),
                .init(kind: .typeIdentifier,    spelling: "NSError",     preciseIdentifier: "error-parameter-symbol-id"),
                .init(kind: .text,              spelling: " **) ",       preciseIdentifier: nil),
                .init(kind: .internalParameter, spelling: "error",       preciseIdentifier: nil),
                .init(kind: .text,              spelling: ";",           preciseIdentifier: nil),
            ]
        ])
        switch goal {
        case .richness:
            #expect(declaration.childCountForTesting == 2)
            #expect(declaration.childrenForTesting.first?.plainTextForTesting == """
            func doSomething(
                with first: FirstParameterValue,
                and second: SecondParameterValue
            ) throws -> ReturnValue
            """)
            #expect(declaration.childrenForTesting.last?.plainTextForTesting == """
            - (ReturnValue) doSomethingWithFirst: (FirstParameterValue) first
                                       andSecond: (SecondParameterValue) second
                                           error: (NSError **) error;
            """)
            declaration.assertMatches(prettyFormatted: true, expected: """
            <pre id="declaration"><code class="swift-only"><span class="keyword">func</span> doSomething(
                with <span class="internalParameter">first</span>: <a class="typeIdentifier" href="../../firstparametervalue/">FirstParameterValue</a>,
                and <span class="internalParameter">second</span>: <a class="typeIdentifier" href="../../secondparametervalue/">SecondParameterValue</a>
            ) <span class="keyword">throws</span> -> <a class="typeIdentifier" href="../../returnvalue/">ReturnValue</a></code><code class="occ-only">- (<a class="typeIdentifier" href="../../returnvalue/">ReturnValue</a>) doSomethingWithFirst: (<a class="typeIdentifier" href="../../firstparametervalue/">FirstParameterValue</a>) <span class="internalParameter">first</span>
                                       andSecond: (<a class="typeIdentifier" href="../../secondparametervalue/">SecondParameterValue</a>) <span class="internalParameter">second</span>
                                           error: (<a class="typeIdentifier" href="../../../foundation/nserror/">NSError</a> **) <span class="internalParameter">error</span>;</code></pre>
            """)
            
        case .conciseness:
            declaration.assertMatches(prettyFormatted: true, expected: """
            <pre><code>func doSomething(with first: FirstParameterValue, and second: SecondParameterValue) throws -> ReturnValue</code></pre>
            """)
        }
    }
    
    @Test(arguments: RenderGoal.allCases, ["Topics", "See Also"])
    func renderingSingleLanguageGroupedSectionsWithMultiLanguageLinks(goal: RenderGoal, expectedGroupTitle: String) {
        let elements = [
            LinkedElement(
                path: "documentation/ModuleName/SomeClass/".lowercased(),
                names: .languageSpecificSymbol([
                    .swift:      "SomeClass",
                    .objectiveC: "TLASomeClass",
                ]),
                subheadings: .languageSpecificSymbol([
                    .swift: [
                        .init(text: "class ",    kind: .decorator),
                        .init(text: "SomeClass", kind: .identifier),
                    ],
                    .objectiveC: [
                        .init(text: "@interface ",  kind: .decorator),
                        .init(text: "TLASomeClass", kind: .identifier),
                    ],
                ]),
                abstract: parseMarkup(string: "Some _formatted_ description of this class").first as? Paragraph
            ),
            LinkedElement(
                path: "documentation/ModuleName/SomeArticle/".lowercased(),
                names: .single(.conceptual("Some Article")),
                subheadings: .single(.conceptual("Some Article")),
                abstract: parseMarkup(string: "Some **formatted** description of this _article_.").first as? Paragraph,
                icon: .article
            ),
            LinkedElement(
                path: "documentation/ModuleName/SomeClass/someMethod(with:and:)/".lowercased(),
                names: .languageSpecificSymbol([
                    .swift:      "someMethod(with:and:)",
                    .objectiveC: "someMethodWithFirst:andSecond:",
                ]),
                subheadings: .languageSpecificSymbol([
                    .swift: [
                        .init(text: "func ",      kind: .decorator),
                        .init(text: "someMethod", kind: .identifier),
                        .init(text: "(",          kind: .decorator),
                        .init(text: "with",       kind: .identifier),
                        .init(text: ": Int, ",    kind: .decorator),
                        .init(text: "and",        kind: .identifier),
                        .init(text: ": String)",  kind: .decorator),
                    ],
                    .objectiveC: [
                        .init(text: "- ", kind: .decorator),
                        .init(text: "someMethodWithFirst:andSecond:", kind: .identifier),
                    ],
                ]),
                abstract: nil
            ),
        ]
        
        var renderer = makeRenderer(goal: goal, elementsToReturn: elements)
        let expectedSectionID = expectedGroupTitle.replacingOccurrences(of: " ", with: "-")
        let groupedSection = renderer.groupedSection(named: expectedGroupTitle, groups: [
            .swift: [
                .init(title: "Group title", content: parseMarkup(string: "Some description of this group"), references: [
                    "documentation/ModuleName/SomeClass/".lowercased(),
                    "documentation/ModuleName/SomeArticle/".lowercased(),
                    "documentation/ModuleName/SomeClass/someMethod(with:and:)/".lowercased(),
                ])
            ]
        ])
        
        switch goal {
        case .richness:
            groupedSection.assertMatches(prettyFormatted: true, expected: """
            <section id="\(expectedSectionID)">
              <h2>
                <a href="#\(expectedSectionID)">\(expectedGroupTitle)</a>
              </h2>
              <h3 id="Group-title">
                <a href="#Group-title">Group title</a>
              </h3>
              <p>Some description of this group</p>
              <ul>
                <li>
                  <a href="../../someclass/">
                    <code class="swift-only">
                      class <b>
                        Some<wbr>Class
                      </b>
                    </code>
                    <code class="occ-only">
                      @interface <b>
                        TLASome<wbr>Class
                      </b>
                    </code>
                  </a>
                  <p>
                    Some <em>formatted</em> description of this class
                  </p>
                </li>
                <li>
                  <a href="../../somearticle/">
                    <p class="article">
                      Some Article
                    </p>
                  </a>
                  <p>
                    Some <strong>formatted</strong> description of this <em>article</em>.
                  </p>
                </li>
                <li>
                  <a href="../../someclass/somemethod(with:and:)/">
                    <code class="swift-only">
                      func <b>
                        some<wbr>Method
                      </b>(<b>with</b>: Int, <b>and</b>: String)
                    </code>
                    <code class="occ-only">
                      - <b>
                        some<wbr>Method<wbr>With<wbr>First:<wbr>and<wbr>Second:
                      </b>
                    </code>
                  </a>
                </li>
              </ul>
            </section>
            """)
        case .conciseness:
            groupedSection.assertMatches(prettyFormatted: true, expected: """
            <h2>\(expectedGroupTitle)</h2>
            <h3>Group title</h3>
            <p>Some description of this group</p>
            <ul>
              <li>
                <a href="../../someclass/">
                  <code>class SomeClass</code>
                </a>
                <p>
                  Some <em>formatted</em> description of this class
                </p>
              </li>
              <li>
                <a href="../../somearticle/">
                  <p>Some Article</p>
                </a>
                <p>
                  Some <strong>formatted</strong> description of this <em>article</em>.
                </p>
              </li>
              <li>
                <a href="../../someclass/somemethod(with:and:)/">
                  <code>func someMethod(with: Int, and: String)</code>
                </a>
              </li>
            </ul>
            """)
        }
    }
    
    @Test(arguments: RenderGoal.allCases)
    func renderingRelationshipsWithConditionalConformance(goal: RenderGoal) throws {
        let equatablePath = "documentation/Swift/Equatable/".lowercased()
        let hashablePath  = "documentation/Swift/Hashable/".lowercased()
        let sendablePath  = "documentation/Swift/Sendable/".lowercased()

        let elements = [equatablePath: "Equatable", hashablePath: "Hashable", sendablePath: "Sendable"].map { path, name in
            LinkedElement(
                path: path,
                names: .single(.symbol(name)),
                subheadings: .single(.symbol([
                    .init(text: "protocol ", kind: .decorator),
                    .init(text: name, kind: .identifier),
                ])),
                abstract: nil
            )
        }

        let options = ConditionalConformance.ConstraintRenderOptions(isLeaf: false, parentName: nil, selfName: "Something")

        // All constraints on the same type and relationship are folded into a single clause.
        let singleConstraint = try #require(ConditionalConformance(
            conformanceConstraints: [.init(kind: .conformance, leftTypeName: "Element", rightTypeName: "Equatable")],
            availabilityConstraints: nil,
            options: options
        ))
        // Constraints on different types are rendered as a list.
        let multipleConstraints = try #require(ConditionalConformance(
            conformanceConstraints: [
                .init(kind: .conformance, leftTypeName: "Element", rightTypeName: "Hashable"),
                .init(kind: .sameType,    leftTypeName: "Key",     rightTypeName: "Int"),
            ],
            availabilityConstraints: nil,
            options: options
        ))

        var renderer = makeRenderer(goal: goal, elementsToReturn: elements)
        let section = renderer.groupedListSection(named: "Relationships", groups: [
            .swift: [
                .init(title: "Conforms To", references: [(equatablePath, singleConstraint), (hashablePath, multipleConstraints), (sendablePath, nil)])
            ]
        ])

        // The conditional constraints are rendered after the link (and are not part of it) for the symbols that have them.
        switch goal {
        case .richness:
            section.assertMatches(prettyFormatted: true, expected: """
            <section id="Relationships">
              <h2>
                <a href="#Relationships">Relationships</a>
              </h2>
              <h3 id="Conforms-To">
                <a href="#Conforms-To">Conforms To</a>
              </h3>
              <ul>
                <li>
                  <a href="../../../swift/equatable/">
                    <code>Equatable</code>
                  </a>
                  <p>
                    <small>
                      Conforms when <code>Element</code> conforms to <code>Equatable</code>.
                    </small>
                  </p>
                </li>
                <li>
                  <a href="../../../swift/hashable/">
                    <code>Hashable</code>
                  </a>
                  <p>
                    <small>
                      Conforms when <code>Element</code> conforms to <code>Hashable</code> and <code>Key</code> is <code>Int</code>.
                    </small>
                  </p>
                </li>
                <li>
                  <a href="../../../swift/sendable/">
                    <code>Sendable</code>
                  </a>
                </li>
              </ul>
            </section>
            """)
        case .conciseness:
            section.assertMatches(prettyFormatted: true, expected: """
            <h2>Relationships</h2>
            <h3>Conforms To</h3>
            <ul>
              <li>
                <a href="../../../swift/equatable/">
                  <code>Equatable</code>
                </a>
                <p>
                  <small>
                    Conforms when <code>Element</code> conforms to <code>Equatable</code>.
                  </small>
                </p>
              </li>
              <li>
                <a href="../../../swift/hashable/">
                  <code>Hashable</code>
                </a>
                <p>
                  <small>
                    Conforms when <code>Element</code> conforms to <code>Hashable</code> and <code>Key</code> is <code>Int</code>.
                  </small>
                </p>
              </li>
              <li>
                <a href="../../../swift/sendable/">
                  <code>Sendable</code>
                </a>
              </li>
            </ul>
            """)
        }
    }

    @Test(arguments: RenderGoal.allCases)
    func testEmptyDiscussionSection(goal: RenderGoal) {
        var renderer = makeRenderer(goal: goal)
        let discussion = renderer.discussion([], fallbackSectionName: "Fallback")
        #expect(discussion.isEmpty)
    }
    
    @Test(arguments: RenderGoal.allCases)
    func testDiscussionSectionWithoutHeading(goal: RenderGoal) {
        var renderer = makeRenderer(goal: goal)
        let discussion = renderer.discussion(parseMarkup(string: """
        First paragraph
        
        Second paragraph
        """), fallbackSectionName: "Fallback")
        
        let commonHTML = """
        <p>First paragraph</p>
        <p>Second paragraph</p>
        """
        
        switch goal {
        case .richness:
            discussion.assertMatches(prettyFormatted: true, expected: """
            <section id="Fallback">
              <h2>
                <a href="#Fallback">Fallback</a>
              </h2>
            \(commonHTML.indenting(depth: 1))
            </section>
            """)
        case .conciseness:
            discussion.assertMatches(prettyFormatted: true, expected: """
            <h2>Fallback</h2>
            \(commonHTML)
            """)
        }
    }
    
    @Test(arguments: RenderGoal.allCases)
    func testDiscussionSectionWithHeading(goal: RenderGoal) {
        var renderer = makeRenderer(goal: goal)
        let discussion = renderer.discussion(parseMarkup(string: """
        ## Some Heading
        
        First paragraph
        
        Second paragraph
        """), fallbackSectionName: "Fallback")
        
        let commonHTML = """
        <p>First paragraph</p>
        <p>Second paragraph</p>
        """
        
        switch goal {
        case .richness:
            discussion.assertMatches(prettyFormatted: true, expected: """
            <section id="Some-Heading">
              <h2>
                <a href="#Some-Heading">Some Heading</a>
              </h2>
            \(commonHTML.indenting(depth: 1))
            </section>
            """)
        case .conciseness:
            discussion.assertMatches(prettyFormatted: true, expected: """
            <h2>Some Heading</h2>
            \(commonHTML)
            """)
        }
    }
    
    @Test(arguments: RenderGoal.allCases)
    func rendersRequirementLabelsInGroupedSections(goal: RenderGoal) {
        func element(_ name: String, requirementLabel: [HTMLNode]?) -> LinkedElement {
            LinkedElement(
                path: "documentation/ModuleName/SomeProtocol/\(name)()/".lowercased(),
                names: .single(.symbol("\(name)()")),
                subheadings: .single(.symbol([.init(text: "\(name)()", kind: .identifier)])),
                abstract: nil,
                requirementLabel: requirementLabel
            )
        }

        var renderer = makeRenderer(goal: goal, elementsToReturn: [
            element("a", requirementLabel: nil),
            element("b", requirementLabel: [strong(contents: [.text("Required")])]),
            element("c", requirementLabel: [strong(contents: [.text("Required")]), .text(" Default implementations provided.")]),
        ])
        let groupedSection = renderer.groupedSection(named: "Topics", groups: [
            .swift: [
                .init(title: nil, content: [], references: [
                    "documentation/ModuleName/SomeProtocol/a()/".lowercased(),
                    "documentation/ModuleName/SomeProtocol/b()/".lowercased(),
                    "documentation/ModuleName/SomeProtocol/c()/".lowercased(),
                ])
            ]
        ])

        switch goal {
        case .richness:
            groupedSection.assertMatches(prettyFormatted: true, expected: """
            <section id="Topics">
              <h2>
                <a href="#Topics">Topics</a>
              </h2>
              <ul>
                <li>
                  <a href="../../someprotocol/a()/">
                    <code>
                      <b>a()</b>
                    </code>
                  </a>
                </li>
                <li>
                  <a href="../../someprotocol/b()/">
                    <code>
                      <b>b()</b>
                    </code>
                  </a>
                  <p>
                    <small>
                      <strong>Required</strong>
                    </small>
                  </p>
                </li>
                <li>
                  <a href="../../someprotocol/c()/">
                    <code>
                      <b>c()</b>
                    </code>
                  </a>
                  <p>
                    <small>
                      <strong>Required</strong> Default implementations provided.
                    </small>
                  </p>
                </li>
              </ul>
            </section>
            """)
        case .conciseness:
            groupedSection.assertMatches(prettyFormatted: true, expected: """
            <h2>Topics</h2>
            <ul>
              <li>
                <a href="../../someprotocol/a()/">
                  <code>a()</code>
                </a>
              </li>
              <li>
                <a href="../../someprotocol/b()/">
                  <code>b()</code>
                </a>
                <p>
                  <small>
                    <strong>Required</strong>
                  </small>
                </p>
              </li>
              <li>
                <a href="../../someprotocol/c()/">
                  <code>c()</code>
                </a>
                <p>
                  <small>
                    <strong>Required</strong> Default implementations provided.
                  </small>
                </p>
              </li>
            </ul>
            """)
        }
    }

    // MARK: -
    
    private func makeRenderer(
        goal: RenderGoal,
        elementsToReturn: [LinkedElement] = [],
        pathsToReturn: [String: String] = [:],
        assetsToReturn: [String: LinkedAsset] = [:],
        fallbackLinkTextsToReturn: [String: String] = [:]
    ) -> MarkdownRenderer<some LinkProvider, some RenderableDirectiveParser> {
        let path = "documentation/ModuleName/Something/ThisPage/".lowercased()
        
        var elementsByURL = [
            path: LinkedElement(
                path: path,
                names: .single( .symbol("ThisPage") ),
                subheadings: .single( .symbol([
                    .init(text: "class ", kind: .decorator),
                    .init(text: "ThisPage", kind: .identifier),
                ])),
                abstract: nil
            )
        ]
        for element in elementsToReturn {
            elementsByURL[element.path] = element
        }
        
        return MarkdownRenderer(path: path, goal: goal, linkProvider: MultiValueLinkProvider(
            elementsToReturn: elementsByURL,
            pathsToReturn: pathsToReturn,
            assetsToReturn: assetsToReturn,
            fallbackLinkTextsToReturn: fallbackLinkTextsToReturn
        ), renderableDirectiveParser: SingleValueDirectiveParser(),
        defaultCodeListingLanguage: nil)
    }
    
    private func parseMarkup(string: String) -> [any Markup] {
        let document = Document(parsing: string, options: [.parseBlockDirectives, .parseSymbolLinks])
        return Array(document.children)
    }
}

struct MultiValueLinkProvider: LinkProvider {
    var elementsToReturn: [String: LinkedElement]
    func element(for path: String) -> LinkedElement? {
        elementsToReturn[path]
    }
    
    var pathsToReturn: [String: String]
    func pathForSymbolID(_ usr: String) -> String? {
        pathsToReturn[usr]
    }
    
    var assetsToReturn: [String: LinkedAsset]
    func assetNamed(_ assetName: String) -> LinkedAsset? {
        assetsToReturn[assetName]
    }
    
    var fallbackLinkTextsToReturn: [String: String]
    func fallbackLinkText(linkString: String) -> String {
        fallbackLinkTextsToReturn[linkString] ?? linkString
    }
}

extension RenderGoal: CaseIterable {
    static var allCases: [RenderGoal] {
        [.richness, .conciseness]
    }
}

private extension HTMLNode {
    var plainTextForTesting: String {
        var result = ""
        for child in self.childrenForTesting {
            switch child._storage {
                case .text(let text): result.append(text)
                case .element:        result.append(child.plainTextForTesting)
                case .voidElement:    continue
                
                case .verbatimCustomHeaderOrFooter(let text): result.append(text)
            }
        }
        return result
    }
    
    var childrenForTesting: [HTMLNode] {
        switch _storage {
            case .element(_, _, let contents): contents
            case .text, .voidElement:          []
            
            case .verbatimCustomHeaderOrFooter: []
        }
    }
    
    var childCountForTesting: Int {
        childrenForTesting.count
    }
}

private extension String {
    func indenting(depth: Int) -> String {
        let indentation = String(repeating: "  ", count: depth)
        return indentation + replacingOccurrences(of: "\n", with: "\n" + indentation)
    }
}
