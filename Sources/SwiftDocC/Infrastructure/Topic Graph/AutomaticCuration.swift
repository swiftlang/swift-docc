/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2021-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

private import Foundation
private import Markdown
@preconcurrency import SymbolKit
private import DocCCommon

private let automaticSeeAlsoLimit: Int = {
    ProcessInfo.processInfo.environment["DOCC_AUTOMATIC_SEE_ALSO_LIMIT"].flatMap { Int($0) } ?? 15
}()

/// A set of functions that add automatic symbol curation to a topic graph.
public struct AutomaticCuration {
    /// A value type to store an automatically curated task group and its sorting index.
    struct ReferenceGroup {
        let title: String
        let sortOrder: Int
        var references = [ResolvedTopicReference]()
        
        init(title: String, sortOrder: Int = 0, references: [ResolvedTopicReference] = []) {
            self.title = title
            self.sortOrder = sortOrder
            self.references = references
        }
    }
    
    /// A mapping between a symbol kind and its matching group.
    typealias ReferenceGroupIndex = [SymbolGraph.Symbol.KindIdentifier: ReferenceGroup]
    
    /// A static list of predefined groups for each supported kind of symbol.
    static var groups: ReferenceGroupIndex {
        return groupKindOrder.enumerated().reduce(into: ReferenceGroupIndex()) { (result, next) in
            result[next.element] = ReferenceGroup(title: AutomaticCuration.groupTitle(for: next.element), sortOrder: next.offset)
        }
    }
    
    /// Automatic curation task group.
    typealias TaskGroup = (title: String?, references: [ResolvedTopicReference])
    
    /// Returns a list of "automatic curation" task groups, organized by their symbol kind or page kind, with the given traits for the given documentation node.
    /// - Parameters:
    ///   - node: The node to generate "automatic curation" task groups for.
    ///   - variantsTraits: The variant traits to filter the automatic curation task groups for.
    ///   - context: The context to lookup entities and topic graph edges in.
    /// - Returns: A list of title and references pairs.
    static func topics(
        for node: DocumentationNode,
        withTraits variantsTraits: Set<DocumentationDataVariantsTrait>,
        context: DocumentationContext
    ) throws -> [TaskGroup] {
        let languagesFilter = SmallSourceLanguageSet(variantsTraits.compactMap(\.sourceLanguage))
        
        // Because the `TopicGraph` uses the same nodes for both language representations and doesn't have awareness of language specific edges,
        // it can't correctly determine language specific automatic curation. Instead we ask the `PathHierarchy` which is source-language-aware.
        let children = context.linkResolver.localResolver.directDescendants(of: node.reference, languagesFilter: languagesFilter)
            .sorted(by: \.path)
        
        return try topics(
            for: children,
            inInheritedSymbolsAPICollection: GeneratedDocumentationTopics.isInheritedSymbolsAPICollectionNode(node.reference, in: context.topicGraph),
            withTraits: variantsTraits,
            context: context
        )
    }
    
