/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2021-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Foundation
import SwiftDocC
private import Markdown

struct ConvertFileWritingConsumer: _WillBeMadeNonPublicConvertOutputConsumer, ExternalNodeConsumer, ConvertOutputMarkdownConsumer, RemoveThisNavigatorIndexWorkaround {
    var targetFolder: URL
    var bundleRootFolder: URL?
    var inputFileManager: any ReadOnlyFileManagerProtocol
    var outputFileManager: any FileManagerProtocol
    var context: DocumentationContext
    var renderNodeWriter: JSONEncodingRenderNodeWriter
    var indexer: ConvertAction.Indexer?
    let enableCustomTemplates: Bool
    let enableCustomScripts: Bool
    var assetPrefixComponent: String?

    private enum CustomTemplateIdentifier: String {
        case header = "custom-header"
        case footer = "custom-footer"
    }
    
    init(
        targetFolder: URL,
        catalogRootFolder: URL?,
        inputFileManager: any ReadOnlyFileManagerProtocol,
        outputFileManager: any FileManagerProtocol,
        context: DocumentationContext,
        indexer: ConvertAction.Indexer?,
        enableCustomTemplates: Bool = false,
        enableCustomScripts: Bool = true,
        transformForStaticHostingIndexHTML: URL?,
        inputsID: DocumentationContext.Inputs.Identifier?
    ) {
        self.targetFolder = targetFolder
        self.bundleRootFolder = catalogRootFolder
        self.inputFileManager = inputFileManager
        self.outputFileManager = outputFileManager
        self.context = context
        self.renderNodeWriter = JSONEncodingRenderNodeWriter(
            targetFolder: targetFolder,
            fileManager: outputFileManager,
            transformForStaticHostingIndexHTML: transformForStaticHostingIndexHTML
        )
        self.indexer = indexer
        self.enableCustomTemplates = enableCustomTemplates
        self.enableCustomScripts = enableCustomScripts
        self.assetPrefixComponent = inputsID?.rawValue.split(separator: "/").joined(separator: "-")
    }
    
    func consume(renderNode: RenderNode) throws {
        // Write the render node to disk
        try renderNodeWriter.write(renderNode, encoder: makeEncoder())
        
        // Index the node, if indexing is enabled.
        indexer?.index(renderNode)
    }
    
    func consume(navigatorIndexRenderNode renderNode: RenderNode) throws {
        indexer?.index(renderNode)
    }
    
    func consume(markdownNode: WritableMarkdownOutputNode) throws {
        try renderNodeWriter.write(markdownNode)
    }
    
    func consume(markdownManifest: MarkdownOutputManifest) throws {
        let url = targetFolder.appendingPathComponent("\(markdownManifest.title)-markdown-manifest.json", isDirectory: false)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        #if DEBUG
        encoder.outputFormatting.insert(.prettyPrinted)
        #endif
        let data = try encoder.encode(markdownManifest)
        try outputFileManager.createFile(at: url, contents: data)
    }
    
    func consume(externalRenderNode: ExternalRenderNode) throws {
        // Index the external node, if indexing is enabled.
        indexer?.index(externalRenderNode)
    }
    
