/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2025-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

private import Foundation

//TODO: rdar://166607119 consider an alternative to a semantic visitor for this work
/// Visits the semantic structure of a documentation node and returns a ``MarkdownOutputNode``
struct MarkdownOutputSemanticVisitor: SemanticVisitor {
    
    let context: DocumentationContext
    let documentationNode: DocumentationNode
    let identifier: ResolvedTopicReference
    var markdownWalker: MarkdownOutputMarkupWalker
    var manifest: MarkdownOutputManifest?
    
    init(context: DocumentationContext, node: DocumentationNode) {
        self.context = context
        self.documentationNode = node
        self.identifier = node.reference
        self.markdownWalker = MarkdownOutputMarkupWalker(context: context, identifier: identifier)
    }
    
    typealias Result = MarkdownOutputNode?
    
    // Tutorial processing
    private var sectionIndex = 0
    private var stepIndex = 0
    private var lastCode: Code?
    
    mutating func createOutput() -> MarkdownOutputNode? {
        visit(documentationNode.semantic)
    }
}

private extension MarkdownOutputSemanticVisitor {
    /// Finds the name of the module that owns the given reference, by walking up its curation ancestors
    /// looking for the nearest symbol.
    ///
    /// Based on the logic from ``RenderNodeTranslator/visitArticle(_:)``
    func nearestCuratingModuleName(for reference: ResolvedTopicReference) -> String? {
        for ancestor in context.topicGraph.reverseEdgesGraph.breadthFirstSearch(from: reference) {
            guard let moduleReference = (try? context.entity(with: ancestor).semantic as? Symbol)?.moduleReference else {
                continue
            }
            return context.moduleName(forModuleReference: moduleReference).symbolName
        }
        return nil
    }
}

// MARK: - Manifest construction
extension MarkdownOutputSemanticVisitor {
    
    mutating func add(target: ResolvedTopicReference, type: MarkdownOutputManifest.RelationshipType, subtype: RelationshipsGroup.Kind?) {
        add(targetIdentifier: target.path, type: type, subtype: subtype)
    }
    
    mutating func add(fallbackTarget: String, type: MarkdownOutputManifest.RelationshipType, subtype: RelationshipsGroup.Kind?) {
        add(targetIdentifier: fallbackTarget, type: type, subtype: subtype)
    }
    
    mutating func add(targetIdentifier: String, type: MarkdownOutputManifest.RelationshipType, subtype: RelationshipsGroup.Kind?) {
        let relationship = MarkdownOutputManifest.Relationship(sourceIdentifier: identifier.path, relationshipType: type, subtype: subtype, targetIdentifier: targetIdentifier)
        manifest?.relationships.insert(relationship)
    }
}

// MARK: - Automatic curation

extension MarkdownOutputSemanticVisitor {

    /// The variant trait to generate automatic curation for.
    ///
    /// Unlike render nodes, which describe every language representation of a page in a single document, the markdown
    /// output only describes the page's primary language, so only that language's curation is included.
    var automaticCurationTrait: DocumentationDataVariantsTrait {
        DocumentationDataVariantsTrait(sourceLanguage: documentationNode.sourceLanguage)
    }

    /// Renders automatically generated task groups, adding a "Topics" heading if the page doesn't already have one.
    ///
    /// Each group becomes a level 3 heading followed by a link to each of its references, in the same "link, then abstract"
    /// format as an authored link list. Empty groups—and the "Topics" heading itself—are only rendered if there's something to render.
    ///
    /// - Parameters:
    ///   - groups: The automatically generated task groups to render, in the order they should appear.
    ///   - hasTopicsHeading: Whether the page already has a "Topics" heading. If it doesn't, and this call renders any
    ///     groups, a heading is added and this value is set to `true` so that later calls don't add a second one.
    mutating func visit(automaticTaskGroups groups: [AutomaticCuration.TaskGroup], hasTopicsHeading: inout Bool) {
        let groups = groups.filter { !$0.references.isEmpty }
        guard !groups.isEmpty else { return }

        if !hasTopicsHeading {
            markdownWalker.visit(Heading(level: 2, Text("Topics")))
            hasTopicsHeading = true
        }

        // Copied to a local because the walker requires exclusive access to `self` for the duration of the closure below.
        let context = self.context
        markdownWalker.withRenderingLinkList {
            for group in groups {
                // Automatically generated task groups always have a title.
                $0.visit(Heading(level: 3, Text(group.title ?? "Symbols")))
                for reference in group.references {
                    // Rendering the reference as markup—instead of formatting a link directly—reuses the walker's link
                    // handling, which resolves the link's title, appends the target's abstract, and records the
                    // "belongs to topic" relationship for the manifest.
                    if context.documentationCache[reference]?.semantic is Symbol {
                        $0.visit(Paragraph(SymbolLink(destination: reference.absoluteString)))
                    } else {
                        $0.visit(Paragraph(Link(destination: reference.absoluteString)))
                    }
                }
            }
        }
    }

