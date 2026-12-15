/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2025-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

package extension MarkdownRenderer {
    /// Information about the versions that a piece of API is available for a given platform.
    struct AvailabilityInfo {
        /// The name of the platform that this information applies to.
        package var name: String
        /// The pre-formatted version string that describes the version that this API was introduced in for this platform.
        package var introduced: String?
        /// The pre-formatted version string that describes the version that this API was deprecated in for this platform.
        package var deprecated: String?
        /// A Boolean value indicating if this API is unconditionally deprecated for this platform.
        package var isUnconditionallyDeprecated: Bool
        /// A Boolean value indicating if this API is currently in beta for this platform.
        package var isBeta: Bool
        
        package init(name: String, introduced: String? = nil, deprecated: String? = nil, isUnconditionallyDeprecated: Bool, isBeta: Bool) {
            self.name = name
            self.introduced = introduced
            self.deprecated = deprecated
            self.isUnconditionallyDeprecated = isUnconditionallyDeprecated
            self.isBeta = isBeta
        }
    }
    
    /// Creates an HTML element that describes the versions that a piece of API is available for the platforms and modules described in the given availability information.
    ///
    /// - Parameters:
    ///   - info: The availability information for each platform.
    ///   - moduleNames: The names of the modules that the API belongs to or is related to.
    func availability(_ info: [AvailabilityInfo], moduleNames: [String] = []) -> HTMLNode {
        // Add the modules
        var items: [HTMLNode] = moduleNames.map {
            li(attributes: goal == .richness ? [.class("module")] : [], contents: [.text($0)])
        }
        // Add the availability
        items += info.map {
            var text = $0.name
            
            let availablePhrase = $0.isUnconditionallyDeprecated ? "Unconditionally deprecated" : "Available"
            let description: String
            if let introduced = $0.introduced {
                if let deprecated  = $0.deprecated {
                    text += " \(introduced)–\(deprecated)"
                    description = "Introduced in \($0.name) \(introduced) and deprecated in \($0.name) \(deprecated)"
                } else {
                    text += " \(introduced)+"
                    let descriptionSuffix = $0.isBeta ? "as beta" : "and later"
                    description = "\(availablePhrase) on \($0.name) \(introduced) \(descriptionSuffix)"
                }
            } else {
                description = "\(availablePhrase) on \($0.name)"
            }
            
            let attributes: [HTMLNode.Attribute] = [
                .init(name: "aria-label", value: "\(text), \(description)"),
                .title(description),
            ]
            
            var contents = [HTMLNode.text(text)]
            if let status = Status(isDeprecated: $0.isUnconditionallyDeprecated || $0.deprecated != nil, isBeta: $0.isBeta) {
                contents.append(status.badge(goal: goal))
            }
            return li(
                attributes: goal == .richness ? attributes : [],
                contents: contents
            )
        }
        
        return ul(attributes: [.id("availability")], contents: items)
    }

    /// The beta or deprecated state that can apply to the current page or to a linked page.
    enum Status {
        case deprecated
        case beta
        
        package init?(isDeprecated: @autoclosure () -> Bool, isBeta: @autoclosure () -> Bool) {
            if isDeprecated() {
                self = .deprecated
            } else if isBeta() {
                self = .beta
            } else {
                return nil
            }
        }
        
        /// A "class" HTML attributes that CSS queries can use to style elements that in one way or another indicate either a "deprecated" status or a "beta" status.
        package func badge(goal: RenderGoal) -> HTMLNode {
            switch self {
                case .deprecated: strong(attributes: goal == .richness ? [.class("deprecated")] : [], contents: [.text("Deprecated")])
                case .beta:       strong(attributes: goal == .richness ? [.class("beta")]       : [], contents: [.text("Beta")])
            }
        }
    }
}
