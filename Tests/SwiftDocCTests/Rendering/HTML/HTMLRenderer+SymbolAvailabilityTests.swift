/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import Testing
import Foundation
import DocCHTML
@testable import SwiftDocC
import DocCTestUtilities
import SymbolKit

/// Tests the rendering of availability related HTML elements.
struct HTMLRendererSymbolAvailabilityTests {
    
    // MARK: Tests for availability tag and badges

    // BUG: A deprecation from an `@Available` directive displays a badge in the availability list but no tag next to the title,
    // because `isDeprecated` doesn't consider directives (rdar://173761647).
    @Test
    func testDeprecationFromDirectiveDisplaysBadgeAndTag() async throws {
        // The directive is the source of availability and it deprecates the symbol on every platform that it displays.
        let (html, _) = try await renderSomeClass(docComment: """
        A symbol that's deprecated by a directive.

        @Metadata {
          @Available(macOS, introduced: 1.0, deprecated: 2.0)
        }
        """)
        let title = try title(in: html)
        let macOSRow = try availabilityRow(for: "macOS", in: html)
        #expect(macOSRow.contains("deprecated-badge"), "The macOS item shows the badge: \(macOSRow)")
        withKnownIssue("Available directive isn't considered by `isDeprecated` (rdar://173761647)") {
            #expect(title.contains(#"<small class="deprecated-tag">"#), "\(html)")
        }
    }

    @Test
    func testBetaFromInfoPlistDefaultAvailabilityDisplaysBadgeAndTag() async throws {
        // The symbol has no in-source availability.
        // Its introduced version comes from the Info.plist default availability.
        let (html, _) = try await renderSomeClass(
            infoPlist: InfoPlist(defaultAvailability: [
                .init(platformName: .macOS, platformVersion: "2.0"),
            ]),
            betaPlatforms: ["macOS": .init(.init(2, 0, 0), beta: true)]
        )
        let title = try title(in: html)
        let macOSRow = try availabilityRow(for: "macOS", in: html)
        #expect(macOSRow.contains("beta-badge"), "The macOS item shows the badge: \(macOSRow)")
        #expect(title.contains(#"<small class="beta-tag">"#), "\(html)")
    }

    @Test
    func testBetaFromDirectiveDisplaysBetaBadgeAndTag() async throws {
        let (html, _) = try await renderSomeClass(
            docComment: """
            A symbol that's introduced in a beta version by a directive.

            @Metadata {
              @Available(macOS, introduced: 2.0)
            }
            """,
            betaPlatforms: ["macOS": .init(.init(2, 0, 0), beta: true)]
        )
        let title = try title(in: html)
        let macOSRow = try availabilityRow(for: "macOS", in: html)
        #expect(macOSRow.contains("beta-badge"), "The macOS item shows the badge: \(macOSRow)")
        #expect(title.contains(#"<small class="beta-tag">"#), "\(html)")
    }

    @Test
    func testUnconditionalWildcardDeprecationDisplaysTag() async throws {
        // `@available(*, deprecated)` without a message.
        let wildcardDeprecation = SymbolGraph.Symbol.Availability.AvailabilityItem(
            domain: nil, introducedVersion: nil, deprecatedVersion: nil, obsoletedVersion: nil, message: nil, renamed: nil,
            isUnconditionallyDeprecated: true, isUnconditionallyUnavailable: false, willEventuallyBeDeprecated: false
        )
        let (html, _) = try await renderSomeClass(availability: [wildcardDeprecation])
        #expect(try title(in: html).contains(#"<small class="deprecated-tag">"#), "\(html)")
    }

