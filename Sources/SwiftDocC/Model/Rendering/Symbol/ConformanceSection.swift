/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2021 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Foundation
import SymbolKit
import DocCCommon
import Markdown

typealias Constraint = SymbolGraph.Symbol.Swift.GenericConstraint

/// A section that contains a list of generic constraints for a symbol.
///
/// The section contains a list of generic constraints that describe the conditions
/// when a symbol is available or conforms to a protocol. For example:
/// "Available when `Element` conforms to `Equatable` and `S` conforms to `StringLiteral`."
public struct ConformanceSection: Codable, Equatable {
    /// A prefix with which to prepend availability constraints.
    public var availabilityPrefix: [RenderInlineContent]
    /// A prefix with which to prepend conformance constraints.
    public var conformancePrefix: [RenderInlineContent]
    
    /// The section constraints rendered as inline content.
    public var constraints: [RenderInlineContent]
    
    init(
        constraints: [RenderInlineContent],
        availabilityPrefix: [RenderInlineContent],
        conformancePrefix: [RenderInlineContent]
    ) {
        self.constraints = constraints
        self.availabilityPrefix = availabilityPrefix
        self.conformancePrefix = conformancePrefix
    }
    
    /// Creates a new conformance section.
    /// - Parameter constraints: The list of constraints to render.
    /// - Parameter options: The list of options to apply while rendering.
    ///
    /// Returns `nil` if the given constraints list is empty.
    init?(constraints: [Constraint], options: ConditionalConformance.ConstraintRenderOptions) {
        guard let conditionalConformance = ConditionalConformance(genericConstraints: constraints, options: options) else {
            return nil
        }
        
        self.conformancePrefix  = [ .text(conditionalConformance.conformancePrefix ) ]
        self.availabilityPrefix = [ .text(conditionalConformance.availabilityPrefix) ]

        self.constraints = conditionalConformance.conformanceText.compactMap { markup -> RenderInlineContent? in
            switch markup {
            case let text as Text:
                return .text(text.string)
            case let code as InlineCode:
                return .codeVoice(code: code.code)
            default:
                return nil
            }
        }
    }
}

// Diffable conformance
extension ConformanceSection: RenderJSONDiffable {
    /// Returns the differences between this ConformanceSection and the given one.
    func difference(from other: ConformanceSection, at path: CodablePath) -> JSONPatchDifferences {
        var diffBuilder = DifferenceBuilder(current: self, other: other, basePath: path)

        diffBuilder.addDifferences(atKeyPath: \.availabilityPrefix, forKey: CodingKeys.availabilityPrefix)
        diffBuilder.addDifferences(atKeyPath: \.conformancePrefix, forKey: CodingKeys.conformancePrefix)
        diffBuilder.addDifferences(atKeyPath: \.constraints, forKey: CodingKeys.constraints)

        return diffBuilder.differences
    }
}
