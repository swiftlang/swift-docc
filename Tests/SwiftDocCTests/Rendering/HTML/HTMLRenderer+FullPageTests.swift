/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Testing
import DocCHTML
@testable import SwiftDocC
import DocCTestUtilities
import DocCCommon

struct HTMLRenderFullPageTests {
    private let reference = ResolvedTopicReference(bundleID: "com.example", path: "/documentation/ModuleName/SomePage/someMethod(with:and:)", fragment: nil, sourceLanguage: .swift)
    
    @Test
    func includesMainContentInFullPage() async throws {
        let mainContent = article(contents: [
            p(contents: [
                .text("Some documentation")
            ])
        ])
        
        let fullPage = HTMLRenderer.makeFullPage(
            pageInfo: .init(
                content: mainContent,
                metadata: .init(title: "Some title", plainDescription: "Some description"),
                codeBlockLanguages: []
            ),
            for: reference,
            hasFaviconICO: true,
            hasFaviconSVG: true
        )
        
        assert(fullPage, matches: """
        <!DOCTYPE html>
        <html lang="en-US">
          <head>
            <meta charset="utf-8">
            <meta content="width=device-width,initial-scale=1,viewport-fit=cover" name="viewport">
            <link href="../../../../favicon.ico" rel="icon">
            <link href="../../../../favicon.svg" rel="mask-icon" color="#333333">
            <link href="../../../../reference.css" rel="stylesheet">
            <title>Some title</title>
            <script src="../../../../navigator.js" defer></script>
            <meta content="Some description" name="description">
          </head>
          <body>
            <header>
              <h2>Documentation</h2>
              <span>Language: Swift</span>
            </header>
            <div class="full-width-container">
              <main>
                <article>
                  <p>Some documentation</p>
                </article>
              </main>
            </div>
            <footer>
              <fieldset role="radiogroup">
                <legend>Select a color scheme preference</legend>
                <label>
                  <input name="color-scheme" type="radio" value="light">
                  Light
                </label>
                <label>
                  <input name="color-scheme" type="radio" value="dark">
                  Dark
                </label>
                <label>
                  <input checked name="color-scheme" type="radio" value="auto">
                  Auto
                </label>
              </fieldset>
            </footer>
          </body>
        </html>
        """)
    }
    
    @Test
    func includesSyntaxHighlightScriptWhenCodeBlockLanguagesIsNotEmpty() async throws {
        let mainContent = article(contents: [
            pre(contents: [
                code(attributes: [.class("swift")], contents: [
                    .text("func doSomething()")
                ])
            ])
        ])
        
        let fullPage = HTMLRenderer.makeFullPage(
            pageInfo: .init(
                content: mainContent,
                metadata: .init(title: "Some title", plainDescription: nil),
                codeBlockLanguages: [.swift]
            ),
            for: reference,
            hasFaviconICO: false,
            hasFaviconSVG: false
        )
        
        assert(fullPage, matches: """
        <!DOCTYPE html>
        <html lang="en-US">
          <head>
            <meta charset="utf-8">
            <meta content="width=device-width,initial-scale=1,viewport-fit=cover" name="viewport">
            <link href="../../../../reference.css" rel="stylesheet">
            <title>Some title</title>
            <script src="../../../../navigator.js" defer></script>
            <script src="../../../../highlight.mjs" type="module" async></script>
          </head>
          <body>
            <header>
              <h2>Documentation</h2>
              <span>Language: Swift</span>
            </header>
            <div class="full-width-container">
              <main>
                <article>
                  <pre><code class="swift">func doSomething()</code></pre>
                </article>
              </main>
            </div>
            <footer>
              <fieldset role="radiogroup">
                <legend>Select a color scheme preference</legend>
                <label>
                  <input name="color-scheme" type="radio" value="light">
                  Light
                </label>
                <label>
                  <input name="color-scheme" type="radio" value="dark">
                  Dark
                </label>
                <label>
                  <input checked name="color-scheme" type="radio" value="auto">
                  Auto
                </label>
              </fieldset>
            </footer>
          </body>
        </html>
        """)
    }
    
    @Test
    func includesCustomHeaderAndFooterInFullPage() async throws {
        let customHeader = header {
            "A custom header"
        }
        let customFooter = footer {
            "A custom footer"
        }
        
        // Render the page a few times in parallel to verify that the custom header/footer nodes can be "reused".
        [1,2,3].concurrentPerform { _ in    
            let mainContent = article(contents: [
                p(contents: [
                    .text("Some documentation")
                ])
            ])
            
            let fullPage = HTMLRenderer.makeFullPage(
                pageInfo: .init(
                    content: mainContent,
                    metadata: .init(title: "Some title", plainDescription: nil),
                    codeBlockLanguages: []
                ),
                for: reference,
                customHeader: customHeader,
                customFooter: customFooter,
                hasFaviconICO: true,
                hasFaviconSVG: false
            )
            
            assert(fullPage, matches: """
            <!DOCTYPE html>
            <html lang="en-US">
              <head>
                <meta charset="utf-8">
                <meta content="width=device-width,initial-scale=1,viewport-fit=cover" name="viewport">
                <link href="../../../../favicon.ico" rel="icon">
                <link href="../../../../reference.css" rel="stylesheet">
                <title>Some title</title>
                <script src="../../../../navigator.js" defer></script>
              </head>
              <body>
                <header>A custom header</header>
                <header>
                  <h2>Documentation</h2>
                  <span>Language: Swift</span>
                </header>
                <div class="full-width-container">
                  <main>
                    <article>
                      <p>Some documentation</p>
                    </article>
                  </main>
                </div>
                <footer>
                  <fieldset role="radiogroup">
                    <legend>Select a color scheme preference</legend>
                    <label>
                      <input name="color-scheme" type="radio" value="light">
                      Light
                    </label>
                    <label>
                      <input name="color-scheme" type="radio" value="dark">
                      Dark
                    </label>
                    <label>
                      <input checked name="color-scheme" type="radio" value="auto">
                      Auto
                    </label>
                  </fieldset>
                </footer>
                <footer>A custom footer</footer>
              </body>
            </html>
            """)
        }
    }
    
    @Test(arguments: [true, false])
    func includesCustomScriptsEntryPointAtEndOfFullPageBody(includesCustomScripts: Bool) async throws {
        let fullPage = HTMLRenderer.makeFullPage(
            pageInfo: .init(
                content: article(contents: []),
                metadata: .init(title: "Some title", plainDescription: nil),
                codeBlockLanguages: []
            ),
            for: reference,
            hasFaviconICO: false,
            hasFaviconSVG: false,
            includesCustomScripts: includesCustomScripts
        )
        
        let formattedPage = String(decoding: HTMLFormatter.format(fullPage, options: .prettyPrint), as: UTF8.self)
        #expect(formattedPage.contains("""
            </footer>
            <script src="../../../../custom-scripts/custom.js" type="module"></script>
          </body>
        """) == includesCustomScripts)
        #expect(formattedPage.contains("custom-scripts") == includesCustomScripts)
    }
}

func assert(_ page: HTMLNode, matches expected: String, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(String(decoding: HTMLFormatter.format(page, options: .prettyPrint), as: UTF8.self) == expected, sourceLocation: sourceLocation)
}