    @Test
    func testDeprecationOnSomePlatformsDisplaysBadgeButNoTag() async throws {
        // The symbol is deprecated on macOS but not on iOS, so the page as a whole isn't deprecated, only the specific platforms.
        let (html, _) = try await renderSomeClass(availability: [
            makeAvailabilityItem(domainName: "macOS", introduced: .init(major: 1, minor: 0, patch: 0), deprecated: .init(major: 2, minor: 0, patch: 0)),
            makeAvailabilityItem(domainName: "iOS",   introduced: .init(major: 1, minor: 0, patch: 0)),
        ])
        let macOSRow = try availabilityRow(for: "macOS", in: html)
        let iOSRow = try availabilityRow(for: "iOS", in: html)
        #expect(macOSRow.contains("deprecated-badge"), "The macOS item shows the badge: \(macOSRow)")
        #expect(!iOSRow.contains("deprecated-badge"), "The iOS item doesn't show a badge: \(iOSRow)")
        let pageTitle = try title(in: html)
        #expect(!pageTitle.contains("deprecated-tag"), "The page as a whole isn't deprecated: \(html)")
    }

    @Test
    func testBetaOnAllPlatformsDisplaysBadgesAndTag() async throws {
        let (html, _) = try await renderSomeClass(
            availability: [
                makeAvailabilityItem(domainName: "macOS", introduced: .init(major: 2, minor: 0, patch: 0)),
                makeAvailabilityItem(domainName: "iOS",   introduced: .init(major: 2, minor: 0, patch: 0)),
            ],
            betaPlatforms: [
                "macOS": .init(.init(2, 0, 0), beta: true),
                "iOS":   .init(.init(2, 0, 0), beta: true),
            ]
        )
        // The fallback information from iOS gives iPadOS and Mac Catalyst the same beta status, so every item shows the badge.
        let rows = try availabilityRows(in: html)
        #expect(!rows.isEmpty, "\(html)")
        #expect(rows.allSatisfy { $0.contains("beta-badge") }, "Every item shows the badge: \(rows)")
        #expect(try title(in: html).contains(#"<small class="beta-tag">"#), "\(html)")
    }

    @Test
    func testBetaOnSomePlatformsDisplaysBadgeButNoTag() async throws {
        // The symbol is introduced in beta on macOS, but not on iOS.
        let (html, _) = try await renderSomeClass(
            availability: [
                makeAvailabilityItem(domainName: "macOS", introduced: .init(major: 2, minor: 0, patch: 0)),
                makeAvailabilityItem(domainName: "iOS",   introduced: .init(major: 1, minor: 0, patch: 0)),
            ],
            betaPlatforms: [
                "macOS": .init(.init(2, 0, 0), beta: true),
                "iOS":   .init(.init(2, 0, 0), beta: true),
            ]
        )
        let macOSRow = try availabilityRow(for: "macOS", in: html)
        let iOSRow = try availabilityRow(for: "iOS", in: html)
        #expect(macOSRow.contains("beta-badge"), "The macOS item shows the badge: \(macOSRow)")
        #expect(!iOSRow.contains("beta-badge"), "The iOS item doesn't show a badge: \(iOSRow)")
        let pageTitle = try title(in: html)
        #expect(!pageTitle.contains("beta-tag"), "The page as a whole isn't beta\n\(html)")
    }

    @Test
    func testDeprecationOnAllPlatformsDisplaysBadgesAndTag() async throws {
        let (html, _) = try await renderSomeClass(availability: [
            makeAvailabilityItem(domainName: "macOS", introduced: .init(major: 1, minor: 0, patch: 0), deprecated: .init(major: 2, minor: 0, patch: 0)),
            makeAvailabilityItem(domainName: "iOS",   introduced: .init(major: 1, minor: 0, patch: 0), deprecated: .init(major: 2, minor: 0, patch: 0)),
        ])
        let rows = try availabilityRows(in: html)
        #expect(!rows.isEmpty, "\(html)")
        #expect(rows.allSatisfy { $0.contains("deprecated-badge") }, "Every item shows the badge: \(rows)")
        let pageTitle = try title(in: html)
        #expect(pageTitle.contains(#"<small class="deprecated-tag">"#), "\(html)")
    }