    /// Organizes the given list of references into "automatic curation" task groups based on their symbol kind or page kind.
    /// - Parameters:
    ///   - references: The list of references to organize into "automatic curation" task groups.
    ///   - inInheritedSymbolsAPICollection: Whether or not this automatic curation is for a "inherited symbols" API collection.
    ///   - variantsTraits: The variant traits to filter the automatic curation task groups for.
    ///   - context: The context to lookup entities and topic graph edges in.
    /// - Returns: A list of title and references pairs.
    static func topics(
        for references: [ResolvedTopicReference],
        inInheritedSymbolsAPICollection: Bool,
        withTraits variantsTraits: Set<DocumentationDataVariantsTrait>,
        context: DocumentationContext
    ) throws -> [TaskGroup] {
        try references
            .reduce(into: AutomaticCuration.groups) { groupsIndex, reference in
                guard let topicNode = context.topicGraph.nodeWithReference(reference),
                      !topicNode.isEmptyExtension,
                      topicNode.shouldAutoCurateInCanonicalLocation
                else {
                    return
                }
                
                // Skip members of "inherited" API collections unless the automatic curation is for an Inherited API collection.
                guard inInheritedSymbolsAPICollection
                   || !(context.topicGraph.reverseEdges[reference] ?? []).contains(where: { GeneratedDocumentationTopics.isInheritedSymbolsAPICollectionNode($0, in: context.topicGraph) })
                else {
                    return
                }

                // If this symbol is an overload group and all its overloaded children were manually
                // curated elsewhere, skip it so it doesn't clutter the curation hierarchy with a
                // duplicate symbol.
                if let overloads = context.linkResolver.localResolver.overloads(ofGroup: reference), overloads.isEmpty {
                    return
                }

                let childNode = try context.entity(with: reference)
                guard let childSymbol = childNode.semantic as? Symbol else {
                    return
                }
                
                // If we have a specific trait to collect topics for, we only want
                // to include children that have a kind available for that trait.
                //
                // Otherwise, we'll fall back to the first kind variant.
                let childSymbolKindIdentifier: SymbolGraph.Symbol.KindIdentifier?
                if !variantsTraits.isEmpty {
                    if let matchingTrait = variantsTraits.first(where: { childSymbol.kindVariants[$0] != nil }) {
                        childSymbolKindIdentifier = childSymbol.kindVariants[matchingTrait]?.identifier
                    } else {
                        childSymbolKindIdentifier = nil
                    }
                } else {
                    childSymbolKindIdentifier = childSymbol.kindVariants.firstValue?.identifier
                }
                
                if let childSymbolKindIdentifier {
                    groupsIndex[childSymbolKindIdentifier]?.references.append(reference)
                }
            }
            .lazy
            // Sort the groups in the order intended for rendering
            .sorted(by: \.value.sortOrder)
            // Map to sorted tuples
            .compactMap { groupIndex in
                let group = groupIndex.value
                guard !group.references.isEmpty else { return nil }
                return (title: group.title, references: group.references.sorted(by: \.path))
            }
    }
    
    /// Returns a list of automatically curated See Also task groups for the given documentation node.
    /// - Parameters:
    ///   - node: A node for which to generate a See Also group.
    ///   - context: A documentation context.
    /// - Returns: A group title and the group's references or links.
    ///   `nil` if the method can't find any relevant links to automatically generate a See Also content.
    static func seeAlso(
        for node: DocumentationNode,
        withTraits variantsTraits: Set<DocumentationDataVariantsTrait>,
        context: DocumentationContext,
        renderContext: RenderContext?,
        renderer: DocumentationContentRenderer
    ) -> TaskGroup? {
        if (node.options?.automaticSeeAlsoEnabled ?? context.options?.automaticSeeAlsoEnabled) == false {
            return nil
        }
        
        // FIXME: A single canonical path may still be insufficient for variants with multiple languages.
        // First try getting the canonical path from a render context, default to the documentation context
        guard let canonicalPath = renderContext?.store.content(for: node.reference)?.canonicalPath ?? context.shortestFinitePath(to: node.reference),
              let parentReference = canonicalPath.last
        else {
            // If the symbol is not curated or is a root symbol, no See Also please.
            return nil
        }
        
        let variantLanguages = SmallSourceLanguageSet(variantsTraits.compactMap(\.sourceLanguage))
        
        func isRelevant(_ filteredGroup: DocumentationContentRenderer.ReferenceGroup) -> Bool {
            // Check if the task group is filtered to a subset of languages
            if let languageFilter = filteredGroup.languageFilter,
               languageFilter.isDisjoint(with: variantLanguages)
            {
                // This group is only applicable to other languages than the given variant traits.
                return false
            }
            
            // Otherwise, check that the group contains the this reference.
            return filteredGroup.references.contains(node.reference)
        }
        
        func filterReferences(_ references: [ResolvedTopicReference]) -> [ResolvedTopicReference] {
            Array(
                references
                .filter { reference in
                    // Don't include the current node.
                    reference != node.reference
                    &&
                    // Don't include nodes that aren't available in any of the given traits.
                    !context.sourceLanguages(for: reference).isDisjoint(with: variantLanguages)
                }
                // Don't create too long See Also sections
                .prefix(automaticSeeAlsoLimit)
            )
        }
        
        func linkingGroup(in parent: ResolvedTopicReference) -> DocumentationContentRenderer.ReferenceGroup? {
            renderContext?.store.content(for: parent)?.taskGroups?.first(where: isRelevant)
                ?? renderer.taskGroups(for: parent)?.first(where: isRelevant)
        }

        // Preserve authored curation, including single-member groups, when it applies to this language.
        // A group without a language filter can still belong to a language-specific container.
        var group = linkingGroup(in: parentReference)
        if node.kind.isSymbol, node.availableSourceLanguages.count > 1,
           variantLanguages.count == 1, let language = variantLanguages.first,
           group == nil || !context.sourceLanguages(for: parentReference).contains(language)
        {
            let parents = context.parents(of: node.reference)
            guard parents.count > 1,
                  let container = context.linkResolver.localResolver.breadcrumbs(of: node.reference, in: language)?.last,
                  container != parentReference, parents.contains(container),
                  context.sourceLanguages(for: container).contains(language)
            else {
                return nil
            }
            group = linkingGroup(in: container)
        }

        guard let group, group.references.count > 1 else {
            return nil
        }

        return (title: group.title, references: filterReferences(group.references))
    }
}

