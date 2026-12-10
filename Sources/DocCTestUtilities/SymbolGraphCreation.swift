/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2021-2025 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

package import Foundation
package import SymbolKit
@testable package import SwiftDocC
import DocCCommon

// MARK: - Symbol Graph objects

package func makeSymbolGraph(
    moduleName: String,
    platform: SymbolGraph.Platform = .init(),
    symbols: [SymbolGraph.Symbol] = [],
    relationships: [SymbolGraph.Relationship] = []
) -> SymbolGraph {
    return SymbolGraph(
        metadata: makeMetadata(),
        module: makeModule(moduleName: moduleName, platform: platform),
        symbols: symbols,
        relationships: relationships
    )
}

package func makeMetadata(major: Int = 0, minor: Int = 6, patch: Int = 0) -> SymbolGraph.Metadata {
    SymbolGraph.Metadata(
        formatVersion: SymbolGraph.SemanticVersion(major: major, minor: minor, patch: patch),
        generator: "unit-test"
    )
}

package func makeModule(moduleName: String, platform: SymbolGraph.Platform = .init()) -> SymbolGraph.Module {
    SymbolGraph.Module(name: moduleName, platform: platform)
}

// MARK: Line List

package func makeLineList(
    docComment: String,
    moduleName: String?,
    startOffset: SymbolGraph.LineList.SourceRange.Position = defaultSymbolPosition,
    url: URL = defaultSymbolURL
) -> SymbolGraph.LineList {
    SymbolGraph.LineList(
        // Create a `LineList/Line` for each line of the doc comment and calculate a realistic range for each line.
        docComment.components(separatedBy: .newlines)
            .enumerated()
            .map { lineOffset, line in
                SymbolGraph.LineList.Line(
                    text: line,
                    range: SymbolGraph.LineList.SourceRange(
                        start: .init(line: startOffset.line + lineOffset, character: startOffset.character),
                        end:   .init(line: startOffset.line + lineOffset, character: startOffset.character + line.count)
                    )
                )
            },
        // We want to include the file:// scheme here
        uri: url.absoluteString,
        moduleName: moduleName
    )
}

package func makeMixins(_ mixins: [any Mixin]) -> [String: any Mixin] {
    [String: any Mixin](
        mixins.map { (type(of: $0).mixinKey, $0) },
        uniquingKeysWith: { old, _ in old /* Keep the first encountered value */ }
    )
}

// MARK: Symbol

package func makeSymbol(
    id: String,
    language: SourceLanguage = .swift,
    kind kindID: SymbolGraph.Symbol.KindIdentifier,
    pathComponents: [String],
    docComment: String? = nil,
    moduleName: String? = nil,
    accessLevel: SymbolGraph.Symbol.AccessControl = .init(rawValue: "public"), // Defined internally in SwiftDocC
    location: (position: SymbolGraph.LineList.SourceRange.Position, url: URL)? = (defaultSymbolPosition, defaultSymbolURL),
    signature: SymbolGraph.Symbol.FunctionSignature? = nil,
    availability: [SymbolGraph.Symbol.Availability.AvailabilityItem]? = nil,
    declaration: [SymbolGraph.Symbol.DeclarationFragments.Fragment]? = nil,
    subHeading: [SymbolGraph.Symbol.DeclarationFragments.Fragment]? = nil,
    otherMixins: [any Mixin] = []
) -> SymbolGraph.Symbol {
    guard let title = pathComponents.last else {
        preconditionFailure("Need at least one path component to name the symbol")
    }
    
    var mixins = otherMixins // Earlier mixins are prioritized if there are duplicates
    if let location {
        mixins.append(SymbolGraph.Symbol.Location(uri: location.url.absoluteString /* we want to include the file:// scheme */, position: location.position))
    }
    if let signature {
        mixins.append(signature)
    }
    if let availability {
        mixins.append(SymbolGraph.Symbol.Availability(availability: availability))
    }
    let names: SymbolGraph.Symbol.Names
    let declarationFragments: [SymbolGraph.Symbol.DeclarationFragments.Fragment]
    if let declaration {
        names = .init(title: title, navigator: declaration, subHeading: subHeading ?? declaration, prose: nil)
        declarationFragments = declaration
    } else {
        names = makeSymbolNames(name: title, kind: kindID, language: language)
        declarationFragments = makeSimplifiedDeclaration(name: title, kind: kindID, language: language)
    }
    mixins.append(SymbolGraph.Symbol.DeclarationFragments(declarationFragments: declarationFragments))
    
    return SymbolGraph.Symbol(
        identifier: SymbolGraph.Symbol.Identifier(precise: id, interfaceLanguage: language.id),
        names: names,
        pathComponents: pathComponents,
        docComment: docComment.map {
            makeLineList(
                docComment: $0,
                moduleName: moduleName,
                startOffset: location?.position ?? defaultSymbolPosition,
                url: location?.url ?? defaultSymbolURL
            )
        },
        accessLevel: accessLevel,
        kind: makeSymbolKind(kindID),
        mixins: makeMixins(mixins)
    )
}

