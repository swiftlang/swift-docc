/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2021-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

private import Foundation

extension String {
    /// A list of the lines in this string, derived by splitting the string on its line breaks.
    ///
    /// If the original string ends with a line break, the last empty line is excluded from the list of lines.
    ///
    /// A CRLF ("\r\n") sequence is treated as a single line break.
    var splitByNewlines: [String] {
        // Splitting on `Character.isNewline` treats "\r\n" as a single line break because Swift represents it as a single grapheme cluster.
        // Splitting on `CharacterSet.newlines` would instead produce an empty line between every CRLF-terminated line.
        let lines = split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        return lines.last == "" ? .init(lines.dropLast()) : lines
    }
}
