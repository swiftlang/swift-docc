/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2023-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Foundation
import SymbolKit

/// Translates a symbol's response into a render node's response section.
struct HTTPResponsesSectionTranslator: RenderSectionTranslator {
    func translateSection(
        for symbol: Symbol,
        renderNode: inout RenderNode,
        renderNodeTranslator: inout RenderNodeTranslator
    ) -> VariantCollection<CodableContentSection?>? {
        guard let httpResponsesSection = symbol.httpResponsesSection else { return nil }
        
        // Filter out responses that aren't backed by a symbol
        let filteredResponses = httpResponsesSection.responses.filter { $0.symbol != nil }
        guard !filteredResponses.isEmpty else { return nil }
        
        return VariantCollection(defaultValue: CodableContentSection(
            RESTResponseRenderSection(
                title: HTTPResponsesSection.title,
                responses: filteredResponses.map { translateResponse($0, &renderNodeTranslator) }
            )
        ))
    }
    
    private func translateResponse(_ response: HTTPResponse, _ renderNodeTranslator: inout RenderNodeTranslator) -> RESTResponse {
        let responseContent = renderNodeTranslator.visitMarkupContainer(
            MarkupContainer(response.contents)
        ) as! [RenderBlockContent]
        
        var renderedTokens: [DeclarationRenderSection.Token]? = nil
        
        if let responseSymbol = response.symbol {
            // Convert the dictionary key's declaration into section tokens
            if let fragments = responseSymbol.declarationFragments {
                renderedTokens = fragments.map { token -> DeclarationRenderSection.Token in
                    let reference: ResolvedTopicReference?
                    if let preciseIdentifier = token.preciseIdentifier,
                       let resolved = renderNodeTranslator.context.localOrExternalReference(symbolID: preciseIdentifier)
                    {
                        reference = resolved
                        
                        // Add relationship to render references
                        renderNodeTranslator.collectedTopicReferences.append(resolved)
                    } else {
                        reference = nil
                    }
                    
                    // Add the declaration token
                    return DeclarationRenderSection.Token(fragment: token, identifier: reference?.absoluteString)
                }
            }
        }
        
        return RESTResponse(
            status: response.statusCode,
            reason: response.reason ?? HTTPResponse.defaultReason(forStatusCode: response.statusCode),
            mimeType: response.mediaType,
            type: renderedTokens ?? [],
            content: responseContent
        )
    }
}
