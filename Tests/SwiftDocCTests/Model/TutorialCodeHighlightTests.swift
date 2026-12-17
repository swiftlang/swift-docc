/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Testing
@testable import SwiftDocC
import DocCTestUtilities
import DocCCommon

struct TutorialCodeHighlightTests {
    @Test(arguments: [
        ("@Code(file: after.swift, name: Example.swift)", [], "Example.swift"),
        ("@Code(file: after.swift, name: Example.swift, reset: true)", [], "Example.swift"),
        ("@Code(file: after.swift, name: Example.swift, previousFile: before.swift)", [2], "Example.swift"),
        ("@Code(file: after.swift, name: Other.swift)", [], "Other.swift"),
    ], [false, true])
    func preservesHighlightsWhenLaterStepsReuseCodeFiles(
        lastListing: (directive: String, highlights: [Int], name: String),
        inSeparateSection: Bool
    ) async throws {
        let firstSteps = [
            "@Code(file: before.swift, name: Example.swift)",
            "@Code(file: after.swift, name: Example.swift)",
        ]
        let sections = inSeparateSection ? [firstSteps, [lastListing.directive]] : [firstSteps + [lastListing.directive]]
        let codeReferences = try await renderedCodeReferences(sections: sections)
        #expect(codeReferences.count == 3)
        #expect(codeReferences.map { $0.highlights.map(\.line) } == [[], [2], lastListing.highlights])
        #expect(codeReferences.map(\.content) == [["func foo() {}"], ["func foo() {}", "func bar() {}"], ["func foo() {}", "func bar() {}"]])
        #expect(codeReferences.map(\.fileName) == ["Example.swift", "Example.swift", lastListing.name])
    }

    @Test
    func preservesHighlightsAroundStepsWithoutCode() async throws {
        let codeReferences = try await renderedCodeReferences(sections: [[
            "",
            "@Code(file: before.swift, name: Example.swift)",
            "",
            "@Code(file: after.swift, name: Example.swift)",
            "",
            "@Code(file: after.swift, name: Example.swift)",
        ]])
        #expect(codeReferences.map { $0.highlights.map(\.line) } == [[], [2], []])
    }

    private func renderedCodeReferences(sections: [[String]]) async throws -> [FileReference] {
        let sectionMarkup = sections.enumerated().map { index, listings in
            """
            @Section(title: "Section \(index)") {
                @ContentAndMedia {
                    Add another function.
                }
                @Steps {
                    \(listings.map { "@Step {\nFollow this step.\n\($0)\n}" }.joined(separator: "\n"))
                }
            }
            """
        }.joined(separator: "\n")
        let context = try await load(catalog: Folder(name: "Highlights.docc") {
            TextFile(name: "Overview.tutorial", utf8Content: """
            @Tutorials(name: "Highlights") {
                @Intro(title: "Highlights") {
                    Learn to highlight changes.
                }
                @Chapter(name: "Chapter") {
                    @Image(source: chapter.png, alt: "Chapter")
                    @TutorialReference(tutorial: Tutorial)
                }
            }
            """)
            TextFile(name: "Tutorial.tutorial", utf8Content: """
            @Tutorial(time: 10) {
                @Intro(title: "Tutorial") {
                    Follow these steps.
                }
                \(sectionMarkup)
            }
            """)
            TextFile(name: "chapter.png", utf8Content: "")
            TextFile(name: "before.swift", utf8Content: "func foo() {}")
            TextFile(name: "after.swift", utf8Content: "func foo() {}\nfunc bar() {}")
        })
        #expect(context.diagnosticEngine.diagnostics.isEmpty, "Unexpected diagnostics: \(context.diagnosticEngine.diagnostics)")
        let reference = ResolvedTopicReference(bundleID: context.inputs.id, path: "/tutorials/Highlights/Tutorial", sourceLanguage: .swift)
        let tutorial = try context.entity(with: reference)
        var translator = RenderNodeTranslator(context: context, identifier: reference)
        let node = try #require(translator.visit(tutorial.semantic) as? RenderNode)
        let section = try #require(node.sections.compactMap { $0 as? TutorialSectionsRenderSection }.first)
        return section.tasks.flatMap(\.stepsSection).compactMap { block -> FileReference? in
            guard case .step(let step) = block, let code = step.code else { return nil }
            return node.references[code.identifier] as? FileReference
        }
    }
}