    /// The automatically generated task groups for the given automatic task group sections with the given render position preference.
    func automaticTaskGroups(
        _ sections: [AutomaticTaskGroupSection],
        at position: AutomaticTaskGroupSection.PositionPreference
    ) -> [AutomaticCuration.TaskGroup] {
        sections
            .filter { $0.renderPositionPreference == position }
            .map { (title: $0.title, references: $0.references) }
    }
}

// MARK: Article Output
extension MarkdownOutputSemanticVisitor {
    
    mutating func visitArticle(_ article: Article) -> MarkdownOutputNode? {
        let framework = nearestCuratingModuleName(for: identifier) ?? context.inputs.displayName
        var metadata = MarkdownOutputNode.Metadata(documentType: .article, identifier: identifier.path, title: article.title?.plainText ?? identifier.lastPathComponent, framework: framework)
                
        let document = MarkdownOutputManifest.Document(
            identifier: identifier.path,
            documentType: .article,
            title: metadata.title
        )
        
        manifest = MarkdownOutputManifest(title: context.inputs.displayName, documents: [document])
        
        if let platforms = article.availability.makePlatforms(context.currentBetaPlatforms) {
            metadata.availability = platforms.map { .init($0) }
        }
        metadata.role = DocumentationContentRenderer.roleForArticle(article, nodeKind: documentationNode.kind).rawValue
        markdownWalker.visit(article.title)
        markdownWalker.visit(article.abstract)
        markdownWalker.visit(section: article.discussion)
        
        // Only care about references from these sections
        markdownWalker.outgoingReferences = []
        let markdownBeforeTopics = markdownWalker.markdown
        markdownWalker.withRenderingLinkList {
            $0.visit(section: article.topics, addingHeading: "Topics")
        }
        // The walker reverts a section that turns out to have no content, so comparing the markdown is the only reliable
        // way to know whether an authored "Topics" heading was added.
        var hasTopicsHeading = markdownWalker.markdown != markdownBeforeTopics

        // Place "top" rendering preference automatic task groups after any authored task groups but before automatic curation.
        visit(
            automaticTaskGroups: automaticTaskGroups(article.automaticTaskGroups, at: .top),
            hasTopicsHeading: &hasTopicsHeading
        )

        // If there's no authored curation and no automatic task groups, curate this page's children in groups named after
        // their kind, matching `RenderNodeTranslator.visitArticle(_:)`.
        if article.topics?.taskGroups.isEmpty ?? true, article.automaticTaskGroups.isEmpty {
            let alreadyCurated = Set(markdownWalker.outgoingReferences.map(\.sourceIdentifier))
            let generatedGroups = (try? AutomaticCuration.topics(
                for: documentationNode,
                withTraits: [automaticCurationTrait],
                context: context
            ))?.compactMap { group -> AutomaticCuration.TaskGroup? in
                // Remove references that have already been curated, and groups left with no references.
                let references = group.references.filter { !alreadyCurated.contains($0.path) }
                guard !references.isEmpty else { return nil }
                return (title: group.title, references: references)
            } ?? []

            visit(automaticTaskGroups: generatedGroups, hasTopicsHeading: &hasTopicsHeading)
        }

        // Place "bottom" rendering preference automatic task groups after automatic curation.
        visit(
            automaticTaskGroups: automaticTaskGroups(article.automaticTaskGroups, at: .bottom),
            hasTopicsHeading: &hasTopicsHeading
        )

        markdownWalker.withRenderingLinkList {
            $0.visit(section: article.seeAlso, addingHeading: "See also")
        }

        manifest?.relationships.formUnion(markdownWalker.outgoingReferences)
        return MarkdownOutputNode(metadata: metadata, markdown: markdownWalker.markdown)
    }
}

import Markdown

// MARK: Symbol Output
extension MarkdownOutputSemanticVisitor {
    
