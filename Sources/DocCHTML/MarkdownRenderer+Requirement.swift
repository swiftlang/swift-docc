/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

package import Markdown

package extension MarkdownRenderer {
    /// Creates a paragraph that labels a protocol requirement, for example "**Required** Default implementations provided."
    ///
    /// This label appears both under a requirement's declaration and in the Topics section entry that links to the requirement.
    ///
    /// When the renderer has a ``RenderGoal/richness`` goal, the paragraph has a `requirement-label` class so that it can be styled through CSS.
    ///
    /// - Parameter content: The text of the label, or an empty array if the element isn't a required protocol requirement.
    /// - Returns: The label paragraph, or `nil` if the content is empty.
    mutating func makeRequirementLabel(_ content: [any InlineMarkup]) -> HTMLNode? {
        guard !content.isEmpty else {
            return nil
        }
        var children: [HTMLNode] = []
        children.reserveCapacity(content.count)
        for markup in content {
            visit(markup, into: &children)
        }
        return p(attributes: goal == .richness ? [.class("requirement-label")] : [], contents: children)
    }
}
