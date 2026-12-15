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

    /// Creates a new conformance section from a conditional conformance.
    init(_ conditionalConformance: ConditionalConformance) {
        self.conformancePrefix = [ .text(conditionalConformance.conformancePrefix ) ]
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

extension ConditionalConformance {
    /// Creates the conditional conformance for the given symbol reference using information from the DocumentationContext.
    ///
    /// The constraints come from one of two sources:
    /// - `collectedConstraints[reference]`: describing when a type conforms to the protocol that `reference` refers to.
    ///   Pass the constraints that were collected while processing the relationships of the page that links to `reference`.
    /// - The symbol's own constraints: describing when the symbol itself is available.
    ///   Pass `nil` to use these exclusively, for example when describing the current page's own symbol.
    ///
    /// Returns `nil` if the reference isn't a known symbol, if it has no constraints,
    /// or if none of its constraints are render-significant (e.g. always true constraints on `Self`).
    ///
    /// - Parameters:
    ///   - reference: The reference to the symbol to create the conditional conformance for.
    ///   - collectedConstraints: The constraints that were collected from relationships, keyed by the related topic reference.
    ///   - context: The context that the symbol is a part of.
    init?(
        for reference: ResolvedTopicReference,
        collectedConstraints: [TopicReference: [SymbolGraph.Symbol.Swift.GenericConstraint]]?,
        context: DocumentationContext
    ) {
        let collected = collectedConstraints?[.successfullyResolved(reference)]

        guard let node = try? context.entity(with: reference), let symbol = node.symbol else {
            // Couldn't find a local node for this reference. If it's an external symbol, such as a protocol from a dependency,
            // the constraints that were collected from the conforming type's relationship can still be rendered.
            guard let external = context.externalCache[reference] else {
                return nil
            }
            // The only external symbols that appear in a relationship with constraints are protocols and other types that can have children.
            self.init(
                conformanceConstraints: collected,
                availabilityConstraints: nil,
                options: ConstraintRenderOptions(
                    isLeaf: false,
                    parentName: nil,
                    selfName: external.title.components(separatedBy: .punctuationCharacters)[0]
                )
            )
            return
        }

        // A symbol can be reached in the topic graph through one or more parent nodes.
        // To ensure stable ordering, use the parent with the shortest path to the symbol.
        let parentName = context.shortestFinitePath(to: reference)?.last
            .flatMap { try? context.entity(with: $0).symbol?.names.title }

        let options = ConstraintRenderOptions(
            isLeaf: SymbolReference.isLeaf(symbol),
            parentName: parentName,
            selfName: symbol.names.title.components(separatedBy: .punctuationCharacters)[0]
        )

        self.init(
            conformanceConstraints: collected,
            availabilityConstraints: (node.semantic as? Symbol)?.constraints,
            options: options
        )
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
