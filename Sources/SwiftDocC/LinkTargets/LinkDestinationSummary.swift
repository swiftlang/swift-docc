/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2021-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

public import Foundation
private import Markdown
private import SymbolKit
public import DocCCommon

// Link resolution works in two parts:
//
//  1. When DocC compiles documentation inputs and encounters an "external" reference it will call out to
//     resolve that reference using the external resolver that's been registered for that identifier.
//     The reference may be a page in another documentation archive or a page from another source.
//
//  2. Once DocC has finished compiling the documentation inputs it will summarize all the pages and on-page
//     elements that can be linked to.
//     This information is returned when another documentation inputs resolves a reference for that page.
//
//
//   DocC                                                                                           Backend endpoint
//  ┌──────────────────────────────────────────────────────────┐                                   ┌───────────────────────────────┐
//  │ ┌──────────────────────────┐                             │                                   │                               │
//  │ │                          │                             │                                   │                               │
//  │ │   DocumentationContext   │                             │                                   │                               │
//  │ │     Register inputs      │                             │                                   │                               │
//  │ │                          │                             │                                   │                               │
//  │ └──────────────────────────┘       Resolve external      │                                   │                               │
//  │               │                       references         │                                   │                               │
//  │               ▼                                          │                                   │                               │
//  │ ┌──────────────────────────┐       ┌────────────────┐    │    ┌───────────────────────┐      │                               │
//  │ │                          │       │                │    │    │                       │      │                               │
//  │ │   DocumentationContext   │──────▶│ Out-of-process │────┼───▶│  Request information  │─────▶│                               │
//  │ │      Resolve links       │◀──────│    resolver    │◀───┼────│     from a server     │◀─────│◀ ─ ┬ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─      │
//  │ │                          │       │                │    │    │                       │      │                         │     │
//  │ └──────────────────────────┘       └────────────────┘    │    └───────────────────────┘      │    │                          │
//  │               │                                          │                                   │        Either respond   │     │
//  │               │                                          │                                   │    │  with information        │
//  │               │                                          │                                   │         about another   │     │
//  │              ...                                         │                                   │    │      DocC page           │
//  │               │                                          │                                   │                         │     │
//  │               │                                          │                                   │    │         OR               │
//  │               ▼                                          │                                   │                         │     │
//  │ ┌──────────────────────────┐                             │                                   │    │    Respond with          │
//  │ │                          │                             │                                   │       information about │     │
//  │ │      ConvertAction       │                             │                                   │    │     a page from          │
//  │ │    Convert and render    │                             │                                   │        another source   │     │
//  │ │                          │                             │                                   │    │                          │
//  │ └──────────────────────────┘                             │                                   │                         │     │
//  │               │                Encode information about  │                                   │    │                          │
//  │               ▼                 every page and on-page   │                                   │                         │     │
//  │ ┌──────────────────────────┐     element that can be     │    ┌───────────────────────┐      │    │                          │   Other sources
//  │ │                          │    referenced externally    │    │                       │      │                         ┝ ─ ─ ┤◀────────────────
//  │ │      ConvertAction       │                             │    │  Process and upload   │      │    │                          │
//  │ │ write linkable entities  │─────────────────────────────┼───▶│ information about the │─────▶├ ─ ─                     └ ─ ─ ┤◀────────────────
//  │ │                          │                             │    │   linkable elements   │      │                               │
//  │ └──────────────────────────┘                             │    │                       │      │                               │
//  │                                                          │    └───────────────────────┘      │                               │
//  └──────────────────────────────────────────────────────────┘                                   └───────────────────────────────┘

/// A summary of an element that you can link to from outside the local documentation.
///
/// The non-optional properties of this summary are all the information needed when another unit of documentation references this element.
///
/// Various information from the summary is used depending on what content references the summarized element. For example:
///  - In a paragraph of text, a link to this element will use the ``title`` as the link text and style the tile in code font if the ``kind`` is a type of symbol.
///  - In a task group, the ``title`` and ``abstract`` is displayed together to give more context about this element and the element may be marked as deprecated
///    based on the values of its  ``platforms`` and other metadata about the current versions of the platforms.
///
/// The summary may include content that vary based on the source language. The content that is different in another source language is specified in a ``Variant``. Any property on the variant that is `nil` has the same value as the summarized element's value. 
public struct LinkDestinationSummary: Codable, Equatable {
    /// The kind of the summarized element.
    public let kind: DocumentationNode.Kind
    
    /// The language of the summarized element.
    public let language: SourceLanguage
    
    /// The relative presentation URL for this element.
    public let relativePresentationURL: URL
    
    /// The absolute presentation URL for this element, or `nil` if only the _relative_ presentation URL is known.
    ///
    /// - Note: The absolute presentation URL (if one exists) and the relative presentation URL will always have the same path and fragment components.
    let absolutePresentationURL: URL?
    
    /// The resolved reference identifier for this element.
    public var referenceIdentifier: RenderReferenceIdentifier
    
    @available(*, deprecated, renamed: "referenceIdentifier", message: "Use 'referenceIdentifier' instead. This deprecated API will be removed after 6.6 is released.")
    public var referenceURL: URL {
        get { URL(string: referenceIdentifier.identifier) ?? URL(string: "doc://unknown")! }
        set { referenceIdentifier.identifier = newValue.absoluteString }
    }
    
    /// The title of the summarized element.
    public let title: String
    
    /// An abstract is a single paragraph of rendered inline content.
    public typealias Abstract = [RenderInlineContent]
    /// The abstract of the summarized element.
    public let abstract: Abstract?
    
    /// All the languages in which the summarized element is available.
    public let availableLanguages: Set<SourceLanguage>

    /// The availability information for a platform.
    public typealias PlatformAvailability = AvailabilityRenderItem
    /// Information about the platforms for which the summarized element is available.
    public var platforms: [PlatformAvailability]?
    
    /// A value that indicates whether the the summarized element is deprecated.
    public let isDeprecated: Bool
    /// A value that indicates whether the summarized element is under development and likely to change.
    public let isBeta: Bool
    
    // Note to implementors when adding new properties:
    //  Any new property that DocC doesn't need to get back when resolving references should be optional
    //  so that external documentation sources don't need to provide that data.
    //  Adding new required properties is considered breaking change since existing external documentation sources
    //  wouldn't necessarily meet these new requirements.
    //  Make sure to update the encoding, decoding and Equatable implementations when adding new properties.
    
    /// The unique, precise identifier for this symbol that you use to reference it across different systems, or `nil` if the summarized element isn't a symbol.
    public let usr: String?
    
    /// The plain text declaration of this symbol, derived from its full declaration fragments, or `nil` if the summarized element isn't a symbol.
    public let plainTextDeclaration: String?
    
    /// The rendered fragments of a symbol's declaration.
    public typealias DeclarationFragments = [DeclarationRenderSection.Token]
    /// The simplified "subheading" declaration fragments for this symbol, or `nil` if the summarized element isn't a symbol.
    ///
    /// These subheading fragments are suitable to use to refer to a symbol that's linked to in a topic group.
    ///
    /// - Note: The subheading fragments do not represent the symbol's full declaration.
    ///   Different overloads may have indistinguishable subheading fragments.
    public let subheadingDeclarationFragments: DeclarationFragments?

