/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

/// Functions providing tools for generating English language.
package struct EnglishLanguage: Sendable {
    private static let vowels = "aeiou"
    
    /// A list of separators to insert between a given number of list items. For example for a list with 3 items,
    /// the result is `[", ", ", ", ", and "]`. These can be use to convert this array of strings `["one", "two", "three"]` into
    /// a human readable sentence: `"one, two, and three"`
    package static func listSeparators(itemsCount: Int) -> [String] {
        let separator = "and"
        
        switch itemsCount {
            case 2:
                // Two alternatives.
                return [" \(separator) "]
            case 3...:
                // A list with an Oxford comma.
                var separators = [String](repeating: ", ", count: itemsCount-2)
                separators.append(", \(separator) ")
                return separators
            default:
                // 1 or less items don't need separators.
                return []
        }
    }
} 