    mutating func visitSymbol(_ symbol: Symbol) -> MarkdownOutputNode? {
        let inputs = context.inputs
        let framework = context.moduleName(forModuleReference: symbol.moduleReference).symbolName
        var metadata = MarkdownOutputNode.Metadata(documentType: .symbol, identifier: identifier.path, title: symbol.title, framework: framework)
        
        metadata.symbol = .init(symbol, context: context)
        metadata.role = symbol.kind.displayName
        
        let document = MarkdownOutputManifest.Document(
            identifier: identifier.path,
            documentType: .symbol,
            title: metadata.title
        )
        manifest = MarkdownOutputManifest(title: inputs.displayName, documents: [document])
        
        // Availability
        if let platforms = symbol.consolidatedAvailability.firstValue?.makePlatforms(context.currentBetaPlatforms) {
            metadata.availability = platforms.map { .init($0) }
        }
                 
        if symbol.consolidatedAvailability.firstValue?.isDeprecated == true || symbol.deprecatedSummaryVariants[.swift] != nil {
            metadata.isDeprecated = true
        }
        
        // Content
        
        markdownWalker.visit(Heading(level: 1, Text(symbol.title)))
        markdownWalker.visit(symbol.abstract)
        
        // Declarations
        
        // The main declaration is [[Platform] : Declaration]
        // Alternate declarations are [[Platform] : [Declaration]]
        let declarations = symbol.declaration.expandingPlatformsAndSorting()
            
        // Obtain the alternate declarations
        let alternates = symbol.alternateDeclarationVariants[.swift]?.expandingPlatformsAndSorting()
           
        func addAlternates(for platforms: [PlatformName?]) {
            if let (_, alternateDeclarations) = alternates?.first(where: { $0.0 == platforms }) {
                for alt in alternateDeclarations {
                    let code = CodeBlock(alt.spelling())
                    markdownWalker.visit(code)
                }
            }
        }
        
        if declarations.count == 1 {
            let (platforms, declaration) = declarations[0]
            let code = CodeBlock(declaration.spelling())
            markdownWalker.visit(code)
            addAlternates(for: platforms)
        } else {
            for (platforms, declaration) in declarations {
                let platformNames = platforms
                    .compactMap { $0?.displayName }
                    .joined(separator: ", ")
                markdownWalker.visitParagraph(Paragraph(Text("\(platformNames):")))
                markdownWalker.visit(CodeBlock(declaration.spelling()))
                addAlternates(for: platforms)
            }
        }
        
        // Deprecation message
        // Call out deprecated symbols in the text, with the message if there is one.
        let deprecationMessage = symbol.deprecatedSummaryVariants[.swift]?.content
        if deprecationMessage != nil || metadata.isDeprecated == true {
            var blocks: [any BlockMarkup] = [Paragraph([Text("Deprecated")])]
            blocks.append(contentsOf: (deprecationMessage ?? []).compactMap { $0 as? any BlockMarkup })
            markdownWalker.visit(BlockQuote(blocks))
        }
                
        // HTTP endpoint

        visit(httpEndpointSection: symbol.httpEndpointSection)

        // Parameters
        
        if let parametersSection = symbol.parametersSection, parametersSection.parameters.isEmpty == false {
            markdownWalker.visit(Heading(level: 2, Text(ParametersSection.title ?? "Parameters")))
            for parameter in parametersSection.parameters {
                markdownWalker.visit(Paragraph(InlineCode(parameter.name)))
                markdownWalker.visit(container: MarkupContainer(parameter.contents))
            }
        }
        
        // REST and property list sections, in the same order as `RenderNodeTranslator.visitSymbol(_:)`

        visit(httpParametersSection: symbol.httpParametersSection)
        visit(httpBodySection: symbol.httpBodySection)
        visit(httpResponsesSection: symbol.httpResponsesSection)
        visitPropertyListDetails(of: symbol)
        visit(possibleValuesSection: symbol.possibleValuesSection)
        visit(dictionaryKeysSection: symbol.dictionaryKeysSection)
        visit(attributes: symbol.attributesVariants.firstValue)

        markdownWalker.visit(section: symbol.returnsSection)
        visitMentionedIn()
        
        markdownWalker.visit(section: symbol.discussion, addingHeading: symbol.kind.identifier.swiftSymbolCouldHaveChildren ? "Overview" : "Discussion")
        
        markdownWalker.outgoingReferences = []
        let markdownBeforeTopics = markdownWalker.markdown
        markdownWalker.withRenderingLinkList {
            $0.visit(section: symbol.topics, addingHeading: "Topics")
        }
        // The walker reverts a section that turns out to have no content, so comparing the markdown is the only reliable
        // way to know whether an authored "Topics" heading was added.
        var hasTopicsHeading = markdownWalker.markdown != markdownBeforeTopics

        let automaticTaskGroupSections = symbol.automaticTaskGroupsVariants[automaticCurationTrait] ?? []

        // Place "top" rendering preference automatic task groups after any authored task groups but before automatic curation.
        visit(
            automaticTaskGroups: automaticTaskGroups(automaticTaskGroupSections, at: .top),
            hasTopicsHeading: &hasTopicsHeading
        )

        // Children of this symbol that haven't been curated manually are curated in groups named after their kind,
        // matching `RenderNodeTranslator.visitSymbol(_:)`.
        //
        // Unlike render nodes, a generated group whose title matches an authored section is rendered as a separate group
        // rather than merged into the authored one (rdar://61899214). Both groups link to the same anchor, so the
        // manifest relationships are unaffected.
        let generatedGroups = (try? AutomaticCuration.topics(
            for: documentationNode,
            withTraits: [automaticCurationTrait],
            context: context
        )) ?? []
        visit(automaticTaskGroups: generatedGroups, hasTopicsHeading: &hasTopicsHeading)

        // Place "bottom" rendering preference automatic task groups after automatic curation.
        visit(
            automaticTaskGroups: automaticTaskGroups(automaticTaskGroupSections, at: .bottom),
            hasTopicsHeading: &hasTopicsHeading
        )

        markdownWalker.withRenderingLinkList {
            $0.visit(section: symbol.seeAlso, addingHeading: "See also")
        }
        
        manifest?.relationships.formUnion(markdownWalker.outgoingReferences)
        
        let relationships = symbol.relationshipsVariants.firstValue ?? .init()
        if relationships.groups.isEmpty == false {
            markdownWalker.visit(Heading(level: 2, Text(RelationshipsSection.title)))
        }
        for relationshipGroup in relationships.groups {
            markdownWalker.visit(Heading(level: 3, Text(relationshipGroup.sectionTitle)))
            for destination in relationshipGroup.destinations {
                switch context.resolve(destination, in: identifier) {
                case .success(let resolved):
                    // Add the relationship to the manifest
                    add(target: resolved, type: .relatedSymbol, subtype: relationshipGroup.kind)
                    
                    // Add the relationship to the markdown
                    markdownWalker.startNewParagraphIfRequired()
                    let link = Link(destination: resolved.markdownOutputLinkDestination, title: resolved.lastPathComponent, [InlineCode(resolved.lastPathComponent)])
                    markdownWalker.defaultVisit(link)
                    
                case .failure:
                    if let fallback = relationships.targetFallbacks[destination] {
                        add(fallbackTarget: fallback, type: .relatedSymbol, subtype: relationshipGroup.kind)
                        markdownWalker.startNewParagraphIfRequired()
                        markdownWalker.defaultVisit(InlineCode(fallback))
                    }
                }
            }
        }
        return MarkdownOutputNode(metadata: metadata, markdown: markdownWalker.markdown)
        
    }
}