    /// The simplified "navigator" declaration fragments for this symbol, or `nil` if the summarized element isn't a symbol.
    @available(*, deprecated, renamed: "navigatorTitle", message: "Use 'navigatorTitle' instead. This deprecated API will be removed after 6.6 is released.")
    public var navigatorDeclarationFragments: DeclarationFragments? {
        navigatorTitle.map { [.init(text: $0, kind: .text)] }
    }

    /// The simplified "navigator" title of this symbol, derived from a simplification of its declaration fragments and joined together, or `nil` if the summarized element isn't a symbol.
    ///
    /// This text is suitable to use to refer to a symbol when it's displayed in a navigator.
    ///
    /// - Note: The navigator title does not represent the symbol's full declaration.
    ///   Different overloads may have indistinguishable navigator fragments.
    public let navigatorTitle: String?
    
    /// Any previous URLs for this element.
    ///
    /// A web server can use this list of URLs to redirect to the current URL.
    public let redirects: [URL]?
        
    /// Images that are used to represent the summarized element.
    public let topicImages: [TopicImage]?
    
    /// References used in the content of the summarized element.
    ///
    /// This includes the element's ``topicImages`` or references from the element's ``abstract``.
    /// This also includes any references for all variants' content.
    public var references: [any RenderReference]?
    
    /// A variant of content for a summarized element.
    ///
    /// - Note: All properties except for ``traits`` are optional. If a property is `nil` it means that the value is the same as the summarized element's value.
    public struct Variant: Codable, Equatable {
        /// The traits of the variant.
        public let traits: [RenderNode.Variant.Trait]
        
        /// A wrapper for variant values that can either be specified, meaning the variant has a custom value, or not, meaning the variant has the same value as the summarized element.
        ///
        /// This alias is used to make the property declarations more explicit while at the same time offering the convenient syntax of optionals.
        public typealias VariantValue = Optional
        
        /// The kind of the variant or `nil` if the kind is the same as the summarized element.
        public let kind: VariantValue<DocumentationNode.Kind>
        
        /// The source language of the variant or `nil` if the kind is the same as the summarized element.
        public let language: VariantValue<SourceLanguage>
        
        /// The relative presentation URL of the variant or `nil` if the relative is the same as the summarized element.
        public let relativePresentationURL: VariantValue<URL>
        
        /// The title of the variant or `nil` if the title is the same as the summarized element.
        public let title: VariantValue<String>
        
        /// The abstract of the variant or `nil` if the abstract is the same as the summarized element.
        ///
        /// If the summarized element has an abstract but the variant doesn't, this property will be `Optional.some(nil)`.
        public let abstract: VariantValue<Abstract?>
        
        /// The precise symbol identifier of the variant or `nil` if the precise symbol identifier is the same as the summarized element.
        ///
        /// If the summarized element has a precise symbol identifier but the variant doesn't, this property will be `Optional.some(nil)`.
        public let usr: VariantValue<String?>
        
        /// The plain text declaration of this symbol, derived from its full declaration fragments, or `nil` if the precise symbol identifier is the same as the summarized element.
        ///
        /// If the summarized element has a plain text declaration but the variant doesn't, this property will be `Optional.some(nil)`.
        public let plainTextDeclaration: VariantValue<String?>
        
        /// The simplified "subheading" declaration fragments for this symbol, or `nil` if the declaration is the same as the summarized element.
        ///
        /// These subheading fragments are suitable to use to refer to a symbol that's linked to in a topic group.
        ///
        /// If the summarized element has a declaration but the variant doesn't, this property will be `Optional.some(nil)`.
        public let subheadingDeclarationFragments: VariantValue<DeclarationFragments?>

        /// The simplified "navigator" declaration fragments for this symbol,  or `nil` if the navigator title is the same as the summarized element.
        @available(*, deprecated, renamed: "navigatorTitle", message: "Use 'navigatorTitle' instead. This deprecated API will be removed after 6.6 is released.")
        public var navigatorDeclarationFragments: VariantValue<DeclarationFragments?> {
            navigatorTitle.map { declarationText in
                declarationText.map { [.init(text: $0, kind: .text)] }
            }
        }
        
        /// The simplified "navigator" title of this symbol, derived from a simplification of its declaration fragments and joined together, or `nil` if the navigator title is the same as the summarized element.
        ///
        /// This text is suitable to use to refer to a symbol when it's displayed in a navigator.
        ///
        /// If the summarized element has a navigator title but the variant doesn't, this property will be `Optional.some(nil)`.
        public let navigatorTitle: VariantValue<String?>
        
        /// A value that indicates whether the variant is deprecated, or `nil` if the deprecation status is the same as the summarized element.
        public let isDeprecated: VariantValue<Bool>

        /// Creates a new summary variant with the values that are different from the main summarized values.
        /// 
        /// - Parameters:
        ///   - traits: The traits of the variant.
        ///   - kind: The kind of the variant or `nil` if the kind is the same as the summarized element.
        ///   - language: The source language of the variant or `nil` if the kind is the same as the summarized element.
        ///   - relativePresentationURL: The relative presentation URL of the variant or `nil` if the relative is the same as the summarized element.
        ///   - title: The title of the variant or `nil` if the title is the same as the summarized element.
        ///   - abstract: The abstract of the variant or `nil` if the abstract is the same as the summarized element.
        ///   - usr: The precise symbol identifier of the variant or `nil` if the precise symbol identifier is the same as the summarized element.
        ///   - plainTextDeclaration: The plain text declaration of this symbol, derived from its full declaration fragments, or `nil` if the precise symbol identifier is the same as the summarized element.
        ///   - subheadingDeclarationFragments: The simplified "subheading" declaration fragments for this symbol, to display in topic groups, or `nil` if the declaration is the same as the summarized element.
        ///   - navigatorTitle: The simplified "navigator" title for this symbol, to display in navigation, or `nil` if the declaration is the same as the summarized element.
        ///   - isDeprecated: A value that indicates whether the variant is deprecated, or `nil` if the deprecation status is the same as the summarized element.
        public init(
            traits: [RenderNode.Variant.Trait],
            kind: VariantValue<DocumentationNode.Kind> = nil,
            language: VariantValue<SourceLanguage> = nil,
            relativePresentationURL: VariantValue<URL> = nil,
            title: VariantValue<String> = nil,
            abstract: VariantValue<LinkDestinationSummary.Abstract?> = nil,
            usr: VariantValue<String?> = nil,
            plainTextDeclaration: VariantValue<String?> = nil,
            subheadingDeclarationFragments: VariantValue<LinkDestinationSummary.DeclarationFragments?> = nil,
            navigatorTitle: VariantValue<String?> = nil,
            isDeprecated: VariantValue<Bool> = nil
        ) {
            self.traits = traits
            self.kind = kind
            self.language = language
            self.relativePresentationURL = relativePresentationURL
            self.title = title
            self.abstract = abstract
            self.usr = usr
            self.plainTextDeclaration = plainTextDeclaration
            self.subheadingDeclarationFragments = subheadingDeclarationFragments
            self.navigatorTitle = navigatorTitle
            self.isDeprecated = isDeprecated
        }
        
