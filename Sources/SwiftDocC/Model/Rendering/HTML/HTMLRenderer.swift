/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2025-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import struct Foundation.URL
package import DocCHTML
import Markdown
private import SymbolKit
private import DocCCommon

/// A link provider that provider structured information about resolved links and assets to the underlying HTML renderer.
private struct ContextLinkProvider: LinkProvider {
    let reference: ResolvedTopicReference
    let context: DocumentationContext
    let goal: RenderGoal
    
    func element(for reference: String) -> LinkedElement? {
        guard let url = URL(string: reference), url.scheme == "doc", let rawBundleID = url.host else {
            return nil
        }
        let reference = ResolvedTopicReference(
            bundleID: .init(rawValue: rawBundleID),
            path: url.path,
            fragment: url.fragment(percentEncoded: false), // The reference initializer re-encodes the fragment, so we need to decode it first
            sourceLanguage: .swift // The reference's language doesn't matter
        )
        if let node = context.documentationCache[reference] {
            return makeLocalPageElement(for: node)
        } else if let anchor = context.nodeAnchorSections[reference] {
            return .init(
                path: "\(Self.filePath(for: reference))#\(url.fragment() ?? "")",
                names: .single(.conceptual(anchor.title)),
                subheadings: .single(.conceptual(anchor.title)),
                abstract: nil,
                isDeprecated: false,
                isBeta: false
            )
        }
        // TODO: Support returning information about external pages (rdar://165912415)
        return nil
    }
    
    private func makeLocalPageElement(for node: DocumentationNode) -> LinkedElement {
        // A helper function that transforms SymbolKit fragments into renderable identifier/decorator fragments
        func convert(_ fragments: [SymbolGraph.Symbol.DeclarationFragments.Fragment]) -> [LinkedElement.SymbolNameFragment] {
            func convert(_ fragment: SymbolGraph.Symbol.DeclarationFragments.Fragment) -> LinkedElement.SymbolNameFragment.Kind {
                switch fragment.kind {
                    case .identifier, .externalParameter,
                         .keyword where fragment.spelling == "init":
                            .identifier
                    default:
                            .decorator
                }
            }
            guard var current = fragments.first.map({ LinkedElement.SymbolNameFragment(text: $0.spelling, kind: convert($0)) }) else {
                return []
            }
            
            // Join together multiple fragments of the same identifier/decorator kind to produce a smaller output.
            var result: [LinkedElement.SymbolNameFragment] = []
            for fragment in fragments.dropFirst() {
                let kind = convert(fragment)
                if kind == current.kind  {
                    current.text += fragment.spelling
                } else {
                    result.append(current)
                    current = .init(text: fragment.spelling, kind: kind)
                }
            }
            result.append(current)
            return result
        }
        
        let subheadings: LinkedElement.Subheadings = if let symbol = node.semantic as? Symbol, node.kind != .module {
            switch symbol.subHeadingVariantsWithDeclarationAndTitleFallback.values(goal: goal) {
                case .single(let subHeading):
                    .single(.symbol(convert(subHeading)))
                case .languageSpecific(let subHeadings):
                    .languageSpecificSymbol(subHeadings.mapValues(convert))
                case .empty:
                    // This shouldn't happen but because of a shortcoming in the API design of `DocumentationDataVariants`, it can't be guaranteed.
                    .single(.symbol([]))
            }
        } else {
            .single(.conceptual(node.name.plainText))
        }
        
        // Render links with a deprecated/beta status when applicable
        let isDeprecated: Bool
        let isBeta: Bool
        switch node.semantic {
        case let symbol as Symbol:
            isDeprecated = symbol.consolidatedAvailability.firstValue?.isDeprecated == true
            isBeta       = symbol.consolidatedAvailability.firstValue?.isBeta(context.currentBetaPlatforms) == true
        case let article as Article:
            // `Availability` doesn't include the deprecation summary, so this only reflects the article's platform availability.
            // Articles with a deprecation summary aren't displayed as deprecated (rdar://173763060)
            isDeprecated = article.availability.isDeprecated
            isBeta       = false // Articles are never displayed as beta (rdar://189415274)
        default:
            isDeprecated = false
            isBeta       = false
        }
        
        // TODO: Decide where it makes sense to pass custom `@PageImage` assets that may display in `@Links` directives. (rdar://191209771)
        // This matches the `required` and `defaultImplementationCount` values on the JSON render reference.
        let icon: LinkedElement.Icon?
        if node.kind == .collection || node.kind == .module {
            icon = .module
        } else if let article = node.semantic as? Article {
            if article.topics != nil || !article.automaticTaskGroups.isEmpty {
                icon = .collection
            } else {
                icon = .article
            }
        } else {
            icon = nil
        }
        
        return .init(
            path: Self.filePath(for: node.reference),
            names: node.makeNames(goal: goal),
            subheadings: subheadings,
            abstract: (node.semantic as? (any Abstracted))?.abstract,
            isDeprecated: isDeprecated,
            isBeta: isBeta,
            requirementLabel: (node.semantic as? Symbol)?.requirementLabel,
            icon: icon
        )
    }
    
