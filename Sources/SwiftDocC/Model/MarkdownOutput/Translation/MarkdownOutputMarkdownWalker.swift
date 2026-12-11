/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2025-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Markdown
private import SymbolKit
private import DocCCommon
import Foundation

/// Performs any markup processing necessary to build the final output markdown
internal struct MarkdownOutputMarkupWalker: MarkupWalker {
    let context: DocumentationContext
    let identifier: ResolvedTopicReference
    private let formatOptions = MarkupFormatter.Options(unorderedListMarker: .dash, orderedListNumerals: .incrementing(start: 1))
    
    init(context: DocumentationContext, identifier: ResolvedTopicReference) {
        self.context = context
        self.identifier = identifier
    }
    
    var markdown = ""
    // All references to other documents explicitly referenced in the text
    var outgoingReferences: Set<MarkdownOutputManifest.Relationship> = []
     
    private(set) var indentationToRemove: String?
    private(set) var isRenderingLinkList = false
    private var lastHeading: String? = nil
    
    /// Perform actions while rendering a link list, which affects the output formatting of links
    mutating func withRenderingLinkList(value: Bool = true, _ process: (inout Self) -> Void) {
        let previous = isRenderingLinkList
        isRenderingLinkList = value
        process(&self)
        isRenderingLinkList = previous
    }

    /// Perform actions while removing a base level of indentation, typically while processing the contents of block directives.
    mutating func withRemoveIndentation(from base: (any Markup)?, process: (inout Self) -> Void) {
        indentationToRemove = nil
        if let toRemove = base?
            .format(options: formatOptions)
            .splitByNewlines
            .first(where: { $0.isEmpty == false })?
            .prefix(while: { $0.isWhitespace && !$0.isNewline })
        {
            if toRemove.isEmpty == false {
                indentationToRemove = String(toRemove)
            }
        }
        process(&self)
        indentationToRemove = nil
    }
}

extension MarkdownOutputMarkupWalker {
    mutating func visit(_ optionalMarkup: (any Markup)?) {
        if let markup = optionalMarkup {
            self.visit(markup)
        }
    }
    
    mutating func visit(section: (any Section)?, addingHeading: String? = nil) {
        guard
            let section = section,
            section.content.isEmpty == false else {
            return
        }
        
        // Some content is filtered from the markdown export. If this entire section consists of filtered content, the heading should not be added. 
        let markdownBeforeSection = markdown
        
        if let heading = addingHeading ?? type(of: section).title, heading.isEmpty == false {
            // Don't add if there is already a heading in the content
            if let first = section.content.first as? Heading, first.level == 2 {
                // Do nothing
            } else {
                visit(Heading(level: 2, Text(heading)))
            }
        }
        let markdownWithSectionHeading = markdown
        
        for content in section.content {
            self.visit(content)
        }
        
        if markdown == markdownWithSectionHeading {
            // No content was added for this section, revert to where we were before
            markdown = markdownBeforeSection
        }
    }
        
    mutating func startNewParagraphIfRequired() {
        if !markdown.isEmpty, !markdown.hasSuffix("\n\n") { markdown.append("\n\n") }
    }
}

extension MarkdownOutputMarkupWalker {
    
    mutating func defaultVisit(_ markup: any Markup) {
        var output = markup.format(options: formatOptions)
        if let indentationToRemove, output.hasPrefix(indentationToRemove) {
            output.removeFirst(indentationToRemove.count)
        }
        // Format term lists after processing other elements
        // Markup before:
        // - term Term: definition
        // Markup after:
        // - Term: definition
        if markup is UnorderedList {
            // Start of line, list indicator, term keyword
            let termPattern = #/^(\s*- )term /#.anchorsMatchLineEndings(true)
            for match in output.matches(of: termPattern).reversed() {
                let listIndicator = match.output.1
                output.replaceSubrange(match.range, with: listIndicator)
            }
        }
        markdown.append(output)
    }
    
    mutating func visitHeading(_ heading: Heading) {
        startNewParagraphIfRequired()
        markdown.append(heading.detachedFromParent.format(options: formatOptions))
        if heading.level > 1 {
            lastHeading = heading.plainText
        }
    }
    