    func consume(assetsInInputs inputs: DocumentationContext.Inputs) throws {
        func copyAsset(_ asset: DataAsset, to destinationFolder: URL) throws {
            for sourceURL in asset.variants.values where !sourceURL.isAbsoluteWebURL {
                let assetName = sourceURL.lastPathComponent
                try inputFileManager.copyItem(
                    at: sourceURL,
                    to: destinationFolder.appendingPathComponent(assetName, isDirectory: false),
                    writingUsing: outputFileManager
                )
            }
        }

        let inputsID = inputs.id
        assert(inputsID.rawValue == self.assetPrefixComponent, "Unexpectedly encoding assets for a bundle other than the one this output consumer was created for.")
        
        // Create images directory if needed.
        let imagesDirectory = targetFolder
            .appendingPathComponent("images", isDirectory: true)
            .appendingPathComponent(inputsID.rawValue, isDirectory: true)
        if !outputFileManager.directoryExists(atPath: imagesDirectory.path) {
            try outputFileManager.createDirectory(at: imagesDirectory, withIntermediateDirectories: true, attributes: nil)
        }
        
        // Copy all registered images to the output directory.
        for imageAsset in context.registeredImageAssets(for: inputsID) {
            try copyAsset(imageAsset, to: imagesDirectory)
        }
        
        // Create videos directory if needed.
        let videosDirectory = targetFolder
            .appendingPathComponent("videos", isDirectory: true)
            .appendingPathComponent(inputsID.rawValue, isDirectory: true)
        if !outputFileManager.directoryExists(atPath: videosDirectory.path) {
            try outputFileManager.createDirectory(at: videosDirectory, withIntermediateDirectories: true, attributes: nil)
        }
        
        // Copy all registered videos to the output directory.
        for videoAsset in context.registeredVideoAssets(for: inputsID) {
            try copyAsset(videoAsset, to: videosDirectory)
        }
        
        // Create downloads directory if needed.
        let downloadsDirectory = targetFolder
            .appendingPathComponent(DownloadReference.locationName, isDirectory: true)
            .appendingPathComponent(inputsID.rawValue, isDirectory: true)
        if !outputFileManager.directoryExists(atPath: downloadsDirectory.path) {
            try outputFileManager.createDirectory(at: downloadsDirectory, withIntermediateDirectories: true, attributes: nil)
        }

        // Copy all downloads into the output directory.
        for downloadAsset in context.registeredDownloadsAssets(for: inputsID) {
            try copyAsset(downloadAsset, to: downloadsDirectory)
        }
        
        // If the catalog has a `custom.js` file and this feature is enabled, copy `custom.js`
        // into the archive's custom-scripts directory, along with the catalog's other
        // JavaScript files so `custom.js` can import them.
        if inputs.customScriptsEntryPoint != nil, enableCustomScripts {
            // Do not append the catalog identifier: when merging archives, only the first
            // archive's custom-scripts directory survives (mirroring the behavior of
            // theme-settings.json and the favicon), so there is no need to namespace the
            // custom-scripts directory with a catalog identifier.
            let scriptsDirectory = targetFolder
                .appendingPathComponent(NodeURLGenerator.Path.customScriptsFolderName, isDirectory: true)
            if !outputFileManager.directoryExists(atPath: scriptsDirectory.path) {
                try outputFileManager.createDirectory(at: scriptsDirectory, withIntermediateDirectories: true, attributes: nil)
            }
            
            // The renderer template may already contain an empty `custom.js`, which prevents a 404
            // on websites without custom scripts. If so, remove it so that the catalog's `custom.js`
            // replaces it.
            let templateEntryPoint = scriptsDirectory.appendingPathComponent(DocumentationCatalogFileTypes.customScriptsEntryPointFileName, isDirectory: false)
            if outputFileManager.fileExists(atPath: templateEntryPoint.path) {
                try outputFileManager.removeItem(at: templateEntryPoint)
            }
            
            for scriptAsset in context.registeredScriptAssets(for: inputsID) {
                try copyAsset(scriptAsset, to: scriptsDirectory)
            }
        }

        // If the bundle contains a `header.html` file, inject a <template> into
        // the `index.html` file using its contents. This will only be done if
        // the --experimental-enable-custom-templates flag is given
        if let customHeader = inputs.customHeader, enableCustomTemplates {
            try injectCustomTemplate(customHeader, identifiedBy: .header)
        }

        // If the bundle contains a `footer.html` file, inject a <template> into
        // the `index.html` file using its contents. This will only be done if
        // the --experimental-enable-custom-templates flag is given
        if let customFooter = inputs.customFooter, enableCustomTemplates {
            try injectCustomTemplate(customFooter, identifiedBy: .footer)
        }

        // Copy the `theme-settings.json` file into the output directory if one
        // is provided. It will override any default `theme-settings.json` file
        // that the renderer template may already contain.
        if let themeSettings = inputs.themeSettings {
            let targetFile = targetFolder.appendingPathComponent(themeSettings.lastPathComponent, isDirectory: false)
            if outputFileManager.fileExists(atPath: targetFile.path) {
                try outputFileManager.removeItem(at: targetFile)
            }
            try inputFileManager.copyItem(at: themeSettings, to: targetFile, writingUsing: outputFileManager)
        }

        // If a custom favicon is provided, it will be copied in the output directory
        // The custom favicon will override the default one.
        if let customFavicon = inputs.customFavicon {
            let targetFile = targetFolder.appendingPathComponent(customFavicon.lastPathComponent, isDirectory: false)
            if outputFileManager.fileExists(atPath: targetFile.path) {
                try outputFileManager.removeItem(at: targetFile)
            }
            try inputFileManager.copyItem(at: customFavicon, to: targetFile, writingUsing: outputFileManager)
        }
    }
    
    private var linkableElementsData = Synchronized(Data([UTF8.CodeUnit(ascii: "[")]))
    
    /// Consumes one linkable element summary produced during a conversion.
    func consumeIncremental(linkableElementSummary: LinkDestinationSummary) throws {
        let data = try encode(linkableElementSummary)
        linkableElementsData.sync {
            if $0.count >= 2 { // The data is initialized with an opening square brace (`[`).
                $0.append(UTF8.CodeUnit(ascii: ","))
            }
            $0.append(data)
        }
    }
    
    /// Finishes consuming the linkable element summaries produced during a conversion.
    func finishConsumingLinkableElementSummaries() throws {
        let linkableElementsURL = targetFolder.appendingPathComponent(Self.linkableEntitiesFileName, isDirectory: false)
        let data = linkableElementsData.sync { accumulatedData in
            var data = Data()
            swap(&data, &accumulatedData)
            data.append(UTF8.CodeUnit(ascii: "]"))
            
            return data
        }
        try outputFileManager.createFile(at: linkableElementsURL, contents: data)
    }
    
