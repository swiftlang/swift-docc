/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

package import struct Foundation.URL
private import class Foundation.JSONDecoder
package import DocCHTML

package extension HTMLRenderer {
    /// Wraps the unique rendered documentation content and its metadata into a full-page document.
    ///
    /// - Parameters:
    ///   - pageInfo: The rendered documentation content and meta information for this page.
    ///   - reference: The reference that the content and metadata is associated with.
    ///   - customHeader: A custom HTML header that the renderer will include in the full-page output.
    ///   - customFooter: A custom HTML footer that the renderer will include in the full-page output.
    ///   - hasFaviconICO: A Boolean value indicating that the documentation has a "favicon.ico" file that the page should link to.
    ///   - hasFaviconSVG: A Boolean value indicating that the documentation has a "favicon.svg" file that the page should link to.
    ///   - customScripts: Custom scripts that the renderer will include, in order, in the full-page output.
    /// - Returns: A full-page static HTML document.
    static func makeFullPage(
        pageInfo: RenderedPageInfo,
        for reference: ResolvedTopicReference,
        customHeader: HTMLNode? = nil,
        customFooter: HTMLNode? = nil,
        hasFaviconICO: Bool,
        hasFaviconSVG: Bool,
        customScripts: [CustomScript] = []
    ) -> HTMLNode {
        // Use relative paths to shared assets like a style sheet or favicon.
        let pathPrefixToArchiveRoot = String(repeating: "../", count: reference.url.pathComponents.count - 1)
        
        // The full page body consists of 6 elements, in order;
        var bodyElements: [HTMLNode] = []
        // 1. An optional custom header
        if let customHeader {
            bodyElements.append(customHeader)
        }
        
        return html(.lang("en-US")) {
            head {
                meta(.charSet)
                meta(
                    .content("width=device-width,initial-scale=1,viewport-fit=cover"),
                    .name("viewport"),
                )
                if hasFaviconICO {
                    link(
                        .href("\(pathPrefixToArchiveRoot)favicon.ico"),
                        .rel(.icon),
                    )
                }
                if hasFaviconSVG {
                    link(
                        .href("\(pathPrefixToArchiveRoot)favicon.svg"),
                        .rel(.maskIcon),
                        .maskIconColor("#333333"),
                    )
                }
                link(
                    .href("\(pathPrefixToArchiveRoot)reference.css"),
                    .rel(.stylesheet),
                )
                title(text: pageInfo.metadata.title)
                // The navigator script adds a navigator sidebar to the page once the browser has parsed it.
                script(attributes: [.src("\(pathPrefixToArchiveRoot)\(StaticResources.navigatorScript.filename)"), .defer], contents: [])
                
                if let description = pageInfo.metadata.plainDescription {
                    meta(
                        .content(description),
                        .name("description"),
                    )
                }
                if !pageInfo.codeBlockLanguages.isEmpty {
                    script(attributes: [.src("\(pathPrefixToArchiveRoot)\(StaticResources.highlightScript.filename)"), .type("module"), .async], contents: [])
                }
            }
            
            // The full page body consists of 6 elements, in order;
            body {
                // 1. An optional custom header
                if let customHeader {
                    customHeader
                }
                
                // 2. The default header
                header {
                    h2 { "Documentation" }
                    
                    // FIXME: Support switching between language representations of the page (rdar://177705327)
                    // The rough idea is to use <select> & <option> elements (when there are multiple languages)
                    // and to add some very minimal JavaScript to modify the display of the "swift-only" and "occ-only" CSS classes based on that selection.
                    span(contents: [.text("Language: Swift")])
                }
                
                // 3. The unique documentation content for this page, in a container that the navigator sidebar displays next to
                div(attributes: [.class("full-width-container")], contents: [
                    main(contents: pageInfo.content.map { [$0] } ?? []),
                ])
                
                // 4. The default footer
                footer {
                    // FIXME: Interacting with this radio group doesn't change the page's color scheme (rdar://177705056)
                    fieldSet(.role(.radioGroup)) {
                        legend { "Select a color scheme preference" }
                        
                        label {
                            input(          .name("color-scheme"), .type("radio"), .value("light"))
                            "Light"
                        }
                        label {
                            input(          .name("color-scheme"), .type("radio"), .value("dark"))
                            "Dark"
                        }
                        label {
                            input(.checked, .name("color-scheme"), .type("radio"), .value("auto"))
                            "Auto"
                        }
                    }
                }
                
                // 5. An optional custom footer
                if let customFooter {
                    customFooter
                }
                
                // 6. Any custom scripts, which go at the end of the <body> so the documentation content exists (and can be manipulated by the scripts) by the time they run
                for customScript in customScripts {
                    HTMLNode(
                        from: customScript,
                        localScriptsPath: "\(pathPrefixToArchiveRoot)\(NodeURLGenerator.Path.customScriptsFolderName)/"
                    )
                }
            }
        }
    }
    
    /// Prepares the provided custom header, footer, and scripts files to be included in the full-page structure.
    ///
    /// - Parameters:
    ///   - customHeader: A custom HTML file that the renderer will include as a header in the full-page output.
    ///   - customFooter: A custom HTML file that the renderer will include as a footer in the full-page output.
    ///   - customScripts: A `custom-scripts.json` file that declares custom scripts to include in the full-page output.
    ///     Custom scripts that don't have exactly one of a `url` or a `name` are skipped.
    ///   - fileManager: The file manager that the HTML renderer uses to read the custom files.
    /// - Returns: The custom header, custom footer, and valid custom scripts in the order in which they're declared, ready to be included in the full-page output.
    static func prepareForFullPage(
        customHeader: URL?,
        customFooter: URL?,
        customScripts: URL? = nil,
        fileManager: some ReadOnlyFileManagerProtocol
    ) throws -> (customHeader: HTMLNode?, customFooter: HTMLNode?, customScripts: [CustomScript]) {
        func parse(contentsOf url: URL) throws -> HTMLNode? {
            let content = String(decoding: try fileManager.contents(of: url), as: UTF8.self)
            return HTMLNode(verbatimCustomHeaderOrFooter: content)
        }
        
        func parseCustomScripts(contentsOf url: URL) throws -> [CustomScript] {
            try JSONDecoder().decode([CustomScript].self, from: try fileManager.contents(of: url))
                .filter { ($0.url == nil) != ($0.name == nil) }
        }
        
        return (
            customHeader: try customHeader.flatMap(parse(contentsOf:)),
            customFooter: try customFooter.flatMap(parse(contentsOf:)),
            customScripts: try customScripts.map(parseCustomScripts(contentsOf:)) ?? []
        )
    }
}