    func pathForSymbolID(_ usr: String) -> String? {
        context.localOrExternalReference(symbolID: usr).map {
            Self.filePath(for: $0)
        }
    }
    
    func assetNamed(_ assetName: String) -> LinkedAsset? {
        guard let asset = context.resolveAsset(named: assetName, in: reference, withType: .image) else {
            // The context doesn't have an asset with this name
            return nil
        }
        let imagesBaseLocation = "images/\(context.inputs.id.rawValue)/"
        
        var files = [LinkedAsset.ColorStyle: [Int: String]]()
        for (traits, url) in asset.variants {
            let scale = (traits.displayScale ?? .standard).scaleFactor
            
            files[traits.userInterfaceStyle == .dark ? .dark : .light, default: [:]][scale] = imagesBaseLocation.appending(url.lastPathComponent)
        }
        
        return .init(files: files)
    }
    
    func fallbackLinkText(linkString: String) -> String {
        // For unresolved links, especially to symbols, prefer to display only the the last link component without its disambiguation
        PathHierarchy.PathParser.parse(path: linkString).components.last.map { String($0.name) } ?? linkString
    }
    
    static func filePath(for reference: ResolvedTopicReference) -> String {
        NodeURLGenerator.fileSafeReferencePath(reference, lowercased: true).appendingTrailingSlash
    }
}

// MARK: HTML Renderer