// MARK: REST and property list symbol sections

private extension MarkdownOutputSemanticVisitor {

    /// Adds the "URL" and "Sandbox URL" sections, matching ``HTTPEndpointSectionTranslator``.
    mutating func visit(httpEndpointSection section: HTTPEndpointSection?) {
        guard let endpoint = section?.endpoint else { return }

        func endpointText(baseURL: URL) -> String {
            "\(endpoint.method) \(baseURL.absoluteString.appendingTrailingSlash)\(endpoint.path.removingLeadingSlash)"
        }

        markdownWalker.visit(Heading(level: 2, Text("URL")))
        markdownWalker.visit(CodeBlock(endpointText(baseURL: endpoint.baseURL)))

        if let sandboxURL = endpoint.sandboxURL {
            markdownWalker.visit(Heading(level: 2, Text("Sandbox URL")))
            markdownWalker.visit(CodeBlock(endpointText(baseURL: sandboxURL)))
        }
    }

    /// Adds a section for each source of HTTP parameters, matching ``HTTPParametersSectionTranslator``.
    mutating func visit(httpParametersSection section: HTTPParametersSection?) {
        guard let section else { return }

        for source in [RESTParameterSource.path, .query, .cookie, .header] {
            // Filter out parameters that aren't backed by a symbol or have a different source
            let parameters = section.parameters.filter { $0.symbol != nil && $0.source == source.rawValue }
            guard !parameters.isEmpty else { continue }

            markdownWalker.visit(Heading(level: 2, Text("\(source.rawValue.capitalized) parameters")))
            for parameter in parameters {
                visitProperty(name: parameter.name, contents: parameter.contents, required: parameter.required, symbol: parameter.symbol)
            }
        }
    }

    /// Adds the "HTTP body" section, matching ``HTTPBodySectionTranslator``.
    mutating func visit(httpBodySection section: HTTPBodySection?) {
        guard let body = section?.body,
              let bodySymbol = body.symbol,
              let mediaType = body.mediaType
        else { return }

        markdownWalker.visit(Heading(level: 2, Text("HTTP body")))

        var summary = typeMarkup(for: bodySymbol.declarationFragments)
        if !summary.isEmpty {
            summary.append(Text(" "))
        }
        summary.append(contentsOf: [Text("("), InlineCode(mediaType), Text(")")] as [any InlineMarkup])
        markdownWalker.visit(Paragraph(summary))
        markdownWalker.visit(container: MarkupContainer(body.contents))

        // Filter out parameters that aren't backed by a symbol or don't have a "body" source
        let parameters = body.parameters.filter { $0.symbol != nil && $0.source == "body" }
        if !parameters.isEmpty {
            markdownWalker.visit(Heading(level: 3, Text("Body parameters")))
            for parameter in parameters {
                visitProperty(name: parameter.name, contents: parameter.contents, required: parameter.required, symbol: parameter.symbol)
            }
        }
    }

    /// Adds the "Response codes" section, matching ``HTTPResponsesSectionTranslator``.
    mutating func visit(httpResponsesSection section: HTTPResponsesSection?) {
        // Filter out responses that aren't backed by a symbol
        let responses = section?.responses.filter { $0.symbol != nil } ?? []
        guard !responses.isEmpty else { return }

        markdownWalker.visit(Heading(level: 2, Text(HTTPResponsesSection.title)))
        for response in responses {
            var summary: [any InlineMarkup] = [InlineCode(String(response.statusCode))]
            if let reason = response.reason ?? HTTPResponsesSectionTranslator.reasonForStatusCode[response.statusCode] {
                summary.append(Text(" \(reason)"))
            }

            let type = typeMarkup(for: response.symbol?.declarationFragments)
            if !type.isEmpty || response.mediaType != nil {
                summary.append(Text(":"))
            }
            if !type.isEmpty {
                summary.append(Text(" "))
                summary.append(contentsOf: type)
            }
            if let mediaType = response.mediaType {
                summary.append(contentsOf: [Text(" ("), InlineCode(mediaType), Text(")")] as [any InlineMarkup])
            }

            markdownWalker.visit(Paragraph(summary))
            markdownWalker.visit(container: MarkupContainer(response.contents))
        }
    }