        @available(*, deprecated, renamed: "init(traits:kind:language:relativePresentationURL:title:abstract:usr:plainTextDeclaration:subheadingDeclarationFragments:navigatorTitle:isDeprecated:)", message: "Use 'init(traits:kind:language:relativePresentationURL:title:abstract:usr:plainTextDeclaration:subheadingDeclarationFragments:navigatorTitle:isDeprecated:)' instead. This deprecated API will be removed after 6.6 is released.")
        @_disfavoredOverload
        public init(
            traits: [RenderNode.Variant.Trait],
            kind: VariantValue<DocumentationNode.Kind> = nil,
            language: VariantValue<SourceLanguage> = nil,
            relativePresentationURL: VariantValue<URL> = nil,
            title: VariantValue<String> = nil,
            abstract: VariantValue<LinkDestinationSummary.Abstract?> = nil,
            usr: VariantValue<String?> = nil,
            plainTextDeclaration: VariantValue<String?> = nil,
            subheadingDeclarationFragments: VariantValue<LinkDestinationSummary.DeclarationFragments?> = nil,
            navigatorTitle: VariantValue<String?> = nil
        ) {
            self.init(
                traits: traits,
                kind: kind,
                language: language,
                relativePresentationURL: relativePresentationURL,
                title: title,
                abstract: abstract,
                usr: usr,
                plainTextDeclaration: plainTextDeclaration,
                subheadingDeclarationFragments: subheadingDeclarationFragments,
                navigatorTitle: navigatorTitle,
                isDeprecated: nil
            )
        }

        @available(*, deprecated, renamed: "init(traits:kind:language:relativePresentationURL:title:abstract:usr:plainTextDeclaration:subheadingDeclarationFragments:navigatorTitle:)", message: "Use 'init(traits:kind:language:relativePresentationURL:title:abstract:usr:plainTextDeclaration:subheadingDeclarationFragments:navigatorTitle:)' instead. This deprecated API will be removed after 6.5 is released.")
        @_disfavoredOverload
        public init(
            traits: [RenderNode.Variant.Trait],
            kind: VariantValue<DocumentationNode.Kind> = nil,
            language: VariantValue<SourceLanguage> = nil,
            relativePresentationURL: VariantValue<URL> = nil,
            title: VariantValue<String> = nil,
            abstract: VariantValue<LinkDestinationSummary.Abstract?> = nil,
            usr: VariantValue<String?> = nil,
            plainTextDeclaration: VariantValue<String?> = nil,
            subheadingDeclarationFragments: VariantValue<LinkDestinationSummary.DeclarationFragments?> = nil,
            navigatorDeclarationFragments: VariantValue<LinkDestinationSummary.DeclarationFragments?> = nil
        ) {
            self.init(
                traits: traits,
                kind: kind,
                language: language,
                relativePresentationURL: relativePresentationURL,
                title: title,
                abstract: abstract,
                usr: usr,
                plainTextDeclaration: plainTextDeclaration,
                subheadingDeclarationFragments: subheadingDeclarationFragments,
                navigatorTitle: navigatorDeclarationFragments.map { fragments in
                    fragments.map { $0.map(\.text).joined() }
                }
            )
        }
    }
    
    /// The variants of content (kind, title, abstract, path, urs, declaration, and task groups) for this summarized element.
    public let variants: [Variant]
    
    /// Creates a new summary of an element that can be linked to from outside the local documentation.
    ///
    /// - Parameters:
    ///   - kind: The kind of the summarized element.
    ///   - language: The language of the summarized element.
    ///   - relativePresentationURL: The relative presentation URL for this element.
    ///   - referenceIdentifier: The resolved reference identifier for this element.
    ///   - title: The title of the summarized element.
    ///   - abstract: The abstract of the summarized element.
    ///   - availableLanguages: All the languages in which the summarized element is available.
    ///   - isDeprecated: A value that indicates whether this symbol is considered deprecated.
    ///   - isBeta: A value that indicates whether the summarized element is under development and likely to change.
    ///   - platforms: Information about the platforms for which the summarized element is available.
    ///   - usr: The unique, precise identifier for this symbol that you use to reference it across different systems, or `nil` if the summarized element isn't a symbol.
    ///   - plainTextDeclaration: The plain text declaration of this symbol, derived from its full declaration fragments, or `nil` if the summarized element isn't a symbol.
    ///   - subheadingDeclarationFragments: The simplified "subheading" fragments for this symbol, to display in topic groups, or `nil` if the summarized element isn't a symbol.
    ///   - navigatorTitle: The simplified "navigator" declaration text for this symbol, to display in navigation, or `nil` if the summarized element isn't a symbol.
    ///   - redirects: Any previous URLs for this element, or `nil` if this element has no previous URLs.
    ///   - topicImages: Images that are used to represent the summarized element, or `nil` if this element has no topic images.
    ///   - references: References used in the content of the summarized element, or `nil` if this element has no references to other content.
    ///   - variants: The variants of content (kind, title, abstract, path, urs, declaration, and task groups) for this summarized element.
    public init(
        kind: DocumentationNode.Kind,
        language: SourceLanguage,
        relativePresentationURL: URL,
        referenceIdentifier: RenderReferenceIdentifier,
        title: String,
        abstract: LinkDestinationSummary.Abstract? = nil,
        availableLanguages: Set<SourceLanguage>,
        isDeprecated: Bool = false,
        isBeta: Bool = false,
        platforms: [LinkDestinationSummary.PlatformAvailability]? = nil,
        usr: String? = nil,
        plainTextDeclaration: String? = nil,
        subheadingDeclarationFragments: LinkDestinationSummary.DeclarationFragments? = nil,
        navigatorTitle: String? = nil,
        redirects: [URL]? = nil,
        topicImages: [TopicImage]? = nil,
        references: [any RenderReference]? = nil,
        variants: [LinkDestinationSummary.Variant]
    ) {
        self.kind = kind
        self.language = language
        self.relativePresentationURL = relativePresentationURL
        self.absolutePresentationURL = nil
        self.referenceIdentifier = referenceIdentifier
        self.title = title
        self.abstract = abstract
        self.availableLanguages = availableLanguages
        self.isDeprecated = isDeprecated
        self.isBeta = isBeta
        self.platforms = platforms
        self.usr = usr
        self.plainTextDeclaration = plainTextDeclaration
        self.subheadingDeclarationFragments = subheadingDeclarationFragments
        self.navigatorTitle = navigatorTitle
        self.redirects = redirects
        self.topicImages = topicImages
        self.references = references
        self.variants = variants
    }
    
