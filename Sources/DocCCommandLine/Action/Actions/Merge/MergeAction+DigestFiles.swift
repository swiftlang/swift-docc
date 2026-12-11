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
    /// The JSON files that a conversion with `--emit-digest` writes at the root of an archive, and that list one entry per page or asset.
    private static let digestFileNames = ["indexing-records.json", "linkable-entities.json", "assets.json"]
    
    /// Adds the entries from the digest files at the root of the given archive to the digest files in the combined archive.
    ///
    /// The combined archive starts out as a copy of the first archive, so it only has that archive's digest entries unless the other archives' entries are added to them.
    func combineDigestFiles(from archive: URL, into targetURL: URL) throws {
        for fileName in Self.digestFileNames {
            let source = archive.appendingPathComponent(fileName)
            guard fileManager.fileExists(atPath: source.path) else {
                continue
            }
            
            let destination = targetURL.appendingPathComponent(fileName)
            guard fileManager.fileExists(atPath: destination.path) else {
                try fileManager._copyItem(at: source, to: destination)
                continue
            }
            
            let existing = try JSONSerialization.jsonObject(with: fileManager.contents(of: destination))
            let new = try JSONSerialization.jsonObject(with: fileManager.contents(of: source))
            
            let combined: Any
            switch (existing, new) {
            case let (existing as [Any], new as [Any]):
                // The indexing records and the linkable entities are arrays of entries.
                combined = existing + new
                
            case let (existing as [String: [Any]], new as [String: [Any]]):
                // The assets are arrays of images, videos, and downloads. Different archives can reference the same asset.
                combined = existing.merging(new) { existingAssets, newAssets in
                    var seenIdentifiers = Set(existingAssets.compactMap { ($0 as? [String: Any])?["identifier"] as? String })
                    return existingAssets + newAssets.filter { asset in
                        guard let identifier = (asset as? [String: Any])?["identifier"] as? String else {
                            return true
                        }
                        return seenIdentifiers.insert(identifier).inserted
                    }
                }
                
            default:
                throw CocoaError.error(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: source.path])
            }
            
            var options: JSONSerialization.WritingOptions = [.sortedKeys]
            #if DEBUG
            options.insert(.prettyPrinted)
            #endif
            try fileManager.createFile(at: destination, contents: JSONSerialization.data(withJSONObject: combined, options: options))
        }
    }
}