package func makeAvailabilityItem(
    domainName: String,
    introduced: SymbolGraph.SemanticVersion? = nil,
    deprecated: SymbolGraph.SemanticVersion? = nil,
    obsoleted: SymbolGraph.SemanticVersion? = nil,
    renamed: String? = nil,
    unconditionallyDeprecated: Bool = false,
    unconditionallyUnavailable: Bool = false
) -> SymbolGraph.Symbol.Availability.AvailabilityItem {
    return SymbolGraph.Symbol.Availability.AvailabilityItem(domain: .init(rawValue: domainName), introducedVersion: introduced, deprecatedVersion: deprecated, obsoletedVersion: obsoleted, message: nil, renamed: renamed, isUnconditionallyDeprecated: unconditionallyDeprecated, isUnconditionallyUnavailable: unconditionallyUnavailable, willEventuallyBeDeprecated: false)
}

package func makeSymbolNames(name: String, kind: SymbolGraph.Symbol.KindIdentifier, language: SourceLanguage) -> SymbolGraph.Symbol.Names {
    SymbolGraph.Symbol.Names(
        title: name,
        navigator: [.init(kind: .identifier, spelling: name, preciseIdentifier: nil)],
        subHeading: makeSimplifiedSubHeading(name: name, kind: kind, language: language),
        prose: nil
    )
}

private func makeSimplifiedDeclaration(name: String, kind: SymbolGraph.Symbol.KindIdentifier, language: SourceLanguage) -> [SymbolGraph.Symbol.DeclarationFragments.Fragment] {
    // For now we use the same test data for subheadings and declarations.
    makeSimplifiedSubHeading(name: name, kind: kind, language: language)
}

private func makeSimplifiedSubHeading(name: String, kind: SymbolGraph.Symbol.KindIdentifier, language: SourceLanguage) -> [SymbolGraph.Symbol.DeclarationFragments.Fragment] {
    let kindSpelling: String?
    switch language {
        case .swift:
        kindSpelling = switch kind {
            case .class:          "class"
            case .struct:         "struct"
            case .enum:           "enum"
            case .protocol:       "protocol"
            case .case:           "case"
            case .typealias:      "typealias"
            case .associatedtype: "associatedtype"
            case .property, .typeProperty:               "var"
            case .method, .typeMethod, .func, .operator: "func"
            case .subscript, .typeSubscript:             "subscript"
            case .extension:                             "extension"
            // Note: This is a very non-exhaustive list of symbol kinds.
            // It's only meant to produce moderately realistic subheadings/declarations for a few common cases.
            // Tests that have more specific requirements should pass explicit subheadings and/or declarations to `makeSymbol(...)`
            default: nil
        }
        case .objectiveC:
        kindSpelling = switch kind {
            case .class:    "@interface"
            case .protocol: "@protocol"
            case .property: "@property"
            // Note: This is a very non-exhaustive list of symbol kinds.
            // It's only meant to produce moderately realistic subheadings/declarations for a few common cases.
            // Tests that have more specific requirements should pass explicit subheadings and/or declarations to `makeSymbol(...)`
            default: nil
        }
        default:
        kindSpelling = nil
    }
    
    guard let kindSpelling else {
        return [.init(kind: .identifier, spelling: name, preciseIdentifier: nil)]
    }
    
    // This is a big simplification but for most tests it's close enough to be useful.
    return [
        .init(kind: .keyword,    spelling: kindSpelling, preciseIdentifier: nil),
        .init(kind: .text,       spelling: " ",          preciseIdentifier: nil),
        .init(kind: .identifier, spelling: name,         preciseIdentifier: nil),
    ]
}

