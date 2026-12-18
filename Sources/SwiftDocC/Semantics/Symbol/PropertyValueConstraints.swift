/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import SymbolKit

/// A constraint on the value of a property, like a dictionary key or an HTTP parameter.
enum PropertyValueConstraint {
    /// The value of the property if it isn't specified.
    case defaultValue(SymbolGraph.AnyScalar)
    /// The smallest allowed value, inclusive.
    case minimum(SymbolGraph.AnyNumber)
    /// The largest allowed value, inclusive.
    case maximum(SymbolGraph.AnyNumber)
    /// The smallest allowed value, exclusive.
    case minimumExclusive(SymbolGraph.AnyNumber)
    /// The largest allowed value, exclusive.
    case maximumExclusive(SymbolGraph.AnyNumber)
    /// The smallest allowed length of the value.
    case minimumLength(Int)
    /// The largest allowed length of the value.
    case maximumLength(Int)
    /// The values that the property allows.
    case allowedValues([SymbolGraph.AnyScalar])
    /// The declaration fragments of each type that the property allows.
    case allowedTypes([[SymbolGraph.Symbol.DeclarationFragments.Fragment]])
}

extension SymbolGraph.Symbol {
    /// The constraints on the value of this property, in the order that the documentation lists them.
    ///
    /// The allowed types are only included if there's more than one, because a single allowed type is the same as the property's declaration.
    var propertyValueConstraints: [PropertyValueConstraint] {
        var constraints: [PropertyValueConstraint] = []
        if let value = defaultValue {
            constraints.append(.defaultValue(value))
        }
        if let value = minimum {
            constraints.append(.minimum(value))
        }
        if let value = maximum {
            constraints.append(.maximum(value))
        }
        if let value = minimumExclusive {
            constraints.append(.minimumExclusive(value))
        }
        if let value = maximumExclusive {
            constraints.append(.maximumExclusive(value))
        }
        if let value = minimumLength {
            constraints.append(.minimumLength(value))
        }
        if let value = maximumLength {
            constraints.append(.maximumLength(value))
        }
        if let values = allowedValues {
            constraints.append(.allowedValues(values))
        }
        if let allowedTypes = typeDetails?.compactMap(\.fragments), allowedTypes.count > 1 {
            constraints.append(.allowedTypes(allowedTypes))
        }
        return constraints
    }

    /// Whether this property is deprecated on any platform.
    var isDeprecatedOnAnyPlatform: Bool {
        availability?.contains(where: { $0.isUnconditionallyDeprecated || $0.deprecatedVersion != nil }) == true
    }

    /// The version that this property was introduced in on the first platform in its availability that has an introduced version.
    var firstIntroducedVersion: SymbolGraph.SemanticVersion? {
        availability?.lazy.compactMap(\.introducedVersion).first
    }
}
