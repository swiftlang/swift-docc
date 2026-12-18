/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2025-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

@testable import DocCCommon
import Foundation
import Testing
import SymbolKit

struct FastSymbolGraphJSONDecoderTest {
    
    @Test
    func decodingIntWithLeadingSpace() throws {
        let json = "      123"
        
        let number = try FastSymbolGraphJSONDecoder.decode(Int.self, from: Data(json.utf8))
        #expect(number == 123)
    }

    @Test(arguments: [
        ("123", 123),
        ("-45", -45),
    ])
    func decodingIntThatEndsAtTheEndOfTheData(number: String, expected: Int) throws {
        // Decode from a slice of a larger buffer, so that the bytes immediately after the decoded data are more digits.
        // This verifies that the decoder doesn't scan beyond the end of the data that it's decoding.
        //
        // The leading whitespace makes the slice too large for `Data` to store inline, so that it shares the larger buffer's storage.
        let json = String(repeating: " ", count: 32) + number
        let largerBuffer = Data((json + "4567890123456789").utf8)
        let data = largerBuffer.prefix(json.utf8.count)

        let decoded = try FastSymbolGraphJSONDecoder.decode(Int.self, from: data)
        #expect(decoded == expected)
    }
    
    @Test
    func unescapesDecodedStringValuesTowardsEndOfBuffer() throws {
         struct Container: FastJSONDecodable {
            var property: String
            
            // This is the standard decoding boilerplate
            init(using decoder: inout DocCCommon.FastSymbolGraphJSONDecoder) throws(DecodingError) {
                typealias _MaybeDecodedValue = Optional

                // 1 required properties
                var property: _MaybeDecodedValue<String> = nil
                
                try decoder.descendIntoObject()
                while try decoder.advanceToNextKey() {
                    if decoder.matchKey("property") {
                        property = try decoder.decode(String.self)
                    }
                    // Do nothing for all unknown keys
                    else {
                        try decoder.ignoreValue()
                    }
                }
                
                // Unwrap all required properties
                guard let property else {
                    throw decoder.makeKeyNotFoundError("property")
                }
                
                self.property = property
            }
        }
        
        let decodedContainer = try FastSymbolGraphJSONDecoder.decode(Container.self, from: Data(#"{"property": "\n"}"#.utf8))
        #expect(decodedContainer.property == "\n")
        
        let decodedContainerWithLongerValue = try FastSymbolGraphJSONDecoder.decode(Container.self, from: Data(#"{"property": "long value that end with \n"}"#.utf8))
        #expect(decodedContainerWithLongerValue.property == "long value that end with \n")
        
        let decodedContainerWithOtherFieldAfter = try FastSymbolGraphJSONDecoder.decode(Container.self, from: Data(#"{"property": "\n", "ignoredProperty": "ignoredValue"}"#.utf8))
        #expect(decodedContainerWithOtherFieldAfter.property == "\n")
        
        let decodedString = try FastSymbolGraphJSONDecoder.decode(String.self, from: Data(#""\n""#.utf8))
        #expect(decodedString == "\n")
    }
    
    @Test
    func decodingStringArray() throws {
        let json = #"""
        [
          "ABC",
           "DEF",
            "GHI"
        ]
        """#
        
        let array = try FastSymbolGraphJSONDecoder.decode([String].self, from: Data(json.utf8))
        #expect(array == ["ABC","DEF","GHI"])
    }
    
    @Test
    func decodingLineListWithEscapedSlashBeforeStringDelimiter() throws {
        // This example has some extra indentation because it's extracted from a real example
        let json = #"""
              { 
                "lines" : [
                  {
                    "text" : "  If one cookie costs \\(price) dollars, \\"
                  },
                  {
                    "text" : "    let b = (\"a\", 1, 2, 3, 4, 5)"
                  }
                ]
              }
        """#
        let lineList = try FastSymbolGraphJSONDecoder.decode(SymbolGraph.LineList.self, from: Data(json.utf8))
        
        #expect(lineList.lines.count == 2)
    }
    
    @Test
    func decodingLineList2() throws {
        // This example has some extra indentation because it's extracted from a real example
        let json = #"""
              {
                "lines" : [
                  {
                    "text" : "Places the annotation \"as-is\"."
                  }
                ]
              }
        """#
        let lineList = try FastSymbolGraphJSONDecoder.decode(SymbolGraph.LineList.self, from: Data(json.utf8))
        
        #expect(lineList.lines.count == 1)
    }
    
    @Test
    func decodingLineListWithEscapedQuoteBeforeStringDelimiter() throws {
        // This example has some extra indentation because it's extracted from a real example
        let json = #"""
              {
                "lines" : [
                  {
                    "text" : "Provides support for \"if\" statements with `#available()` clauses in"
                  },
                  {
                    "text" : "multi-statement closures, producing conditional content for the \"then\""
                  },
                  {
                    "text" : "branch, i.e. the conditionally-available branch."
                  }
                ]
              }
        """#
        
        let data = Data(json.utf8)
        let lineList = try FastSymbolGraphJSONDecoder.decode(SymbolGraph.LineList.self, from: data)
        
        #expect(lineList.lines.count == 3)
    }
    
    @Test
    func decodingVersion() throws {
        // The key "major" has all the bits of "minor" set (with a couple extra bit).
        // Verify that this doesn't cause any decoding issues (which would cause the version to decode as "2.0.3")
        let json = #"""
        {
          "major" : 1,
          "minor" : 2,
          "patch" : 3
        }
        """#
        let version = try FastSymbolGraphJSONDecoder.decode(SymbolGraph.SemanticVersion.self, from: Data(json.utf8))
        #expect(version.description == "1.2.3")
    }
}