    @available(*, deprecated, renamed: "init(kind:language:relativePresentationURL:referenceIdentifier:title:abstract:availableLanguages:isDeprecated:isBeta:platforms:usr:plainTextDeclaration:subheadingDeclarationFragments:navigatorTitle:redirects:topicImages:references:variants:)", message: "Use 'init(kind:language:relativePresentationURL:referenceIdentifier:title:abstract:availableLanguages:isDeprecated:isBeta:platforms:usr:plainTextDeclaration:subheadingDeclarationFragments:navigatorTitle:redirects:topicImages:references:variants:)' instead. This deprecated API will be removed after 6.6 is released.")
    @_disfavoredOverload
    public init(
        kind: DocumentationNode.Kind,
        language: SourceLanguage,
        relativePresentationURL: URL,
        referenceURL: URL,
        title: String,
        abstract: LinkDestinationSummary.Abstract? = nil,
        availableLanguages: Set<SourceLanguage>,
        platforms: [LinkDestinationSummary.PlatformAvailability]? = nil,
        usr: String? = nil,
        plainTextDeclaration: String? = nil,
        subheadingDeclarationFragments: LinkDestinationSummary.DeclarationFragments? = nil,
        navigatorDeclarationFragments: LinkDestinationSummary.DeclarationFragments? = nil,
        redirects: [URL]? = nil,
        topicImages: [TopicImage]? = nil,
        references: [any RenderReference]? = nil,
        variants: [LinkDestinationSummary.Variant]
    ) {
        self.init(
            kind: kind,
            language: language,
            relativePresentationURL: relativePresentationURL,
            referenceIdentifier: .init(referenceURL.absoluteString),
            title: title,
            abstract: abstract,
            availableLanguages: availableLanguages,
            isDeprecated: platforms.map { Self._computeLegacyFallbackIsDeprecated(for: $0) } ?? false,
            isBeta: platforms.map { Self._computeLegacyFallbackIsBeta(for: $0) } ?? false,
            platforms: platforms,
            usr: usr,
            plainTextDeclaration: plainTextDeclaration,
            subheadingDeclarationFragments: subheadingDeclarationFragments,
            navigatorTitle: navigatorDeclarationFragments.map { $0.map(\.text).joined() },
            redirects: redirects,
            topicImages: topicImages,
            references: references,
            variants: variants
        )
    }
}

// MARK: - Accessing the externally linkable elements

public extension DocumentationNode {
    /// Summarizes the node and all of its child elements that you can link to from outside the local documentation.
    ///
    /// - Parameters:
    ///   - context: The context in which references that are found the node's content are resolved in.
    ///   - renderNode: The render node representation of this documentation node.
    ///   - includePerPlatformAvailabilityInformation: Whether or not the link summaries should include per-platform availability information.
    ///     Note that the summary's beta and deprecation status is represented by ``LinkDestinationSummary/isBeta`` and ``LinkDestinationSummary/isDeprecated``.
    /// - Returns: The list of summary elements, with the node's summary as the first element.
    func externallyLinkableElementSummaries(
        context: DocumentationContext,
        renderNode: RenderNode,
        includePerPlatformAvailabilityInformation: Bool = false
    ) -> [LinkDestinationSummary] {
        guard context.inputs.id == reference.bundleID else {
            // Don't return anything for external references in the local context.
            return []
        }
        let urlGenerator = PresentationURLGenerator(baseURL: context.inputs.baseURL)
        let relativePresentationURL = urlGenerator.presentationURLForReference(reference).withoutHostAndPortAndScheme()
        
        var compiler = RenderContentCompiler(context: context, identifier: reference)

        let isBeta, isDeprecated: Bool
        if let symbol = semantic as? Symbol {
            isBeta       = symbol.consolidatedAvailability.allValues.contains { $1.isBeta(context.currentBetaPlatforms) }
            isDeprecated = symbol.deprecatedSummary != nil
                        || renderNode.metadata.platforms.map { LinkDestinationSummary._computeLegacyFallbackIsDeprecated(for: $0) } ?? false
        } else {
            isBeta       = renderNode.metadata.platforms.map { LinkDestinationSummary._computeLegacyFallbackIsBeta(for: $0) }       ?? false
            isDeprecated = renderNode.metadata.platforms.map { LinkDestinationSummary._computeLegacyFallbackIsDeprecated(for: $0) } ?? false
        }
        
        let landmarkSummaries = ((semantic as? Tutorial)?.landmarks ?? (semantic as? TutorialArticle)?.landmarks ?? []).compactMap {
            LinkDestinationSummary(
                landmark: $0,
                relativeParentPresentationURL: relativePresentationURL,
                page: self,
                isPageDeprecated: isDeprecated,
                isPageBeta: isBeta,
                compiler: &compiler
            )
        }
        
        return [
            LinkDestinationSummary(
                documentationNode: self,
                renderNode: renderNode,
                relativePresentationURL: relativePresentationURL,
                isDeprecated: isDeprecated,
                isBeta: isBeta,
                includePerPlatformAvailabilityInformation: includePerPlatformAvailabilityInformation,
                compiler: &compiler
            )
        ] + landmarkSummaries
    }
}

// MARK: - Creating Link Destination Summaries

extension Abstracted {
    /// Renders an optionally-available element abstract.
    ///
    /// - Parameter compiler: The content compiler to render the abstract.
    /// - Returns: The rendered abstract, or `nil` of the element doesn't have an abstract.
    func renderedAbstract(using compiler: inout RenderContentCompiler) -> LinkDestinationSummary.Abstract? {
        guard let abstract, case RenderBlockContent.paragraph(let p)? = compiler.visitParagraph(abstract).first else {
            return nil
        }
        return p.inlineContent
    }
}

extension LinkDestinationSummary {
    
