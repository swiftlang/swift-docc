/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2025-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import struct Foundation.URL
import struct Foundation.Data
import SwiftDocC
import DocCHTML

struct FileWritingHTMLContentConsumer: HTMLContentConsumer {
    var prettyPrintOutput: Bool
    let _isPrimaryOutputFormat = false
    
    private struct HTMLTemplate {
        var original: String
        var contentReplacementRange:     Range<String.Index>
        var titleReplacementRange:       Range<String.Index>
        var metadataInsertionRange:      Range<String.Index>
        
        struct CustomTemplate {
            var id, content: String
        }
        
        init(data: Data, customTemplates: [CustomTemplate]) throws {
            var content = String(decoding: data, as: UTF8.self)
            
            // Ensure that the index.html file has at least a `<head>` and a `<body>`.
            guard var beforeEndOfHead  = content.utf8.firstRange(of: "</head>".utf8)?.lowerBound,
                  var afterStartOfBody = content.range(of: "<body[^>]*>", options: .regularExpression)?.upperBound
            else {
                struct MissingRequiredTagsError: DescribedError {
                    let errorDescription = "Missing required `<head>` and `<body>` elements in \"index.html\" file."
                }
                throw MissingRequiredTagsError()
            }
            
            for template in customTemplates { // Use the order as `ConvertFileWritingConsumer`
                content.insert(contentsOf: "<template id=\"\(template.id)\">\(template.content)</template>", at: afterStartOfBody)
            }
            
            if let titleStart = content.utf8.firstRange(of:  "<title>".utf8)?.upperBound,
               let titleEnd   = content.utf8.firstRange(of: "</title>".utf8)?.lowerBound
            {
                titleReplacementRange = titleStart ..< titleEnd
            } else {
                content.insert(contentsOf: "<title></title>\n", at: beforeEndOfHead)
                content.utf8.formIndex(&beforeEndOfHead,  offsetBy: "<title></title>\n".utf8.count)
                content.utf8.formIndex(&afterStartOfBody, offsetBy: "<title></title>\n".utf8.count)
                let titleInside = content.utf8.index(beforeEndOfHead, offsetBy: -"</title>\n".utf8.count)
                titleReplacementRange = titleInside ..< titleInside
            }
            
            if let noScriptStart = content.utf8.firstRange(of:  "<noscript>".utf8)?.upperBound,
               let noScriptEnd   = content.utf8.firstRange(of: "</noscript>".utf8)?.lowerBound
            {
                contentReplacementRange = noScriptStart ..< noScriptEnd
            } else {
                content.insert(contentsOf: "<noscript></noscript>\n", at: afterStartOfBody)
                let noScriptInside = content.utf8.index(afterStartOfBody, offsetBy: "<noscript>".utf8.count)
                contentReplacementRange = noScriptInside ..< noScriptInside
            }
                        
            original = content
            metadataInsertionRange = beforeEndOfHead ..< beforeEndOfHead
            
            assert(titleReplacementRange.upperBound < metadataInsertionRange.lowerBound, "The title replacement range should be before the metadata insertion range")
            assert(metadataInsertionRange.upperBound < contentReplacementRange.lowerBound, "The metadata insertion range should be before the content replacement range")
        }
        
        func makeContent(
            content: HTMLNode?,
            title: String,
            plainDescription: String?,
            canonicalURL: URL?,
            prettyPrint: Bool
        ) -> String {
            var copy = original
            // Replace the content in reverse order so that the earlier ranges remain valid.
            
            // Keep the "JavaScript required" information in the <noscript> tag unless we have a static HTML representation of the page's content.
            if let content {
                copy.replaceSubrange(contentReplacementRange, with: content.rendered(prettyPrinted: prettyPrint))
            }
            let description = plainDescription.map { meta(.content($0), .name("description")).rendered(prettyPrinted: prettyPrint) }
            let canonicalLink = canonicalURL.map { link(.rel(.canonical), .href($0.absoluteString)).rendered(prettyPrinted: prettyPrint) }
            copy.replaceSubrange(metadataInsertionRange, with: [description, canonicalLink].compactMap { $0 }.joined(separator: "\n"))
            copy.replaceSubrange(titleReplacementRange, with: title)
            
            return copy
        }
    }
    private var htmlTemplate: HTMLTemplate
    private let canonicalLocation: URL?
    // FIXME: Extract the file writing (and directory creation) functionality from this RenderNode (JSON) specific type.
    private let fileWriter: JSONEncodingRenderNodeWriter
    
    init(
        targetFolder: URL,
        inputFileManager: some ReadOnlyFileManagerProtocol,
        outputFileManager: some FileManagerProtocol,
        htmlTemplate: URL,
        canonicalLocation: URL? = nil,
        customHeader: URL?,
        customFooter: URL?,
        prettyPrintOutput: Bool = shouldPrettyPrintOutputHTML
    ) throws {
        var customTemplates: [HTMLTemplate.CustomTemplate] = []
        if let customHeader {
            customTemplates.append(.init(
                id: "custom-header",
                content: String(decoding: try inputFileManager.contents(of: customHeader), as: UTF8.self)
            ))
        }
        if let customFooter {
            customTemplates.append(.init(
                id: "custom-footer",
                content: String(decoding: try inputFileManager.contents(of: customFooter), as: UTF8.self)
            ))
        }
        self.htmlTemplate = try HTMLTemplate(
            data: inputFileManager.contents(of: htmlTemplate),
            customTemplates: customTemplates
        )
        self.prettyPrintOutput = prettyPrintOutput
        self.canonicalLocation = canonicalLocation
        self.fileWriter = JSONEncodingRenderNodeWriter(
            targetFolder: targetFolder,
            fileManager: outputFileManager,
            transformForStaticHostingIndexHTML: nil
        )
    }
    
    func consume(pageInfo: HTMLRenderer.RenderedPageInfo, forPage reference: ResolvedTopicReference) throws {
        let pagePath = NodeURLGenerator.fileSafeReferencePath(reference, lowercased: true)
        let htmlString = htmlTemplate.makeContent(
            content: pageInfo.content,
            title: pageInfo.metadata.title,
            plainDescription: pageInfo.metadata.plainDescription,
            canonicalURL: canonicalLocation?.appendingPathComponent(pagePath, isDirectory: false),
            prettyPrint: prettyPrintOutput
        )
        
        let relativeFilePath = pagePath + "/index.html"
        try fileWriter.write(Data(htmlString.utf8), toFileSafePath: relativeFilePath)
    }
}

private extension HTMLNode {
    func rendered(prettyPrinted: Bool) -> String {
        let data = HTMLFormatter.format(self, options: prettyPrinted ? .prettyPrint : [.omitOptionalEndTags, .omitOptionalQuotesAroundAttributeValues])
        return String(decoding: data, as: UTF8.self)
    }
}