extension AutomaticCuration {
    /// Returns a topics group title for the given symbol kind.
    /// - Parameter symbolKind: A symbol kind, such as a protocol or a variable.
    /// - Returns: A group title for symbols of the given kind.
    static func groupTitle(`for` symbolKind: SymbolGraph.Symbol.KindIdentifier) -> String {
        switch symbolKind {
            case .`associatedtype`: return "Associated types"
            case .`class`: return "Classes"
            case .`deinit`: return "Deinitializers"
            case .`enum`: return "Enumerations"
            case .`case`: return "Enumeration cases"
            case .dictionary: return "Dictionaries"
            case .extension: return "Extensions"
            case .`func`: return "Functions"
            case .httpRequest: return "Endpoints"
            case .`operator`: return "Operators"
            case .`init`: return "Initializers"
            case .ivar: return "Instance variables"
            case .macro: return "Macros"
            case .`method`: return "Instance methods"
            case .namespace: return "Namespaces"
            case .`property`: return "Instance properties"
            case .`protocol`: return "Protocols"
            case .`struct`: return "Structures"
            case .`subscript`: return "Subscripts"
            case .`typeMethod`: return "Type methods"
            case .`typeProperty`: return "Type properties"
            case .`typeSubscript`: return "Type subscripts"
            case .`typealias`: return "Type aliases"
            case .union: return "Unions"
            case .`var`: return "Variables"
            case .module: return "Modules"
            case .extendedModule: return "Extended modules"
            case .extendedClass: return "Extended classes"
            case .extendedStructure: return "Extended structures"
            case .extendedEnumeration: return "Extended enumerations"
            case .extendedProtocol: return "Extended protocols"
            case .unknownExtendedType: return "Extended types"
            default: return "Symbols"
        }
    }

    /// The order of symbol kinds when grouped automatically.
    ///
    /// Add a symbol kind to `KindIdentifier.noPageKinds` if it should not generate a page in the
    /// documentation hierarchy.
    static let groupKindOrder: [SymbolGraph.Symbol.KindIdentifier] = [
        .namespace,

        .`class`,
        .`protocol`,
        .`struct`,
        .`union`,
        .`httpRequest`,
        .`dictionary`,
        .`var`,
        .`func`,
        .`operator`,
        .`macro`,

        .`associatedtype`,
        .`case`,
        .`init`,
        .`deinit`,
        .`ivar`,
        .`property`,
        .`method`,
        .`subscript`,

        .`typealias`,
        .`typeProperty`,
        .`typeMethod`,
        .`enum`,
        .`typeSubscript`,
        
        .extendedModule,
        .extendedClass,
        .extendedProtocol,
        .extendedStructure,
        .extendedEnumeration,
        .unknownExtendedType,

        .extension,
    ]
}
