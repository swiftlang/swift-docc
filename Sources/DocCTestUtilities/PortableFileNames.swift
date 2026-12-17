/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Foundation
import SwiftDocC

/// Returns the given page path—or text that contains page paths—with portable file names applied, if they're enabled.
///
/// When portable file names are enabled—which is the default on Windows—DocC replaces characters that aren't valid in Windows file names
/// with underscores in the generated file names and page URLs. Use this function in tests that verify page paths or URLs so that the expected
/// values match the output on all platforms.
///
/// This function intentionally doesn't call the production implementation, so that tests verify its behavior independently.
///
/// - Important: Only pass strings where every replaceable character is part of a page path.
package func applyingPortableFileNamesIfEnabled(_ path: String) -> String {
    guard NodeURLGenerator.usesPortableFileNames else {
        return path
    }
    return String(String.UnicodeScalarView(path.unicodeScalars.map { scalar in
        // DocC also replaces `"` and `\`, but page paths never contain those characters, and they'd need escaping in JSON.
        switch scalar {
        case "<", ">", ":", "|", "?", "*": "_"
        default: scalar
        }
    }))
}

/// Returns the given JSON text with portable file names applied to its `"path"` values, if they're enabled.
///
/// When portable file names are enabled—which is the default on Windows—DocC replaces characters that aren't valid in Windows file names
/// with underscores in the generated file names and page URLs. Use this function in tests that compare against JSON with page paths, for example a render index,
/// so that the expected values match the output on all platforms.
package func applyingPortableFileNamesIfEnabled(toJSONPathValuesIn json: String) -> String {
    guard NodeURLGenerator.usesPortableFileNames else {
        return json
    }
    // Match `"path": "<value>"` where the value doesn't contain any escaped quotes.
    let pathValuePattern = try! NSRegularExpression(pattern: #"("path"\s*:\s*")([^"\\]*(?:\\/[^"\\]*)*)(")"#)
    let nsJSON = json as NSString
    var result = ""
    var lastEnd = 0
    for match in pathValuePattern.matches(in: json, range: NSRange(location: 0, length: nsJSON.length)) {
        let valueRange = match.range(at: 2)
        result += nsJSON.substring(with: NSRange(location: lastEnd, length: valueRange.location - lastEnd))
        result += applyingPortableFileNamesIfEnabled(nsJSON.substring(with: valueRange))
        lastEnd = valueRange.location + valueRange.length
    }
    result += nsJSON.substring(from: lastEnd)
    return result
}