    /// Creates a link destination summary for this page.
    ///
    /// - Parameters:
    ///   - documentationNode: The node to summarize.
    ///   - renderNode: The corresponding render node for that page.
    ///   - relativePresentationURL: The relative presentation URL for this page.
    ///   - isDeprecated: A value that indicates whether this symbol is considered deprecated.
    ///   - isBeta: A value that indicates whether the summarized element is under development and likely to change.
    ///   - includePerPlatformAvailabilityInformation: Whether or not the link summaries should include per-platform availability information.
    ///     Note that the summary's beta and deprecation status is represented by ``LinkDestinationSummary/isBeta`` and ``LinkDestinationSummary/isDeprecated``.
    ///   - compiler: The content compiler that's used to render the node's abstract.
    init(
        documentationNode: DocumentationNode,
        renderNode: RenderNode,
        relativePresentationURL: URL,
        isDeprecated: Bool,
        isBeta: Bool,
        includePerPlatformAvailabilityInformation: Bool,
        compiler: inout RenderContentCompiler
    ) {
        let redirects = (documentationNode.semantic as? (any Redirected))?.redirects?.map { $0.oldPath }
        let referenceIdentifier = documentationNode.reference.absoluteString
        
        let topicImages = renderNode.metadata.images
        var referenceIdentifiers = Set(topicImages.map(\.identifier))
        for case .reference(identifier: let identifier, isActive: _, overridingTitle: _, overridingTitleInlineContent: _) in renderNode.abstract ?? [] {
            referenceIdentifiers.insert(identifier)
        }
        
        guard let symbol = documentationNode.semantic as? Symbol, let summaryTrait = documentationNode.availableVariantTraits.first(where: { $0.sourceLanguage == documentationNode.sourceLanguage }) else {
            // Only symbol documentation currently support multi-language variants (rdar://86580915)
            let references = referenceIdentifiers
                .compactMap { renderNode.references[$0.identifier] }
                .sorted(by: \.identifier.identifier)
            
            self.init(
                kind: documentationNode.kindForLinkDestinationSummary,
                language: documentationNode.sourceLanguage,
                relativePresentationURL: relativePresentationURL,
                referenceIdentifier: .init(referenceIdentifier),
                title: ReferenceResolver.title(forNode: documentationNode),
                abstract: (documentationNode.semantic as? (any Abstracted))?.renderedAbstract(using: &compiler),
                availableLanguages: documentationNode.availableSourceLanguages,
                isDeprecated: isDeprecated,
                isBeta: isBeta,
                platforms: includePerPlatformAvailabilityInformation ? renderNode.metadata.platforms : nil,
                usr: nil,
                subheadingDeclarationFragments: nil,
                redirects: redirects,
                topicImages: topicImages.nilIfEmpty,
                references: references.nilIfEmpty,
                variants: []
            )
            return
        }
        
        // Precompute the summarized elements information so that variants can compare their information against it and remove redundant duplicate information.
        
        // Multi-language symbols need to access the default content via the variant accessors (rdar://86580516)
        let kind = DocumentationNode.kind(forKind: (symbol.kindVariants[summaryTrait] ?? symbol.kind).identifier)
        let title = symbol.proseTitleVariants[summaryTrait] ?? symbol.title
        
        func renderSymbolAbstract(_ symbolAbstract: Paragraph?) -> Abstract? {
            guard let abstractParagraph = symbolAbstract, case RenderBlockContent.paragraph(let p)? = compiler.visitParagraph(abstractParagraph).first else {
                return nil
            }
            return p.inlineContent
        }
        
        let abstract = renderSymbolAbstract(symbol.abstractVariants[summaryTrait] ?? symbol.abstract)
        let usr = symbol.externalIDVariants[summaryTrait] ?? symbol.externalID
        let plainTextDeclaration = symbol.plainTextDeclaration(for: summaryTrait)
        let language = documentationNode.sourceLanguage
        // If no abbreviated declaration fragments are available, use the full declaration fragments instead.
        // In this case, they are assumed to be the same.
        let subheadingDeclarationFragments = symbol.subHeadingVariants[summaryTrait]?.renderDeclarationTokens()
                                          ?? symbol.declarationVariants[summaryTrait]?.renderDeclarationTokens()
        let navigatorTitle  = symbol.navigatorVariants[summaryTrait]?.renderDeclarationTokens().map(\.text).joined()

        let variants: [Variant] = documentationNode.availableVariantTraits.compactMap { trait in
            // Skip the variant for the summarized elements source language.
            guard let sourceLanguage = trait.sourceLanguage, sourceLanguage != documentationNode.sourceLanguage else {
                return nil
            }
            
            let abstractVariant: Variant.VariantValue<Abstract?> = symbol.abstractVariants[trait].map { renderSymbolAbstract($0) }
            
            func nilIfEqual<Value: Equatable>(main: Value, variant: Value?) -> Value? {
                return main == variant ? nil : variant
            }
            
            let plainTextDeclarationVariant = symbol.plainTextDeclaration(for: trait)
            let variantTraits = [RenderNode.Variant.Trait.interfaceLanguage(sourceLanguage.id)]
            
            // Use the abbreviated declaration fragments instead of the full declaration fragments.
            // These have been derived from the symbol's subheading declaration fragments as part of rendering.
            // We only want an abbreviated version of the declaration in the link summary (for display in Topic sections, the navigator, etc.).
            // Otherwise, the declaration would be too verbose.
            //
            // However if no abbreviated declaration fragments are available, use the full declaration fragments instead.
            // In this case, they are assumed to be the same.
            let subheadingDeclarationFragmentsVariant = symbol.subHeadingVariants[trait]?.renderDeclarationTokens()
                                                     ?? symbol.declarationVariants[trait]?.renderDeclarationTokens()
            let navigatorTitleVariant  = symbol.navigatorVariants[trait]?.renderDeclarationTokens().map(\.text).joined()
            let isDeprecatedVariant = symbol.deprecatedSummaryVariants[trait] != nil
                || symbol.consolidatedAvailability[trait]?.makePlatforms(compiler.context.currentBetaPlatforms)?.contains(where: { $0.isUnconditionallyDeprecated || $0.deprecated != nil }) == true
            return Variant(
                traits: variantTraits,
                kind: nilIfEqual(main: kind, variant: symbol.kindVariants[trait].map { DocumentationNode.kind(forKind: $0.identifier) }),
                language: nilIfEqual(main: language, variant: sourceLanguage),
                relativePresentationURL: nil, // The symbol variant uses the same relative path
                title: nilIfEqual(main: title, variant: symbol.proseTitleVariants[trait]),
                abstract: nilIfEqual(main: abstract, variant: abstractVariant),
                usr: nil, // The symbol variant uses the same USR
                plainTextDeclaration: nilIfEqual(main: plainTextDeclaration, variant: plainTextDeclarationVariant),
                subheadingDeclarationFragments: nilIfEqual(main: subheadingDeclarationFragments, variant: subheadingDeclarationFragmentsVariant),
                navigatorTitle: nilIfEqual(main: navigatorTitle, variant: navigatorTitleVariant),
                isDeprecated: nilIfEqual(main: isDeprecated, variant: isDeprecatedVariant)
            )
        }
        
        let references = referenceIdentifiers
            .compactMap { renderNode.references[$0.identifier] }
            .sorted(by: \.identifier.identifier)
        
        self.init(
            kind: kind,
            language: language,
            relativePresentationURL: relativePresentationURL,
            referenceIdentifier: .init(referenceIdentifier),
            title: title,
            abstract: abstract,
            availableLanguages: documentationNode.availableSourceLanguages,
            isDeprecated: isDeprecated,
            isBeta: isBeta,
            platforms: includePerPlatformAvailabilityInformation ? renderNode.metadata.platforms : nil,
            usr: usr,
            plainTextDeclaration: plainTextDeclaration,
            subheadingDeclarationFragments: subheadingDeclarationFragments,
            navigatorTitle: navigatorTitle,
            redirects: redirects,
            topicImages: topicImages.nilIfEmpty,
            references: references.nilIfEmpty,
            variants: variants
        )
    }
}

extension LinkDestinationSummary {
    static func _computeLegacyFallbackIsBeta(for availability: [AvailabilityRenderItem]) -> Bool {
        !availability.isEmpty && availability.allSatisfy { $0.beta == true }
    }
    
    static func _computeLegacyFallbackIsDeprecated(for availability: [AvailabilityRenderItem]) -> Bool {
        availability.contains(where: { $0.isUnconditionallyDeprecated == true || $0.deprecated != nil })
    }
}

extension LinkDestinationSummary {
    