    /// Adds the "Details" section for property list keys, matching ``PlistDetailsSectionTranslator``.
    mutating func visitPropertyListDetails(of symbol: Symbol) {
        guard let details = symbol.mixinsVariants.allValues.mapFirst(where: { mixin in
            mixin.variant[SymbolGraph.Symbol.PlistDetails.mixinKey] as? SymbolGraph.Symbol.PlistDetails
        }) else { return }

        var items: [ListItem] = [
            ListItem(Paragraph(Text("Key: "), InlineCode(details.rawKey)))
        ]
        if let displayName = details.customTitle {
            items.append(ListItem(Paragraph(Text("Name: \(displayName)"))))
        }
        if let baseType = details.baseType {
            let type: [any InlineMarkup] = details.arrayMode == true
                ? [Text("Type: array of "), InlineCode(baseType)]
                : [Text("Type: "), InlineCode(baseType)]
            items.append(ListItem(Paragraph(type)))
        }

        markdownWalker.visit(Heading(level: 2, Text("Details")))
        markdownWalker.visit(UnorderedList(items))
    }

    /// Adds the "Mentioned in" section, matching ``MentionsSectionTranslator``.
    ///
    /// This lists the articles that mention the symbol, with the articles that mention it the most first.
    /// Like the rendered page, each article is a link with its title, without its abstract.
    mutating func visitMentionedIn() {
        guard context.configuration.featureFlags.isMentionedInEnabled else { return }

        let mentions = context.articleSymbolMentions.articlesMentioning(identifier)
        guard !mentions.isEmpty else { return }

        markdownWalker.visit(Heading(level: 2, Text("Mentioned in")))
        for article in mentions {
            // The walker resolves the link's title and destination when it visits it.
            markdownWalker.visit(Paragraph(Link(destination: article.absoluteString)))
        }
    }

    /// Adds the "Possible values" section, matching ``PossibleValuesSectionTranslator``.
    mutating func visit(possibleValuesSection section: PropertyListPossibleValuesSection?) {
        guard let section, !section.possibleValues.isEmpty else { return }

        markdownWalker.visit(Heading(level: 2, Text(PropertyListPossibleValuesSection.title)))
        for possibleValue in section.possibleValues {
            markdownWalker.visit(Paragraph(InlineCode(possibleValue.value)))
            markdownWalker.visit(container: MarkupContainer(possibleValue.contents))
        }
    }

    /// Adds the "Properties" section, matching ``DictionaryKeysSectionTranslator``.
    mutating func visit(dictionaryKeysSection section: DictionaryKeysSection?) {
        // Filter out keys that aren't backed by a symbol
        let keys = section?.dictionaryKeys.filter { $0.symbol != nil } ?? []
        guard !keys.isEmpty else { return }

        markdownWalker.visit(Heading(level: 2, Text(DictionaryKeysSection.title)))
        for key in keys {
            visitProperty(name: key.name, contents: key.contents, required: key.required, symbol: key.symbol)
        }
    }

    /// Adds the "Attributes" section for the symbol's own value constraints, matching ``AttributesSectionTranslator``.
    mutating func visit(attributes: [RenderAttribute.Kind: Any]?) {
        guard let attributes else { return }

        let items: [(title: String, value: [any InlineMarkup])] = attributes.compactMap { kind, value in
            switch (kind, value) {
            case (.minimum, let value as SymbolGraph.AnyNumber):
                return ("Minimum", [InlineCode(String(value))])
            case (.maximum, let value as SymbolGraph.AnyNumber):
                return ("Maximum", [InlineCode(String(value))])
            case (.minimumExclusive, let value as SymbolGraph.AnyNumber):
                return ("Minimum (exclusive)", [InlineCode(String(value))])
            case (.maximumExclusive, let value as SymbolGraph.AnyNumber):
                return ("Maximum (exclusive)", [InlineCode(String(value))])
            case (.minimumLength, let value as Int):
                return ("Minimum length", [InlineCode(String(value))])
            case (.maximumLength, let value as Int):
                return ("Maximum length", [InlineCode(String(value))])
            case (.default, let value as SymbolGraph.AnyScalar):
                return ("Default value", [InlineCode(String(value))])
            case (.allowedTypes, let types as [SymbolGraph.Symbol.TypeDetail]):
                let typeList = types.compactMap { $0.fragments }.map { typeMarkup(for: $0) }.joined(separator: ", ")
                return typeList.isEmpty ? nil : ("Possible types", typeList)
            default:
                return nil
            }
        }.sorted { $0.title < $1.title }
        guard !items.isEmpty else { return }

        markdownWalker.visit(Heading(level: 2, Text("Attributes")))
        markdownWalker.visit(UnorderedList(items.map { title, value in
            ListItem(Paragraph([Text("\(title): ")] + value))
        }))
    }

