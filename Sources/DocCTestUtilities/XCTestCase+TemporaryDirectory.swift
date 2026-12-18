/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2021-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

public import Foundation
public import XCTest

// These helpers methods exist to put temp files for different test executions in different locations when running in Swift CI.

extension FileManager {
    
    @available(*, deprecated, message: "Use `createTemporaryDirectory` instead in unit tests to avoid referencing a shared location in Swift CI.")
    var temporaryDirectory: URL {
        XCTFail("Use `createTemporaryDirectory` instead in unit tests to avoid referencing a shared location in Swift CI.")
        return URL(fileURLWithPath: Foundation.NSTemporaryDirectory())
    }
}

public extension XCTestCase {
    
    @available(*, deprecated, message: "Use `createTemporaryDirectory` instead in unit tests to avoid referencing a shared location in Swift CI.")
    func NSTemporaryDirectory() -> String {
        XCTFail("Use `createTemporaryDirectory` instead in unit tests to avoid referencing a shared location in Swift CI.")
        return Foundation.NSTemporaryDirectory()
    }
    
    /// Creates a new temporary directory and returns the URL of that directory.
    ///
    /// After the current test method has returned the temporary directory is automatically removed.
    ///
    /// - Parameters:
    ///   - pathComponents: The name of the temporary directory.
    /// - Returns: The URL of the newly created directory.
    func createTemporaryDirectory(named: String) throws -> URL {
        try createTemporaryDirectory(pathComponents: named)
    }
        
    /// Creates a new temporary directory and returns the URL of that directory.
    ///
    /// After the current test method has returned the temporary directory is automatically removed.
    ///
    /// - Parameters:
    ///   - pathComponents: Additional path components to add to the temporary URL.
    /// - Returns: The URL of the newly created directory.
    func createTemporaryDirectory(pathComponents: String...) throws -> URL {
        let bundleParentDir = Bundle(for: Self.self).bundleURL.deletingLastPathComponent()
        let baseURL = bundleParentDir.appendingPathComponent(name.replacingWhitespaceAndPunctuation(with: "-"))
        
        var tempURL = baseURL.appendingPathComponent(ProcessInfo.processInfo.globallyUniqueString)
        for component in pathComponents {
            tempURL.appendPathComponent(component)
        }
        tempURL.standardize()
        
        addTeardownBlock {
            do {
                if FileManager.default.fileExists(atPath: baseURL.path) {
                    #if os(Windows)
                    // On Windows, a directory can't be removed while it's the process's current working directory.
                    // If a test changed the working directory to somewhere inside this temporary directory, move out of it first.
                    // Tests that change the working directory are responsible for restoring it afterwards.
                    let currentDirectory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).standardizedFileURL.path.lowercased()
                    let temporaryDirectory = baseURL.standardizedFileURL.path.lowercased()
                    if currentDirectory == temporaryDirectory || currentDirectory.hasPrefix(temporaryDirectory + "/") {
                        _ = FileManager.default.changeCurrentDirectoryPath(bundleParentDir.path)
                    }
                    #endif
                    try FileManager.default.removeItem(at: baseURL)
                }
            } catch {
                XCTFail("Failed to remove temporary directory: '\(error)'")
            }
        }
        
        if !FileManager.default.fileExists(atPath: bundleParentDir.path) {
            // Create the base URL directory without intermediate directories so that an error is raised if the parent directory doesn't exist.
            try FileManager.default.createDirectory(at: baseURL, withIntermediateDirectories: false, attributes: nil)
        }
         
        try FileManager.default.createDirectory(at: tempURL, withIntermediateDirectories: true, attributes: nil)
        
        return tempURL
    }
}

private extension String {
    func replacingWhitespaceAndPunctuation(with separator: String) -> String {
        let charactersToStrip = CharacterSet.whitespaces.union(.punctuationCharacters)
        return components(separatedBy: charactersToStrip).filter({ !$0.isEmpty }).joined(separator: separator)
    }
}
