/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Foundation
import SwiftDocC

extension MergeAction {
    /// Adds the entries from the digest files at the root of the given archive to the digest files in the combined archive.
    ///
    /// The combined archive starts out as a copy of the first archive, so it only has that archive's digest entries unless the other archives' entries are added to them.
    func combineDigestFiles(from archive: URL, into targetURL: URL) throws {
        // The indexing records and the linkable entities are arrays of entries.
        try combineDigestFile("indexing-records.json", of: [IndexingRecord].self, from: archive, into: targetURL) { $0 + $1 }
        try combineDigestFile("linkable-entities.json", of: [LinkDestinationSummary].self, from: archive, into: targetURL) { $0 + $1 }
        
        // The assets are lists of images, videos, and downloads. Different archives can reference the same asset.
        try combineDigestFile("assets.json", of: Digest.Assets.self, from: archive, into: targetURL) { existing, new in
            Digest.Assets(
                images: (existing.images + new.images).uniqueElements(by: \.identifier),
                videos: (existing.videos + new.videos).uniqueElements(by: \.identifier),
                downloads: (existing.downloads + new.downloads).uniqueElements(by: \.identifier)
            )
        }
    }
    
    private func combineDigestFile<Digest: Codable>(
        _ fileName: String,
        of type: Digest.Type,
        from archive: URL,
        into targetURL: URL,
        combine: (Digest, Digest) -> Digest
    ) throws {
        let source = archive.appendingPathComponent(fileName)
        guard fileManager.fileExists(atPath: source.path) else {
            return
        }
        
        let destination = targetURL.appendingPathComponent(fileName)
        guard fileManager.fileExists(atPath: destination.path) else {
            try fileManager._copyItem(at: source, to: destination)
            return
        }
        
        let decoder = JSONDecoder()
        let existing = try decoder.decode(Digest.self, from: fileManager.contents(of: destination))
        let new = try decoder.decode(Digest.self, from: fileManager.contents(of: source))
        
        try fileManager.createFile(at: destination, contents: RenderJSONEncoder.makeEncoder().encode(combine(existing, new)))
    }
}
