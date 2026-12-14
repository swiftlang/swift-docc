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
    private static let indexingRecordsFileName = "indexing-records.json"
    private static let linkableEntitiesFileName = ConvertFileWritingConsumer.linkableEntitiesFileName
    private static let assetsFileName = "assets.json"
    
    /// The JSON files that a conversion with `--emit-digest` writes at the root of an archive, and that list one entry per page or asset.
    private static var digestFileNames: [String] {
        [indexingRecordsFileName, linkableEntitiesFileName, assetsFileName]
    }
    
    /// Validate that each digest file is either in all archives or in none of them.
    ///
    /// A digest file is only written when the archive was created with `--emit-digest`, so a merged digest file that only describes some of the archives would be misleading.
    func validateThatDigestFilesAreInAllArchivesOrNone() throws {
        for fileName in Self.digestFileNames {
            let archivesWithFile = Set(archives.filter { fileManager.fileExists(atPath: $0.appendingPathComponent(fileName).path) }.map(\.lastPathComponent))
            guard !archivesWithFile.isEmpty, archivesWithFile.count != Set(archives.map(\.lastPathComponent)).count else {
                continue
            }
            
            struct DifferentDigestFilesError: DescribedError {
                var fileName: String
                var withFile: Set<String>
                var withoutFile: Set<String>
                
                var errorDescription: String {
                    """
                    Different digest files in different archives.
                    
                    \(withFile.sorted().joined(separator: ", ")) \(withFile.count == 1 ? "has" : "have") the '\(fileName)' file \
                    but \(withoutFile.sorted().joined(separator: ", ")) \(withoutFile.count == 1 ? "doesn't" : "don't").
                    Convert all archives with '--emit-digest' (or none of them) before merging them.
                    """
                }
            }
            throw DifferentDigestFilesError(
                fileName: fileName,
                withFile: archivesWithFile,
                withoutFile: Set(archives.map(\.lastPathComponent)).subtracting(archivesWithFile)
            )
        }
    }
    
    /// Combines the digest files in the given archives and writes the combined files to the root of the target directory.
    ///
    /// The merged digest files list the entries from all the archives, in the order that the archives are passed.
    /// Because each archive keeps its own copy of its assets in a separate subdirectory, an asset identifier that more than one archive uses is only listed for the first of those archives.
    /// This logs a warning for each such identifier.
    func combineDigestFiles(into targetURL: URL, logHandle: inout LogHandle) throws {
        func read<Value: Decodable>(_ type: Value.Type, named fileName: String) throws -> [Value] {
            try archives.compactMap { archive in
                let url = archive.appendingPathComponent(fileName)
                guard fileManager.fileExists(atPath: url.path) else {
                    return nil
                }
                return try JSONDecoder().decode(Value.self, from: fileManager.contents(of: url))
            }
        }
        func write(_ value: some Encodable, named fileName: String) throws {
            try fileManager.createFile(
                at: targetURL.appendingPathComponent(fileName),
                contents: RenderJSONEncoder.makeEncoder().encode(value)
            )
        }
        
        let indexingRecords = try read([IndexingRecord].self, named: Self.indexingRecordsFileName)
        if !indexingRecords.isEmpty {
            try write(indexingRecords.flatMap { $0 }, named: Self.indexingRecordsFileName)
        }
        
        let linkableEntities = try read([LinkDestinationSummary].self, named: Self.linkableEntitiesFileName)
        if !linkableEntities.isEmpty {
            try write(linkableEntities.flatMap { $0 }, named: Self.linkableEntitiesFileName)
        }
        
        let assets = try read(Digest.Assets.self, named: Self.assetsFileName)
        if !assets.isEmpty {
            var seen = Set<String>()
            func unique<Reference: RenderReference>(_ references: [Reference]) -> [Reference] {
                references.filter { reference in
                    let isNew = seen.insert("\(reference.type.rawValue)/\(reference.identifier.identifier)").inserted
                    if !isNew {
                        logHandle.write("warning: Multiple archives use the \(reference.type.rawValue) identifier '\(reference.identifier.identifier)'. Only the first one is listed in \(Self.assetsFileName).\n")
                    }
                    return isNew
                }
            }
            let combined = Digest.Assets(
                images: unique(assets.flatMap(\.images)),
                videos: unique(assets.flatMap(\.videos)),
                downloads: unique(assets.flatMap(\.downloads))
            )
            try write(combined, named: Self.assetsFileName)
        }
    }
}