    func consume(linkableElementSummaries summaries: [LinkDestinationSummary]) throws {
        let linkableElementsURL = targetFolder.appendingPathComponent(Self.linkableEntitiesFileName, isDirectory: false)
        let data = try encode(summaries)
        try outputFileManager.createFile(at: linkableElementsURL, contents: data)
    }
    
    func consume(indexingRecords: [IndexingRecord]) throws {
        let recordsURL = targetFolder.appendingPathComponent("indexing-records.json", isDirectory: false)
        let data = try encode(indexingRecords)
        try outputFileManager.createFile(at: recordsURL, contents: data)
    }
    
    func consume(assets: [RenderReferenceType : [any RenderReference]]) throws {
        let uniqueAssets = assets.mapValues({ referencesForTypeOfAsset in referencesForTypeOfAsset.uniqueElements(by: { $0.identifier }) })
        
        let digest = Digest.Assets(
            images: (uniqueAssets[.image] as? [ImageReference]) ?? [],
            videos: (uniqueAssets[.video] as? [VideoReference]) ?? [],
            downloads: (uniqueAssets[.download] as? [DownloadReference]) ?? []
        )

        let assetsURL = targetFolder.appendingPathComponent("assets.json", isDirectory: false)
        let data = try encode(digest)
        try outputFileManager.createFile(at: assetsURL, contents: data)
    }
    
    func consume(benchmarks: Benchmark) throws {
        let data = try encode(benchmarks)
        let benchmarkURL = targetFolder.appendingPathComponent("benchmark.json", isDirectory: false)
        try outputFileManager.createFile(at: benchmarkURL, contents: data)
    }

    func consume(documentationCoverageInfo: [CoverageDataEntry]) throws {
        let data = try encode(documentationCoverageInfo)
        let docCoverageURL = targetFolder.appendingPathComponent(Self.docCoverageFileName, isDirectory: false)
        try outputFileManager.createFile(at: docCoverageURL, contents: data)
    }
    
    func consume(buildMetadata: BuildMetadata) throws {
        let data = try encode(buildMetadata)
        let buildMetadataURL = targetFolder.appendingPathComponent(Self.buildMetadataFileName, isDirectory: false)
        try outputFileManager.createFile(at: buildMetadataURL, contents: data)
    }
    
    func consume(linkResolutionInformation: SerializableLinkResolutionInformation) throws {
        let data = try encode(linkResolutionInformation)
        let linkResolutionInfoURL = targetFolder.appendingPathComponent(Self.linkHierarchyFileName, isDirectory: false)
        
        try outputFileManager.createFile(at: linkResolutionInfoURL, contents: data)
    }
    
    /// Encodes the given value using the default render node JSON encoder.
    private func encode(_ value: some Encodable) throws -> Data {
        try makeEncoder().encode(value)
    }
    
    private func makeEncoder() -> JSONEncoder {
        RenderJSONEncoder.makeEncoder(assetPrefixComponent: assetPrefixComponent)
    }

    // Injects a <template> tag into the index.html <body> using the contents of
    // the given URL for the provided HTML file
    private func injectCustomTemplate(_ templateURL: URL, identifiedBy id: CustomTemplateIdentifier) throws {
        let index = targetFolder.appendingPathComponent("index.html", isDirectory: false)
        guard let indexData = inputFileManager.contents(atPath: index.path),
              let indexContents = String(data: indexData, encoding: .utf8),
              let templateData = inputFileManager.contents(atPath: templateURL.path),
              let templateContents = String(data: templateData, encoding: .utf8),
              let bodyTagRange = indexContents.range(of: "<body[^>]*>", options: .regularExpression) else {
            return
        }

        let template = "<template id=\"\(id.rawValue)\">\(templateContents)</template>"
        var newIndexContents = indexContents
        newIndexContents.replaceSubrange(bodyTagRange, with: indexContents[bodyTagRange] + template)
        try outputFileManager.createFile(at: index, contents: Data(newIndexContents.utf8))
    }
    
    /// File name for the documentation coverage file emitted during conversion.
    static let docCoverageFileName = "documentation-coverage.json"
    
    /// File name for the build metadata file emitted during conversion.
    static let buildMetadataFileName = "metadata.json"
    
    /// File name for the linkable entity file emitted during conversion.
    static let linkableEntitiesFileName = "linkable-entities.json"
    
    /// File name for the link hierarchy file emitted during conversion.
    static let linkHierarchyFileName = "link-hierarchy.json"
}

enum Digest {
    struct Assets: Codable {
        let images: [ImageReference]
        let videos: [VideoReference]
        let downloads: [DownloadReference]
    }
}
