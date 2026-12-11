#[[
This source file is part of the Swift open source project

Copyright © 2014 - 2026 Apple Inc. and the Swift project authors
Licensed under Apache License v2.0 with Runtime Library Exception

See https://swift.org/LICENSE.txt for license information
#]]

add_library(DocCHTML STATIC
  HTMLBuilder.swift
  HTMLFormatter.swift
  HTMLNode.swift
  HTMLNode+Attributes.swift
  HTMLNode+fromXMLNode.swift
  HTMLNode+Tags.swift
  LinkProvider.swift
  HighlightLanguage.swift
  MarkdownRenderer+Availability.swift
  MarkdownRenderer+Breadcrumbs.swift
  MarkdownRenderer+Declaration.swift
  MarkdownRenderer+Discussion.swift
  MarkdownRenderer+Parameters.swift
  MarkdownRenderer+Relationships.swift
  MarkdownRenderer+Requirement.swift
  MarkdownRenderer+Returns.swift
  MarkdownRenderer+Topics.swift
  MarkdownRenderer.swift
  RenderableDirectiveParser.swift
  StaticResources.swift
  SourceLanguage+Attribute.swift
  WordBreak.swift)
target_link_libraries(DocCHTML PRIVATE
  DocCCommon)
target_link_libraries(DocCHTML PUBLIC
  SwiftMarkdown::Markdown
  DocC::SymbolKit)
# FIXME(compnerd) workaround leaking dependencies
target_link_libraries(DocCHTML PUBLIC
  libcmark-gfm
  libcmark-gfm-extensions)
set_target_properties(DocCHTML PROPERTIES
  Swift_LANGUAGE_VERSION 6)