    /// Creates a link destination summary for a landmark on a page.
    ///
    /// - Parameters:
    ///   - landmark: The landmark to summarize.
    ///   - relativeParentPresentationURL: The bundle-relative path of the page that contain this section.
    ///   - page: The topic reference of the page that contain this section.
    ///   - isPageDeprecated: A value that indicates whether the containing page is considered deprecated.
    ///   - isPageBeta: A value that indicates whether the containing page is under development and likely to change.
    ///   - compiler: The content compiler that's used to render the section's abstract.
    init?(
        landmark: any Landmark,
        relativeParentPresentationURL: URL,
        page: DocumentationNode,
        isPageDeprecated: Bool,
        isPageBeta: Bool,
        compiler: inout RenderContentCompiler
    ) {
        let anchor = urlReadableFragment(landmark.title)
        
        guard let relativePresentationURL: URL = {
            var components = URLComponents(url: relativeParentPresentationURL, resolvingAgainstBaseURL: false)
            components?.fragment = anchor // use an in-page anchor for the landmark's path
            return components?.url
        }() else {
            return nil
        }
        
        let abstract: Abstract?
        if let abstracted = landmark as? (any Abstracted) {
            abstract = abstracted.renderedAbstract(using: &compiler) ?? []
        } else if let paragraph = landmark.markup.children.lazy.compactMap({ $0 as? Paragraph }).first, case RenderBlockContent.paragraph(let p)? = compiler.visitParagraph(paragraph).first {
            abstract = p.inlineContent
        } else {
            abstract = nil
        }
        
        self.init(
            kind: .onPageLandmark,
            language: page.sourceLanguage,
            relativePresentationURL: relativePresentationURL,
            referenceIdentifier: .init(page.reference.withFragment(anchor).absoluteString),
            title: landmark.title,
            abstract: abstract,
            availableLanguages: page.availableSourceLanguages,
            isDeprecated: isPageDeprecated,
            isBeta: isPageBeta,
            usr: nil, // Only symbols have a USR
            subheadingDeclarationFragments: nil, // Only symbols have declarations
            redirects: (landmark as? (any Redirected))?.redirects?.map { $0.oldPath },
            topicImages: nil, // Landmarks doesn't have topic images
            references: nil, // Landmarks have no references, since only topic image references is currently supported
            variants: []
        )
    }
}

// MARK: - Codable conformance

// Add Codable methods—which include an initializer—in an extension so that it doesn't override the member-wise initializer.
extension LinkDestinationSummary {
    enum CodingKeys: String, CodingKey {
        case kind, referenceURL, title, abstract, language, usr, availableLanguages, platforms, redirects, topicImages, references, variants, plainTextDeclaration
        case isBeta = "beta", isDeprecated = "deprecated"
        case relativePresentationURL = "path"
        case subheadingDeclarationFragments = "fragments"
        case navigatorDeclarationFragments = "navigatorFragments"
        case navigatorTitle
    }
    
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if DocumentationNode.Kind.allKnownValues.contains(kind) {
            try container.encode(kind.id, forKey: .kind)
        } else {
            try container.encode(kind, forKey: .kind)
        }
        try container.encode(absolutePresentationURL ?? relativePresentationURL, forKey: .relativePresentationURL)
        try container.encode(referenceIdentifier, forKey: .referenceURL)
        try container.encode(title, forKey: .title)
        try container.encodeIfPresent(abstract, forKey: .abstract)
        if SourceLanguage.knownLanguages.contains(language) {
            try container.encode(language.id, forKey: .language)
        } else {
            try container.encode(language, forKey: .language)
        }
        var languagesContainer = container.nestedUnkeyedContainer(forKey: .availableLanguages)
        for language in availableLanguages.sorted() {
            if SourceLanguage.knownLanguages.contains(language) {
                try languagesContainer.encode(language.id)
            } else {
                try languagesContainer.encode(language)
            }
        }
        if let platforms {
            // If we're encoding the platforms we need to explicitly encode "beta" and "deprecated" statuses.
            // Otherwise, there's a risk that the decoding logic for compatibility with older formats---
            // which derives these values from the collection of platforms---will compute a different value than what the link summary was originally created with.
            try container.encode(isBeta, forKey: .isBeta)
            try container.encode(isDeprecated, forKey: .isDeprecated)
            try container.encode(platforms, forKey: .platforms)
        } else {
            // If we're not encoding the platforms then we only need to encode the "beta" and "deprecated" statuses if they're `true`.
            // If they're missing they default to `false` during decoding.
            try container.encodeIfTrue(isBeta, forKey: .isBeta)
            try container.encodeIfTrue(isDeprecated, forKey: .isDeprecated)
        }
        try container.encodeIfPresent(usr, forKey: .usr)
        try container.encodeIfPresent(plainTextDeclaration, forKey: .plainTextDeclaration)
        try container.encodeIfPresent(subheadingDeclarationFragments, forKey: .subheadingDeclarationFragments)
        try container.encodeIfPresent(navigatorTitle, forKey: .navigatorTitle)
        try container.encodeIfPresent(redirects, forKey: .redirects)
        try container.encodeIfPresent(topicImages, forKey: .topicImages)
        try container.encodeIfPresent(references?.map { CodableRenderReference($0) }, forKey: .references)
        