    @Test
    func testDeprecatedAndBetaPlatformsDisplayOnlyTheDeprecatedStatus() async throws {
        // The symbol is introduced in the beta version and deprecated in a later version, on every platform.
        // Deprecated takes precedence over beta, both in the list and next to the title.
        let (html, _) = try await renderSomeClass(
            availability: [
                makeAvailabilityItem(domainName: "macOS", introduced: .init(major: 2, minor: 0, patch: 0), deprecated: .init(major: 3, minor: 0, patch: 0)),
                makeAvailabilityItem(domainName: "iOS",   introduced: .init(major: 2, minor: 0, patch: 0), deprecated: .init(major: 3, minor: 0, patch: 0)),
            ],
            betaPlatforms: [
                "macOS": .init(.init(2, 0, 0), beta: true),
                "iOS":   .init(.init(2, 0, 0), beta: true),
            ]
        )
        let rows = try availabilityRows(in: html)
        #expect(!rows.isEmpty, "\(html)")
        #expect(rows.allSatisfy { $0.contains("deprecated-badge") && !$0.contains("beta-badge") }, "Every item shows only the deprecated badge: \(rows)")
        let pageTitle = try title(in: html)
        #expect(pageTitle.contains(#"<small class="deprecated-tag">"#), "\(html)")
        #expect(!pageTitle.contains("beta-tag"), "\(html)")
    }

    @Test
    func testSymbolWithoutAvailabilityDisplaysNeitherBadgesNorTag() async throws {
        let (html, _) = try await renderSomeClass()
        let pageTitle = try title(in: html)
        #expect(!pageTitle.contains("deprecated-tag") && !pageTitle.contains("beta-tag"), "\(html)")
        #expect(!html.contains("deprecated-badge") && !html.contains("beta-badge"), "\(html)")
    }

    // BUG: A symbol with a @DeprecationSummary and no deprecated availability gets no
    // deptrecated tag.
    @Test
    func testDeprecationSummaryDisplaysTagForSymbol() async throws {
        // The symbol has a deprecation summary,
        // so the symbol has a deprecation tag.
        let (html, symbol) = try await renderSomeClass(docComment: """
        A symbol with a deprecation summary.

        @DeprecationSummary {
          This is the deprecation summary.
        }
        """)
        let pageTitle = try title(in: html)
        #expect(symbol.deprecatedSummary != nil)
        // The JSON output treats a page with a deprecation summary as deprecated, but `isDeprecated` only looks at the availability.
        withKnownIssue("A deprecation summary doesn't mark the page as deprecated in the HTML output") {
            #expect(pageTitle.contains(#"<small class="deprecated-tag">"#), "\(html)")
        }
    }

