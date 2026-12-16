/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2025-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

package import Markdown
package import DocCCommon

/// A type that provides information about other pages, and on-page elements, that the rendered page references.
package protocol LinkProvider {
    /// Provide information about another page or on-page element, or `nil` if the other page can't be found.
    func element(for path: String) -> LinkedElement?
    
    /// Provide the path for a symbol based on its unique identifier, or `nil` if the other symbol with that identifier can't be found.
    func pathForSymbolID(_ usr: String) -> String?
    
    /// Provide information about an asset (for example an image or video), or `nil` if the asset can't be found.
    func assetNamed(_ assetName: String) -> LinkedAsset?
    
    /// Fallback link text for a link string that the provider couldn't provide any information for.
    func fallbackLinkText(linkString: String) -> String
}

package struct LinkedElement {
    /// The path within the output archive to the linked element.
    package var path: String
    /// The names of the linked element, for display when the element is referenced in inline content.
    ///
    /// Articles, headings, tutorials, and similar pages have a ``Names/single(_:)`` ``Name/conceptual(_:)`` name.
    /// Symbols can either have a ``Names/single(_:)`` ``Name/symbol(_:)`` name or have different names for each language representation (``Names/languageSpecificSymbol(_:)``).
    package var names: Names
    /// The subheadings of the linked element, for display when the element is referenced in either a Topics section, See Also section, or in a `@Links` directive.
    ///
    /// Articles, headings, tutorials, and similar pages have a ``Subheadings/single(_:)`` ``Subheading/conceptual(_:)`` name.
    /// Symbols can either have a ``Subheadings/single(_:)`` ``Subheading/symbol(_:)`` name or have different names for each language representation (``Subheadings/languageSpecificSymbol(_:)``).
    package var subheadings: Subheadings
    /// The abstract of the page—to be displayed in either a Topics section, See Also section, or in a `@Links` directive—or `nil` if the linked element doesn't have an abstract.
    package var abstract: Paragraph?

    // FIXME: The status comes from the first language representation, like the page's availability list. Revisit this when availability can differ per language.
    /// A Boolean value that indicates whether the linked element is deprecated, for display as a "Deprecated" badge when the element is referenced in either a Topics section or See Also section.
    package var isDeprecated: Bool
    /// A Boolean value that indicates whether the linked element is in beta, for display as a "Beta" badge when the element is referenced in either a Topics section or See Also section.
    package var isBeta: Bool
    
    /// The text that labels the linked element as a required protocol requirement—to be displayed in a Topics section—or an empty array if the linked element isn't a required protocol requirement.
    ///
    /// For example: "**Required** Default implementations provided."
    package var requirementLabel: [HTMLNode]?

    /// The built-in icon to display in Topics sections, See Also sections, or in `@Links` directives; or`nil` if the page represents a symbol or doesn't display an icon.
    package var icon: Icon?

    package init(
        path: String,
        names: Names,
        subheadings: Subheadings,
        abstract: Paragraph?,
        isDeprecated: Bool = false,
        isBeta: Bool = false,
        requirementLabel: [HTMLNode]? = nil,
        icon: Icon? = nil
    ) {
        assert(path.first != "/")
        self.path = path
        self.names = names
        self.subheadings = subheadings
        self.abstract = abstract
        self.isDeprecated = isDeprecated
        self.isBeta = isBeta
        self.requirementLabel = requirementLabel
        self.icon = icon
    }
    
    /// The single name or language-specific names to use when referring to a linked element in inline content.
    package enum Names {
        /// This element has the same name in all language representations
        case single(Name)
        /// This element is a symbol with different names in different languages.
        ///
        /// Because `@DisplayName` applies to all language representations, these language specific names are always the symbol's subheading declaration and should display in a monospaced font.
        case languageSpecificSymbol([SourceLanguage: String])
    }
    package enum Name {
        /// The name refers to an article, heading, or custom `@DisplayName` and should display as regular text.
        case conceptual(String)
        /// The name refers to a symbol's subheading declaration and should display in a monospaced font.
        case symbol(String)
    }
    
    /// The single subheading or language-specific subheadings to use when referring to a linked element in either a Topics section, See Also section, or in a `@Links` directive.
    package enum Subheadings {
        /// This element has the same name in all language representations
        case single(Subheading)
        /// This element is a symbol with different names in different languages.
        ///
        /// Because `@DisplayName` applies to all language representations, these language specific names are always the symbol's subheading declaration and should display in a monospaced font.
        case languageSpecificSymbol([SourceLanguage: [SymbolNameFragment]])
    }
    package enum Subheading {
        /// The name refers to an article, heading, or custom `@DisplayName` and should display as regular text.
        case conceptual(String)
        /// The name refers to a symbol's subheading declaration and should display in a monospaced font.
        case symbol([SymbolNameFragment])
    }
    
    /// A fragment in a symbol's name
    package struct SymbolNameFragment {
        /// The textual spelling of this fragment
        package var text: String
        /// The kind of fragment
        package var kind: Kind
        
        /// The display kind of a single  symbol name fragment
        package enum Kind: String {
            case identifier, decorator
        }
        
        package init(text: String, kind: Kind) {
            self.text = text
            self.kind = kind
        }
    }
    
    /// An identifier for a built-in icon.
    package enum Icon {
        /// The built-in icon for modules and root pages.
        case module
        /// The built-in icon for articles.
        case article
        /// The built-in icon for API collections.
        case collection
        
        /// A class name that can be used to identify which built-in icon to display.
        var className: String {
            switch self {
            case .module:     "module"
            case .article:    "article"
            case .collection: "api-collection"
            }
        }
    }
}

/// Information about a referenced image, video, or download asset that may be represented by more than one file for different color styles and display scales.
package struct LinkedAsset {
    /// The path within the output archive to each file for this asset, grouped by their light/dark style and display scale.
    package var files: [ColorStyle: [Int /* display scale*/: String]]
    
    package init(files: [ColorStyle : [Int /* display scale*/: String]]) {
        self.files = files
    }
    
    package enum ColorStyle: String {
        case light, dark
    }
}
