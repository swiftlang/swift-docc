/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2021-2025 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Foundation
import SwiftDocC
import DocCHTML

/// An object that writes render nodes, as JSON files, into a target folder.
///
/// The render node writer writes the JSON files into a hierarchy of folders and subfolders based on the relative URL for each node.
class JSONEncodingRenderNodeWriter {
    private let targetFolder: URL
    private let transformForStaticHostingIndexHTML: URL?
    private let canonicalLocation: URL?
    private let fileManager: any FileManagerProtocol
    private let renderReferenceCache = RenderReferenceCache([:])
    
    /// Creates a writer object that write render node JSON into a given folder.
    ///
    /// - Parameters:
    ///   - targetFolder: The folder to which the writer object writes the files.
    ///   - fileManager: The file manager with which the writer object writes data to files.
    init(targetFolder: URL, fileManager: any FileManagerProtocol, transformForStaticHostingIndexHTML: URL?, canonicalLocation: URL? = nil) {
        self.targetFolder = targetFolder
        self.transformForStaticHostingIndexHTML = transformForStaticHostingIndexHTML
        self.canonicalLocation = canonicalLocation
        self.fileManager = fileManager
    }
    
    // The already created directories on disk
    let directoryIndex = Synchronized(Set<URL>())
    
    /// Writes a render node to a JSON file at a location based on the node's relative URL.
    ///
    /// If the target path to the JSON file includes intermediate folders that don't exist, the writer object will ask the file manager, with which it was created, to
    /// create those intermediate folders before writing the JSON file.
    ///
    /// - Parameters:
    ///   - renderNode: The node which the writer object writes to a JSON file.
    ///   - encoder: The encoder to serialize the render node with.
    func write(_ renderNode: RenderNode, encoder: JSONEncoder) throws {
        let fileSafePath = NodeURLGenerator.fileSafeReferencePath(
            renderNode.identifier,
            lowercased: true
        )
        
        try write(
            renderNode.encodeToJSON(with: encoder, renderReferenceCache: renderReferenceCache),
            // The path on disk to write the render node JSON file at.
            toFileSafePath: "data/\(fileSafePath).json"
        )
        
        guard let indexHTML = transformForStaticHostingIndexHTML else {
            return
        }

        if let canonicalLocation {
            var html = String(decoding: try fileManager.contents(of: indexHTML), as: UTF8.self)
            guard let endOfHead = html.range(of: "</head>", options: .caseInsensitive) else {
                struct MissingHeadEndTagError: DescribedError {
                    let errorDescription = "Missing required `</head>` tag in \"index.html\" for '--canonical-location'."
                }
                throw MissingHeadEndTagError()
            }
            let canonicalURL = canonicalLocation.appendingPathComponent(fileSafePath, isDirectory: false)
            let canonicalLink = HTMLFormatter.format(link(.rel(.canonical), .href(canonicalURL.absoluteString)))
            html.insert(contentsOf: String(decoding: canonicalLink, as: UTF8.self), at: endOfHead.lowerBound)
            try write(Data(html.utf8), toFileSafePath: "\(fileSafePath)/index.html")
            return
        }
        
        let htmlTargetFolderURL = targetFolder.appendingPathComponent(
            fileSafePath,
            isDirectory: true
        )
        let htmlTargetFileURL = htmlTargetFolderURL.appendingPathComponent(
            HTMLTemplate.indexFileName.rawValue,
            isDirectory: false
        )
        
        // Note that it doesn't make sense to use the above-described `directoryIndex` for this use
        // case since we expect every 'index.html' file to require the creation of
        // its own unique parent directory.
        try fileManager.createDirectory(
            at: htmlTargetFolderURL,
            withIntermediateDirectories: true,
            attributes: nil
        )
        
        if fileManager.fileExists(atPath: htmlTargetFileURL.path) {
            try fileManager.removeItem(at: htmlTargetFileURL)
        }
        try fileManager.copyItem(at: indexHTML, to: htmlTargetFileURL, writingUsing: fileManager)
    }
    
    /// Writes a markdown node to a file at a location based on the node's relative URL.
    ///
    /// If the target path to the markdown file includes intermediate folders that don't exist, the writer object will ask the file manager, with which it was created, to
    /// create those intermediate folders before writing the markdown file.
    ///
    /// - Parameters:
    ///   - markdownNode: The node which the writer object writes
    func write(_ markdownNode: WritableMarkdownOutputNode) throws {
        let fileSafePath = NodeURLGenerator.fileSafeReferencePath(
            markdownNode.identifier,
            lowercased: true
        )
        
        try write(
            markdownNode.node.generateDataRepresentation(),
            toFileSafePath: "data/\(fileSafePath).md"
        )
    }
    
    func write(_ data: Data, toFileSafePath fileSafePath: String) throws {
        // The path on disk to write the data at.
        let fileURL = targetFolder.appendingPathComponent(fileSafePath, isDirectory: false)
        let containingFolderURL = fileURL.deletingLastPathComponent()
        
        // On Linux sometimes it takes a moment for the directory to be created and that leads to
        // errors when trying to write files concurrently in the same target location.
        // We keep an index in `directoryIndex` and create new sub-directories as needed.
        // When the symbol's directory already exists no code is executed during the lock below
        // besides the set lookup.
        try directoryIndex.sync { directoryIndex in
            let (insertedRenderNodeTargetFolderURL, _) = directoryIndex.insert(containingFolderURL)
            if insertedRenderNodeTargetFolderURL {
                try fileManager.createDirectory(
                    at: containingFolderURL,
                    withIntermediateDirectories: true,
                    attributes: nil
                )
            }
        }
        
        try fileManager.createFile(at: fileURL, contents: data, options: nil)
    }
}
