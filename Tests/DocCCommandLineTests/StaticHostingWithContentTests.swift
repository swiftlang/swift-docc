/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2025-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Testing
import Foundation
import SwiftDocC
@testable import DocCCommandLine
import DocCTestUtilities

struct StaticHostingWithContentTests {
    enum PageOutput {
        case archiveWithContent, archiveWithoutContent, standaloneHTML
    }
    
    @Test(arguments: [PageOutput.archiveWithContent, .archiveWithoutContent, .standaloneHTML])
    func includesCanonicalLinkInPageHead(_ pageOutput: PageOutput) async throws {
        let template = """
        <html>
          <head><link rel="icon" href="{{BASE_PATH}}/favicon.ico" /></head>
          <body><div id="app"></div></body>
        </html>
        """
        let fileSystem = try TestFileSystem {
            Folder(name: "Something.docc") {
                TextFile(name: "RootArticle.md", utf8Content: "# The root article\n\nSome content.")
            }
            Folder(name: "template") {
                TextFile(name: "index.html", utf8Content: template.replacingOccurrences(of: "{{BASE_PATH}}", with: ""))
                TextFile(name: "index-template.html", utf8Content: template)
            }
            Folder(name: "output-dir") {}
        }
        let action = try ConvertAction(
            documentationBundleURL: URL(fileURLWithPath: "/Something.docc"),
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: URL(fileURLWithPath: "/output-dir"),
            htmlTemplateDirectory: pageOutput == .standaloneHTML ? nil : URL(fileURLWithPath: "/template"),
            emitDigest: false,
            currentPlatforms: nil,
            buildIndex: false,
            inputFileManager: fileSystem,
            outputFileManager: fileSystem,
            temporaryDirectory: URL(fileURLWithPath: "/tmp"),
            outputFormat: pageOutput == .standaloneHTML ? .experimentalHTML : .json,
            transformForStaticHostingOptions: pageOutput == .archiveWithoutContent ? .withoutContent : .withContent,
            hostingBasePath: "/6.4",
            canonicalLocation: URL(string: "https://docs.example.com/Latest%20Release/")!
        )
        let result = try await action.perform(logHandle: .none)
        #expect(!result.didEncounterError)
        
        let pageData = try fileSystem.contents(of: URL(fileURLWithPath: "/output-dir/documentation/rootarticle/index.html"))
        let page = String(decoding: pageData, as: UTF8.self)
        let headEnd = try #require(page.range(of: "</head>") ?? page.range(of: "<body"))
        // The canonical link should be included in the page head, regardless of whether the page is a standalone HTML page or part of an archive.
        #expect(page[..<headEnd.lowerBound].contains(#/<link rel="?canonical"? href="?https:\/\/docs\.example\.com\/Latest%20Release\/documentation\/rootarticle"?>/#))
        
        if pageOutput != .standaloneHTML {
            #expect(page.contains(#"href="/6.4/favicon.ico""#))
            let rootData = try fileSystem.contents(of: URL(fileURLWithPath: "/output-dir/index.html"))
            #expect(!String(decoding: rootData, as: UTF8.self).contains("canonical"))
        }
    }
    
    @Test(arguments: [true, false])
    func includesBasePathInPerPageIndexHTMLFile(includeHTMLContent: Bool) async throws {
        let catalog = Folder(name: "Something.docc") {
            TextFile(name: "RootArticle.md", utf8Content: """
            # A single article
            
            This is a _formatted_ article that becomes the root page (because there is only one page).
            """)
            
            TextFile(name: "header.html", utf8Content: """
            <p>Some header content</p>
            """)
            TextFile(name: "footer.html", utf8Content: """
            <p>Some footer content</p>
            """)
        }
        let htmlTemplateContent = """
        <html>
          <head>
            <meta charset="utf-8" />
            <link rel="icon" href="{{BASE_PATH}}/favicon.ico" />
            <title>Documentation</title>
          </head>
          <body>
            <noscript>
              <p>Some existing information inside the no script tag</p>
            </noscript>
            <div id="app"></div>
          </body>
        </html>
        """
        
        let fileSystem = try TestFileSystem {
            Folder(name: "path") {
                Folder(name: "to") {
                    catalog
                }
            }
            Folder(name: "template") {
                TextFile(name: "index.html", utf8Content: htmlTemplateContent.replacingOccurrences(of: "{{BASE_PATH}}", with: ""))
                TextFile(name: "index-template.html", utf8Content: htmlTemplateContent)
            }
            Folder(name: "output-dir") {}
        }
        
        let basePath = "some/test/base-path"
        
        let action = try ConvertAction(
            documentationBundleURL: URL(fileURLWithPath: "/path/to/\(catalog.name)"),
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: URL(fileURLWithPath: "/output-dir"),
            htmlTemplateDirectory: URL(fileURLWithPath: "/template"),
            emitDigest: false,
            currentPlatforms: nil,
            buildIndex: false,
            inputFileManager: fileSystem,
            outputFileManager: fileSystem,
            temporaryDirectory: URL(fileURLWithPath: "/tmp"),
            experimentalEnableCustomTemplates: true,
            transformForStaticHostingOptions: includeHTMLContent ? .withContent : .withoutContent,
            hostingBasePath: basePath
        )
        
        _ = try await action.perform(logHandle: .none)
        
        // Because the TestOutputConsumer below, doesn't create any files, we only expect the HTML files in the output directory
        #expect(fileSystem.dump(subHierarchyFrom: "/output-dir") == """
        output-dir/
        ├╴data/
        │ ╰╴documentation/
        │   ╰╴rootarticle.json
        ├╴documentation/
        │ ╰╴rootarticle/
        │   ╰╴index.html
        ├╴downloads/
        │ ╰╴Something/
        ├╴images/
        │ ╰╴Something/
        ├╴index.html
        ├╴index/
        │ ╰╴index.json
        ├╴link-hierarchy.json
        ├╴linkable-entities.json
        ├╴metadata.json
        ╰╴videos/
          ╰╴Something/
        """)
        
        let expectedTitleAndMetaContent = includeHTMLContent ? """
          <title>A single article</title>
          <meta content="This is a formatted article that becomes the root page (because there is only one page)." name=description>
        """ : "  <title>Documentation</title>\n  "
        
        let expectedNoScriptContent = includeHTMLContent ? """
            <noscript>\
        <article>\
        <section>\
        <ul>\
        <li>RootArticle\
        </ul>\
        <hgroup>\
        <p>Article\
        <h1>RootArticle</h1>\
        </hgroup>\
        <p>This is a <em>formatted</em> article that becomes the root page (because there is only one page).\
        </section>\
        </article>\
        </noscript>
        """ : """
        
            <noscript>
              <p>Some existing information inside the no script tag</p>
            </noscript>
        """
        
        // The footer comes before the header to match the behavior of ConvertFileWritingConsumer.
        try assert(readHTML: fileSystem.contents(of: URL(fileURLWithPath: "/output-dir/documentation/rootarticle/index.html")), matches: """
        <html>
          <head>
            <meta charset="utf-8" />
            <link rel="icon" href="/some/test/base-path/favicon.ico" />
          \(expectedTitleAndMetaContent)</head>
          <body><template id="custom-footer"><p>Some footer content</p></template><template id="custom-header"><p>Some header content</p></template>\(includeHTMLContent ? "\n" : "")\(expectedNoScriptContent)
            <div id="app"></div>
          </body>
        </html>
        """)
    }
}