        if !variants.isEmpty {
            try container.encode(variants, forKey: .variants)
        }
    }
    
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Kind can either be a known identifier or a full structure
        do {
            let kindID = try container.decode(String.self, forKey: .kind)
            guard let foundKind = DocumentationNode.Kind.allKnownValues.first(where: { $0.id == kindID }) else {
                throw DecodingError.dataCorruptedError(forKey: .kind, in: container, debugDescription: "Unknown DocumentationNode.Kind identifier: '\(kindID)'.")
            }
            kind = foundKind
        } catch {
            kind = try container.decode(DocumentationNode.Kind.self, forKey: .kind)
        }
        let decodedURL = try container.decode(URL.self, forKey: .relativePresentationURL)
        (relativePresentationURL, absolutePresentationURL) = Self._checkIfDecodedURLWasAbsolute(decodedURL)
        
        referenceIdentifier = try container.decode(RenderReferenceIdentifier.self, forKey: .referenceURL)
        title = try container.decode(String.self, forKey: .title)
        abstract = try container.decodeIfPresent(Abstract.self, forKey: .abstract)
        // Language can either be an identifier of a known language or a full structure
        do {
            let languageID = try container.decode(String.self, forKey: .language)
            guard let foundLanguage = SourceLanguage.knownLanguages.first(where: { $0.id == languageID }) else {
                throw DecodingError.dataCorruptedError(forKey: .language, in: container, debugDescription: "Unknown SourceLanguage identifier: '\(languageID)'.")
            }
            language = foundLanguage
        } catch DecodingError.typeMismatch {
            language = try container.decode(SourceLanguage.self, forKey: .language)
        }
          
        // The set of languages can be a mix of identifiers and full structure
        var languagesContainer = try container.nestedUnkeyedContainer(forKey: .availableLanguages)
        var decodedLanguages = Set<SourceLanguage>()
        while !languagesContainer.isAtEnd {
            do {
                let languageID = try languagesContainer.decode(String.self)
                guard let foundLanguage = SourceLanguage.knownLanguages.first(where: { $0.id == languageID }) else {
                    throw DecodingError.dataCorruptedError(forKey: .availableLanguages, in: container, debugDescription: "Unknown SourceLanguage identifier: '\(languageID)'.")
                }
                decodedLanguages.insert( foundLanguage )
            } catch DecodingError.typeMismatch {
                decodedLanguages.insert( try languagesContainer.decode(SourceLanguage.self) )
            }
        }
        availableLanguages = decodedLanguages
        
        let platforms = try container.decodeIfPresent([AvailabilityRenderItem].self, forKey: .platforms)
        self.platforms = platforms
        
        // Prefer to decode deprecation and beta information from the new boolean fields
        var isBeta       = try container.decodeIfPresent(Bool.self, forKey: .isBeta)
        var isDeprecated = try container.decodeIfPresent(Bool.self, forKey: .isDeprecated)
        // If neither value was present, check if the data contained the platforms field instead.
        if isBeta == nil, isDeprecated == nil, let platforms {
            isBeta       = Self._computeLegacyFallbackIsBeta(for: platforms)
            isDeprecated = Self._computeLegacyFallbackIsDeprecated(for: platforms)
        }
        self.isBeta       = isBeta       ?? false
        self.isDeprecated = isDeprecated ?? false
        
        usr = try container.decodeIfPresent(String.self, forKey: .usr)
        plainTextDeclaration = try container.decodeIfPresent(String.self, forKey: .plainTextDeclaration)
        subheadingDeclarationFragments = try container.decodeIfPresent(DeclarationFragments.self, forKey: .subheadingDeclarationFragments)
        
        // Prefer to decode the navigator title from the string field
        var navigatorTitle = try container.decodeIfPresent(String.self, forKey: .navigatorTitle)
        // If the string value wasn't present, check the deprecated navigator fragments field instead.
        if navigatorTitle == nil, let navigatorDeclarationFragments = try container.decodeIfPresent(DeclarationFragments.self, forKey: .navigatorDeclarationFragments) {
            navigatorTitle = navigatorDeclarationFragments.map(\.text).joined()
        }
        self.navigatorTitle = navigatorTitle
        
        redirects = try container.decodeIfPresent([URL].self, forKey: .redirects)
        topicImages = try container.decodeIfPresent([TopicImage].self, forKey: .topicImages)
        references = try container.decodeIfPresent([CodableRenderReference].self, forKey: .references).map { decodedReferences in
            decodedReferences.map(\.reference)
        }
        
        variants = try container.decodeIfPresent([Variant].self, forKey: .variants) ?? []
    }
    
    static func _checkIfDecodedURLWasAbsolute(_ decodedURL: URL) -> (relative: URL, absolute: URL?) {
        guard decodedURL.isAbsoluteWebURL,
              var components = URLComponents(url: decodedURL, resolvingAgainstBaseURL: false)
        else {
            // If the decoded URL isn't an absolute web URL that's valid according to RFC 3986, then treat it as relative.
            return (relative: decodedURL, absolute: nil)
        }
        
        // Remove the scheme, user, port, and host to create a relative URL.
        components.scheme = nil
        components.user   = nil
        components.host   = nil
        components.port   = nil
            
        guard let relativeURL = components.url else {
            // If we can't create a relative URL that's valid according to RFC 3986, then treat the original as relative.
            return (relative: decodedURL, absolute: nil)
        }
        
        return (relative: relativeURL, absolute: decodedURL)
    }
}

extension LinkDestinationSummary.Variant {
    enum CodingKeys: String, CodingKey {
        case traits, kind, title, abstract, language, usr, plainTextDeclaration
        case relativePresentationURL = "path"
        case declarationFragments = "fragments"
        case navigatorDeclarationFragments = "navigatorFragments"
        case navigatorTitle
        case isDeprecated = "deprecated"
    }
    
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(traits, forKey: .traits)
        if let kind {
            if DocumentationNode.Kind.allKnownValues.contains(kind) {
                try container.encode(kind.id, forKey: .kind)
            } else {
                try container.encode(kind, forKey: .kind)
            }
        }
        try container.encodeIfPresent(relativePresentationURL, forKey: .relativePresentationURL)
        try container.encodeIfPresent(title, forKey: .title)
        try container.encodeIfPresent(abstract, forKey: .abstract)
        if let language {
            if SourceLanguage.knownLanguages.contains(language) {
                try container.encode(language.id, forKey: .language)
            } else {
                try container.encode(language, forKey: .language)
            }
        }
        try container.encodeIfPresent(usr, forKey: .usr)
        try container.encodeIfPresent(plainTextDeclaration, forKey: .plainTextDeclaration)
        try container.encodeIfPresent(subheadingDeclarationFragments, forKey: .declarationFragments)
        try container.encodeIfPresent(navigatorTitle, forKey: .navigatorTitle)
        try container.encodeIfPresent(isDeprecated, forKey: .isDeprecated)
    }
    
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        traits = try container.decode([RenderNode.Variant.Trait].self, forKey: .traits)
        
        if container.contains(.kind) {
            // The kind can either be a known identifier or a full structure
            do {
                let kindID = try container.decode(String.self, forKey: .kind)
                guard let foundKind = DocumentationNode.Kind.allKnownValues.first(where: { $0.id == kindID }) else {
                    throw DecodingError.dataCorruptedError(forKey: .kind, in: container, debugDescription: "Unknown DocumentationNode.Kind identifier: '\(kindID)'.")
                }
                kind = foundKind
            } catch {
                kind = try container.decode(DocumentationNode.Kind.self, forKey: .kind)
            }
        } else {
            kind = nil
        }
        
        if container.contains(.language) {
            // Language can either be an identifier of a known language or a full structure
            do {
                let languageID = try container.decode(String.self, forKey: .language)
                guard let foundLanguage = SourceLanguage.knownLanguages.first(where: { $0.id == languageID }) else {
                    throw DecodingError.dataCorruptedError(forKey: .language, in: container, debugDescription: "Unknown SourceLanguage identifier: '\(languageID)'.")
                }
                language = foundLanguage
            } catch DecodingError.typeMismatch {
                language = try container.decode(SourceLanguage.self, forKey: .language)
            }
        } else {
            language = nil
        }
        relativePresentationURL = try container.decodeIfPresent(URL.self, forKey: .relativePresentationURL)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        abstract = try container.decodeOptionalVariantValueIfPresent(LinkDestinationSummary.Abstract?.self, forKey: .abstract)
        usr = try container.decodeOptionalVariantValueIfPresent(String?.self, forKey: .usr)
        plainTextDeclaration = try container.decodeOptionalVariantValueIfPresent(String?.self, forKey: .plainTextDeclaration)
        subheadingDeclarationFragments = try container.decodeOptionalVariantValueIfPresent(LinkDestinationSummary.DeclarationFragments?.self, forKey: .declarationFragments)
        
        // Prefer to decode the navigator title from the string field
        navigatorTitle = if container.contains(.navigatorTitle) {
            .some(try container.decode(String?.self, forKey: .navigatorTitle))
        } else if container.contains(.navigatorDeclarationFragments) {
            // If the string value wasn't present, check the deprecated navigator fragments field instead.
            .some(try container.decode(LinkDestinationSummary.DeclarationFragments?.self, forKey: .navigatorDeclarationFragments)?.map(\.text).joined())
        } else {
            nil
        }
        isDeprecated = try container.decodeIfPresent(Bool.self, forKey: .isDeprecated)
    }
}

private extension KeyedDecodingContainer {
    func decodeOptionalVariantValueIfPresent<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T? {
        if contains(key) {
            .some(try decode(type, forKey: key))
        } else {
            nil
        }
    }
}

// MARK: - Equatable conformance

