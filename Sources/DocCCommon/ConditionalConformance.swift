/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/


package import Markdown
package import SymbolKit

package typealias Constraint = SymbolGraph.Symbol.Swift.GenericConstraint

package extension Constraint.Kind {
    /// The spelling to use when rendering this kind of constraint.
    var spelling: String {
        switch self {
        case .conformance: "conforms to"
        case .sameType:    "is"
        case .superclass:  "inherits"
        case .sameShape:   "is the same shape as"
        }
    }
}

package struct ConditionalConformance {
    /// A prefix with which to prepend availability constraints.
    package var availabilityPrefix: String = "Available when"
    /// A prefix with which to prepend conformance constraints.
    package var conformancePrefix: String = "Conforms when"
    /// The natural language text that describes the conformance constraints.
    package var conformanceText: [any Markup]
    
    /// Additional parameters to consider when rendering conformance constraints.
    package struct ConstraintRenderOptions {
        /// Whether the symbol is a leaf symbol, such as a function or a property.
        package let isLeaf: Bool
        
        /// The name of the parent symbol.
        package let parentName: String?
        
        /// The symbol name of `Self`.
        package let selfName: String
        
        package init(isLeaf: Bool, parentName: String?, selfName: String) {
            self.isLeaf = isLeaf
            self.parentName = parentName
            self.selfName = selfName
        }
    }
    
    /// Creates a conditional conformance from either the constraints collected from a relationship or the symbol's availability constraints.
    /// 
    /// - Parameters:
    ///   - conformanceConstraints: The constraints that were collected from a relationship to the symbol, if any.
    ///   - availabilityConstraints: The constraints that the symbol itself is available under, if any.
    ///   - options: The options to apply while rendering.
    package init?(
        conformanceConstraints: [Constraint]?,
        availabilityConstraints: [Constraint]?,
        options: ConstraintRenderOptions
    ) {
        var genericConstraints = conformanceConstraints ?? availabilityConstraints ?? []
        
        guard !genericConstraints.isEmpty else { return nil }
        
        // Groom somewhat a constraint list coming from the Swift compiler.
        let constraints = Self.filterConstraints(genericConstraints, options: options)

        // If no valid constraints are left return `nil`.
        guard !constraints.isEmpty else { return nil }
        
        // Checks if all requirements are on the same type & relation.
        let areRequirementsSameTypeAndRelation = constraints.allSatisfy { constraint in
            return (constraints[0].leftTypeName == constraint.leftTypeName)
                && (constraints[0].kind == constraint.kind)
        }
        
        // If all constraints are on the same type, fold the constraints and return
        if areRequirementsSameTypeAndRelation {
            self.conformanceText = Self.groupRequirements(constraints) + [Text(".")]
            return
        }

        // Render all constraints as a sentence.
        let separators = EnglishLanguage.listSeparators(itemsCount: constraints.count)
            .map { Text($0) }

        let rendered = constraints.map { constraint -> [any Markup] in
            return [
                InlineCode(Self.displayNameForConformingType(constraint.leftTypeName)),
                Text(constraint.kind.spelling.spaceDelimited),
                InlineCode(constraint.rightTypeName)
            ]
        }
        
        // Adds "," or ", and" to the requirements wherever necessary.
        var merged: [any Markup] = []
        merged.reserveCapacity(rendered.count * 4) // 3 for each constraint and 1 for each separator
        for (constraint, separator) in zip(rendered, separators) {
            merged.append(contentsOf: constraint)
            merged.append(separator)
        }
        merged.append(contentsOf: rendered.last!)
        merged.append(Text("."))
        
        self.conformanceText = merged
    }
    
    /// Filters the list of constraints to the significant constraints only.
    ///
    /// This method removes symbol graph constraints on `Self` that are always fulfilled.
    private static func filterConstraints(_ constraints: [Constraint], options: ConstraintRenderOptions) -> [Constraint] {
        return constraints
            .filter { constraint -> Bool in
                let leftTypeIsSelf    = constraint.leftTypeName == "Self"
                let rightTypeIsParent = constraint.rightTypeName == options.parentName
                let rightTypeIsSelf   = constraint.rightTypeName == options.selfName
                
                if options.isLeaf {
                    // Leaf symbol.
                    if leftTypeIsSelf && rightTypeIsParent {
                        // The Swift compiler will sometimes include a constraint's to `Self`'s type,
                        // filter those generic constraints out.
                        return false
                    }
                    return true
                } else {
                    // Non-leaf symbol.
                    if leftTypeIsSelf && rightTypeIsSelf {
                        // The Swift compiler will sometimes include a constraint's to `Self`'s type,
                        // filter those generic constraints out.
                        return false
                    }
                    return true
                }
            }
    }
    
    /// Groups all input requirements into a single multipart requirement.
    ///
    /// For example, converts the following repetitive constraints:
    /// ```
    /// Key conforms to Hashable, Key conforms to Equatable, Key conforms to Codable
    /// ```
    /// to the shorter version of:
    /// ```
    /// Key conforms to Hashable, Equatable, and Codable
    /// ```
    /// All requirements must be on the same type and with the same
    /// relation kind, for example, "is a" or "conforms to". The `conformances` parameter
    /// contains at least one requirement.
    private static func groupRequirements(_ constraints: [Constraint]) -> [any Markup] {
        precondition(!constraints.isEmpty)
        
        let separators = EnglishLanguage.listSeparators(itemsCount: constraints.count)

        // Two leading elements (the conforming type and the relation), then the
        // constraint type names interleaved with separators.
        var result: [any Markup] = []
        result.reserveCapacity(2 + constraints.count + separators.count)

        result.append(InlineCode(displayNameForConformingType(constraints[0].leftTypeName)))
        result.append(Text(constraints[0].kind.spelling.spaceDelimited))

        for (index, constraint) in constraints.enumerated() {
            result.append(InlineCode(constraint.rightTypeName))
            // `separators` may be shorter than `constraints`, so the last items have no trailing separator.
            if index < separators.count {
                result.append(Text(separators[index]))
            }
        }

        return result
    }
    
    private static let selfPrefix = "Self."
    
    /// Returns, modified if necessary, a conforming type's name for rendering.
    private static func displayNameForConformingType(_ typeName: String) -> String {
        if typeName.hasPrefix(Self.selfPrefix) {
            return String(typeName.dropFirst(Self.selfPrefix.count))
        }
        return typeName
    }
}

private extension String {
    /// Returns the string surrounded by spaces.
    var spaceDelimited: String { return " \(self) "}
}