package func makeSymbolKind(_ kindID: SymbolGraph.Symbol.KindIdentifier) -> SymbolGraph.Symbol.Kind {
    var documentationNodeKind: DocumentationNode.Kind {
        switch kindID {
        case .associatedtype: .associatedType
        case .class:          .class
        case .deinit:         .deinitializer
        case .enum:           .enumeration
        case .case:           .enumerationCase
        case .func:           .function
        case .operator:       .operator
        case .`init`:         .initializer
        case .ivar:           .instanceVariable
        case .macro:          .macro
        case .method:         .instanceMethod
        case .namespace:      .namespace
        case .property:       .instanceProperty
        case .protocol:       .protocol
        case .snippet:        .snippet
        case .struct:         .structure
        case .subscript:      .instanceSubscript
        case .typeMethod:     .typeMethod
        case .typeProperty:   .typeProperty
        case .typeSubscript:  .typeSubscript
        case .typealias:      .typeAlias
        case .union:          .union
        case .var:            .globalVariable
        case .module:         .module
        case .extension:      .extension
        case .dictionary:     .dictionary
        case .dictionaryKey:  .dictionaryKey
        case .httpRequest:    .httpRequest
        case .httpParameter:  .httpParameter
        case .httpResponse:   .httpResponse
        case .httpBody:       .httpBody
        default:              .unknown
        }
    }
    return SymbolGraph.Symbol.Kind(parsedIdentifier: kindID, displayName: documentationNodeKind.name)
}

package extension SymbolGraph.Symbol.Availability.AvailabilityItem {
    init(
        domainName: String?,
        introduced: String?,
        deprecated: String?,
        obsoleted: String? = nil,
        message: String? = nil,
        renamed: String? = nil,
        isUnconditionallyDeprecated:  Bool = false,
        isUnconditionallyUnavailable: Bool = false,
        willEventuallyBeDeprecated:   Bool = false
    ) {
        self.init(
            domain: domainName.map { .init(rawValue: $0) },
            introducedVersion: introduced.flatMap { .init(string: $0) },
            deprecatedVersion: deprecated.flatMap { .init(string: $0) },
            obsoletedVersion:   obsoleted.flatMap { .init(string: $0) },
            message: message,
            renamed: renamed,
            isUnconditionallyDeprecated: isUnconditionallyDeprecated,
            isUnconditionallyUnavailable: isUnconditionallyUnavailable,
            willEventuallyBeDeprecated: willEventuallyBeDeprecated
        )
    }
}

// MARK: Relationships

package extension SymbolGraph.Relationship {
    init(
        _ source: String,
        _ kind: SymbolGraph.Relationship.Kind,
        _ target: String,
        targetFallback: String? = nil,
        mixins: [any Mixin] = []
    ) {
        self.init(source: source, target: target, kind: kind, targetFallback: targetFallback)
        self.mixins = makeMixins(mixins)
    }
}

// MARK: Constants

private let defaultSymbolPosition = SymbolGraph.LineList.SourceRange.Position(line: 11, character: 17) // an arbitrary non-zero start position
private let defaultSymbolURL = URL(fileURLWithPath: "/Users/username/path/to/SomeFile.swift")