// Manually implement `==(_:_:)` since ``RenderReference`` doesn't conform to Equatable.
// (Adding that conformance would add a Self requirement that would add the need for type erasure in other places)
extension LinkDestinationSummary {
    public static func == (lhs: LinkDestinationSummary, rhs: LinkDestinationSummary) -> Bool {
        // The reference URL and usr have identity-like qualities.
        // If those are different the other data-like properties would also be different.
        guard lhs.referenceIdentifier == rhs.referenceIdentifier else { return false }
        guard lhs.usr == rhs.usr else { return false }
        
        // Compare the data-like properties in the order that they are declared (above).
        guard lhs.kind == rhs.kind else { return false }
        guard lhs.language == rhs.language else { return false }
        guard lhs.relativePresentationURL == rhs.relativePresentationURL else { return false }
        guard lhs.absolutePresentationURL == rhs.absolutePresentationURL else { return false }
        guard lhs.title == rhs.title else { return false }
        guard lhs.abstract == rhs.abstract else { return false }
        guard lhs.availableLanguages == rhs.availableLanguages else { return false }
        guard lhs.isBeta == rhs.isBeta else { return false }
        guard lhs.isDeprecated == rhs.isDeprecated else { return false }
        guard lhs.plainTextDeclaration == rhs.plainTextDeclaration else { return false }
        guard lhs.subheadingDeclarationFragments == rhs.subheadingDeclarationFragments else { return false }
        guard lhs.navigatorTitle == rhs.navigatorTitle else { return false }
        guard lhs.redirects == rhs.redirects else { return false }
        guard lhs.topicImages == rhs.topicImages else { return false }
        guard lhs.variants == rhs.variants else { return false }
        
        // Since `RenderReference` doesn't conform to Equatable, the `references` need to be compared manually.
        // There's a known number of render references types for the various `RenderReferenceType` cases.
        guard lhs.references?.count == rhs.references?.count else { return false }
        for (lhsRef, rhsRef) in zip(lhs.references ?? [], rhs.references ?? []) {
            switch (lhsRef, rhsRef) {
            case let (lhsImageRef, rhsImageRef) as (ImageReference, ImageReference):
                guard lhsImageRef == rhsImageRef else { return false }
                continue
                
            case let (lhsVideoRef, rhsVideoRef) as (VideoReference, VideoReference):
                guard lhsVideoRef == rhsVideoRef else { return false }
                continue
                
            case let (lhsFileRef, rhsFileRef) as (FileReference, FileReference):
                guard lhsFileRef == rhsFileRef else { return false }
                continue
                
            case let (lhsFileTypeRef, rhsFileTypeRef) as (FileTypeReference, FileTypeReference):
                guard lhsFileTypeRef == rhsFileTypeRef else { return false }
                continue
                
            case let (lhsXcodeRequirementRef, rhsXcodeRequirementRef) as (XcodeRequirementReference, XcodeRequirementReference):
                guard lhsXcodeRequirementRef == rhsXcodeRequirementRef else { return false }
                continue
                
            // This case covers both `topic` and `section` render references. See CodableRenderReference.
            case let (lhsTopicRef, rhsTopicRef) as (TopicRenderReference, TopicRenderReference):
                guard lhsTopicRef == rhsTopicRef else { return false }
                continue
                
            case let (lhsDownloadRef, rhsDownloadRef) as (DownloadReference, DownloadReference):
                guard lhsDownloadRef == rhsDownloadRef else { return false }
                continue
                    
            case let (lhsLinkRef, rhsLinkRef) as (LinkReference, LinkReference):
                guard lhsLinkRef == rhsLinkRef else { return false }
                continue
                
            case let (lhsUnresolvedRef, rhsUnresolvedRef) as (UnresolvedRenderReference, UnresolvedRenderReference):
                guard lhsUnresolvedRef == rhsUnresolvedRef else { return false }
                continue
                
            default:
                return false
            }
        }
        
        return true
    }
}

private extension DocumentationNode {
    /// The documentation node kind that should be used when creating a link destination
    /// summary for this node.
    var kindForLinkDestinationSummary: DocumentationNode.Kind {
        // If this page has an explicit page kind set with the `@PageKind` metadata directive, that
        // is the one that should be used for the link destination summary.
        //
        // This allows specialized articles, like SampleCode pages, that are otherwise treated as
        // articles in the compilation process to still be rendered correctly when linked against.
        // However, this solution is less than ideal...
        //
        // FIXME: Implement a more robust solution for handling specialized article-like pages.
        //
        // This implementation is less than ideal. There should be a more robust way of handling
        // specialized articles, like sample code pages, that benefit from being treated as articles in
        // some parts of the compilation process (like curation) but not others (like link destination
        // summary creation and render node translation).
        let baseKind = metadata?.pageKind?.kind.documentationNodeKind ?? kind

        // For articles, check if they should be treated as API Collections (collectionGroup).
        // This ensures that linkable entities have the same kind detection logic as the rendering system,
        // fixing cross-framework references where API Collections were incorrectly showing as articles.
        if baseKind == .article,
           let article = semantic as? Article,
           DocumentationContentRenderer.roleForArticle(article, nodeKind: kind) == .collectionGroup {
            return .collectionGroup
        }

        return baseKind
    }
}

extension LinkDestinationSummary {
    func makeResolvedTopicReference() -> ResolvedTopicReference {
        let identifier = referenceIdentifier.identifier
        assert(identifier.hasPrefix("doc://"), "Reference identifiers should always have a 'doc' scheme and should always specify a host.")
        let sourceLanguages = SmallSourceLanguageSet(availableLanguages)
        
        let substring = identifier.dropFirst(6 /* doc:// */)
        let utf8View  = substring.utf8
        
        // The path begins with the first slash (after the scheme and "//" authority prefix)
        guard let pathSeparator = utf8View.firstIndex(of: .init(ascii: "/")) else {
            assertionFailure("Reference identifier '\(identifier)' has no path component. At least '/documentation/ModuleName/' is expected.")
            return .init(bundleID: .init(rawValue: String(substring)), path: "", sourceLanguages: sourceLanguages)
        }
        let hostName = DocumentationContext.Inputs.Identifier(rawValue: String(substring[..<pathSeparator]))
        
        // An optional fragment begins after the first "#"
        if let anchorSeparator = utf8View[pathSeparator...].firstIndex(of: .init(ascii: "#")) {
            return .init(
                bundleID: hostName,
                path: substring[pathSeparator..<anchorSeparator],
                fragment: substring[anchorSeparator...].dropFirst(/* the "#" is not included in the fragment */),
                sourceLanguages: sourceLanguages
            )
        } else {
            return .init(
                bundleID: hostName,
                path: substring[pathSeparator...],
                sourceLanguages: sourceLanguages
            )
        }
    }
}

// MARK: - Private helpers

private extension Collection {
    var nilIfEmpty: Self? {
        isEmpty ? nil : self
    }
}

private extension Symbol {
    func plainTextDeclaration(for trait: DocumentationDataVariantsTrait) -> String? {
        guard let fullDeclaration = (self.declarationVariants[trait] ?? self.declaration).mainRenderFragments() else { return nil }
        return fullDeclaration.declarationFragments.map(\.spelling).joined().split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
    }
}