    /// Adds a named property—a dictionary key or an HTTP parameter—with its type, description, and constraints.
    ///
    /// This includes the same information as ``RenderNodeTranslator/createRenderProperty(name:contents:required:symbol:)``.
    /// The output is formatted like the "Parameters" section, the name and type followed by the description:
    ///
    /// ```
    /// `name`: `type` (Required)
    ///
    /// Description of the property.
    ///
    /// - Default value: `value`
    /// ```
    mutating func visitProperty(name: String, contents: [any Markup], required: Bool, symbol: SymbolGraph.Symbol?) {
        var summary: [any InlineMarkup] = [InlineCode(name)]
        let type = typeMarkup(for: symbol?.declarationFragments)
        if !type.isEmpty {
            summary.append(Text(": "))
            summary.append(contentsOf: type)
        }

        var flags: [String] = []
        if required {
            flags.append("Required")
        }
        if symbol?.isReadOnly == true {
            flags.append("Read-only")
        }
        if symbol?.availability?.contains(where: { $0.isUnconditionallyDeprecated || $0.deprecatedVersion != nil }) == true {
            flags.append("Deprecated")
        }
        if !flags.isEmpty {
            summary.append(Text(" (\(flags.joined(separator: ", ")))"))
        }
        markdownWalker.visit(Paragraph(summary))
        markdownWalker.visit(container: MarkupContainer(contents))

        guard let symbol else { return }

        // Constraints, in the same order as the render node's attributes
        var constraints: [[any InlineMarkup]] = []
        if let mediaType = symbol.httpMediaType {
            constraints.append([Text("Content type: "), InlineCode(mediaType)])
        }
        if let value = symbol.defaultValue {
            constraints.append([Text("Default value: "), InlineCode(String(value))])
        }
        if let value = symbol.minimum {
            constraints.append([Text("Minimum: "), InlineCode(String(value))])
        }
        if let value = symbol.maximum {
            constraints.append([Text("Maximum: "), InlineCode(String(value))])
        }
        if let value = symbol.minimumExclusive {
            constraints.append([Text("Minimum (exclusive): "), InlineCode(String(value))])
        }
        if let value = symbol.maximumExclusive {
            constraints.append([Text("Maximum (exclusive): "), InlineCode(String(value))])
        }
        if let value = symbol.minimumLength {
            constraints.append([Text("Minimum length: "), InlineCode(String(value))])
        }
        if let value = symbol.maximumLength {
            constraints.append([Text("Maximum length: "), InlineCode(String(value))])
        }
        if let values = symbol.allowedValues, !values.isEmpty {
            constraints.append([Text("Possible values: ")] + values.map { [InlineCode(String($0))] }.joined(separator: ", "))
        }
        // If there is only one type declaration it's redundant with the type above, so it's skipped.
        if let typeDeclarations = symbol.typeDetails?.compactMap(\.fragments), typeDeclarations.count > 1 {
            constraints.append([Text("Possible types: ")] + typeDeclarations.map { typeMarkup(for: $0) }.joined(separator: ", "))
        }
        if let baseTypes = baseTypesMarkup(for: symbol) {
            constraints.append(baseTypes)
        }
        // Unlike the render node, which only includes the first introduced version, this includes the version for each platform.
        let introducedVersions: [[any InlineMarkup]] = (symbol.availability ?? []).compactMap { item in
            guard let version = item.introducedVersion else { return nil }
            let versionText = [item.domain?.rawValue, version.description].compactMap { $0 }.joined(separator: " ")
            return [Text(versionText)]
        }
        if !introducedVersions.isEmpty {
            constraints.append([Text("Introduced: ")] + introducedVersions.joined(separator: ", "))
        }

        if !constraints.isEmpty {
            markdownWalker.visit(UnorderedList(constraints.map { ListItem(Paragraph($0)) }))
        }
    }