    mutating func visitOrderedList(_ orderedList: OrderedList) {
        let converted = convertList(orderedList, relationships: &outgoingReferences)
        startNewParagraphIfRequired()
        defaultVisit(converted)
    }
    
    mutating func visitUnorderedList(_ unorderedList: UnorderedList) {
        if isRenderingLinkList {
            startNewParagraphIfRequired()
            for item in unorderedList.listItems {
                for child in item.children {
                    visit(child)
                }
                startNewParagraphIfRequired()
            }
        } else {
            let converted = convertList(unorderedList, relationships: &outgoingReferences)
            startNewParagraphIfRequired()
            defaultVisit(converted)
        }
    }
    
    // When processing a list, we have to convert the child elements of each list item so that links or nested lists are processed correctly instead of using the output of format().
    // The function is mutating because processing a link updates the manifest contents.
    private func convertList<List: ListItemContainer>(_ list: List, relationships: inout Set<MarkdownOutputManifest.Relationship>) -> List {
        let newItems: [ListItem] = list.listItems.map {
            convertListItem($0, relationships: &relationships)
        }
        return List(newItems)
    }
    
    // Iterate over the child elements to ensure nested lists and links are processed correctly instead of using the output of format()
    private func convertListItem(_ item: ListItem, relationships: inout Set<MarkdownOutputManifest.Relationship>) -> ListItem {
        
        func convertParagraph(_ paragraph: Paragraph) -> Paragraph {
            let newComponents: [any InlineMarkup] = paragraph.inlineChildren.compactMap { inlineChild in
                switch inlineChild {
                case let link as Link:
                    let (converted, _) = convertLink(link, relationships: &relationships)
                    return converted
                case let symbolLink as SymbolLink:
                    let converted = convertSymbolLink(symbolLink, relationships: &relationships)
                    return converted?.link
                default:
                    return inlineChild
                }
            }
            return Paragraph(newComponents)
        }
        
        let newChildren: [any BlockMarkup] = item.blockChildren.map { child in
            switch child {
            case let nestedList as any ListItemContainer:
                return convertList(nestedList, relationships: &relationships)
            case let paragraph as Paragraph:
                return convertParagraph(paragraph)
            default:
                return child
            }
        }
        return ListItem(newChildren)
    }
        
    mutating func visitImage(_ image: Image) {
        guard let source = image.source else {
            return
        }
        let unescaped = source.removingPercentEncoding ?? source

        if let resolved = context.resolveAsset(named: unescaped, in: identifier, withType: .image) {
            for traits in DataTraitCollection.allCases {
                if let match = resolved.variants[traits], match.isFileURL {
                    let filename = match.lastPathComponent
                    markdown.append("![\(image.altText ?? "")](images/\(context.inputs.id)/\(filename))")
                    return
                }
            }
        }
        markdown.append(image.format(options: formatOptions))
    }
       
    mutating func visitCodeBlock(_ codeBlock: CodeBlock) {
        startNewParagraphIfRequired()
        markdown.append(codeBlock.detachedFromParent.format(options: formatOptions))
    }
    
    /// The page that a link refers to, either in this build or in another documentation archive.
    private enum LinkTarget {
        case local(DocumentationNode)
        case external(LinkResolver.ExternalEntity)
    }

    /// Finds the page that a link destination refers to, in this build or in another documentation archive.
    ///
    /// Links are resolved before the markdown output is created, which replaces their destinations with the resolved references' absolute strings.
    /// Like rendering, this only reads the context's resolved links. It doesn't resolve them again.
    ///
    /// - Returns: The resolved reference and the page it refers to, or `nil` if the destination isn't a resolved link to a known page.
    private func linkTarget(for destination: String) -> (reference: ResolvedTopicReference, target: LinkTarget)? {
        // The reference index includes both local references and references that resolved to other documentation archives.
        let resolved: ResolvedTopicReference
        if let indexed = context.referenceIndex[destination] {
            resolved = indexed
        } else if let url = ValidatedURL(parsingExact: destination), case .success(let externallyResolved)? = context.externallyResolvedLinks[url] {
            resolved = externallyResolved
        } else {
            return nil
        }

        // Links to sections on a page are resolved to the page itself.
        if let doc = try? context.entity(with: resolved.withFragment(nil)) {
            return (resolved, .local(doc))
        }
        if let entity = context.externalCache[resolved] ?? context.externalCache[resolved.withFragment(nil)] {
            return (resolved, .external(entity))
        }
        return nil
    }