/// A type that renders documentation pages into semantic HTML elements.
package struct HTMLRenderer {
    let reference: ResolvedTopicReference
    let context: DocumentationContext
    let jsonRenderContext: RenderContext // FIXME: Don't use a (JSON) RenderContext for static HTML output. (rdar://177867282)
    let goal: RenderGoal
    let featureFlags: FeatureFlags
    
    private typealias WrappedRenderer = MarkdownRenderer<ContextLinkProvider, ContextDirectiveParser>
    private var renderer: WrappedRenderer
    
    init(reference: ResolvedTopicReference, context: DocumentationContext, jsonRenderContext: RenderContext, goal: RenderGoal, featureFlags: FeatureFlags) {
        self.reference = reference
        self.context = context
        self.jsonRenderContext = jsonRenderContext
        self.goal = goal
        self.featureFlags = featureFlags
        self.renderer = MarkdownRenderer(
            path: ContextLinkProvider.filePath(for: reference),
            goal: goal,
            linkProvider: ContextLinkProvider(reference: reference, context: context, goal: goal),
            renderableDirectiveParser: ContextDirectiveParser(context: context),
            defaultCodeListingLanguage: context.inputs.info.defaultCodeListingLanguage
        )
    }
    
    /// Information about a rendered page
    package struct RenderedPageInfo {
        /// The HTML content of the page.
        ///
        /// The string representation of this node hierarchy is intended to be inserted _somewhere_ inside the `<body>` HTML element.
        /// It _doesn't_ include a page header, footer, navigator, etc. and may be an insufficient representation of the "entire" page
        package var content: HTMLNode?
        /// The title and description/abstract of the page.
        package var metadata: Metadata
        /// Meta information about the page that belongs in the HTML `<head>` element.
        package struct Metadata {
            /// The plain text title of this page, suitable as content for the HTML `<title>` element.
            package var title: String
            /// The plain text description/abstract of this page, suitable a data for a `<meta>` element for sharing purposes.
            package var plainDescription: String?
        }
        /// The supported syntax highlighting languages that can be found in ``content``.
        package var codeBlockLanguages: Set<HighlightLanguage>
    }
    
    mutating func renderArticle(_ article: Article) -> RenderedPageInfo {
        let node = context.documentationCache[reference]!
        let hasTopics = article.topics != nil || !article.automaticTaskGroups.isEmpty
        var heroElements = makeArticleBreadcrumbsEyebrowAndTitle(
            title: node.name.plainText,
            kind: node.kind,
            hasTopics: hasTopics,
            isDeprecated: article.availability.isDeprecated
        )

        // Abstract
        if let abstract = article.abstract {
            renderer.visit(abstract, into: &heroElements)
        }
        
        // Availability
        if let platforms = article.availability.makePlatforms(context.currentBetaPlatforms) {
            heroElements.append(
                renderer.availability(platforms.map {
                    .init(
                        name: $0.name,
                        introduced: $0.introduced?.stringRepresentation(precisionUpToNonsignificant: .minor),
                        deprecated: $0.deprecated?.stringRepresentation(precisionUpToNonsignificant: .minor),
                        isUnconditionallyDeprecated: $0.isUnconditionallyDeprecated,
                        isBeta: $0.isBeta
                    )
                })
            )
        }
        
        // Deprecation message
        if let deprecationMessage = article.deprecationSummary?.elements {
            heroElements.append(makeDeprecationSummaryAside(for: deprecationMessage))
        }
        
        // Draw a background color for the hero section and an article/collection glyph
        let hero = section(
            attributes: goal == .richness ? [.id("hero"), .class(hasTopics ? "api-collection" : "article")] : [],
            contents: consume heroElements
        )
        
        var articleElements = [consume hero]
        
        // Discussion
        if let discussion = article.discussion {
            articleElements.append(contentsOf: renderer.discussion(discussion.content, fallbackSectionName: "Overview"))
        }
        
        // Topics
        if hasTopics {
            typealias TaskGroupInfo = WrappedRenderer.TaskGroupInfo
            
            // TODO: Support language specific topic sections, indicated using @SupportedLanguage directives (rdar://166308418)
            var taskGroupInfo = [TaskGroupInfo]()
            
            if let topics = article.topics {
                taskGroupInfo.append(contentsOf: topics.taskGroups.map { group in
                    .init(title: group.heading?.title, content: group.content, references: group.links.compactMap {
                        $0.destination
                    })
                })
            }
            // The only "articles" with automatic topics are the synthesized default implementation collection pages.
            taskGroupInfo.append(contentsOf: article.automaticTaskGroups.map { group in
                .init(title: group.title, content: [], references: group.references.compactMap {
                    $0.absoluteString
                })
            })
            
            articleElements.append(contentsOf:
                renderer.groupedSection(named: "Topics", groups: [
                    .swift: taskGroupInfo
                ])
            )
        }
        
        // See Also
        if let seeAlsoSection = makeSeeAlsoSection(authored: article.seeAlso, node: node) {
            articleElements.append(contentsOf: seeAlsoSection)
        }
        
        return RenderedPageInfo(
            content: DocCHTML.article(contents: consume articleElements),
            metadata: .init(
                title: article.title?.plainText ?? node.name.plainText,
                plainDescription: article.abstract.map { removeAllFormatting(from: $0) }
            ),
            codeBlockLanguages: renderer.encounteredCodeBlockLanguages
        )
    }
    
    private func makeArticleBreadcrumbsEyebrowAndTitle(title: String, kind: DocumentationNode.Kind, hasTopics: Bool, isDeprecated: Bool) -> [HTMLNode] {
        let status = WrappedRenderer.Status(isDeprecated: isDeprecated, isBeta: false)
        
        return if kind == .collection {
            // Root pages don't display breadcrumbs. Additionally, root _articles_ don't display an "eyebrow"
            [
                h1() {
                    title
                    if let status {
                        status.badge(goal: goal)
                    }
                }
            ]
        } else {
            [
                // Breadcrumbs
                renderer.breadcrumbs(
                    references: (context.shortestFinitePath(to: reference) ?? [context.soleRootModuleReference!]).map { $0.absoluteString },
                    currentPageNames: .single(.conceptual(title)),
                    isDeprecated: isDeprecated
                ),
                // Eyebrow, title, and deprecated/beta status
                hgroup {
                    p(contents: [.text(hasTopics ? "API collection" : "Article")])
                    h1() {
                        title
                        if let status {
                            status.badge(goal: goal
                            )
                        }
                    }
                }
            ]
        }
    }
    
    mutating func renderSymbol(_ symbol: Symbol) -> RenderedPageInfo {
        let node = context.documentationCache[reference]!
        let isDeprecated = symbol.consolidatedAvailability.firstValue?.isDeprecated == true
        let isBeta = symbol.consolidatedAvailability.firstValue?.isBeta(context.currentBetaPlatforms) == true
        let isModule = symbol.kind.identifier == .module
        var heroElements: [HTMLNode] = []
        
        if !isModule {
            // Breadcrumbs
            heroElements.append(renderer.breadcrumbs(
                references: (context.linkResolver.localResolver.breadcrumbs(of: reference, in: reference.sourceLanguage) ?? []).map { $0.absoluteString },
                currentPageNames: node.makeNames(goal: goal),
                isDeprecated: isDeprecated,
                isBeta: isBeta
            ))
        }
        // Eyebrow and title
        heroElements.append(makeSymbolEyebrowAndTitle(symbol, isDeprecated: isDeprecated, isBeta: isBeta))
        
        // Abstract
        let inheritDocs = context.configuration.externalMetadata.inheritDocs
        let abstract = symbol.displayedAbstractVariants(inheritDocs: inheritDocs).firstValue

        if let abstract {
            renderer.visit(abstract, into: &heroElements)
        }
        
        // Modules and availability
        let moduleName = context.moduleName(forModuleReference: symbol.moduleReference)
        let moduleNames = symbol.modules(moduleName: moduleName, extendedModule: symbol.extendedModuleVariants.firstValue).moduleNames
        let availability = symbol.consolidatedAvailability.firstValue?.makePlatforms(context.currentBetaPlatforms) ?? []

        if !availability.isEmpty || !moduleNames.isEmpty {
            heroElements.append(
                renderer.availability(availability.map { item in
                    .init(
                        name: item.name,
                        introduced: item.introduced?.stringRepresentation(precisionUpToNonsignificant: .minor),
                        deprecated: item.deprecated?.stringRepresentation(precisionUpToNonsignificant: .minor),
                        isUnconditionallyDeprecated: item.isUnconditionallyDeprecated,
                        isBeta: item.isBeta
                    )
                }, moduleNames: moduleNames)
            )
        }
        
        // Declaration
        if !symbol.declarationVariants.allValues.isEmpty {
            // TODO: Display platform specific declarations
            
            var fragmentsByLanguage = [SourceLanguage: [SymbolGraph.Symbol.DeclarationFragments.Fragment]]()
            for (trait, variant) in symbol.declarationVariants.allValues {
                guard let language = trait.sourceLanguage else { continue }
                fragmentsByLanguage[language] = variant.mainRenderFragments()?.declarationFragments
            }
            
            if fragmentsByLanguage.values.contains(where: { !$0.isEmpty }) {
                heroElements.append( renderer.declaration(fragmentsByLanguage) )
            }
        }
        
        // Constraints ("Available when...")
        if let conditionalConformance = ConditionalConformance(for: reference, collectedConstraints: nil, context: context) {
            var sentence: [HTMLNode] = [.text("\(conditionalConformance.availabilityPrefix) ")]
            for markup in conditionalConformance.conformanceText {
                renderer.visit(markup, into: &sentence)
            }
            heroElements.append(p(contents: [small(contents: sentence)]))
        }

        // Create protocol requirement label
        // TODO: Display language-specific protocol requirements
        if let requirementLabelContents = symbol.requirementLabel {
            let attributes: [HTMLNode.Attribute] = goal == .richness ? [.class("protocol-requirement")] : []
            heroElements.append(p(attributes: attributes, contents: [small(contents: requirementLabelContents)]))
        }

        // Deprecation message
        if let deprecationMessage = symbol.deprecatedSummary?.content {
            heroElements.append(makeDeprecationSummaryAside(for: deprecationMessage))
        }
        
        let hero = section(
            // Draw a background color for the hero section and a module glyph
            attributes: isModule && goal == .richness ? [.id("hero"), .class("module")] : [],
            contents: consume heroElements
        )
        
        var articleElements = [consume hero]
        
        // Parameters
        if let parameterSections = symbol.parametersSectionVariants
            .values(goal: goal, by: { $0.parameters.elementsEqual($1.parameters, by: { $0.name == $1.name }) })
            .valuesByLanguage()
        {
            articleElements.append(contentsOf: renderer.parameters(
                parameterSections.mapValues { section in
                    section.parameters.map {
                        MarkdownRenderer<ContextLinkProvider, ContextDirectiveParser>.ParameterInfo(name: $0.name, content: $0.contents)
                    }
                }
            ))
        }
        
        // Return value
        if !symbol.returnsSectionVariants.allValues.isEmpty {
            articleElements.append(contentsOf:
                renderer.returns(
                    .init(
                        symbol.returnsSectionVariants.allValues.map { trait, returnSection in (
                            key:   trait.sourceLanguage ?? .swift,
                            value: returnSection.content
                        )},
                        uniquingKeysWith: { _, new in new }
                    )
                )
            )
        }
        
        // Mentioned In
        if featureFlags.isMentionedInEnabled {
            articleElements.append(contentsOf:
                renderer.groupedListSection(named: "Mentioned in", groups: [
                    .swift: [.init(title: nil, references: context.articleSymbolMentions.articlesMentioning(reference).map({ ($0.absoluteString, nil) }))]
                ])
            )
        }

        // Discussion
        if let discussion = symbol.discussion {
            articleElements.append(contentsOf:
                renderer.discussion(discussion.content, fallbackSectionName: symbol.kind.identifier.swiftSymbolCouldHaveChildren ? "Overview" : "Discussion")
            )
        }
        
        // Topics
        do {
            typealias TaskGroupInfo = WrappedRenderer.TaskGroupInfo
            
            // TODO: Support language specific topic sections, indicated using @SupportedLanguage directives (rdar://166308418)
            var taskGroupInfo = [TaskGroupInfo]()
            
            if let authored = symbol.topics?.taskGroups {
                taskGroupInfo.append(contentsOf: authored.map { group in
                    .init(title: group.heading?.title, content: group.content, references: group.links.compactMap(\.destination))
                })
            }
            
            var atBottomGroups = [TaskGroupInfo]()
            // This poorly named variable only hold either:
            // - the articles, that appear before the automatic curation, on module pages.
            // - the default implementations, that appear at the very bottom, for protocol requirement pages.
            for group in symbol.automaticTaskGroups {
                let info = TaskGroupInfo(title: group.title, content: [], references: group.references.compactMap(\.absoluteString))
                if group.renderPositionPreference == .top {
                    // Append the group without storing it in an intermediate
                    taskGroupInfo.append(info)
                } else {
                    atBottomGroups.append(info)
                }
            }
            
            if let automatic = try? AutomaticCuration.topics(for: node, withTraits: [.swift, .objectiveC], context: context) {
                taskGroupInfo.append(contentsOf: automatic.map { group in
                    .init(title: group.title, content: [], references: group.references.compactMap(\.absoluteString))
                })
            }
            taskGroupInfo.append(contentsOf: consume atBottomGroups)
            
            if !taskGroupInfo.isEmpty {
                articleElements.append(contentsOf: renderer.groupedSection(named: "Topics", groups: [.swift: taskGroupInfo]))
            }
        }
        
        // Relationships
        if let relationships = symbol.relationshipsVariants
            .values(goal: goal, by: { $0.groups.elementsEqual($1.groups, by: { $0 == $1 }) })
            .valuesByLanguage()
        {
            articleElements.append(contentsOf:
                renderer.groupedListSection(named: "Relationships", groups: relationships.mapValues { section in
                    section.groups.sorted(by: \.sectionOrder).map { group in
                        var references = [(String, ConditionalConformance?)]()
                        
                        for topic in group.destinations {
                            guard case .resolved(.success(let reference)) = topic else { continue }
                            let conditionalConformance = ConditionalConformance(for: reference, collectedConstraints: section.constraints, context: context)
                            references.append((reference.absoluteString, conditionalConformance))
                        }
                        
                        return .init(title: group.sectionTitle, references: references)
                    }
                })
            )
        }
        
        // Default Implementations
        if let relationships = symbol.defaultImplementationsVariants
            .map(transform: \.groups)
            .values(goal: goal, by: { $0.elementsEqual($1, by: ==) })
            .valuesByLanguage()
        {
            articleElements.append(contentsOf:
                renderer.groupedSection(named: "Default implementations", groups: relationships.mapValues { groups in
                    groups.map {
                        .init(title: $0.heading, content: [], references: $0.references.compactMap { topic in
                            switch topic {
                                case .resolved(.success(let reference)): reference.absoluteString
                                case .unresolved, .resolved(.failure):   nil
                            }
                        })
                    }
                })
            )
        }
        
        // See Also
        if let seeAlsoSection = makeSeeAlsoSection(authored: symbol.seeAlso, node: node) {
            articleElements.append(contentsOf: seeAlsoSection)
        }
        
        return RenderedPageInfo(
            content: article(contents: consume articleElements),
            metadata: .init(
                title: symbol.title,
                plainDescription: abstract.map { removeAllFormatting(from: $0) }
            ),
            codeBlockLanguages: renderer.encounteredCodeBlockLanguages
        )
    }
    
    private func makeSymbolEyebrowAndTitle(_ symbol: Symbol, isDeprecated: Bool, isBeta: Bool) -> HTMLNode {
        let status = WrappedRenderer.Status(isDeprecated: isDeprecated, isBeta: isBeta)
        
        return hgroup {
            p(contents: [.text(symbol.roleHeading)])
            
            switch symbol.titleVariants.values(goal: goal) {
            case .single(let title):
                h1 {
                    renderer.wordBreak(symbolName: title)
                    if let status {
                        status.badge(goal: goal)
                    }
                }
                
            case .languageSpecific(let languageSpecificTitles):
                for (language, languageSpecificTitle) in languageSpecificTitles.sorted(by: { $0.key < $1.key }) {
                    h1(language.filterAttribute) {
                        renderer.wordBreak(symbolName: languageSpecificTitle)
                        if let status {
                            status.badge(goal: goal)
                        }
                    }
                }
            case .empty:
                // This shouldn't happen but because of a shortcoming in the API design of `DocumentationDataVariants`, it can't be guaranteed.
                h1 {
                    renderer.wordBreak(symbolName: symbol.title /* This is internally force unwrapped */)
                    if let status {
                        status.badge(goal: goal)
                    }
                }
            }
        }
    }
    
    private mutating func makeDeprecationSummaryAside(for markup: [any Markup]) -> HTMLNode {
        var content: [HTMLNode] = [
            p(attributes: [.class("label")], contents: [.text("Deprecated")])
        ]
        content.reserveCapacity(1 + markup.count)
        for child in markup {
            renderer.visit(child, into: &content)
        }
        
        return aside(attributes: [.class("deprecated")], contents: content)
    }
    
    private mutating func makeSeeAlsoSection(authored authoredSeeAlso: SeeAlsoSection?, node: DocumentationNode) -> [HTMLNode]? {
        var groups = [WrappedRenderer.TaskGroupInfo]()
        
        if let authoredSeeAlso {
            groups.append(contentsOf: authoredSeeAlso.taskGroups.map { group in
                .init(title: group.heading?.title, content: group.content, references: group.links.compactMap {
                    $0.destination
                })
            })
        }
        
        // FIXME: Don't use a (JSON) RenderContext for static HTML output. (rdar://177867282)
        // _Automatic_ See Also sections are very heavily tied into the RenderJSON model and require information from the JSON to determine.
        let contentRenderer = DocumentationContentRenderer(context: context)
        if let automaticSeeAlso = AutomaticCuration.seeAlso(for: node, withTraits: node.availableVariantTraits, context: context, renderContext: jsonRenderContext, renderer: contentRenderer),
           !automaticSeeAlso.references.isEmpty
        {
            groups.append(.init(title: automaticSeeAlso.title, content: [], references: automaticSeeAlso.references.map(\.absoluteString)))
        }
        
        guard !groups.isEmpty else {
            return nil
        }
        return renderer.groupedSection(named: "See also", groups: [.swift: groups])
    }
    
    /// Remove all formatting from the paragraph to create a plain text representation that's suitable for the page's `<meta>`  description.
    ///
    /// The `plainText` property in Swift Markdown leaves some unwanted formatting in the output for links and images.
    /// In addition to removing that formatting, this implementation also:
    /// - Uses a link's custom link text, if specified in the markup
    /// - Uses the page's title for resolved links
    /// - Tries to create a new fallback text for unresolved links—see ``LinkProvider.fallbackLinkText(linkString:)``
    /// - Uses an image's alt text or title, if specified in the markup
    func removeAllFormatting(from paragraph: Paragraph) -> String {
        var output = ""
        
        // The link provider extracts titles for resolved links and to create a new fallback text for unresolved links.
        let provider = ContextLinkProvider(reference: reference, context: context, goal: goal)
        
        func symbolTitleOrFallback(_ destination: String) -> String {
            if let element = provider.element(for: destination) {
                switch element.names {
                    case .single(.conceptual(let name)), .single(.symbol(let name)):
                        return name
                    case .languageSpecificSymbol(let names):
                        return names.min(by: { $0.key < $1.key })?.value
                            ?? provider.fallbackLinkText(linkString: destination)
                    }
            }
            return provider.fallbackLinkText(linkString: destination)
        }
        
        func removeFormatting(from markup: any Markup) {
            switch markup {
                case let text as Text:
                    output.append(text.string)
                case let link as Link:
                    // Don't consider the links tooltip text (`link.title`)
                    if link.hasChildren && !link.isAutolink {
                        for inner in link.inlineChildren {
                            removeFormatting(from: inner)
                        }
                    } else if let destination = link.destination {
                        if destination.hasPrefix("http") {
                            output.append(destination)
                        } else {
                            output.append(symbolTitleOrFallback(destination))
                        }
                    }
                case is SoftBreak:
                    output.append(" ")
                case is LineBreak:
                    output.append(" ")
                case let symbolLink as SymbolLink:
                    if let destination = symbolLink.destination {
                        output.append(symbolTitleOrFallback(destination))
                    }
                case let strong as Strong:
                    for inner in strong.inlineChildren {
                        removeFormatting(from: inner)
                    }
                case let emphasis as Emphasis:
                    for inner in emphasis.inlineChildren {
                        removeFormatting(from: inner)
                    }
                case let strikethrough as Strikethrough:
                    for inner in strikethrough.inlineChildren {
                        removeFormatting(from: inner)
                    }
                case let code as InlineCode:
                    output.append(code.code)
                case let image as Image:
                    if let alt = image.altText ?? image.title {
                        output.append(alt)
                    } else {
                        for inner in image.inlineChildren {
                            removeFormatting(from: inner)
                        }
                    }
                default:
                    break
            }
        }
        
        for child in paragraph.inlineChildren {
            removeFormatting(from: child)
            
        }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: Helpers

// Note; this isn't a Comparable conformance so that it can remain private to this file.
private extension DocumentationDataVariantsTrait {
    static func < (lhs: DocumentationDataVariantsTrait, rhs: DocumentationDataVariantsTrait) -> Bool {
        if let lhs = lhs.sourceLanguage {
            if let rhs = rhs.sourceLanguage {
                return lhs < rhs
            }
            return true // nil is after anything
        }
        return false // nil is after anything
    }
}

private extension DocumentationNode {
    func makeNames(goal: RenderGoal) -> LinkedElement.Names {
        switch name {
        case .conceptual(let title):
            // This node has a single "conceptual" name.
            // It could either be an article or a symbol with an authored `@DisplayName`.
            .single(.conceptual(title))
        case .symbol(let nodeTitle):
            if let symbol = semantic as? Symbol {
                symbol.makeNames(goal: goal, fallbackTitle: nodeTitle)
            } else {
                // This node has a symbol name, but for some reason doesn't have a symbol semantic.
                // That's a bit strange and unexpected, but we can still make a single name for it.
                .single(.symbol(nodeTitle))
            }
        }
    }
}

private extension Symbol {
    /// The text that labels this symbol as a required protocol requirement, mentioning if it has default implementations.
    ///
    /// This is empty if the symbol isn't a required protocol requirement.
    var requirementLabel: [HTMLNode]? {
        guard isRequired else {
            return nil
        }
        var label: [HTMLNode] = [strong(contents: [.text("Required")])]
        switch defaultImplementations.implementations.count {
        case 1:
            label.append(.text(" Default implementation provided."))
        case 2...:
            label.append(.text(" Default implementations provided."))
        default:
            break
        }
        return label
    }

    func makeNames(goal: RenderGoal, fallbackTitle: String) -> LinkedElement.Names {
        switch proseTitleVariants.values(goal: goal) {
            case .single(let title):
                .single(.symbol(title))
            case .languageSpecific(let titles):
                .languageSpecificSymbol(titles)
            case .empty:
                // This shouldn't happen but because of a shortcoming in the API design of `DocumentationDataVariants`, it can't be guaranteed.
                .single(.symbol(fallbackTitle))
        }
    }
}

private extension RelationshipsGroup {
    static func == (lhs: RelationshipsGroup, rhs: RelationshipsGroup) -> Bool {
        lhs.kind == rhs.kind && lhs.destinations == rhs.destinations // Everything else is derived from the `kind`
    }
}

private enum VariantValues<Value> {
    case single(Value)
    case languageSpecific([SourceLanguage: Value])
    // This is necessary because of a shortcoming in the API design of `DocumentationDataVariants`.
    case empty
    
    func valuesByLanguage() -> [SourceLanguage: Value]? {
        switch self {
            case .single(let value):
                [.swift: value] // The language doesn't matter when there's only one
            case .languageSpecific(let values):
                values
            case .empty:
                nil
        }
    }
}

// Both `DocumentationDataVariants` and `VariantCollection` are really hard to work with correctly and neither offer a good API that both:
// - Makes a clear distinction between when a value will always exist and when the "values" can be empty.
// - Allows the caller to iterate over all the values.
// TODO: Design and implement a better solution for representing language specific variations of a value (rdar://166211961)
private extension DocumentationDataVariants {
    func values(goal: RenderGoal, by areEquivalent: (Variant, Variant) -> Bool) -> VariantValues<Variant> {
        guard let primaryValue = firstValue else {
            return .empty
        }
               
        guard goal == .richness else {
            // On the rendered page, language specific symbol information _could_ be hidden through CSS but that wouldn't help the tool that reads the raw HTML.
            // So that tools don't need to filter out language specific information themselves, include only the primary language's value.
            return .single(primaryValue)
        }
        
        let values = allValues
        guard allValues.count > 1 else {
            // Return a single value to simplify the caller's code
            return .single(primaryValue)
        }
        
        // Check if the variants has any language-specific values (that are _actually_ different from the primary value)
        if values.contains(where: { _, value in !areEquivalent(value, primaryValue) }) {
            // There are multiple distinct values
            return .languageSpecific([SourceLanguage: Variant](
                values.map { trait, value in
                    (trait.sourceLanguage ?? .swift, value)
                }, uniquingKeysWith: { _, new in new }
            ))
        } else {
            // There are multiple values, but the're all the same
            return .single(primaryValue)
        }
    }
}

private extension DocumentationDataVariants where Variant: Equatable {
    func values(goal: RenderGoal) -> VariantValues<Variant> {
        values(goal: goal, by: ==)
    }
}

private extension ImplementationsGroup {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.heading == rhs.heading && lhs.references == rhs.references
    }
}