    // BUG: An article with a @DeprecationSummary and no deprecated availability gets no
    // deptrecated tag.
    @Test
    func testDeprecationSummaryDisplaysTagForArticle() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            TextFile(name: "Root.md") { """
                # Root

                An article with a deprecation summary.

                @DeprecationSummary {
                  This is the deprecation summary.
                }
                """
            }
        }

        let context = try await load(catalog: catalog)
        let reference = try #require(context.soleRootModuleReference)
        let article = try #require(context.documentationCache[reference]?.semantic as? Article)
        #expect(article.deprecationSummary != nil)
        var renderer = HTMLRenderer(reference: reference, context: context, jsonRenderContext: .init(documentationContext: context), goal: .richness, featureFlags: context.configuration.featureFlags)
        let content = try #require(renderer.renderArticle(article).content)
        let html = String(decoding: HTMLFormatter.format(content, options: .prettyPrint), as: UTF8.self)
        let pageTitle = try title(in: html)
        // The JSON output treats a page with a deprecation summary as deprecated, but `isDeprecated` only looks at the availability.
        withKnownIssue("A deprecation summary doesn't mark the page as deprecated in the HTML output") {
            #expect(pageTitle.contains(#"<small class="deprecated-tag">"#), "\(html)")
        }
    }
    
    // MARK: Tests for breadcrumbs

    @Test
    func testDeprecatedPageDisplaysBadgeInBreadcrumbs() async throws {
        // `@available(*, deprecated)` without a message.
        let wildcardDeprecation = SymbolGraph.Symbol.Availability.AvailabilityItem(
            domain: nil, introducedVersion: nil, deprecatedVersion: nil, obsoletedVersion: nil, message: nil, renamed: nil,
            isUnconditionallyDeprecated: true, isUnconditionallyUnavailable: false, willEventuallyBeDeprecated: false
        )
        let (html, _) = try await renderSomeClass(availability: [wildcardDeprecation])
        let breadcrumbs = try breadcrumbItems(in: html)
        let currentPage = try #require(breadcrumbs.last, "\(html)")
        #expect(currentPage.contains("deprecated-badge"), "The current page shows the badge: \(breadcrumbs)")
        #expect(breadcrumbs.dropLast().allSatisfy { !$0.contains("-badge") }, "Only the current page shows a badge: \(breadcrumbs)")
    }

    @Test
    func testBetaPageDisplaysBadgeInBreadcrumbs() async throws {
        // The symbol is introduced in the beta version on every platform.
        let (html, _) = try await renderSomeClass(
            availability: [
                makeAvailabilityItem(domainName: "macOS", introduced: .init(major: 2, minor: 0, patch: 0)),
                makeAvailabilityItem(domainName: "iOS",   introduced: .init(major: 2, minor: 0, patch: 0)),
            ],
            betaPlatforms: [
                "macOS": .init(.init(2, 0, 0), beta: true),
                "iOS":   .init(.init(2, 0, 0), beta: true),
            ]
        )
        let items = try breadcrumbItems(in: html)
        let currentPage = try #require(items.last, "\(html)")
        #expect(currentPage.contains("beta-badge"), "The current page shows the badge: \(items)")
        #expect(items.dropLast().allSatisfy { !$0.contains("-badge") }, "Only the current page shows a badge: \(items)")
    }

    @Test
    func testPageWithoutStatusDisplaysNoBadgeInBreadcrumbs() async throws {
        let (html, _) = try await renderSomeClass()
        let items = try breadcrumbItems(in: html)
        #expect(!items.isEmpty, "\(html)")
        #expect(items.allSatisfy { !$0.contains("-badge") }, "No item shows a badge: \(items)")
    }
    

    // MARK: Tests for topics

    @Test
    func testDeprecatedMemberDisplaysBadgeInTopics() async throws {
        // `@available(*, deprecated)` without a message.
        let wildcardDeprecation = SymbolGraph.Symbol.Availability.AvailabilityItem(
            domain: nil, introducedVersion: nil, deprecatedVersion: nil, obsoletedVersion: nil, message: nil, renamed: nil,
            isUnconditionallyDeprecated: true, isUnconditionallyUnavailable: false, willEventuallyBeDeprecated: false
        )
        let (classHTML, _) = try await renderSomeClassAndMethod(methodAvailability: [wildcardDeprecation])
        let item = try topicsItem(for: "somemethod()", in: classHTML)
        #expect(item.contains(#"class="deprecated-badge""#), "The deprecated method shows the badge: \(item)")
    }

    @Test
    func testBetaMemberDisplaysBadgeInTopics() async throws {
        // The method is introduced in the beta version on every platform.
        let (classHTML, _) = try await renderSomeClassAndMethod(
            methodAvailability: [
                makeAvailabilityItem(domainName: "macOS", introduced: .init(major: 2, minor: 0, patch: 0)),
                makeAvailabilityItem(domainName: "iOS",   introduced: .init(major: 2, minor: 0, patch: 0)),
            ],
            betaPlatforms: [
                "macOS": .init(.init(2, 0, 0), beta: true),
                "iOS":   .init(.init(2, 0, 0), beta: true),
            ]
        )
        let item = try topicsItem(for: "somemethod()", in: classHTML)
        #expect(item.contains(#"class="beta-badge""#), "The beta method shows the badge: \(item)")
    }

    @Test
    func testMemberWithoutStatusDisplaysNoBadgeInTopics() async throws {
        let (classHTML, _) = try await renderSomeClassAndMethod()
        let item = try topicsItem(for: "somemethod()", in: classHTML)
        #expect(!item.contains("-badge"), "The method doesn't show a badge: \(item)")
    }

    // BUG: A member that's deprecated by an `@Available` directive displays the badge in its own availability list but not in its parent's Topics section,
    // because `isDeprecated` doesn't consider directives (rdar://173761647).
    @Test
    func testDeprecationFromDirectiveOnMemberDisplaysBadgeInTopics() async throws {
        let (classHTML, methodHTML) = try await renderSomeClassAndMethod(methodDocComment: """
        A method that's deprecated by a directive.

        @Metadata {
          @Available(macOS, introduced: 1.0, deprecated: 2.0)
        }
        """)
        // The method's own page shows the badge in its availability list, so its entry in the Topics section should too.
        let macOSRow = try availabilityRow(for: "macOS", in: methodHTML)
        #expect(macOSRow.contains("deprecated-badge"), "The method's availability list shows the badge: \(macOSRow)")
        let item = try topicsItem(for: "somemethod()", in: classHTML)
        withKnownIssue("Available directive isn't considered by `isDeprecated` (rdar://173761647)") {
            #expect(item.contains(#"class="deprecated-badge""#), "\(item)")
        }
    }

    // BUG: A deprecation summary doesn't mark an article as deprecated, so the links to the article don't display the badge.
    @Test
    func testDeprecationSummaryOnArticleDisplaysBadgeInTopics() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            TextFile(name: "Root.md") { """
                # Root

                @Metadata {
                  @TechnologyRoot
                }

                A root page that curates an article.

                ## Topics

                ### Articles

                - <doc:Child>
                """
            }
            TextFile(name: "Child.md") { """
                # Child

                An article with a deprecation summary.

                @DeprecationSummary {
                  This is the deprecation summary.
                }
                """
            }
        }

        let context = try await load(catalog: catalog)
        let rootReference = try #require(context.soleRootModuleReference)
        let childReference = try #require(context.documentationCache.allReferences.first(where: { $0.lastPathComponent == "Child" }))
        let rootHTML = try renderArticle(at: rootReference, in: context)
        let childHTML = try renderArticle(at: childReference, in: context)

        #expect(childHTML.contains(#"<aside class="deprecated">"#), "\(childHTML)")

        let item = try topicsItem(for: "child", in: rootHTML)
        withKnownIssue("A deprecation summary doesn't mark links to the article as deprecated") {
            #expect(item.contains(#"class="deprecated-badge""#), "\(item)")
        }
    }

    // MARK: Tests for the modules in the availability list

    @Test
    func testSymbolDeclaredInExtensionOfAnotherModuleListsBothModules() async throws {
        let html = try await renderMethodDeclaredInExtensionOfAnotherModule()
        let rows = try availabilityRows(in: html)
        #expect(rows.count == 2, "The list has the symbol's module and the extended module: \(html)")
        #expect(rows[0].contains("ModuleName") && rows[0].contains(#"class="module""#), "\(rows[0])")
        #expect(rows[1].contains("OtherModule") && rows[1].contains(#"class="module""#), "\(rows[1])")
    }

    @Test
    func testModulesAreListedBeforePlatformsInTheSameList() async throws {
        let html = try await renderMethodDeclaredInExtensionOfAnotherModule(availability: [
            makeAvailabilityItem(domainName: "macOS", introduced: .init(major: 1, minor: 0, patch: 0)),
        ])
        let rows = try availabilityRows(in: html)
        #expect(rows.count == 3, "The modules and the platform are in one list: \(html)")
        #expect(rows[0].contains("ModuleName"), "\(rows[0])")
        #expect(rows[1].contains("OtherModule"), "\(rows[1])")
        #expect(rows[2].contains("macOS") && !rows[2].contains(#"class="module""#), "\(rows[2])")
    }

    @Test
    func testSymbolDeclaredInItsOwnModuleListsNoModules() async throws {
        let (html, _) = try await renderSomeClass(availability: [
            makeAvailabilityItem(domainName: "macOS", introduced: .init(major: 1, minor: 0, patch: 0)),
        ])
        #expect(!html.contains(#"class="module""#), "Only a symbol with a related module lists modules: \(html)")
    }

    // MARK: Helpers

    /// Renders the page for a method that's declared in this module, in an extension of a type from `OtherModule`.
    private func renderMethodDeclaredInExtensionOfAnotherModule(
        availability: [SymbolGraph.Symbol.Availability.AvailabilityItem] = [],
        goal: RenderGoal = .richness
    ) async throws -> String {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "struct-id", kind: .struct, pathComponents: ["SomeStruct"]),
                makeSymbol(id: "method-id", kind: .method, pathComponents: ["SomeStruct", "someMethod()"], availability: availability, otherMixins: [
                    SymbolGraph.Symbol.Swift.Extension(extendedModule: "OtherModule", typeKind: .struct, constraints: [])
                ]),
            ], relationships: [
                .init("method-id", .memberOf, "struct-id"),
            ]))
        }

        let context = try await load(catalog: catalog)
        let reference = try #require(context.documentationCache.reference(symbolID: "method-id"))
        let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)

        var renderer = HTMLRenderer(reference: reference, context: context, jsonRenderContext: .init(documentationContext: context), goal: goal, featureFlags: context.configuration.featureFlags)
        let content = try #require(renderer.renderSymbol(symbol).content)
        return String(decoding: HTMLFormatter.format(content, options: .prettyPrint), as: UTF8.self)
    }

    /// Renders the page for `SomeClass` in a catalog with a single symbol that has the given in-source availability and doc comment.
    private func renderSomeClass(
        availability: [SymbolGraph.Symbol.Availability.AvailabilityItem] = [],
        docComment: String? = nil,
        infoPlist: InfoPlist? = nil,
        betaPlatforms: [String: PlatformVersion]? = nil
    ) async throws -> (html: String, symbol: Symbol) {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "class-id", kind: .class, pathComponents: ["SomeClass"], docComment: docComment, availability: availability),
            ]))
            if let infoPlist {
                infoPlist
            }
        }

        var configuration = DocumentationContext.Configuration()
        configuration.externalMetadata.currentPlatforms = betaPlatforms

        let context = try await load(catalog: catalog, configuration: configuration)
        #expect(context.diagnostics.isEmpty, "Encountered unexpected problems: \(context.diagnostics.map(\.summary))")

        let reference = try #require(context.documentationCache.reference(symbolID: "class-id"))
        let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)

        var renderer = HTMLRenderer(reference: reference, context: context, jsonRenderContext: .init(documentationContext: context), goal: .richness, featureFlags: context.configuration.featureFlags)
        let content = try #require(renderer.renderSymbol(symbol).content)
        return (String(decoding: HTMLFormatter.format(content, options: .prettyPrint), as: UTF8.self), symbol)
    }

    /// The page's title element, which contains the status tag.
    ///
    /// The element can have attributes, for example when the title is specific to one language.
    private func title(in html: String) throws -> Substring {
        let start = try #require(html.firstRange(of: "<h1"), "Missing <h1 in \(html)")
        let openingTagEnd = try #require(html[start.upperBound...].firstRange(of: ">"), "Missing the end of the <h1> start tag in \(html)")
        let end = try #require(html[openingTagEnd.upperBound...].firstRange(of: "</h1>"), "Missing </h1> in \(html)")
        return html[openingTagEnd.upperBound..<end.lowerBound]
    }

    /// The `<li>` items in the page's availability list, one for each platform, which contain the status badges.
    private func availabilityRows(in html: String) throws -> [String] {
        try slice(of: html, from: #"<ul id="availability">"#, to: "</ul>")
            .components(separatedBy: "</li>")
            .filter { $0.contains("<li") }
    }

    /// The `<li>` item in the availability list for the given platform, which contains that platform's status badge.
    private func availabilityRow(for platform: String, in html: String) throws -> String {
        let rows = try availabilityRows(in: html)
        return try #require(rows.first { $0.contains(platform) }, "No item for \(platform) in the availability list of \(html)")
    }

    /// The `<li>` items in the page's breadcrumbs. The last item is the current page, which contains the status badge.
    private func breadcrumbItems(in html: String) throws -> [String] {
        try slice(of: html, from: #"<nav id="breadcrumbs">"#, to: "</nav>")
            .components(separatedBy: "</li>")
            .filter { $0.contains("<li") }
    }

    /// Renders the pages for `SomeClass` and for its method, `someMethod()`, which has the given doc comment and availability.
    private func renderSomeClassAndMethod(
        methodDocComment: String? = nil,
        methodAvailability: [SymbolGraph.Symbol.Availability.AvailabilityItem] = [],
        betaPlatforms: [String: PlatformVersion]? = nil
    ) async throws -> (classHTML: String, methodHTML: String) {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "class-id", kind: .class, pathComponents: ["SomeClass"]),
                makeSymbol(id: "method-id", kind: .method, pathComponents: ["SomeClass", "someMethod()"], docComment: methodDocComment, availability: methodAvailability),
            ], relationships: [
                .init("method-id", .memberOf, "class-id"),
            ]))
        }

        var configuration = DocumentationContext.Configuration()
        configuration.externalMetadata.currentPlatforms = betaPlatforms

        let context = try await load(catalog: catalog, configuration: configuration)

        func renderedHTML(symbolID: String) throws -> String {
            let reference = try #require(context.documentationCache.reference(symbolID: symbolID))
            let symbol = try #require(context.documentationCache[reference]?.semantic as? Symbol)
            var renderer = HTMLRenderer(reference: reference, context: context, jsonRenderContext: .init(documentationContext: context), goal: .richness, featureFlags: context.configuration.featureFlags)
            let content = try #require(renderer.renderSymbol(symbol).content)
            return String(decoding: HTMLFormatter.format(content, options: .prettyPrint), as: UTF8.self)
        }
        return (try renderedHTML(symbolID: "class-id"), try renderedHTML(symbolID: "method-id"))
    }

    private func renderArticle(at reference: ResolvedTopicReference, in context: DocumentationContext) throws -> String {
        let article = try #require(context.documentationCache[reference]?.semantic as? Article)
        var renderer = HTMLRenderer(reference: reference, context: context, jsonRenderContext: .init(documentationContext: context), goal: .richness, featureFlags: context.configuration.featureFlags)
        let content = try #require(renderer.renderArticle(article).content)
        return String(decoding: HTMLFormatter.format(content, options: .prettyPrint), as: UTF8.self)
    }

    /// The `<li>` item in the page's Topics section for the page whose link contains the given text, which contains that page's status badge.
    private func topicsItem(for linkText: String, in html: String) throws -> String {
        let items = try slice(of: html, from: #"<section id="Topics">"#, to: "</section>")
            .components(separatedBy: "</li>")
            .filter { $0.contains("<li") }
        return try #require(items.first { $0.contains(linkText) }, "No item for \(linkText) in the Topics section of \(html)")
    }

    private func slice(of html: String, from start: String, to end: String) throws -> Substring {
        let startRange = try #require(html.firstRange(of: start), "Missing \(start) in \(html)")
        let endRange = try #require(html[startRange.upperBound...].firstRange(of: end), "Missing \(end) in \(html)")
        return html[startRange.upperBound..<endRange.lowerBound]
    }
}