    private func convertSymbolLink(_ symbolLink: SymbolLink, relationships: inout Set<MarkdownOutputManifest.Relationship>) -> (link: any InlineMarkup, abstract: (any Markup)?)? {
        guard let destination = symbolLink.destination else {
            return nil
        }

        var linkTitle: String
        var linkListAbstract: (any Markup)?

        let found = linkTarget(for: destination)
        switch found?.target {
        case .local(let doc) where doc.semantic is Symbol:
            let symbol = doc.semantic as! Symbol
            linkTitle = symbol.proseVariants[.swift] ?? symbol.title
            if isRenderingLinkList {
                linkListAbstract = symbol.abstract
                if let fragments = symbol.subHeadingVariants[.swift] ?? symbol.declaration.mainRenderFragments()?.declarationFragments {
                    linkTitle = fragments
                        .map { $0.spelling }
                        .joined()
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }

        case .external(let entity):
            linkTitle = entity.title
            if isRenderingLinkList {
                linkListAbstract = abstract(of: entity)
                if let fragments = entity.subheadingDeclarationFragments {
                    linkTitle = fragments
                        .map { $0.text }
                        .joined()
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }

        case .local, nil:
            // Unresolved symbol - use code voice, unless we're in a list, in which case, ignore it
            if isRenderingLinkList {
                return nil
            }
            let code = InlineCode(destination)
            return (code, nil)
        }

        if isRenderingLinkList, let found {
            relationships.insert(relationship(source: found.reference, type: .belongsToTopic, subtype: nil))
        }

        let (link, _) = convertLink(Link(destination: destination, title: linkTitle, [InlineCode(linkTitle)]), relationships: &relationships)
        return (link, linkListAbstract)
    }

    /// Creates a paragraph for the abstract of a page in another documentation archive, if it has one.
    ///
    /// The external content only includes the abstract as rendered content, so the abstract is plain text.
    private func abstract(of entity: LinkResolver.ExternalEntity) -> (any Markup)? {
        guard let abstract = entity.abstract?.plainText, !abstract.isEmpty else {
            return nil
        }
        return Paragraph(Text(abstract))
    }

    mutating func visitSymbolLink(_ symbolLink: SymbolLink) {
        guard let (link, abstract) = convertSymbolLink(symbolLink, relationships: &outgoingReferences) else {
            return
        }
        // Only perform the linked list rendering for the first thing you find
        withRenderingLinkList(value: false) {
            $0.visit(link)
            $0.visit(abstract)
        }
    }
    
    private func convertLink(_ link: Link, relationships: inout Set<MarkdownOutputManifest.Relationship>) -> (link: Link, abstract: (any Markup)?) {
        guard
            let destination = link.destination,
            let (resolved, target) = linkTarget(for: destination)
        else {
            return (link, nil)
        }

        var linkTitle: String
        var linkListAbstract: (any Markup)?
        let isSymbol: Bool
        let isAnchorLink: Bool

        switch target {
        case .local(let doc):
            let anchorSection = resolved.fragment == nil ? nil : doc.anchorSections.first(where: { $0.reference == resolved })
            isAnchorLink = anchorSection != nil
            isSymbol = doc.semantic is Symbol

            if let article = doc.semantic as? Article {
                if isRenderingLinkList {
                    linkListAbstract = article.abstract
                    relationships.insert(relationship(source: resolved, type: .belongsToTopic, subtype: nil))
                }
                linkTitle = anchorSection?.title ?? article.title?.plainText ?? resolved.lastPathComponent
            } else if let symbol = doc.semantic as? Symbol {
                linkTitle = anchorSection?.title ?? symbol.proseVariants[.swift] ?? symbol.title
            } else {
                linkTitle = anchorSection?.title ?? resolved.lastPathComponent
            }

        case .external(let entity):
            isAnchorLink = resolved.fragment != nil
            isSymbol = entity.kind.isSymbol
            linkTitle = entity.title
            if isRenderingLinkList {
                linkListAbstract = abstract(of: entity)
                relationships.insert(relationship(source: resolved, type: .belongsToTopic, subtype: nil))
            }
        }

        // No abstract for an anchor link
        if isAnchorLink {
            linkListAbstract = nil
        }

        var convertedLink = Link(destination: resolved.markdownOutputLinkDestination, title: linkTitle, [])
        // Preserve any inline title markup for the link. If the plain text value is the same as the destination, or was empty, then this was an auto-link or double-backtick symbol link and will require an appropriate title.
        if link.plainText == link.destination || link.plainText.isEmpty {
            if isSymbol {
                convertedLink.setInlineChildren([InlineCode(linkTitle)])
            } else {
                convertedLink.setInlineChildren([Text(linkTitle)])
            }
        } else {
            convertedLink.setInlineChildren(link.inlineChildren)
        }
        
        return (convertedLink, linkListAbstract)
    }
    
    mutating func visitLink(_ link: Link) {
        let (converted, abstract) = convertLink(link, relationships: &outgoingReferences)
        // Only perform the linked list rendering for the first thing you find
        withRenderingLinkList(value: false) {
            $0.defaultVisit(converted)
            $0.visit(abstract)
        }
    }
    
    mutating func visitSoftBreak(_ softBreak: SoftBreak) {
        markdown.append("\n")
    }
        
    mutating func visitParagraph(_ paragraph: Paragraph) {
        
        startNewParagraphIfRequired()
        
        for child in paragraph.children {
            visit(child)
        }
    }
    
    mutating func visitBlockDirective(_ blockDirective: BlockDirective) {
        let inputs = context.inputs
        switch blockDirective.name {
        case VideoMedia.directiveName:
            guard let video = VideoMedia(from: blockDirective, for: inputs, featureFlags: context.configuration.featureFlags) else {
                return
            }
            visit(video)
                        
        case ImageMedia.directiveName:
            guard let image = ImageMedia(from: blockDirective, for: inputs, featureFlags: context.configuration.featureFlags) else {
                return
            }
            visit(image)
            
        case Row.directiveName:
            guard let row = Row(from: blockDirective, for: inputs, featureFlags: context.configuration.featureFlags) else {
                return
            }
            for column in row.columns {
                markdown.append("\n\n")
                withRemoveIndentation(from: column.childMarkup.first) {
                    $0.visit(container: column.content)
                }
            }
        case TabNavigator.directiveName:
            guard let tabs = TabNavigator(from: blockDirective, for: inputs, featureFlags: context.configuration.featureFlags) else {
                return
            }
            let defaultLanguage = identifier.sourceLanguage
            if let languageMatch = tabs.tabs.first(where: { $0.title.lowercased() == defaultLanguage.name.lowercased() })
            {
                visit(container: languageMatch.content)
            } else {
                for tab in tabs.tabs {
                    // Don't make any assumptions about headings here
                    let para = Paragraph([Strong(Text("\(tab.title):"))])
                    visit(para)
                    withRemoveIndentation(from: tab.childMarkup.first) {
                        $0.visit(container: tab.content)
                        
                    }
                }
            }
        case Links.directiveName:
            withRenderingLinkList {
                for child in blockDirective.children {
                    $0.withRemoveIndentation(from: child) {
                        $0.visit(child)
                    }
                }
            }
        case Snippet.directiveName:
            guard let snippet = Snippet(from: blockDirective, for: inputs, featureFlags: context.configuration.featureFlags) else {
                return
            }
            guard case .success(let resolved) = context.snippetResolver.resolveSnippet(path: snippet.path) else {
                return
            }
            
            let lines: [String]
            let renderExplanation: Bool
            if let slice = snippet.slice {
                renderExplanation = false
                guard let sliceRange = resolved.mixin.slices[slice] else {
                    return
                }
                let sliceLines = resolved.mixin
                    .lines[sliceRange]
                    .linesWithoutLeadingWhitespace()
                lines = sliceLines.map { String($0) }
            } else {
                renderExplanation = true
                lines = resolved.mixin.lines
            }
            
            if renderExplanation, let explanation = resolved.explanation {
                visit(explanation)
            }
            
            let code = CodeBlock(language: resolved.mixin.language, lines.joined(separator: "\n"))
            visit(code)
        default: return
        }
        
    }
    
    // HTML is not included in render JSON output, so is omitted here
    mutating func visitHTMLBlock(_ html: HTMLBlock) {
        return
    }
    
    // Inline HTML is stripped of any tags, but its content is included in render JSON output, so the same path is followed here
    mutating func visitInlineHTML(_ inlineHTML: InlineHTML)  {
        return
    }
    
    // Walk the children of the block quote with this walker's own handling (so links and other elements are processed), then prefix each line of the result with the block quote marker.
    // TODO: rdar://193696209 - refactor walker to have a rewrite pass first, then format once.
    mutating func visitBlockQuote(_ blockQuote: BlockQuote) {
        var innerWalker = self
        innerWalker.markdown = ""

        for child in blockQuote.children {
            innerWalker.startNewParagraphIfRequired()
            // format() on a node that is still inside the block quote includes the quote's own "> " prefix, so detach it.
            innerWalker.visit(child.detachedFromParent)
        }
        outgoingReferences.formUnion(innerWalker.outgoingReferences)

        let quoted = innerWalker.markdown
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .splitByNewlines
            .map { $0.trimmingCharacters(in: .whitespaces).isEmpty ? ">" : "> \($0)" }
            .joined(separator: "\n")

        guard quoted.isEmpty == false else { return }

        startNewParagraphIfRequired()
        markdown.append(quoted)
    }

}

// Semantic handling
extension MarkdownOutputMarkupWalker {
    
    mutating func visit(container: MarkupContainer?) {
        for element in container?.elements ?? [] {
            visit(element)
        }
    }
    
    mutating func visit(_ video: VideoMedia) {
        let unescaped = video.source.path.removingPercentEncoding ?? video.source.path
        var filename = video.source.url.lastPathComponent
        if let resolvedVideos = context.resolveAsset(named: unescaped, in: identifier, withType: .video),
           let first = resolvedVideos.variants.first?.value
        {
            filename = first.lastPathComponent
        }
                    
        markdown.append("\n\n![\(video.altText ?? "")](videos/\(context.inputs.id)/\(filename))")
        visit(container: video.caption)
    }
    
    mutating func visit(_ image: ImageMedia) {
        let unescaped = image.source.path.removingPercentEncoding ?? image.source.path
        var filename = image.source.url.lastPathComponent
        if let resolvedImages = context.resolveAsset(named: unescaped, in: identifier, withType: .image),
           let first = resolvedImages.variants.first?.value
        {
            filename = first.lastPathComponent
        }
        markdown.append("\n\n![\(image.altText ?? "")](images/\(context.inputs.id)/\(filename))")
    }
    
    mutating func visit(_ code: Code) {
        guard let codeIdentifier = context.identifier(forAssetName: code.fileReference.path, in: identifier) else {
            return
        }
        let fileReference = ResourceReference(bundleID: code.fileReference.bundleID, path: codeIdentifier)
        let codeText: String
        if let data = try? context.resource(with: fileReference),
           let string = String(data: data, encoding: .utf8)
        {
            codeText = string
        } else if let asset = context.resolveAsset(named: code.fileReference.path, in: identifier),
                  let string = try? String(contentsOf: asset.data(bestMatching: .init()).url, encoding: .utf8)
        {
            codeText = string
        } else {
            return
        }
        
        visit(Paragraph(Emphasis(Text(code.fileName))))
        visit(CodeBlock(codeText))
    }
    
}

// MARK: - Manifest construction
extension MarkdownOutputMarkupWalker {
    func relationship(source: ResolvedTopicReference, type: MarkdownOutputManifest.RelationshipType, subtype: RelationshipsGroup.Kind?) -> MarkdownOutputManifest.Relationship {
        var targetIdentifier = identifier.path
        if let lastHeading {
            targetIdentifier.append("#\(urlReadableFragment(lastHeading))")
        }
        return MarkdownOutputManifest.Relationship(sourceIdentifier: source.path, relationshipType: type, subtype: subtype, targetIdentifier: targetIdentifier)
    }
}

extension ResolvedTopicReference {
    /// The destination for a link to this page in the markdown output.
    ///
    /// This is the same destination as links in the rendered documentation: the page's path, followed by the fragment if the reference is to a section on the page.
    /// Links to pages in other documentation archives use the same format.
    var markdownOutputLinkDestination: String {
        var destination = path
        if let fragment {
            destination += "#" + fragment
        }
        return destination
    }
}