    /// Creates markup for a property's base types, like the render node's type details, if they add information that the rest of the property doesn't show.
    ///
    /// The base types are usually the same as the type or the possible types, for example `string`, but they can add information.
    /// For example, a property list key declared as `string` might have an `array of string` base type.
    func baseTypesMarkup(for symbol: SymbolGraph.Symbol) -> [any InlineMarkup]? {
        let typeDetails = symbol.typeDetails ?? []
        let baseTypes = typeDetails.compactMap { detail -> String? in
            guard let baseType = detail.baseType else { return nil }
            return detail.arrayMode == true ? "array of \(baseType)" : baseType
        }
        guard !baseTypes.isEmpty else { return nil }

        func spelling(_ fragments: [SymbolGraph.Symbol.DeclarationFragments.Fragment]?) -> String? {
            fragments?.map(\.spelling).joined().trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let shownTypes = Set(typeDetails.compactMap { spelling($0.fragments) } + [spelling(symbol.declarationFragments)].compactMap { $0 })
        guard !baseTypes.allSatisfy(shownTypes.contains) else { return nil }

        return [Text(baseTypes.count == 1 ? "Base type: " : "Base types: ")] + baseTypes.map { [InlineCode($0)] }.joined(separator: ", ")
    }

    /// Creates inline markup for a type declaration, as code voice.
    ///
    /// If the declaration refers to exactly one documented page, the type links to that page.
    /// Markdown can't link part of a code span, so if the declaration refers to more than one page, each page is linked after the type instead.
    func typeMarkup(for fragments: [SymbolGraph.Symbol.DeclarationFragments.Fragment]?) -> [any InlineMarkup] {
        guard let fragments else { return [] }
        let spelling = fragments.map(\.spelling).joined().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !spelling.isEmpty else { return [] }

        // The pages that the declaration refers to, in the order they appear, with the text that refers to them.
        var linkedPages: [(reference: ResolvedTopicReference, spelling: String)] = []
        for fragment in fragments {
            guard let preciseIdentifier = fragment.preciseIdentifier,
                  let reference = pageReference(symbolID: preciseIdentifier),
                  !linkedPages.contains(where: { $0.reference == reference })
            else { continue }
            linkedPages.append((reference, fragment.spelling))
        }

        // Like the "Relationships" section and links in the content, links use the same destination as the rendered page, for both local and external pages.
        switch linkedPages.count {
        case 0:
            return [InlineCode(spelling)]
        case 1:
            return [Link(destination: linkedPages[0].reference.markdownOutputLinkDestination, InlineCode(spelling))]
        default:
            let links = linkedPages.map { [Link(destination: $0.reference.markdownOutputLinkDestination, InlineCode($0.spelling))] as [any InlineMarkup] }
            return [InlineCode(spelling), Text(" (")] + links.joined(separator: ", ") + [Text(")")]
        }
    }

    /// Returns the reference to the local or external page for the given symbol, or `nil` if the symbol isn't known or doesn't have its own page.
    func pageReference(symbolID: String) -> ResolvedTopicReference? {
        if let reference = context.documentationCache.reference(symbolID: symbolID) {
            return context.documentationCache[reference]?.kind.isPage == true ? reference : nil
        }
        if let reference = context.externalCache.reference(symbolID: symbolID) {
            return context.externalCache[reference]?.kind.isPage == true ? reference : nil
        }
        return nil
    }
}

private extension Sequence where Element == [any InlineMarkup] {
    /// Returns the concatenated groups of inline markup, with the given separator as text between each non-empty group.
    func joined(separator: String) -> [any InlineMarkup] {
        var result: [any InlineMarkup] = []
        for group in self where !group.isEmpty {
            if !result.isEmpty {
                result.append(Text(separator))
            }
            result.append(contentsOf: group)
        }
        return result
    }
}

import SymbolKit

private extension MarkdownOutputNode.Metadata.Symbol {
    init(_ symbol: SwiftDocC.Symbol, context: DocumentationContext) {
                
        // Gather modules
        var modules = [String]()

        if let main = try? context.entity(with: symbol.moduleReference) {
            modules.append(main.name.plainText)
        }
        if let crossImport = symbol.crossImportOverlayModule {
            modules.append(contentsOf: crossImport.bystanderModules)
        }
        if let extended = symbol.extendedModuleVariants.firstValue, modules.contains(extended) == false {
            modules.append(extended)
        }
        self.init(
            kindDisplayName: symbol.kind.displayName,
            preciseIdentifier: symbol.externalID ?? "",
            modules: modules
        )
    }
}

private extension MarkdownOutputNode.Metadata.Availability {
    init(_ platform: Availability.Platform) {
        let deprecated: Version?
        if platform.isUnconditionallyDeprecated {
            deprecated = .unversioned
        } else if let version = platform.deprecated {
            deprecated = .versioned(version.stringRepresentation(precisionUpToNonsignificant: .minor))
        } else {
            deprecated = nil
        }
        let introduced: Version = platform.introduced.map { .versioned($0.stringRepresentation(precisionUpToNonsignificant: .minor)) } ?? .unversioned
        self.init(
            platform: platform.name,
            introduced: introduced,
            deprecated: deprecated
        )
    }
}

// MARK: Tutorial Output
extension MarkdownOutputSemanticVisitor {
    // Tutorial table of contents is not useful as markdown or indexable content
    func visitTutorialTableOfContents(_ tutorialTableOfContents: TutorialTableOfContents) -> MarkdownOutputNode? {
        return nil
    }
    
    mutating func visitTutorial(_ tutorial: Tutorial) -> MarkdownOutputNode? {
        let title = tutorial.intro.title.isEmpty ? identifier.lastPathComponent : tutorial.intro.title
        let metadata = MarkdownOutputNode.Metadata(documentType: .tutorial, identifier: identifier.path, title: title, framework: context.inputs.displayName)
        
        let document = MarkdownOutputManifest.Document(
            identifier: identifier.path,
            documentType: .tutorial,
            title: metadata.title
        )
        
        manifest = MarkdownOutputManifest(title: metadata.title, documents: [document])
        
        sectionIndex = 0
        for child in tutorial.children {
            _ = visit(child)
        }
        return MarkdownOutputNode(metadata: metadata, markdown: markdownWalker.markdown)
    }
    
    mutating func visitTutorialSection(_ tutorialSection: TutorialSection) -> MarkdownOutputNode? {
        sectionIndex += 1
        
        markdownWalker.visit(Heading(level: 2, Text("Section \(sectionIndex): \(tutorialSection.title)")))
        for child in tutorialSection.children {
            _ = visit(child)
        }
        return nil
    }
    
    mutating func visitSteps(_ steps: Steps) -> MarkdownOutputNode? {
        stepIndex = 0
        for child in steps.children {
            _ = visit(child)
        }
        
        if let code = lastCode {
            markdownWalker.visit(code)
            lastCode = nil
        }
        
        return nil
    }
    
    mutating func visitStep(_ step: Step) -> MarkdownOutputNode? {
        
        // Check if the step contains another version of the current code reference
        if let code = lastCode {
            if let stepCode = step.code {
                if stepCode.fileName != code.fileName {
                    // New reference, render before proceeding
                    markdownWalker.visit(code)
                }
            } else {
                // No code, render the current one before proceeding
                markdownWalker.visit(code)
                lastCode = nil
            }
        }
        
        lastCode = step.code
        
        stepIndex += 1
        markdownWalker.visit(Heading(level: 3, Text("Step \(stepIndex)")))
        for child in step.children {
            _ = visit(child)
        }
        if let media = step.media {
            _ = visit(media)
        }
        return nil
    }
    
    mutating func visitIntro(_ intro: Intro) -> MarkdownOutputNode? {
        
        markdownWalker.visit(Heading(level: 1, Text(intro.title)))
        
        for child in intro.children {
            _ = visit(child)
        }
        return nil
    }
    
    mutating func visitMarkupContainer(_ markupContainer: MarkupContainer) -> MarkdownOutputNode? {
        markdownWalker.withRemoveIndentation(from: markupContainer.elements.first) {
            $0.visit(container: markupContainer)
        }
        return nil
    }
    
    mutating func visitImageMedia(_ imageMedia: ImageMedia) -> MarkdownOutputNode? {
        markdownWalker.visit(imageMedia)
        return nil
    }
    
    mutating func visitVideoMedia(_ videoMedia: VideoMedia) -> MarkdownOutputNode? {
        markdownWalker.visit(videoMedia)
        return nil
    }
    
    mutating func visitContentAndMedia(_ contentAndMedia: ContentAndMedia) -> MarkdownOutputNode? {
        for child in contentAndMedia.children {
            _ = visit(child)
        }
        return nil
    }
    
    mutating func visitCode(_ code: Code) -> MarkdownOutputNode? {
        // Code rendering is handled in visitStep(_:)
        return nil
    }
}


// MARK: Visitors not currently used for markdown output
extension MarkdownOutputSemanticVisitor {
        
    mutating func visitXcodeRequirement(_ xcodeRequirement: XcodeRequirement) -> MarkdownOutputNode? {
        return nil
    }
    
    mutating func visitAssessments(_ assessments: Assessments) -> MarkdownOutputNode? {
        return nil
    }
    
    mutating func visitMultipleChoice(_ multipleChoice: MultipleChoice) -> MarkdownOutputNode? {
        return nil
    }
    
    mutating func visitJustification(_ justification: Justification) -> MarkdownOutputNode? {
        return nil
    }
    
    mutating func visitChoice(_ choice: Choice) -> MarkdownOutputNode? {
        return nil
    }
        
    mutating func visitTechnology(_ technology: TutorialTableOfContents) -> MarkdownOutputNode? {
        return nil
    }
        
    mutating func visitVolume(_ volume: Volume) -> MarkdownOutputNode? {
        return nil
    }
    
    mutating func visitChapter(_ chapter: Chapter) -> MarkdownOutputNode? {
        return nil
    }
    
    mutating func visitTutorialReference(_ tutorialReference: TutorialReference) -> MarkdownOutputNode? {
        return nil
    }
    
    mutating func visitResources(_ resources: Resources) -> MarkdownOutputNode? {
        return nil
    }
    
    mutating func visitTile(_ tile: Tile) -> MarkdownOutputNode? {
        return nil
    }
    
    mutating func visitComment(_ comment: Comment) -> MarkdownOutputNode? {
        return nil
    }
    
    // TODO: Add support for tutorial articles rdar://166124907
    mutating func visitTutorialArticle(_ article: TutorialArticle) -> MarkdownOutputNode? {
        return nil
    }
    
    // TODO: Add support for stacks rdar://166608793
    mutating func visitStack(_ stack: Stack) -> MarkdownOutputNode? {
        return nil
    }
    
    mutating func visitDeprecationSummary(_ summary: DeprecationSummary) -> MarkdownOutputNode? {
        return nil
    }
}

struct CollectedMarkdownOutput {
    let identifier: ResolvedTopicReference
    let node: MarkdownOutputNode
    let manifest: MarkdownOutputManifest?
    
    var writable: WritableMarkdownOutputNode {
        WritableMarkdownOutputNode(identifier: identifier, node: node)
    }
}

package struct WritableMarkdownOutputNode {
    package let identifier: ResolvedTopicReference
    package let node: MarkdownOutputNode
}
