/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2021-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import XCTest
import Foundation
@testable @_spi(ExternalLinks) import SwiftDocC
@testable import DocCCommandLine
import SymbolKit
import Markdown
@testable import DocCTestUtilities
import DocCCommon
import ArgumentParser

class ConvertActionTests: XCTestCase {
    #if !os(iOS)
    let imageFile = Bundle.module.url(
        forResource: "LegacyBundle_DoNotUseInNewTests", withExtension: "docc", subdirectory: "Test Bundles")!
        .appendingPathComponent("figure1.png")
    
    let symbolGraphFile = Bundle.module.url(
        forResource: "LegacyBundle_DoNotUseInNewTests", withExtension: "docc", subdirectory: "Test Bundles")!
        .appendingPathComponent("FillIntroduced.symbols.json")
    
    let objectiveCSymbolGraphFile = Bundle.module.url(
        forResource: "DeckKit-Objective-C",
        withExtension: "symbols.json",
        subdirectory: "Test Resources"
    )!

    let projectZipFile = Bundle.module.url(
        forResource: "LegacyBundle_DoNotUseInNewTests", withExtension: "docc", subdirectory: "Test Bundles")!
        .appendingPathComponent("project.zip")
    
    func testCopyingImageAssets() async throws {
        XCTAssert(FileManager.default.fileExists(atPath: imageFile.path))
        let testImageName = "TestImage.png"
        
        // Documentation catalog that contains an image
        let catalog = Folder(name: "unit-test.docc", content: [
            CopyOfFile(original: imageFile, newName: testImageName),
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
        ])

        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)
        
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
        )
        
        let result = try await action.perform(logHandle: .none)
        // Verify that the following files and folder exist at the output location
        let expectedOutput = Folder(name: ".docc-build", content: [
            Folder(name: "images", content: [
                Folder(name: "com.test.example", content: [
                    CopyOfFile(original: imageFile, newName: testImageName),
                ]),
            ]),
        ])
        expectedOutput.assertExist(at: result.outputs[0], fileManager: testDataProvider)
        
        // Verify that the copied image has the same capitalization as the original
        let copiedImageOutput = testDataProvider._allFilePaths()
            .filter({ $0.hasPrefix(result.outputs[0].appendingPathComponent("images/com.test.example").path + "/") })
            .map({ $0.replacingOccurrences(of: result.outputs[0].appendingPathComponent("images/com.test.example").path + "/", with: "") })
        
        XCTAssertEqual(copiedImageOutput, [testImageName])
    }
    
    func testCopyingVideoAssets() async throws {
        let videoFile = Bundle.module.url(
            forResource: "LegacyBundle_DoNotUseInNewTests", withExtension: "docc", subdirectory: "Test Bundles")!
                .appendingPathComponent("introvideo.mp4")
        
        XCTAssert(FileManager.default.fileExists(atPath: videoFile.path))
        let testVideoName = "TestVideo.mp4"
        
        // Documentation catalog that contains a video
        let catalog = Folder(name: "unit-test.docc", content: [
            CopyOfFile(original: videoFile, newName: testVideoName),
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
        ])

        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)
        
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
        )
        let result = try await action.perform(logHandle: .none)
        
        // Verify that the following files and folder exist at the output location
        let expectedOutput = Folder(name: ".docc-build", content: [
            Folder(name: "videos", content: [
                Folder(name: "com.test.example", content: [
                    CopyOfFile(original: videoFile, newName: testVideoName),
                ]),
            ]),
        ])
        expectedOutput.assertExist(at: result.outputs[0], fileManager: testDataProvider)
        
        // Verify that the copied video has the same capitalization as the original
        let copiedVideoOutput = testDataProvider._allFilePaths()
            .filter({ $0.hasPrefix(result.outputs[0].appendingPathComponent("videos/com.test.example").path + "/") })
            .map({ $0.replacingOccurrences(of: result.outputs[0].appendingPathComponent("videos/com.test.example").path + "/", with: "") })
        
        XCTAssertEqual(copiedVideoOutput, [testVideoName])
    }
    
    // Ensures we don't regress on copying download assets to the build folder (72599615)
    func testCopyingDownloadAssets() async throws {
        let downloadFile = Bundle.module.url(
            forResource: "LegacyBundle_DoNotUseInNewTests", withExtension: "docc", subdirectory: "Test Bundles")!
                .appendingPathComponent("project.zip")
        
        let tutorialFile = Bundle.module.url(
            forResource: "LegacyBundle_DoNotUseInNewTests", withExtension: "docc", subdirectory: "Test Bundles")!
                .appendingPathComponent("TestTutorial.tutorial")
        
        let tutorialOverviewFile = Bundle.module.url(
            forResource: "LegacyBundle_DoNotUseInNewTests", withExtension: "docc", subdirectory: "Test Bundles")!
                .appendingPathComponent("TestOverview.tutorial")
        
        XCTAssert(FileManager.default.fileExists(atPath: downloadFile.path))
        XCTAssert(FileManager.default.fileExists(atPath: tutorialFile.path))
        XCTAssert(FileManager.default.fileExists(atPath: tutorialOverviewFile.path))
        
        // Documentation catalog that contains a download and a tutorial that references it
        let catalog = Folder(name: "unit-test.docc", content: [
            CopyOfFile(original: downloadFile),
            CopyOfFile(original: tutorialFile),
            CopyOfFile(original: tutorialOverviewFile),
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
        ])

        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)
        
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
        )
        let result = try await action.perform(logHandle: .none)
        
        // Verify that the following files and folder exist at the output location
        let expectedOutput = Folder(name: ".docc-build", content: [
            Folder(name: "downloads", content: [
                Folder(name: "com.test.example", content: [
                    CopyOfFile(original: downloadFile),
                ]),
            ]),
        ])
        expectedOutput.assertExist(at: result.outputs[0], fileManager: testDataProvider)
    }
    
    // Ensures we always create the required asset folders even if no assets are explicitly provided
    func testCreationOfAssetFolders() async throws {
        let catalog = Folder(name: "unit-test.docc", content: [
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
        ])

        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)
        
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
        )
        let result = try await action.perform(logHandle: .none)
        
        // Verify that the following files and folder exist at the output location
        let expectedOutput = Folder(name: ".docc-build", content: [
            Folder(name: "downloads", content: []),
            Folder(name: "images", content: []),
            Folder(name: "videos", content: []),
        ])
        expectedOutput.assertExist(at: result.outputs[0], fileManager: testDataProvider)
    }
    
    func testConvertsWithoutErrorsWhenBundleIsNotAtRoot() async throws {
        let catalog = Folder(name: "unit-test.docc", content: [
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
        ])

        let input = Folder(name: "nested", content: [Folder(name: "folders", content: [catalog, Folder.emptyHTMLTemplateDirectory])])

        let testDataProvider = try TestFileSystem(folders: [input, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)

        let action = try ConvertAction(
            documentationBundleURL: input.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
        )
        let result = try await action.perform(logHandle: .none)
        XCTAssertEqual(result.diagnostics.count, 0)
    }
    
    func testConvertWithoutBundle() async throws {
        let myKitSymbolGraph = Bundle.module.url(forResource: "LegacyBundle_DoNotUseInNewTests", withExtension: "docc", subdirectory: "Test Bundles")!
            .appendingPathComponent("mykit-iOS.symbols.json")
        
        XCTAssert(FileManager.default.fileExists(atPath: myKitSymbolGraph.path))
        let symbolGraphFiles = Folder(name: "Not-a-doc-bundle", content: [
            CopyOfFile(original: myKitSymbolGraph, newName: "MyKit.symbols.json")
        ])
        
        let outputLocation = Folder(name: "output", content: [])
        
        let testDataProvider = try TestFileSystem(folders: [Folder.emptyHTMLTemplateDirectory, symbolGraphFiles, outputLocation])
        
        var infoPlistFallbacks = [String: Any]()
        infoPlistFallbacks["CFBundleDisplayName"] = "MyKit" // same as the symbol graph
        infoPlistFallbacks["CFBundleIdentifier"] = "com.example.test"
        infoPlistFallbacks["CDDefaultCodeListingLanguage"] = "swift"
        
        let action = try ConvertAction(
            documentationBundleURL: nil,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: outputLocation.absoluteURL,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory(),
            catalogDiscoveryOptions: CatalogDiscoveryOptions(
                infoPlistFallbacks: infoPlistFallbacks,
                additionalSymbolGraphFiles: [URL(fileURLWithPath: "/Not-a-doc-bundle/MyKit.symbols.json")]
            )
        )
        
        let result = try await action.perform(logHandle: .none)
        XCTAssertEqual(result.diagnostics.count, 0)
        XCTAssertEqual(result.outputs, [outputLocation.absoluteURL])
        
        let outputFiles = testDataProvider._allFilePaths().filter { $0.hasPrefix("/output/data/documentation/") }
        
        XCTAssertEqual(outputFiles.sorted(), [
            "/output/data/documentation/mykit",
            "/output/data/documentation/mykit.json",
            "/output/data/documentation/mykit/myclass",
            "/output/data/documentation/mykit/myclass.json",
            "/output/data/documentation/mykit/myclass/init()-33vaw.json",
            "/output/data/documentation/mykit/myclass/init()-3743d.json",
            "/output/data/documentation/mykit/myclass/myfunction().json",
            "/output/data/documentation/mykit/myprotocol.json",
            "/output/data/documentation/mykit/globalfunction(_:considering:).json",
        ].sorted())
        
        let myKitNodeData = try XCTUnwrap(testDataProvider.contents(atPath: "/output/data/documentation/mykit.json"))
        let myKitNode = try JSONDecoder().decode(RenderNode.self, from: myKitNodeData)
        
        // Verify that framework page doesn't get automatic abstract
        XCTAssertNil(myKitNode.abstract)
        XCTAssertTrue(myKitNode.primaryContentSections.isEmpty)
        XCTAssertEqual(myKitNode.topicSections.count, 3) // Automatic curation of the symbols in the symbol graph file
        
        // Verify that non-framework symbols also do not get automatic abstracts.
        let myProtocolNodeData = try XCTUnwrap(testDataProvider.contents(atPath: "/output/data/documentation/mykit/myprotocol.json"))
        let myProtocolNode = try JSONDecoder().decode(RenderNode.self, from: myProtocolNodeData)
        XCTAssertNil(myProtocolNode.abstract)
    }

    func testMoveOutputCreatesTargetFolderParent() throws {
        // Source folder to test moving
        let source = Folder(name: "source.docc", content: [])

        // The target location to test moving to
        let target = Folder(name: "target", content: [
            Folder(name: "output", content: []),
        ])
        
        // We add only the source to the file system
        let testDataProvider = try TestFileSystem(folders: [source, Folder.emptyHTMLTemplateDirectory])
        let targetURL = target.absoluteURL.appendingPathComponent("output")
        
        XCTAssertNoThrow(try ConvertAction.moveOutput(from: source.absoluteURL, to: targetURL, fileManager: testDataProvider))
        XCTAssertTrue(testDataProvider.fileExists(atPath: targetURL.path, isDirectory: nil))
        XCTAssertFalse(testDataProvider.fileExists(atPath: source.absoluteURL.path, isDirectory: nil))
    }
    
    func testMoveOutputDoesNotCreateIntermediateTargetFolderParents() throws {
        // Source folder to test moving
        let source = Folder(name: "source.docc", content: [])

        // The target location to test moving to
        let target = Folder(name: "intermediate", content: [
            Folder(name: "target", content: [
                Folder(name: "output", content: []),
            ])
        ])
        
        // We add only the source to the file system
        let testDataProvider = try TestFileSystem(folders: [source, Folder.emptyHTMLTemplateDirectory])
        let targetURL = target.absoluteURL.appendingPathComponent("target").appendingPathComponent("output")
        
        XCTAssertThrowsError(try ConvertAction.moveOutput(from: source.absoluteURL, to: targetURL, fileManager: testDataProvider))
    }

    func testConvertDoesNotLowercasesResourceFileNames() async throws {
        // Documentation catalog that contains an image
        let catalog = Folder(name: "unit-test.docc", content: [
            CopyOfFile(original: imageFile, newName: "TEST.png"),
            CopyOfFile(original: imageFile, newName: "VIDEO.mov"),
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
        ])

        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)
        
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
        )
        let result = try await action.perform(logHandle: .none)
        
        // Verify that the following files and folder exist at the output location
        let expectedOutput = Folder(name: ".docc-build", content: [
            Folder(name: "images", content: [
                Folder(name: "com.test.example", content: [
                    CopyOfFile(original: imageFile, newName: "TEST.png"),
                ]),
            ]),
            Folder(name: "videos", content: [
                Folder(name: "com.test.example", content: [
                    CopyOfFile(original: imageFile, newName: "VIDEO.mov"),
                ]),
            ]),
        ])
        expectedOutput.assertExist(at: result.outputs[0], fileManager: testDataProvider)
    }
    
    // Ensures that render JSON produced by the convert action
    // does not include file location information for symbols.
    func testConvertDoesNotIncludeFilePathsInRenderNodes() async throws {
        // Documentation catalog that contains a symbol graph.
        // The symbol graph contains symbols that include location information.
        let catalog = Folder(name: "unit-test.docc", content: [
            CopyOfFile(original: symbolGraphFile),
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
        ])

        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)
        
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
        )
        
        let result = try await action.perform(logHandle: .none)
        // Construct the URLs for the produced render json:
        
        let documentationDataDirectoryURL = result.outputs[0]
            .appendingPathComponent("data", isDirectory: true)
            .appendingPathComponent("documentation", isDirectory: true)
        
        let fillIntroducedDirectoryURL = documentationDataDirectoryURL
            .appendingPathComponent("fillintroduced", isDirectory: true)
            
        let renderNodeURLs = [
            documentationDataDirectoryURL
                .appendingPathComponent("fillintroduced.json", isDirectory: false),
            fillIntroducedDirectoryURL
                .appendingPathComponent("macosonlydeprecated().json", isDirectory: false),
            fillIntroducedDirectoryURL
                .appendingPathComponent("macosonlyintroduced().json", isDirectory: false),
            fillIntroducedDirectoryURL
                .appendingPathComponent("iosmacosonly().json", isDirectory: false),
            fillIntroducedDirectoryURL
                .appendingPathComponent("iosonlydeprecated().json", isDirectory: false),
            fillIntroducedDirectoryURL
                .appendingPathComponent("iosonlyintroduced().json", isDirectory: false),
            fillIntroducedDirectoryURL
                .appendingPathComponent("maccatalystonlydeprecated().json", isDirectory: false),
            fillIntroducedDirectoryURL
                .appendingPathComponent("maccatalystonlyintroduced().json", isDirectory: false),
        ]
        
        let decoder = JSONDecoder()
        
        // Process all of the render JSON:
        for renderNodeURL in renderNodeURLs {
            // Get the data for the render json
            let renderNodeJSON = try testDataProvider.contentsOfURL(renderNodeURL)
            
            // Decode the render node
            let renderNode = try decoder.decode(RenderNode.self, from: renderNodeJSON)
            
            // Confirm that the render node didn't contain the location information
            // from the symbol graph
            XCTAssertNil(renderNode.metadata.sourceFileURI)
        }
    }
    
    // Ensures that render JSON produced by the convert action does not include symbol access level information.
    func testConvertDoesNotIncludeSymbolAccessLevelsInRenderNodes() async throws {
        // Documentation catalog that contains a symbol graph.
        // The symbol graph contains symbols that include access level information.
        let catalog = Folder(name: "unit-test.docc", content: [
            CopyOfFile(original: symbolGraphFile),
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
        ])

        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)
        
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
        )
        let result = try await action.perform(logHandle: .none)
        
        // Construct the URLs for the produced render json:
        
        let documentationDataDirectoryURL = result.outputs[0]
            .appendingPathComponent("data", isDirectory: true)
            .appendingPathComponent("documentation", isDirectory: true)
        
        let fillIntroducedDirectoryURL = documentationDataDirectoryURL
            .appendingPathComponent("fillintroduced", isDirectory: true)
            
        let renderNodeURLs = [
            documentationDataDirectoryURL
                .appendingPathComponent("fillintroduced.json", isDirectory: false),
            fillIntroducedDirectoryURL
                .appendingPathComponent("macosonlydeprecated().json", isDirectory: false),
            fillIntroducedDirectoryURL
                .appendingPathComponent("macosonlyintroduced().json", isDirectory: false),
            fillIntroducedDirectoryURL
                .appendingPathComponent("iosmacosonly().json", isDirectory: false),
            fillIntroducedDirectoryURL
                .appendingPathComponent("iosonlydeprecated().json", isDirectory: false),
            fillIntroducedDirectoryURL
                .appendingPathComponent("iosonlyintroduced().json", isDirectory: false),
            fillIntroducedDirectoryURL
                .appendingPathComponent("maccatalystonlydeprecated().json", isDirectory: false),
            fillIntroducedDirectoryURL
                .appendingPathComponent("maccatalystonlyintroduced().json", isDirectory: false),
        ]
        
        let decoder = JSONDecoder()
        
        // Process all of the render JSON:
        for renderNodeURL in renderNodeURLs {
            // Get the data for the render json
            let renderNodeJSON = try testDataProvider.contentsOfURL(renderNodeURL)
            
            // Decode the render node
            let renderNode = try decoder.decode(RenderNode.self, from: renderNodeJSON)
            
            // Confirm that the render node didn't contain the access level of symbols.
            XCTAssertNil(renderNode.metadata.symbolAccessLevel)
        }
    }
    
    func testOutputFolderIsNotRemovedWhenThereAreErrors() async throws {
        let tutorialsFile = TextFile(name: "TechnologyX.tutorial", utf8Content: """
            @Tutorials(name: "Technology Z") {
               @Intro(title: "Technology Z") {
                  Intro text.
               }
               
               @Volume(name: "Volume A") {
                  This is a volume.

                  @Chapter(name: "Getting Started") {
                     In this chapter, you'll learn about Tutorial 1. Feel free to add more `TutorialReference`s below.

                     @TutorialReference(tutorial: "doc:Tutorial" )
                  }
               }
            }
            """
        )
        
        let tutorialFile = TextFile(name: "Tutorial.tutorial", utf8Content: """
            @Article(time: 20) {
               @Intro(title: "Basic Augmented Reality App") {
                  This is curated under a Swift page and and ObjC page.
               }
            }
            """
        )
        
        let bundleInfoPlist = InfoPlist(displayName: "TestBundle", identifier: "com.test.example")
        
        let goodBundle = Folder(name: "unit-test.docc", content: [
            tutorialsFile,
            tutorialFile,
            bundleInfoPlist,
        ])
        
        let testDataProvider = try TestFileSystem(folders: [goodBundle, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)
        
        do {
            let action = try ConvertAction(
                documentationBundleURL: goodBundle.absoluteURL,
                outOfProcessResolver: nil,
                analyze: false,
                outputLocation: targetDirectory,
                htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
                emitDigest: false,
                currentPlatforms: nil,
                outputFileManager: testDataProvider,
                temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
            )
            let result = try await action.perform(logHandle: .none)
            
            XCTAssertFalse(
                result.didEncounterError,
                "Unexpected error occurred during conversion of test catalog."
            )
            
            // Verify that the build output folder was successfully created
            let expectedOutput = Folder(name: ".docc-build", content: [
                Folder(name: "data", content: [
                    Folder(name: "tutorials", content: []),
                ]),
            ])
            expectedOutput.assertExist(at: targetDirectory, fileManager: testDataProvider)
        }
    }

    /// Verifies that digest is correctly emitted for API documentation topics
    /// like module pages, symbols, and articles.
    // This test uses ``Digest.Diagnostic`` which is deprecated.
    // Deprecating the test silences the deprecation warning when running the tests. It doesn't skip the test.
    @available(*, deprecated)
    func testMetadataIsWrittenToOutputFolderAPIDocumentation() async throws {
        // Example documentation catalog that contains an image
        let catalog = Folder(name: "unit-test.docc", content: [
            // An asset
            CopyOfFile(original: imageFile, newName: "image.png"),
            
            // An Article
            TextFile(name: "Article.md", utf8Content: """
                # This is an article
                Article abstract.
                
                Discussion content
                
                ![my image](image.png)
                
                ## Article Section
                
                This is another section of the __article__.
                """
            ),

            TextFile(name: "SampleArticle.md", utf8Content: """
                # Sample Article

                @Metadata {
                    @PageKind(sampleCode)
                }

                Sample abstract.

                Discussion content
                """
            ),

            // A module page
            TextFile(name: "TestBed.md", utf8Content: """
                # ``TestBed``
                TestBed abstract.
                
                TestBed discussion __content__.
                ## Topics
                ### Basics
                - <doc:Article>
                """
            ),

            // A symbol doc extensions
            TextFile(name: "A.md", utf8Content: """
                # ``TestBed/A``
                An abstract.
                
                `A` discussion __content__.
                """
            ),

            // A symbol graph
            CopyOfFile(original: Bundle.module.url(forResource: "TopLevelCuration.symbols", withExtension: "json", subdirectory: "Test Resources")!),
            
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
        ])
        
        let testDataProvider = try TestFileSystem(folders: [
            catalog,
            Folder.emptyHTMLTemplateDirectory,
            Folder(name: "path", content: [
                Folder(name: "to", content: [])
            ])
        ])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)

        func contentsOfJSONFile<Result: Decodable>(url: URL) -> Result? {
            guard let data = testDataProvider.contents(atPath: url.path) else {
                return nil
            }
            return try? JSONDecoder().decode(Result.self, from: data)
        }

        let diagnosticsOutputFile = URL(fileURLWithPath: "/path/to/some-custom-diagnostics-file.json")
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: true,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory(),
            diagnosticFilePath: diagnosticsOutputFile
        )
        let (result, context) = try await action.perform(logHandle: .none)

        // Because the page order isn't deterministic, we create the indexing records and linkable entities in the same order as the pages.
        let indexingRecords: [IndexingRecord] = context.knownPages.compactMap { reference in
            switch reference.path {
            case "/documentation/TestBed":
                return IndexingRecord(
                    kind: .symbol,
                    location: .topLevelPage(reference),
                    title: "TestBed",
                    summary: "TestBed abstract.",
                    headings: ["Overview"],
                    rawIndexableTextContent: "TestBed abstract. Overview TestBed discussion content."
                )
            case "/documentation/TestBed/A":
                return IndexingRecord(
                    kind: .symbol,
                    location: .topLevelPage(reference),
                    title: "A",
                    summary: "An abstract.",
                    headings: ["Overview"],
                    rawIndexableTextContent: "An abstract. Overview A discussion content."
                )
            case "/documentation/TestBundle/Article":
                return IndexingRecord(
                    kind: .article,
                    location: .topLevelPage(reference),
                    title: "This is an article",
                    summary: "Article abstract.",
                    headings: ["Overview", "Article Section"],
                    rawIndexableTextContent: "Article abstract. Overview Discussion content  Article Section This is another section of the article."
                )
            case "/documentation/TestBundle/SampleArticle":
                return IndexingRecord(
                    kind: .article,
                    location: .topLevelPage(reference),
                    title: "Sample Article",
                    summary: "Sample abstract.",
                    headings: ["Overview"],
                    rawIndexableTextContent: "Sample abstract. Overview Discussion content"
                )
            default:
                XCTFail("Encountered unexpected page '\(reference)'")
                return nil
            }
        }
        let linkableEntities = context.knownPages.flatMap { (reference: ResolvedTopicReference) -> [LinkDestinationSummary] in
            switch reference.path {
            case "/documentation/TestBed":
                return [
                    LinkDestinationSummary(
                        kind: .module,
                        relativePresentationURL: URL(string: "/documentation/testbed")!,
                        referenceIdentifier: reference.absoluteString,
                        title: "TestBed",
                        language: .swift,
                        abstract: "TestBed abstract.",
                        usr: "TestBed",
                        availableLanguages: [.swift],
                        topicImages: nil,
                        references: nil,
                        redirects: nil
                    ),
                ]
            case "/documentation/TestBed/A":
                return [
                    LinkDestinationSummary(
                        kind: .structure,
                        relativePresentationURL: URL(string: "/documentation/testbed/a")!,
                        referenceIdentifier: reference.absoluteString,
                        title: "A",
                        language: .swift,
                        abstract: "An abstract.",
                        usr: "s:7TestBed1AV",
                        availableLanguages: [.swift],
                        topicImages: nil,
                        references: nil,
                        redirects: nil
                    ),
                ]
            case "/documentation/TestBundle/Article":
                return [
                    LinkDestinationSummary(
                        kind: .article,
                        relativePresentationURL: URL(string: "/documentation/testbundle/article")!,
                        referenceIdentifier: reference.absoluteString,
                        title: "This is an article",
                        language: .swift,
                        abstract: "Article abstract.",
                        availableLanguages: [.swift],
                        topicImages: nil,
                        references: nil,
                        redirects: nil
                    ),
                ]
            case "/documentation/TestBundle/SampleArticle":
                return [
                    LinkDestinationSummary(
                        kind: .sampleCode,
                        relativePresentationURL: URL(string: "/documentation/testbundle/samplearticle")!,
                        referenceIdentifier: reference.absoluteString,
                        title: "Sample Article",
                        language: .swift,
                        abstract: "Sample abstract.",
                        availableLanguages: [.swift],
                        topicImages: nil,
                        references: nil,
                        redirects: nil
                    )
                ]
            default:
                XCTFail("Encountered unexpected page '\(reference)'")
                return []
            }
        }
        let images: [ImageReference] = context.knownPages.flatMap {
            reference -> [ImageReference] in
            switch reference.path {
            case "/documentation/TestBundle/Article":
                return [ImageReference(
                    name: "image.png",
                    altText: "my image",
                    userInterfaceStyle: .light,
                    displayScale: .standard
                )]
            default:
                return []
            }
        }

        // Verify diagnostics
        guard let decodedDiagnosticsFile: DiagnosticFile = contentsOfJSONFile(url: diagnosticsOutputFile) else {
            XCTFail("No diagnostics output file in virtual file system at \(diagnosticsOutputFile.path)")
            return
        }
        XCTAssertTrue(decodedDiagnosticsFile.diagnostics.isEmpty)
        
        // Verify indexing records
        let indexingRecordSort: (IndexingRecord, IndexingRecord) -> Bool = { return $0.title < $1.title }
        guard let resultIndexingRecords: [IndexingRecord] = contentsOfJSONFile(url: result.outputs[0].appendingPathComponent("indexing-records.json")) else {
            XCTFail("Can't find indexing-records.json in output")
            return
        }
        XCTAssertEqual(resultIndexingRecords.sorted(by: indexingRecordSort), indexingRecords.sorted(by: indexingRecordSort))

        // Verify linkable entities
        let linkableEntitiesSort: (LinkDestinationSummary, LinkDestinationSummary) -> Bool = { return $0.referenceURL.absoluteString < $1.referenceURL.absoluteString }
        guard let resultLikableEntities: [LinkDestinationSummary] = contentsOfJSONFile(url: result.outputs[0].appendingPathComponent("linkable-entities.json")) else {
            XCTFail("Can't find linkable-entities.json in output")
            return
        }
        XCTAssertEqual(resultLikableEntities.count, linkableEntities.count)
        for (resultEntity, entity) in zip(resultLikableEntities.sorted(by: linkableEntitiesSort), linkableEntities.sorted(by: linkableEntitiesSort)) {
            XCTAssertEqual(resultEntity, entity)
        }
        
        // Verify images
        guard let resultAssets: Digest.Assets = contentsOfJSONFile(url: result.outputs[0].appendingPathComponent("assets.json")) else {
            XCTFail("Can't find assets.json in output")
            return
        }
        XCTAssertEqual(resultAssets.images.map({ $0.identifier.identifier }).sorted(), images.map({ $0.identifier.identifier }).sorted())
    }

    func testLinkableEntitiesMetadataIncludesOverloads() async throws {
        var featureFlags = FeatureFlags()
        featureFlags.isExperimentalOverloadedSymbolPresentationEnabled = true

        let catalog = try Folder.createFromDisk(
            url: Bundle.module.url(
                forResource: "OverloadedSymbols",
                withExtension: "docc",
                subdirectory: "Test Bundles")!
        )

        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)

        func contentsOfJSONFile<Result: Decodable>(url: URL) -> Result? {
            guard let data = testDataProvider.contents(atPath: url.path) else {
                return nil
            }
            return try? JSONDecoder().decode(Result.self, from: data)
        }

        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: true,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory(),
            featureFlags: featureFlags
        )
        let result = try await action.perform(logHandle: .none)

        guard let resultLikableEntities: [LinkDestinationSummary] = contentsOfJSONFile(url: result.outputs[0].appendingPathComponent("linkable-entities.json")) else {
            XCTFail("Can't find linkable-entities.json in output")
            return
        }

        // Rather than comparing all the linkable entities in the file, pull out one overload group
        XCTAssertTrue(resultLikableEntities.contains(where: { $0.usr == "s:8ShapeKit18OverloadedProtocolP20fourthTestMemberName4testSdSS_tF::OverloadGroup" }))
    }

    func testDownloadMetadataIsWrittenToOutputFolder() async throws {
        let catalog = Folder(name: "unit-test.docc", content: [
            CopyOfFile(original: projectZipFile),
            CopyOfFile(original: imageFile, newName: "referenced-tutorials-image.png"),

            TextFile(name: "MyTechnology.tutorial", utf8Content: """
            @Tutorial(time: 10, projectFiles: project.zip) {
              @Intro(title: "TechologyX") {}

              @Section(title: "Section") {
                @Steps {}
              }

              @Assessments {
                @MultipleChoice {
                  text
                  @Choice(isCorrect: true) {
                    text
                    @Justification(reaction: "reaction text") {}
                  }

                  @Choice(isCorrect: false) {
                    text
                    @Justification(reaction: "reaction text") {}
                  }
                }
              }
            }
            """),

            TextFile(name: "TechnologyX.tutorial", utf8Content: """
            @Tutorials(name: TechnologyX) {
               @Intro(title: "Technology X") {
                  Learn about some stuff in Technology X.
               }

               @Volume(name: "Volume 1") {
                  This volume contains Chapter 1.

                  @Image(source: referenced-tutorials-image.png, alt: "Some alt text")

                  @Chapter(name: "Chapter 1") {
                     In this chapter, you'll learn about Tutorial 1.

                     @Image(source: referenced-tutorials-image.png, alt: "Some alt text")
                     @TutorialReference(tutorial: "doc:MyTechnology")
                  }
               }
            }
            """),

            TextFile(name: "MySample.md", utf8Content: """
            # My Sample

            @Metadata {
                @CallToAction(url: "https://example.com/sample.zip", purpose: download)
            }

            This is a page with a download button.
            """),

            TextFile(name: "TestBundle.md", utf8Content: """
            # ``TestBundle``

            This is a test.

            ## Topics

            ### Pages

            - <doc:TechnologyX>
            - <doc:MySample>
            """),

            // A symbol graph
            CopyOfFile(original: Bundle.module.url(forResource: "TopLevelCuration.symbols", withExtension: "json", subdirectory: "Test Resources")!),

            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
        ])

        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)

        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: true,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
        )
        let result = try await action.perform(logHandle: .none)

        func contentsOfJSONFile<Result: Decodable>(url: URL) -> Result? {
            guard let data = testDataProvider.contents(atPath: url.path) else {
                return nil
            }
            return try? JSONDecoder().decode(Result.self, from: data)
        }

        // Verify downloads
        guard let resultAssets: Digest.Assets = contentsOfJSONFile(url: result.outputs[0].appendingPathComponent("assets.json")) else {
            XCTFail("Can't find assets.json in output")
            return
        }
        XCTAssertEqual(resultAssets.downloads.count, 2)

        XCTAssert(resultAssets.downloads.contains(where: {
            $0.identifier.identifier == "project.zip"
        }))
        XCTAssert(resultAssets.downloads.contains(where: {
            $0.identifier.identifier == "https://example.com/sample.zip"
        }))
    }

    // This test uses ``Digest.Diagnostic`` which is deprecated.
    // Deprecating the test silences the deprecation warning when running the tests. It doesn't skip the test.
    @available(*, deprecated)
    func testMetadataIsWrittenToOutputFolder() async throws {
        // Example documentation catalog that contains an image
        let catalog = Folder(name: "unit-test.docc", content: [
            CopyOfFile(original: imageFile, newName: "referenced-article-image.png"),
            CopyOfFile(original: imageFile, newName: "referenced-tutorials-image.png"),
            CopyOfFile(original: imageFile, newName: "UNreferenced-image.png"),
            
            TextFile(name: "Article.tutorial", utf8Content: """
                @Article(time: 20) {
                   @Intro(title: "Making an Augmented Reality App") {
                      This is an abstract for the intro.
                   }
                   
                   ## Section Name
                   
                   ![full width image](referenced-article-image.png)
                }
                """
            ),
            TextFile(name: "TechnologyX.tutorial", utf8Content: """
                @Tutorials(name: TechnologyX) {
                   @Intro(title: "Technology X") {
                      Learn about some stuff in Technology X.
                   }
                   
                   @Volume(name: "Volume 1") {
                      This volume contains Chapter 1.

                      @Image(source: referenced-tutorials-image.png, alt: "Some alt text")

                      @Chapter(name: "Chapter 1") {
                         In this chapter, you'll learn about Tutorial 1.

                         @Image(source: referenced-tutorials-image.png, alt: "Some alt text")
                         @TutorialReference(tutorial: "doc:Article")
                      }
                   }

                }
                """
            ),
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
        ])

        let testDataProvider = try TestFileSystem(folders: [
            catalog,
            Folder.emptyHTMLTemplateDirectory,
            Folder(name: "path", content: [
                Folder(name: "to", content: [])
            ])
        ])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)

        func contentsOfJSONFile<Result: Decodable>(url: URL) -> Result? {
            guard let data = testDataProvider.contents(atPath: url.path) else {
                return nil
            }
            return try? JSONDecoder().decode(Result.self, from: data)
        }

        let diagnosticsOutputFile = URL(fileURLWithPath: "/path/to/some-custom-diagnostics-file.json")
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: true,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory(),
            diagnosticFilePath: diagnosticsOutputFile
        )
        let (result, context) = try await action.perform(logHandle: .none)
        
        // Because the page order isn't deterministic, we create the indexing records and linkable entities in the same order as the pages.
        let indexingRecords: [IndexingRecord] = context.knownPages.compactMap { reference in
            switch reference.path {
            case "/tutorials/TestBundle/Article":
                return IndexingRecord(
                    kind: .article,
                    location: .topLevelPage(reference),
                    title: "Making an Augmented Reality App",
                    summary: "This is an abstract for the intro.",
                    headings: ["Section Name"],
                    rawIndexableTextContent: "This is an abstract for the intro. Section Name "
                )
            case "/tutorials/TechnologyX":
                return IndexingRecord(
                    kind: .overview,
                    location: .topLevelPage(reference),
                    title: "Technology X",
                    summary: "Learn about some stuff in Technology X.",
                    headings: ["Volume 1"],
                    rawIndexableTextContent: "Learn about some stuff in Technology X. This volume contains Chapter 1."
                )
            case "/": return nil
            default:
                XCTFail("Encountered unexpected page '\(reference)'")
                return nil
            }
        }
        let linkableEntities = context.knownPages.flatMap { (reference: ResolvedTopicReference) -> [LinkDestinationSummary] in
            switch reference.path {
            case "/tutorials/TestBundle/Article":
                return [
                    LinkDestinationSummary(
                        kind: .tutorialArticle,
                        relativePresentationURL: URL(string: "/tutorials/testbundle/article")!,
                        referenceIdentifier: reference.absoluteString,
                        title: "Making an Augmented Reality App",
                        language: .swift,
                        abstract: "This is an abstract for the intro.",
                        availableLanguages: [.swift],
                        topicImages: nil,
                        references: nil,
                        redirects: nil
                    ),
                    LinkDestinationSummary(
                        kind: .onPageLandmark,
                        relativePresentationURL: URL(string: "/tutorials/testbundle/article#Section-Name")!,
                        referenceIdentifier: reference.withFragment("Section-Name").absoluteString,
                        title: "Section Name",
                        language: .swift,
                        abstract: nil,
                        availableLanguages: [.swift],
                        topicImages: nil,
                        references: nil,
                        redirects: nil
                    ),
                ]
            case "/tutorials/TechnologyX":
                return [
                    LinkDestinationSummary(
                        kind: .tutorialTableOfContents,
                        relativePresentationURL: URL(string: "/tutorials/technologyx")!,
                        referenceIdentifier: reference.absoluteString,
                        title: "Technology X",
                        language: .swift,
                        abstract: "Learn about some stuff in Technology X.",
                        availableLanguages: [.swift],
                        topicImages: nil,
                        references: nil,
                        redirects: nil
                    ),
                ]
            default:
                XCTFail("Encountered unexpected page '\(reference)'")
                return []
            }
        }
        let images: [ImageReference] = context.knownPages.flatMap {
            reference -> [ImageReference] in
            switch reference.path {
            case "/tutorials/TestBundle/Article":
                return [ImageReference(
                    name: "referenced-article-image.png",
                    altText: "full width image",
                    userInterfaceStyle: .light,
                    displayScale: .standard
                )]
            case "/tutorials/TechnologyX":
                return [ImageReference(
                    name: "referenced-tutorials-image.png",
                    altText: "Some alt text",
                    userInterfaceStyle: .light,
                    displayScale: .standard
                )]
            default:
                XCTFail("Encountered unexpected page '\(reference)'")
                return []
            }
        }
        
        // Verify diagnostics
        guard let decodedDiagnosticsFile: DiagnosticFile = contentsOfJSONFile(url: diagnosticsOutputFile) else {
            XCTFail("No diagnostics output file in virtual file system at \(diagnosticsOutputFile.path)")
            return
        }
        XCTAssertTrue(decodedDiagnosticsFile.diagnostics.isEmpty)
        
        // Verify indexing records
        let indexingRecordSort: (IndexingRecord, IndexingRecord) -> Bool = { return $0.title < $1.title }
        guard let resultIndexingRecords: [IndexingRecord] = contentsOfJSONFile(url: result.outputs[0].appendingPathComponent("indexing-records.json")) else {
            XCTFail("Can't find indexing-records.json in output")
            return
        }
        XCTAssertEqual(resultIndexingRecords.sorted(by: indexingRecordSort), indexingRecords.sorted(by: indexingRecordSort))
        
        // Verify linkable entities
        let linkableEntitiesSort: (LinkDestinationSummary, LinkDestinationSummary) -> Bool = { return $0.referenceURL.absoluteString < $1.referenceURL.absoluteString }
        guard let resultLikableEntities: [LinkDestinationSummary] = contentsOfJSONFile(url: result.outputs[0].appendingPathComponent("linkable-entities.json")) else {
            XCTFail("Can't find linkable-entities.json in output")
            return
        }
        XCTAssertEqual(resultLikableEntities.sorted(by: linkableEntitiesSort), linkableEntities.sorted(by: linkableEntitiesSort))
        
        // Verify images
        guard let resultAssets: Digest.Assets = contentsOfJSONFile(url: result.outputs[0].appendingPathComponent("assets.json")) else {
            XCTFail("Can't find assets.json in output")
            return
        }
        XCTAssertEqual(resultAssets.images.map({ $0.identifier.identifier }).sorted(), images.map({ $0.identifier.identifier }).sorted())
    }
    
        
    func testMetadataIsOnlyWrittenToOutputFolderWhenEmitDigestFlagIsSet() async throws {
        let catalog = Folder(name: "unit-test.docc", content: [
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
        ])

        // Check that they're all written when `--emit-digest` is set
        do {
            let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
            let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
                .appendingPathComponent("target", isDirectory: true)

            let action = try ConvertAction(
                documentationBundleURL: catalog.absoluteURL,
                outOfProcessResolver: nil,
                analyze: false,
                outputLocation: targetDirectory,
                htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
                emitDigest: true, // emit digest files
                currentPlatforms: nil,
                outputFileManager: testDataProvider,
                temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
            )
            let result = try await action.perform(logHandle: .none)
            
            XCTAssertTrue(testDataProvider.fileExists(atPath: result.outputs[0].appendingPathComponent("assets.json").path))
            XCTAssertTrue(testDataProvider.fileExists(atPath: result.outputs[0].appendingPathComponent("indexing-records.json").path))
            XCTAssertTrue(testDataProvider.fileExists(atPath: result.outputs[0].appendingPathComponent("linkable-entities.json").path))
        }
        
        // Check that they're not written when `--emit-digest` is not set
        do {
            let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
            let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
                .appendingPathComponent("target", isDirectory: true)

            let action = try ConvertAction(
                documentationBundleURL: catalog.absoluteURL,
                outOfProcessResolver: nil,
                analyze: false,
                outputLocation: targetDirectory,
                htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
                emitDigest: false, // don't emit digest files
                currentPlatforms: nil,
                outputFileManager: testDataProvider,
                temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
            )
            let result = try await action.perform(logHandle: .none)
            
            XCTAssertFalse(testDataProvider.fileExists(atPath: result.outputs[0].appendingPathComponent("assets.json").path))
            XCTAssertFalse(testDataProvider.fileExists(atPath: result.outputs[0].appendingPathComponent("indexing-records.json").path))
        }
    }

    func testMetadataIsOnlyWrittenToOutputFolderWhenDocumentationCoverage() async throws {
        // An empty documentation catalog, except for a single symbol graph file containing 8 symbols.
        let catalog = Folder(name: "unit-test.docc", content: [
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
            CopyOfFile(original: symbolGraphFile, newName: "MyKit.symbols.json"),
        ])

        func assertCollectedCoverageCount(
            expectedCoverageInfoCount: Int,
            expectedCoverageFileExist: Bool,
            coverageOptions: DocumentationCoverageOptions,
            file: StaticString = #filePath,
            line: UInt = #line
        ) async throws {
            let fileSystem = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
            let currentDirectory = URL(fileURLWithPath: fileSystem.currentDirectoryPath)
            let targetDirectory = currentDirectory.appendingPathComponent("target", isDirectory: true)
            
            let action = try ConvertAction(
                documentationBundleURL: catalog.absoluteURL,
                outOfProcessResolver: nil,
                analyze: false,
                outputLocation: targetDirectory,
                htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
                emitDigest: false,
                currentPlatforms: nil,
                inputFileManager: fileSystem,
                outputFileManager: fileSystem,
                temporaryDirectory: fileSystem.uniqueTemporaryDirectory(),
                documentationCoverageOptions: coverageOptions
            )
            let result = try await action.perform(logHandle: .none)
            
            let coverageFile = result.outputs[0].appendingPathComponent("documentation-coverage.json")
            XCTAssertEqual(expectedCoverageFileExist, fileSystem.fileExists(atPath: coverageFile.path), file: file, line: line)

            if expectedCoverageFileExist {
                let coverageInfo = try JSONDecoder().decode([CoverageDataEntry].self, from: fileSystem.contents(of: coverageFile))
                XCTAssertEqual(coverageInfo.count, expectedCoverageInfoCount, file: file, line: line)
            }
        }
        
        // Check that they're nothing is written for `.noCoverage`
        try await assertCollectedCoverageCount(expectedCoverageInfoCount: 0, expectedCoverageFileExist: false, coverageOptions: .noCoverage)

        // Check that JSON is written for `.brief`
        try await assertCollectedCoverageCount(expectedCoverageInfoCount: 8, expectedCoverageFileExist: true, coverageOptions: .init(level: .brief))
        
        // Check that JSON is written for `.detailed`
        try await assertCollectedCoverageCount(expectedCoverageInfoCount: 8, expectedCoverageFileExist: true, coverageOptions: .init(level: .detailed))
    }
    
    /// Test context gets the current platforms provided by command line.
    func testRelaysCurrentPlatformsToContext() throws {
        // Empty documentation catalog that's nested inside some other directories.
        let catalog = Folder(name: "nested", content: [
            Folder(name: "folders", content: [
                Folder(name: "unit-test.docc", content: [
                    InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
                ]),
            ])
        ])
        
        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)
        
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: [
                "platform1": PlatformVersion(.init(10, 11, 12), beta: false),
                "platform2": PlatformVersion(.init(11, 12, 13), beta: false),
            ],
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
        )
        
        XCTAssertEqual(action.configuration.externalMetadata.currentPlatforms, [
            "platform1" : PlatformVersion(.init(10, 11, 12), beta: false),
            "platform2" : PlatformVersion(.init(11, 12, 13), beta: false),
        ])
    }
    
    func testBetaInAvailabilityFallbackPlatforms() throws {
        func makeConvertAction(currentPlatforms: [String : PlatformVersion]) throws -> ConvertAction {
            let catalog = Folder(name: "nested", content: [
                Folder(name: "folders", content: [
                    Folder(name: "unit-test.docc", content: [
                        InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
                    ]),
                ])
            ])
            let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
            let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
                .appendingPathComponent("target", isDirectory: true)
            
            return try ConvertAction(
                documentationBundleURL: catalog.absoluteURL,
                outOfProcessResolver: nil,
                analyze: false,
                outputLocation: targetDirectory,
                htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
                emitDigest: false,
                currentPlatforms: currentPlatforms,
                outputFileManager: testDataProvider,
                temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
            )
        }
        
        // The current platforms forward the current platforms as-is without applying fallback logic.
        var action = try makeConvertAction(currentPlatforms: ["iOS": PlatformVersion(.init(10, 0, 0), beta: true)])
        XCTAssertEqual(action.configuration.externalMetadata.currentPlatforms, [
            "iOS" : PlatformVersion(.init(10, 0, 0), beta: true),
        ])
        // Test whether the non-missing platforms don't copy the availability information from the fallback platform.
        action = try makeConvertAction(currentPlatforms: [
            "iOS": PlatformVersion(.init(10, 0, 0), beta: true),
            "Mac Catalyst": PlatformVersion(.init(11, 0, 0), beta: false)
        ])
        XCTAssertEqual(action.configuration.externalMetadata.currentPlatforms, [
            "iOS" : PlatformVersion(.init(10, 0, 0), beta: true),
            "Mac Catalyst" : PlatformVersion(.init(11, 0, 0), beta: false),
        ])
        action = try makeConvertAction(currentPlatforms: [
            "iOS": PlatformVersion(.init(10, 0, 0), beta: true),
            "Mac Catalyst" : PlatformVersion(.init(11, 0, 0), beta: true),
            "iPadOS": PlatformVersion(.init(12, 0, 0), beta: false),
        ])
        XCTAssertEqual(action.configuration.externalMetadata.currentPlatforms, [
            "iOS" : PlatformVersion(.init(10, 0, 0), beta: true),
            "Mac Catalyst" : PlatformVersion(.init(11, 0, 0), beta: true),
            "iPadOS" : PlatformVersion(.init(12, 0, 0), beta: false),
        ])
        // Test whether the non-missing platforms don't copy the availability information from the non-fallback platform.
        action = try makeConvertAction(currentPlatforms: [
            "tvOS": PlatformVersion(.init(13, 0, 0), beta: true)
        ])
        XCTAssertEqual(action.configuration.externalMetadata.currentPlatforms, [
            "tvOS": PlatformVersion(.init(13, 0, 0), beta: true)
        ])
    }
    
    func testResolvedTopicReferencesAreCachedByDefaultWhenConverting() async throws {
        let catalog = Folder(
            name: "unit-test.docc",
            content: [
                InfoPlist(displayName: "TestBundle", identifier: #function),
                CopyOfFile(original: symbolGraphFile),
            ]
        )
        
        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)
        
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: [:],
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
        )
        
        _ = try await action.perform(logHandle: .none)
        
        XCTAssertEqual(ResolvedTopicReference._numberOfCachedReferences(bundleID: #function), 8)
    }

    func testIgnoresAnalyzerHintsByDefault() async throws {
        func runCompiler(analyze: Bool) async throws -> [Diagnostic] {
            // This catalog has both non-analyze and analyze style warnings.
            let testCatalogURL = Bundle.module.url(
                forResource: "LegacyBundle_DoNotUseInNewTests", withExtension: "docc", subdirectory: "Test Bundles")!
            let catalog = try Folder.createFromDisk(url: testCatalogURL)

            let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
            let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
                .appendingPathComponent("target", isDirectory: true)

            let engine = DiagnosticEngine()
            let action = try ConvertAction(
                documentationBundleURL: catalog.absoluteURL,
                outOfProcessResolver: nil,
                analyze: analyze, // Turn on/off the analyzer.
                outputLocation: targetDirectory,
                htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
                emitDigest: false,
                currentPlatforms: nil,
                outputFileManager: testDataProvider,
                temporaryDirectory: testDataProvider.uniqueTemporaryDirectory(),
                diagnosticEngine: engine)
            let result = try await action.perform(logHandle: .none)
            XCTAssertFalse(result.didEncounterError)
            return engine.diagnostics
        }

        let analyzeDiagnostics = try await runCompiler(analyze: true)
        let noAnalyzeDiagnostics = try await runCompiler(analyze: false)
        
        XCTAssertTrue(analyzeDiagnostics.contains { $0.severity == .information })
        XCTAssertFalse(noAnalyzeDiagnostics.contains { $0.severity == .information })

        XCTAssertTrue(analyzeDiagnostics.count > noAnalyzeDiagnostics.count, """
            The number of diagnostics with '--analyze' should be more than without '--analyze' \
            (\(analyzeDiagnostics.count) vs \(noAnalyzeDiagnostics.count))
            """
        )
    }
    
    /// Verify that the conversion of the same input given high concurrency and no concurrency,
    /// and also with and without generating digest produces the same results
    func testConvertTestBundleWithHighConcurrency() async throws {
        let testCatalogURL = Bundle.module.url(
            forResource: "LegacyBundle_DoNotUseInNewTests", withExtension: "docc", subdirectory: "Test Bundles")!
        let catalog = try Folder.createFromDisk(url: testCatalogURL)

        struct TestReferenceResolver: ExternalDocumentationSource {
            func resolve(_ reference: TopicReference) -> TopicReferenceResolutionResult {
                return .success(ResolvedTopicReference(bundleID: "com.example.test", path: reference.url!.path, sourceLanguage: .swift))
            }

            func entity(with reference: ResolvedTopicReference) -> LinkResolver.ExternalEntity {
                fatalError("This test never asks for the external entity.")
            }
        }
        
        func convertTestBundle(batchSize: Int, emitDigest: Bool, targetURL: URL, testDataProvider: any FileManagerProtocol) async throws -> ActionResult {
            // Run the create ConvertAction
            var configuration = DocumentationContext.Configuration()
            configuration.externalDocumentationConfiguration.sources["com.example.test"] = TestReferenceResolver()
            
            let action = try ConvertAction(
                documentationBundleURL: catalog.absoluteURL,
                outOfProcessResolver: nil,
                analyze: false,
                outputLocation: targetURL,
                htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
                emitDigest: emitDigest,
                currentPlatforms: nil,
                outputFileManager: testDataProvider,
                temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
            )
            
            // FIXME: This test has never used different batch sizes. (rdar://137885335)
            // All the way since the initial commit, `DocumentationConverter.convert(outputConsumer:)` has called
            // `Collection.concurrentPerform(batches:block:)` without passing a custom number of `batches`.
            
            return try await action.perform(logHandle: .none)
        }

        for withDigest in [false, true] {
            let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])

            // Set a batch size to a high number to have no concurrency
            let serialOutputURL = URL(string: "/serialOutput")!
            let serialResult = try await convertTestBundle(batchSize: 10_000, emitDigest: withDigest, targetURL: serialOutputURL, testDataProvider: testDataProvider)

            // Set a batch size to 1 to have maximum concurrency (this is bad for performance maximizes our chances of encountering an issue).
            let parallelOutputURL = URL(string: "/parallelOutput")!
            let parallelResult = try await convertTestBundle(batchSize: 1, emitDigest: withDigest, targetURL: parallelOutputURL, testDataProvider: testDataProvider)
            
            // Compare the results
            XCTAssertEqual(
                uniformlyPrintDiagnosticMessages(serialResult.diagnostics),
                uniformlyPrintDiagnosticMessages(parallelResult.diagnostics)
            )
            
            XCTAssertEqual(parallelResult.outputs.count, 1)
            XCTAssertEqual(serialResult.outputs.count, 1)
            
            guard let serialOutput = serialResult.outputs.first, let parallelOutput = parallelResult.outputs.first else {
                XCTFail("Missing output to compare")
                return
            }
            
            let serialContent   = testDataProvider._allFilePaths().filter{ $0.hasPrefix(serialOutput.path) }
            let parallelContent = testDataProvider._allFilePaths().filter{ $0.hasPrefix(parallelOutput.path) }

            XCTAssertFalse(serialContent.isEmpty)
            XCTAssertEqual(serialContent.count, parallelContent.count)
            
            let relativePathsSerialContent = serialContent.map({ $0.replacingOccurrences(of: serialOutput.path, with: "") })
            let relativePathsParallelContent = parallelContent.map({ $0.replacingOccurrences(of: parallelOutput.path, with: "") })

            XCTAssertEqual(relativePathsSerialContent.sorted(), relativePathsParallelContent.sorted())
        }
    }
    
    func testConvertActionProducesDeterministicOutput() async throws {
        let testCatalogURL = try XCTUnwrap(
            Bundle.module.url(
                forResource: "LegacyBundle_DoNotUseInNewTests",
                withExtension: "docc",
                subdirectory: "Test Bundles"
            )
        )
        let catalog = try Folder.createFromDisk(url: testCatalogURL)
        
        func performConvertAction(outputURL: URL, testFileSystem: TestFileSystem) async throws {
            let action = try ConvertAction(
                documentationBundleURL: catalog.absoluteURL,
                outOfProcessResolver: nil,
                analyze: false,
                outputLocation: outputURL,
                htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
                emitDigest: false,
                currentPlatforms: nil,
                inputFileManager: testFileSystem,
                outputFileManager: testFileSystem,
                temporaryDirectory: testFileSystem.uniqueTemporaryDirectory()
            )
            action.diagnosticEngine.consumers.sync { $0.removeAll() } 
            
            _ = try await action.perform(logHandle: .none)
        }
        
        // We'll perform 3 sets of conversions to confirm the output is deterministic
        for _ in 1...3 {
            let testFileSystem = try TestFileSystem(
                folders: [catalog, Folder.emptyHTMLTemplateDirectory]
            )
            
            // Convert the same catalog three times and place the output in
            // separate directories.
            
            try await performConvertAction(
                outputURL: URL(fileURLWithPath: "/1", isDirectory: true),
                testFileSystem: testFileSystem
            )
            try await performConvertAction(
                outputURL: URL(fileURLWithPath: "/2", isDirectory: true),
                testFileSystem: testFileSystem
            )
            
            // Extract and sort the RenderJSON output of each conversion
            
            let firstConversionFiles = testFileSystem._allFilePaths()
                .filter { $0.hasPrefix("/1/data/") }
                .map { String($0.dropFirst("/1".count)) }
                .sorted()
            
            let secondConversionFiles = testFileSystem._allFilePaths()
                .filter { $0.hasPrefix("/2/data/") }
                .map { String($0.dropFirst("/2".count)) }
                .sorted()
            
            // Zip the two sets of sorted files and loop through them, ensuring that
            // each conversion produced the same RenderJSON output.
            
            XCTAssertEqual(firstConversionFiles, secondConversionFiles, "The produced file paths are nondeterministic.")
            
            for (first, second) in zip(firstConversionFiles, secondConversionFiles) {
                let firstString  = testFileSystem.contents(atPath: first).map {  String(data: $0, encoding: .utf8) }
                let secondString = testFileSystem.contents(atPath: second).map { String(data: $0, encoding: .utf8) }
                
                XCTAssertEqual(firstString, secondString, "The contents of '\(first)' is nondeterministic.")
            }
        }
    }
    
    func testConvertActionNavigatorIndexGeneration() async throws {
        // The navigator index needs to test with the real file manager
        let catalogURL = Bundle.module.url(forResource: "LegacyBundle_DoNotUseInNewTests", withExtension: "docc", subdirectory: "Test Bundles")!
        
        let targetURL = try createTemporaryDirectory()
        let templateURL = try createTemporaryDirectory().appendingPathComponent("template")
        try Folder.emptyHTMLTemplateDirectory.write(to: templateURL)
        
        // Convert the documentation and create an index
        
        let action = try ConvertAction(
            documentationBundleURL: catalogURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetURL,
            htmlTemplateDirectory: templateURL,
            emitDigest: false,
            currentPlatforms: nil,
            buildIndex: true,
            temporaryDirectory: createTemporaryDirectory() // Create an index
        )
        _ = try await action.perform(logHandle: .none)
        
        let indexURL = targetURL.appendingPathComponent("index")
        
        let indexFromConvertAction = try NavigatorIndex.readNavigatorIndex(url: indexURL)
        XCTAssertEqual(indexFromConvertAction.count, 37)
        
        indexFromConvertAction.environment?.close()
        try FileManager.default.removeItem(at: indexURL)
        
        // Run just the index command over the built documentation
        
        let indexAction = IndexAction(
            archiveURL: targetURL,
            outputURL: indexURL,
            bundleIdentifier: indexFromConvertAction.bundleIdentifier
        )
        _ = try await indexAction.perform(logHandle: .none)
        
        let indexFromIndexAction = try NavigatorIndex.readNavigatorIndex(url: indexURL)
        XCTAssertEqual(indexFromIndexAction.count, 37)
        
        XCTAssertEqual(
            indexFromConvertAction.navigatorTree.root.dumpTree(),
            indexFromIndexAction.navigatorTree.root.dumpTree()
        )
    }
    
    func testObjectiveCNavigatorIndexGeneration() async throws {
        let catalog = Folder(name: "unit-test-objc.docc", content: [
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
            CopyOfFile(original: objectiveCSymbolGraphFile),
        ])
        
        // The navigator index needs to test with the real File Manager
        let testTemporaryDirectory = try createTemporaryDirectory()
        
        let bundleDirectory = testTemporaryDirectory.appendingPathComponent(
            catalog.name,
            isDirectory: true
        )
        try catalog.write(to: bundleDirectory)
        
        let targetDirectory = testTemporaryDirectory.appendingPathComponent(
            "output",
            isDirectory: true
        )
        
        let action = try ConvertAction(
            documentationBundleURL: bundleDirectory,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: nil,
            emitDigest: false,
            currentPlatforms: nil,
            buildIndex: true,
            temporaryDirectory: createTemporaryDirectory()
        )
        
        _ = try await action.perform(logHandle: .none)
        
        let index = try NavigatorIndex.readNavigatorIndex(url: targetDirectory.appendingPathComponent("index"))
        func assertAllChildrenAreObjectiveC(_ node: NavigatorTree.Node) {
            XCTAssertEqual(
                node.item.languageID,
                InterfaceLanguage.objc.mask,
                """
                Node from Objective-C symbol graph did not have Objective-C language ID: \
                '\(node.item.usrIdentifier ?? node.item.title)'"
                """
            )
            
            for childNode in node.children {
                assertAllChildrenAreObjectiveC(childNode)
            }
        }
        
        XCTAssertEqual(
            index.navigatorTree.root.children.count, 1,
            "The root of the navigator tree unexpectedly contained more than one child."
        )
        
        let firstChild = try XCTUnwrap(index.navigatorTree.root.children.first)
        assertAllChildrenAreObjectiveC(firstChild)
    }
    
    func testMixedLanguageNavigatorIndexGeneration() async throws {
        // The navigator index needs to test with the real File Manager
        let temporaryTestOutputDirectory = try createTemporaryDirectory()
        
        let bundleDirectory = try XCTUnwrap(
            Bundle.module.url(
                forResource: "MixedLanguageFramework",
                withExtension: "docc",
                subdirectory: "Test Bundles"
            ),
            "Unexpectedly failed to find 'MixedLanguageFramework.docc' test catalog."
        )
        
        let action = try ConvertAction(
            documentationBundleURL: bundleDirectory,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: temporaryTestOutputDirectory,
            htmlTemplateDirectory: nil,
            emitDigest: false,
            currentPlatforms: nil,
            buildIndex: true,
            temporaryDirectory: createTemporaryDirectory()
        )
        
        _ = try await action.perform(logHandle: .none)
        
        let index = try NavigatorIndex.readNavigatorIndex(
            url: temporaryTestOutputDirectory.appendingPathComponent("index")
        )
        
        func assertForAllChildren(
            _ node: NavigatorTree.Node,
            assert: (_ node: NavigatorTree.Node) -> ()
        ) {
            assert(node)
            
            for childNode in node.children {
                assertForAllChildren(childNode, assert: assert)
            }
        }
        
        XCTAssertEqual(
            index.navigatorTree.root.children.count, 2,
            "The root of the navigator tree should contain '2' children, one for each language"
        )
        
        let swiftRootNode = try XCTUnwrap(
            index.navigatorTree.root.children.first { node in
                return node.item.languageID == InterfaceLanguage.swift.mask
            },
            "The navigator tree should contain a Swift item at the root."
        )
        
        let objectiveCRootNode = try XCTUnwrap(
            index.navigatorTree.root.children.first { node in
                return node.item.languageID == InterfaceLanguage.objc.mask
            },
            "The navigator tree should contain an Objective-C item at the root."
        )
        
        var swiftNavigatorEntries = [String]()
        assertForAllChildren(swiftRootNode) { node in
            XCTAssertEqual(
                node.item.languageID,
                InterfaceLanguage.swift.mask,
                """
                Node from Swift root node did not have Swift language ID: \
                '\(node.item.usrIdentifier ?? node.item.title)'"
                """
            )
            
            swiftNavigatorEntries.append(node.item.title)
        }
        
        let expectedSwiftNavigatorEntires = [
            "Swift",
            "MixedLanguageFramework",
            "Classes",
            "Bar",
            "Type methods",
            "class func myStringFunction(String) throws -> String",
            "Structures",
            "Foo",
            "Initializers",
            "init(rawValue: UInt)",
            "Type properties",
            "static var first: Foo",
            "static var fourth: Foo",
            "static var second: Foo",
            "static var third: Foo",
            "SwiftOnlyStruct",
            "Instance methods",
            "func tada()",
        ]
        
        XCTAssertEqual(
            swiftNavigatorEntries,
            expectedSwiftNavigatorEntires,
            "Swift navigator contained unexpected content."
        )
        
        var objectiveCNavigatorEntries = [String]()
        assertForAllChildren(objectiveCRootNode) { node in
            XCTAssertEqual(
                node.item.languageID,
                InterfaceLanguage.objc.mask,
                """
                Node from Objective-C symbol graph did not have Objective-C language ID: \
                '\(node.item.usrIdentifier ?? node.item.title)'"
                """
            )
            
            objectiveCNavigatorEntries.append(node.item.title)
        }
        
        let expectedObjectiveNavigatorEntries = [
            "Objective-C",
            "MixedLanguageFramework",
            "Classes",
            "Bar",
            "Type methods",
            "myStringFunction:error: (navigator title)",
            "Custom",
            "Foo",
            "Variables",
            "_MixedLanguageFrameworkVersionNumber",
            "_MixedLanguageFrameworkVersionString",
            "Type aliases",
            "Foo",
            "Enumerations",
            "Foo",
            "Enumeration cases",
            "first",
            "fourth",
            "second",
            "third",
        ]
        
        XCTAssertEqual(
            objectiveCNavigatorEntries,
            expectedObjectiveNavigatorEntries,
            "Objective-C navigator contained unexpected content."
        )
    }
    
    func testDiagnosticLevel() async throws {
        let catalog = Folder(name: "unit-test.docc", content: [
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
            CopyOfFile(original: symbolGraphFile, newName: "MyKit.symbols.json"),
            TextFile(name: "Article.md", utf8Content: """
            Bad title

            This article has a malformed title and can't be analyzed, so it
            produces one warning.
            """),
        ])

        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)

        let engine = DiagnosticEngine()
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory(),
            diagnosticLevel: "error",
            diagnosticEngine: engine
        )
        let result = try await action.perform(logHandle: .none)

        XCTAssertEqual(engine.diagnostics.count, 0, "\(ConvertAction.self) didn't filter out diagnostics at-or-above the 'error' level.")
        XCTAssertFalse(result.didEncounterError, "The issues with this test catalog are not severe enough to fail the build.")
    }

    func testDiagnosticLevelIgnoredWhenAnalyzeIsPresent() async throws {
        let catalog = Folder(name: "unit-test.docc", content: [
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
            CopyOfFile(original: symbolGraphFile, newName: "MyKit.symbols.json"),
            TextFile(name: "Article.md", utf8Content: """
            Bad title

            This article has a malformed title and can't be analyzed, so it
            produces one warning.
            """),
        ])

        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)

        let engine = DiagnosticEngine()
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: true,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory(),
            diagnosticLevel: "error",
            diagnosticEngine: engine
        )
        let result = try await action.perform(logHandle: .none)

        XCTAssertEqual(engine.diagnostics.count, 1, "\(ConvertAction.self) shouldn't filter out diagnostics when the '--analyze' flag is passed")
        XCTAssertEqual(engine.diagnostics.map { $0.identifier }, ["org.swift.docc.Article.Title.NotFound"])
        XCTAssertFalse(result.didEncounterError, "The issues with this test catalog are not severe enough to fail the build.")
        XCTAssert(engine.diagnostics.contains(where: { $0.severity == .warning }))
    }

    func testDoesNotIncludeDiagnosticsInThrownError() async throws {
        let catalog = Folder(name: "unit-test.docc", content: [
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
            CopyOfFile(original: symbolGraphFile, newName: "MyKit.symbols.json"),
            TextFile(name: "Article.md", utf8Content: """
            Bad title

            This article has a malformed title and can't be analyzed, so it
            produces one warning.
            """),
        ])

        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)

        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: true,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory(),
            diagnosticLevel: "error"
        )
        try await action.performAndHandleResult(logHandle: .none)
    }
    
    func testWritesDiagnosticFileWhenThrowingError() async throws {
        let catalog = Folder(name: "unit-test.docc", content: [
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
            CopyOfFile(original: symbolGraphFile, newName: "MyKit.symbols.json"),
            TextFile(name: "Article.md", utf8Content: """
            Bad title

            This article has a malformed title and can't be analyzed, so it
            produces one warning.
            """),
        ])

        let testDataProvider = try TestFileSystem(folders: [
            catalog,
            Folder.emptyHTMLTemplateDirectory,
            Folder(name: "path", content: [
                Folder(name: "to", content: [])
            ])
        ])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)

        let diagnosticOutputFile = URL(fileURLWithPath: "/path/to/some-custom-diagnostics-file.json")
        
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: true,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory(),
            diagnosticLevel: "error",
            diagnosticFilePath: diagnosticOutputFile
        )
        
        XCTAssertFalse(testDataProvider.fileExists(atPath: diagnosticOutputFile.path), "Diagnostic file doesn't exist before")
        try await action.performAndHandleResult(logHandle: .none)
        XCTAssertTrue(testDataProvider.fileExists(atPath: diagnosticOutputFile.path), "Diagnostic file exist after")
    }

    func testConvertInheritDocsOption() throws {
        let catalog = Folder(name: "unit-test.docc", content: [])
        
        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)
        
        // Verify setting the flag explicitly
        for flag in [false, true] {
            let action = try ConvertAction(
                documentationBundleURL: catalog.absoluteURL,
                outOfProcessResolver: nil,
                analyze: false,
                outputLocation: targetDirectory,
                htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
                emitDigest: false,
                currentPlatforms: nil,
                outputFileManager: testDataProvider,
                temporaryDirectory: testDataProvider.uniqueTemporaryDirectory(),
                inheritDocs: flag
            )

            XCTAssertEqual(action.configuration.externalMetadata.inheritDocs, flag)
        }
        
        // Verify implicit value
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
        )
        XCTAssertEqual(action.configuration.externalMetadata.inheritDocs, false)
    }
    
    func testRenderIndexJSONGeneration() async throws {
        let catalog = Folder(name: "unit-test.docc", content: [
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
            CopyOfFile(original: symbolGraphFile, newName: "MyKit.symbols.json"),
        ])

        let temporaryDirectory = try createTemporaryDirectory()
        let catalogURL = try catalog.write(inside: temporaryDirectory)
        
        let targetDirectory = temporaryDirectory.appendingPathComponent("target", isDirectory: true)
        
        let action = try ConvertAction(
            documentationBundleURL: catalogURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: nil,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: FileManager.default,
            temporaryDirectory: createTemporaryDirectory()
        )
        
        try await action.performAndHandleResult(logHandle: .none)
        let indexDirectory = targetDirectory.appendingPathComponent("index", isDirectory: true)
        let renderIndexJSON = indexDirectory.appendingPathComponent("index.json", isDirectory: false)
        
        try await action.performAndHandleResult(logHandle: .none)
        XCTAssertTrue(FileManager.default.directoryExists(atPath: indexDirectory.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: renderIndexJSON.path))
        try XCTAssertEqual(FileManager.default.contentsOfDirectory(at: indexDirectory, includingPropertiesForKeys: nil).count, 1)
    }
    
    /// Verifies that a metadata.json file is created in the output folder with additional metadata.
    func testCreatesBuildMetadataFileForBundleWithInfoPlistValues() async throws {
        let catalog = Folder(
            name: "unit-test.docc",
            content: [InfoPlist(displayName: "TestBundle", identifier: "com.test.example")]
        )
        
        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)
        
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory()
        )
        let result = try await action.perform(logHandle: .none)
        
        let expectedOutput = Folder(name: ".docc-build", content: [
            JSONFile(
                name: "metadata.json",
                content: BuildMetadata(bundleDisplayName: "TestBundle", bundleID: "com.test.example")
            ),
        ])
        
        expectedOutput.assertExist(at: result.outputs[0], fileManager: testDataProvider)
    }
    
    // Tests that the default behavior of `docc convert` on the command-line does not throw an error
    // when processing a DocC catalog that does not actually produce documentation. (r91790147)
    func testConvertDocCCatalogThatProducesNoDocumentationDoesNotThrowError() async throws {
        let emptyCatalog = Folder(
            name: "unit-test.docc",
            content: [InfoPlist(displayName: "TestBundle", identifier: "com.test.example")]
        )
        
        let temporaryDirectory = try createTemporaryDirectory()
        let outputDirectory = temporaryDirectory.appendingPathComponent("output", isDirectory: true)
        let doccCatalogDirectory = try emptyCatalog.write(inside: temporaryDirectory)
        let template = Folder(name: "template") {
            TextFile(name: "index.html", utf8Content: """
            <html>
              <head>
                <meta charset="utf-8" />
                <script>var baseUrl = "/"</script>
                <title>Documentation</title>
              </head>
              <body>
                <noscript>
                  <p>Some existing information inside the no script tag</p>
                </noscript>
                <div id="app"></div>
              </body>
            </html>
            """)
        }
        let htmlTemplateDirectory = try template.write(inside: temporaryDirectory)
        
        SetEnvironmentVariable(TemplateOption.environmentVariableKey, htmlTemplateDirectory.path)
        defer {
            UnsetEnvironmentVariable(TemplateOption.environmentVariableKey)
        }
        
        let convertCommand = try Docc.Convert.parse(
            [
                doccCatalogDirectory.path,
                "--output-path", outputDirectory.path,
            ]
        )
        
        let action = try ConvertAction(fromConvertCommand: convertCommand)
        _ = try await action.perform(logHandle: .none)
    }
    
    func emitEmptySymbolGraph(moduleName: String, destination: URL) throws {
        let symbolGraph = SymbolGraph(
            metadata: .init(
                formatVersion: .init(major: 0, minor: 0, patch: 1),
                generator: "unit-test"
            ),
            module: .init(
                name: moduleName,
                platform: .init()
            ),
            symbols: [],
            relationships: []
        )
        
        // Create a unique subfolder to place the symbol graph in
        // in case we're emitting multiple symbol graphs with the same filename.
        let uniqueSubfolder = destination.appendingPathComponent(
            ProcessInfo.processInfo.globallyUniqueString
        )
        try FileManager.default.createDirectory(
            at: uniqueSubfolder,
            withIntermediateDirectories: false
        )
        
        try JSONEncoder().encode(symbolGraph).write(
            to: uniqueSubfolder
                .appendingPathComponent(moduleName, isDirectory: false)
                .appendingPathExtension("symbols.json")
        )
    }

    // Tests that when `docc convert` is given input that produces multiple pages at the same path
    // on disk it does not throw an error when attempting to transform it for static hosting. (94311195)
    func testConvertDocCCatalogThatProducesMultipleDocumentationPagesAtTheSamePathDoesNotThrowError() async throws {
        let temporaryDirectory = try createTemporaryDirectory()
        
        let catalogURL = try Folder(
            name: "unit-test.docc",
            content: [
                InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
            ]
        ).write(inside: temporaryDirectory)
        try emitEmptySymbolGraph(moduleName: "docc", destination: catalogURL)
        try emitEmptySymbolGraph(moduleName: "DocC", destination: catalogURL)
        
        let htmlTemplateDirectory = try Folder.emptyHTMLTemplateDirectory.write(
            inside: temporaryDirectory
        )
        
        let targetDirectory = temporaryDirectory.appendingPathComponent("target.doccarchive", isDirectory: true)
        
        let action = try ConvertAction(
            documentationBundleURL: catalogURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: htmlTemplateDirectory,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: FileManager.default,
            temporaryDirectory: createTemporaryDirectory(),
            transformForStaticHostingOptions: .withoutContent
        )
        
        try await action.performAndHandleResult(logHandle: .none)
    }
    func testConvertWithCustomTemplates() async throws {
        let info = InfoPlist(displayName: "TestConvertWithCustomTemplates", identifier: "com.test.example")
        let index = TextFile(name: "index.html", utf8Content: """
        <!DOCTYPE html>
        <html lang="en">
            <head>
                <title>Test</title>
            </head>
            <body data-color-scheme="auto"><p>hello</p></body>
        </html>
        """)
        let template = Folder(name: "template", content: [index])
        let header = TextFile(name: "header.html", utf8Content: """
        <style>
            header { background-color: rebeccapurple; }
        </style>
        <header>custom header</header>
        """)
        let footer = TextFile(name: "footer.html", utf8Content: """
        <style>
            footer { background-color: #fff; }
        </style>
        <footer>custom footer</footer>
        """)
        let catalog = Folder(name: "TestConvertWithCustomTemplates.docc", content: [
            info,
            header,
            footer,
        ])

        let tempURL = try createTemporaryDirectory()
        let targetURL = tempURL.appendingPathComponent("target", isDirectory: true)

        let bundleURL = try catalog.write(inside: tempURL)
        let templateURL = try template.write(inside: tempURL)

        let action = try ConvertAction(
            documentationBundleURL: bundleURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetURL,
            htmlTemplateDirectory: templateURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: FileManager.default,
            temporaryDirectory: createTemporaryDirectory(),
            experimentalEnableCustomTemplates: true
        )
        let result = try await action.perform(logHandle: .none)

        // The custom template contents should be wrapped in <template> tags and
        // prepended to the <body>
        let expectedIndex = TextFile(name: "index.html", utf8Content: """
        <!DOCTYPE html>
        <html lang="en">
            <head>
                <title>Test</title>
            </head>
            <body data-color-scheme="auto"><template id="custom-footer">\(footer.utf8Content)</template><template id="custom-header">\(header.utf8Content)</template><p>hello</p></body>
        </html>
        """)
        let expectedOutput = Folder(name: ".docc-build", content: [expectedIndex])
        expectedOutput.assertExist(at: result.outputs[0], fileManager: FileManager.default)
    }

    // Tests that custom templates are injected into the extra index.html files generated for static hosting.
    func testConvertWithCustomTemplatesForStaticHosting() async throws {
        let info = InfoPlist(displayName: "TestConvertWithCustomTemplatesForStaticHosting", identifier: "com.test.example")
        let index = TextFile(name: "index.html", utf8Content: """
        <!DOCTYPE html>
        <html lang="en">
            <head>
                <title>Test</title>
            </head>
            <body data-color-scheme="auto"><p>test for custom templates in static hosting</p></body>
        </html>
        """)
        let template = Folder(name: "template", content: [index])
        let header = TextFile(name: "header.html", utf8Content: """
        <header>custom text for header</header>
        """)
        let footer = TextFile(name: "footer.html", utf8Content: """
        <footer>custom text for footer</footer>
        """)

        // Adding this page will generate a file named:
        // /documentation/testconvertwithcustomtemplatesforstatichosting/index.html
        // ...which should have the custom header/footer if they're propagated correctly.
        let technologyPage = TextFile(name: "TestConvertWithCustomTemplatesForStaticHosting.md", utf8Content: """
        # TestConvertWithCustomTemplatesForStaticHosting

        @Metadata {
            @TechnologyRoot
        }

        An abstract.

        ## Overview

        Text for a paragraph.
        """)
        let catalog = Folder(name: "TestConvertWithCustomTemplatesForStaticHosting.docc", content: [
            info,
            header,
            footer,
            technologyPage
        ])

        let tempURL = try createTemporaryDirectory()
        let targetURL = tempURL.appendingPathComponent("target", isDirectory: true)

        let bundleURL = try catalog.write(inside: tempURL)
        let templateURL = try template.write(inside: tempURL)

        let action = try ConvertAction(
            documentationBundleURL: bundleURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetURL,
            htmlTemplateDirectory: templateURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: FileManager.default,
            temporaryDirectory: createTemporaryDirectory(),
            experimentalEnableCustomTemplates: true,
            transformForStaticHostingOptions: .withoutContent
        )
        let result = try await action.perform(logHandle: .none)

        // The custom template contents should be wrapped in <template> tags and
        // prepended to the <body>
        let expectedIndex = TextFile(name: "index.html", utf8Content: """
        <!DOCTYPE html>
        <html lang="en">
            <head>
                <title>Test</title>
            </head>
            <body data-color-scheme="auto"><template id="custom-footer">\(footer.utf8Content)</template><template id="custom-header">\(header.utf8Content)</template><p>test for custom templates in static hosting</p></body>
        </html>
        """)
        
        let expectedTechnologyFolder = Folder(name: "TestConvertWithCustomTemplatesForStaticHosting".lowercased(), content: [expectedIndex])
        let expectedDocsFolder = Folder(name: "documentation", content: [expectedTechnologyFolder])
        let expectedOutput = Folder(name: ".docc-build", content: [expectedDocsFolder])
        expectedOutput.assertExist(at: result.outputs[0], fileManager: FileManager.default)
    }

    func testConvertWithThemeSettings() async throws {
        let info = InfoPlist(displayName: "TestConvertWithThemeSettings", identifier: "com.test.example")
        let index = TextFile(name: "index.html", utf8Content: """
        <!DOCTYPE html>
        <html lang="en">
            <head>
                <title>Test</title>
            </head>
            <body data-color-scheme="auto"><p>hello</p></body>
        </html>
        """)
        let themeSettings = TextFile(name: "theme-settings.json", utf8Content: """
        {
          "meta": {},
          "theme": {
            "colors": {
              "text": "#ff0000"
            }
          },
          "features": {}
        }
        """)
        let template = Folder(name: "template", content: [index])
        let catalog = Folder(name: "TestConvertWithThemeSettings.docc", content: [
            info,
            themeSettings,
        ])

        let tempURL = try createTemporaryDirectory()
        let targetURL = tempURL.appendingPathComponent("target", isDirectory: true)

        let bundleURL = try catalog.write(inside: tempURL)
        let templateURL = try template.write(inside: tempURL)

        let action = try ConvertAction(
            documentationBundleURL: bundleURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetURL,
            htmlTemplateDirectory: templateURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: FileManager.default,
            temporaryDirectory: createTemporaryDirectory(),
            experimentalEnableCustomTemplates: true
        )
        let result = try await action.perform(logHandle: .none)

        let expectedOutput = Folder(name: ".docc-build", content: [
            index,
            themeSettings,
        ])
        expectedOutput.assertExist(at: result.outputs[0], fileManager: FileManager.default)
    }

    func testConvertWithCustomScripts() async throws {
        let (outputURL, customScriptsEntryPoint, importableScript) = try await convertCatalogWithCustomScripts(named: "TestConvertWithCustomScripts", enableCustomScripts: true)

        // The catalog's `custom.js` overrides the template's empty one, and the catalog's other
        // JavaScript files are copied alongside it so `custom.js` can import them.
        let expectedOutput = Folder(name: ".docc-build", content: [
            Folder(name: "custom-scripts", content: [customScriptsEntryPoint, importableScript]),
        ])
        expectedOutput.assertExist(at: outputURL, fileManager: FileManager.default)
    }

    func testConvertWithCustomScriptsDisabled() async throws {
        let (outputURL, _, importableScript) = try await convertCatalogWithCustomScripts(named: "TestConvertWithCustomScriptsDisabled", enableCustomScripts: false)

        // Only the template's empty script is in the output.
        let expectedOutput = Folder(name: ".docc-build", content: [
            Folder(name: "custom-scripts", content: [Self.emptyTemplateScript]),
        ])
        expectedOutput.assertExist(at: outputURL, fileManager: FileManager.default)
        XCTAssertFalse(FileManager.default.fileExists(atPath: outputURL.appendingPathComponent("custom-scripts/\(importableScript.name)").path))
    }

    func testConvertWithoutCustomScriptsEntryPointDoesNotCopyJavaScriptFiles() async throws {
        let (outputURL, _, importableScript) = try await convertCatalogWithCustomScripts(named: "TestConvertWithoutCustomScriptsEntryPoint", enableCustomScripts: true, includeCustomScriptsEntryPoint: false)

        let expectedOutput = Folder(name: ".docc-build", content: [
            Folder(name: "custom-scripts", content: [Self.emptyTemplateScript]),
        ])
        expectedOutput.assertExist(at: outputURL, fileManager: FileManager.default)
        XCTAssertFalse(FileManager.default.fileExists(atPath: outputURL.appendingPathComponent("custom-scripts/\(importableScript.name)").path))
    }

    func testConvertWithCustomScriptsEntryPointInSubdirectory() async throws {
        let (outputURL, customScriptsEntryPoint, importableScript) = try await convertCatalogWithCustomScripts(named: "TestConvertWithCustomScriptsEntryPointInSubdirectory", enableCustomScripts: true, customScriptsEntryPointFolder: "Custom Scripts")

        let expectedOutput = Folder(name: ".docc-build", content: [
            Folder(name: "custom-scripts", content: [customScriptsEntryPoint, importableScript]),
        ])
        expectedOutput.assertExist(at: outputURL, fileManager: FileManager.default)
    }

    func testConvertWithCustomScriptsWarnsAboutDuplicateJavaScriptFileNames() async throws {
        let engine = DiagnosticEngine()
        let duplicateScript = TextFile(name: "helper.js", utf8Content: "console.log('Duplicate');")
        _ = try await convertCatalogWithCustomScripts(
            named: "TestConvertWithDuplicateJavaScriptFileNames",
            enableCustomScripts: true,
            additionalCatalogContent: [Folder(name: "Other", content: [duplicateScript])],
            diagnosticEngine: engine
        )

        let diagnostics = engine.diagnostics.filter { $0.identifier == "org.swift.docc.DuplicateJavaScriptFileName" }
        XCTAssertEqual(diagnostics.count, 1)
        XCTAssertEqual(diagnostics.first?.severity, .warning)
        XCTAssertEqual(diagnostics.first?.summary.contains("'helper.js'"), true)
        XCTAssertEqual(diagnostics.first?.source?.pathComponents.suffix(2), ["Scripts", "helper.js"])
        XCTAssertEqual(diagnostics.first?.notes.map { Array($0.source.pathComponents.suffix(2)) }, [["Other", "helper.js"]])
    }

    func testConvertWithCustomScriptsDisabledDoesNotWarnAboutDuplicateJavaScriptFileNames() async throws {
        let engine = DiagnosticEngine()
        _ = try await convertCatalogWithCustomScripts(
            named: "TestConvertWithDuplicateJavaScriptFileNamesDisabled",
            enableCustomScripts: false,
            additionalCatalogContent: [Folder(name: "Other", content: [TextFile(name: "helper.js", utf8Content: "")])],
            diagnosticEngine: engine
        )

        XCTAssertFalse(engine.diagnostics.contains { $0.identifier == "org.swift.docc.DuplicateJavaScriptFileName" })
    }

    func testConvertWithMultipleCustomScriptsEntryPointsIsAnError() async throws {
        let engine = DiagnosticEngine()
        let (outputURL, _, _) = try await convertCatalogWithCustomScripts(
            named: "TestConvertWithMultipleCustomScriptsEntryPoints",
            enableCustomScripts: true,
            additionalCatalogContent: [Folder(name: "Other", content: [TextFile(name: "custom.js", utf8Content: "")])],
            diagnosticEngine: engine
        )

        let diagnostics = engine.diagnostics.filter { $0.identifier == "org.swift.docc.MultipleCustomScriptsEntryPoints" }
        XCTAssertEqual(diagnostics.count, 1)
        XCTAssertEqual(diagnostics.first?.severity, .error)
        XCTAssertEqual(diagnostics.first?.notes.map { Array($0.source.pathComponents.suffix(2)) }, [
            ["Other", "custom.js"],
            ["TestConvertWithMultipleCustomScriptsEntryPoints.docc", "custom.js"],
        ])
        // The error covers the duplicate `custom.js` files, so there's no warning about their name.
        XCTAssertFalse(engine.diagnostics.contains { $0.identifier == "org.swift.docc.DuplicateJavaScriptFileName" })
        // DocC doesn't write the documentation archive when there's an error.
        XCTAssertFalse(FileManager.default.fileExists(atPath: outputURL.path))
    }

    func testConvertWithCustomScriptsDisabledAllowsMultipleCustomScriptsEntryPoints() async throws {
        let engine = DiagnosticEngine()
        _ = try await convertCatalogWithCustomScripts(
            named: "TestConvertWithMultipleCustomScriptsEntryPointsDisabled",
            enableCustomScripts: false,
            additionalCatalogContent: [Folder(name: "Other", content: [TextFile(name: "custom.js", utf8Content: "")])],
            diagnosticEngine: engine
        )

        XCTAssertFalse(engine.diagnostics.contains { $0.identifier == "org.swift.docc.MultipleCustomScriptsEntryPoints" })
    }

    private static let emptyTemplateScript = TextFile(name: "custom.js", utf8Content: "")

    private func convertCatalogWithCustomScripts(
        named name: String,
        enableCustomScripts: Bool,
        includeCustomScriptsEntryPoint: Bool = true,
        customScriptsEntryPointFolder: String? = nil,
        additionalCatalogContent: [any File] = [],
        diagnosticEngine: DiagnosticEngine = DiagnosticEngine()
    ) async throws -> (outputURL: URL, customScriptsEntryPoint: TextFile, importableScript: TextFile) {
        let info = InfoPlist(displayName: name, identifier: "com.test.example")
        let index = TextFile(name: "index.html", utf8Content: """
        <!DOCTYPE html>
        <html lang="en">
            <head>
                <title>Test</title>
            </head>
            <body data-color-scheme="auto"><p>hello</p></body>
        </html>
        """)
        let customScriptsEntryPoint = TextFile(name: "custom.js", utf8Content: """
        import './helper.js';
        console.log('Hello, world!');
        """)
        let importableScript = TextFile(name: "helper.js", utf8Content: "console.log('Imported');")
        // Like the renderer template, this template contains an empty `custom.js` file.
        let template = Folder(name: "template", content: [
            index,
            Folder(name: "custom-scripts", content: [Self.emptyTemplateScript]),
        ])
        let catalog = Folder(name: "\(name).docc", content: [
            info,
            Folder(name: "Scripts", content: [importableScript]),
        ] + additionalCatalogContent + (includeCustomScriptsEntryPoint ? [customScriptsEntryPointFolder.map { Folder(name: $0, content: [customScriptsEntryPoint]) } ?? customScriptsEntryPoint] : []))

        let tempURL = try createTemporaryDirectory()
        let targetURL = tempURL.appendingPathComponent("target", isDirectory: true)

        let bundleURL = try catalog.write(inside: tempURL)
        let templateURL = try template.write(inside: tempURL)

        let action = try ConvertAction(
            documentationBundleURL: bundleURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetURL,
            htmlTemplateDirectory: templateURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: FileManager.default,
            temporaryDirectory: createTemporaryDirectory(),
            diagnosticEngine: diagnosticEngine,
            enableCustomScripts: enableCustomScripts
        )
        let result = try await action.perform(logHandle: .none)
        return (try XCTUnwrap(result.outputs.first), customScriptsEntryPoint, importableScript)
    }
    
    func testTreatWarningsAsErrors() async throws {
        let catalog = Folder(name: "unit-test.docc", content: [
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
            CopyOfFile(original: symbolGraphFile, newName: "MyKit.symbols.json"),
            TextFile(name: "Article.md", utf8Content: """
            Bad title

            This article has a malformed title and can't be analyzed, so it
            produces one warning.
            """),
        ])

        let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath)
            .appendingPathComponent("target", isDirectory: true)

        // Test DiagnosticEngine with "treatWarningsAsErrors" set to false
        do {
            let engine = DiagnosticEngine(treatWarningsAsErrors: false)
            let action = try ConvertAction(
                documentationBundleURL: catalog.absoluteURL,
                outOfProcessResolver: nil,
                analyze: true,
                outputLocation: targetDirectory,
                htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
                emitDigest: false,
                currentPlatforms: nil,
                outputFileManager: testDataProvider,
                temporaryDirectory: testDataProvider.uniqueTemporaryDirectory(),
                diagnosticEngine: engine
            )
            let result = try await action.perform(logHandle: .none)
            XCTAssertEqual(engine.diagnostics.count, 1)
            XCTAssertTrue(engine.diagnostics.contains(where: { $0.severity == .warning }))
            XCTAssertFalse(result.didEncounterError)
        }
        
        // Test DiagnosticEngine with "treatWarningsAsErrors" set to true
        do {
            let engine = DiagnosticEngine(treatWarningsAsErrors: true)
            let action = try ConvertAction(
                documentationBundleURL: catalog.absoluteURL,
                outOfProcessResolver: nil,
                analyze: true,
                outputLocation: targetDirectory,
                htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
                emitDigest: false,
                currentPlatforms: nil,
                outputFileManager: testDataProvider,
                temporaryDirectory: testDataProvider.uniqueTemporaryDirectory(),
                diagnosticEngine: engine
            )
            let result = try await action.perform(logHandle: .none)
            XCTAssertEqual(engine.diagnostics.count, 1)
            XCTAssertTrue(result.didEncounterError)
        }
        
        do {
            let action = try ConvertAction(
                documentationBundleURL: catalog.absoluteURL,
                outOfProcessResolver: nil,
                analyze: true,
                outputLocation: targetDirectory,
                htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
                emitDigest: false,
                currentPlatforms: nil,
                outputFileManager: testDataProvider,
                temporaryDirectory: testDataProvider.uniqueTemporaryDirectory(),
                diagnosticEngine: nil,
                treatWarningsAsErrors: true
            )
            let result = try await action.perform(logHandle: .none)
            XCTAssertTrue(result.didEncounterError)
        }

    }

    func testConvertWithoutBundleDerivesDisplayNameAndIdentifierFromSingleModuleSymbolGraph() async throws {
        let myKitSymbolGraph = Bundle.module.url(forResource: "LegacyBundle_DoNotUseInNewTests", withExtension: "docc", subdirectory: "Test Bundles")!
            .appendingPathComponent("mykit-iOS.symbols.json")
        
        XCTAssert(FileManager.default.fileExists(atPath: myKitSymbolGraph.path))
        let symbolGraphFiles = Folder(name: "Not-a-doc-bundle", content: [
            CopyOfFile(original: myKitSymbolGraph, newName: "MyKit.symbols.json"),
        ])
        
        let outputLocation = Folder(name: "output", content: [])
        
        let testDataProvider = try TestFileSystem(folders: [Folder.emptyHTMLTemplateDirectory, symbolGraphFiles, outputLocation])
        
        let action = try ConvertAction(
            documentationBundleURL: nil,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: outputLocation.absoluteURL,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory(),
            catalogDiscoveryOptions: CatalogDiscoveryOptions(
                additionalSymbolGraphFiles: [URL(fileURLWithPath: "/Not-a-doc-bundle/MyKit.symbols.json")]
            )
        )
        let (_, context) = try await action.perform(logHandle: .none)

        let catalog = try XCTUnwrap(context.inputs, "Should have registered the generated test inputs.")
        XCTAssertEqual(catalog.displayName, "MyKit")
        XCTAssertEqual(catalog.id, "MyKit")
    }
    
    func testConvertWithoutBundleErrorsForMultipleModulesSymbolGraph() async throws {
        let testBundle = Bundle.module.url(forResource: "LegacyBundle_DoNotUseInNewTests", withExtension: "docc", subdirectory: "Test Bundles")!
        let myKitSymbolGraph = testBundle
            .appendingPathComponent("mykit-iOS.symbols.json")
        let sideKitSymbolGraph = testBundle
            .appendingPathComponent("sidekit.symbols.json")
        
        XCTAssert(FileManager.default.fileExists(atPath: myKitSymbolGraph.path))
        XCTAssert(FileManager.default.fileExists(atPath: sideKitSymbolGraph.path))
        let symbolGraphFiles = Folder(name: "Not-a-doc-bundle", content: [
            CopyOfFile(original: myKitSymbolGraph, newName: "MyKit.symbols.json"),
            CopyOfFile(original: sideKitSymbolGraph, newName: "SideKit.symbols.json")
        ])
        
        let outputLocation = Folder(name: "output", content: [])
        
        let fileSystem = try TestFileSystem(
            folders: [Folder.emptyHTMLTemplateDirectory, symbolGraphFiles, outputLocation]
        )
        do {
            let action = try ConvertAction(
                documentationBundleURL: nil,
                outOfProcessResolver: nil,
                analyze: false,
                outputLocation: outputLocation.absoluteURL,
                htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
                emitDigest: false,
                currentPlatforms: nil,
                inputFileManager: fileSystem,
                outputFileManager: fileSystem,
                temporaryDirectory: fileSystem.uniqueTemporaryDirectory(),
                catalogDiscoveryOptions: CatalogDiscoveryOptions(
                    infoPlistFallbacks: ["CFBundleIdentifier": "com.example.test"],
                    additionalSymbolGraphFiles: [
                        URL(fileURLWithPath: "/Not-a-doc-bundle/MyKit.symbols.json"),
                        URL(fileURLWithPath: "/Not-a-doc-bundle/SideKit.symbols.json")
                    ]
                )
            )
            _ = try await action.perform(logHandle: .none)
            XCTFail("The action didn't raise an error")
        } catch {
            XCTAssertEqual(error.localizedDescription, """
            The information provided as command line arguments isn't enough to generate documentation.

            Missing value for 'CFBundleDisplayName'.
            Use the '--fallback-display-name' argument or add 'CFBundleDisplayName' to the catalog's Info.plist.
            """)
        }
    }
    
    func testConvertWithBundleDerivesDisplayNameFromBundle() async throws {
        let emptyCatalog = try createTemporaryDirectory(named: "Something.docc")
        let outputLocation = try createTemporaryDirectory(named: "output")

        var infoPlistFallbacks = [String: Any]()
        infoPlistFallbacks["CFBundleIdentifier"] = "com.example.test"

        let action = try ConvertAction(
            documentationBundleURL: emptyCatalog,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: outputLocation.absoluteURL,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.write(inside: createTemporaryDirectory(named: "template")),
            emitDigest: false,
            currentPlatforms: nil,
            temporaryDirectory: createTemporaryDirectory(),
            catalogDiscoveryOptions: CatalogDiscoveryOptions(
                infoPlistFallbacks: infoPlistFallbacks,
                additionalSymbolGraphFiles: []
            )
        )
        let (_, context) = try await action.perform(logHandle: .none)

        let catalog = try XCTUnwrap(context.inputs, "Should have registered the generated test inputs.")
        XCTAssertEqual(catalog.displayName, "Something")
        XCTAssertEqual(catalog.id, "com.example.test")
    }

    private func uniformlyPrintDiagnosticMessages(_ diagnostics: [Diagnostic]) -> String {
        return diagnostics.sorted(by: { (lhs, rhs) -> Bool in
            guard lhs.identifier != rhs.identifier else {
                return lhs.summary < rhs.summary
            }
            return lhs.identifier < rhs.identifier
        }) .map { DiagnosticConsoleWriter.formattedDescription(for: $0) }.sorted().joined(separator: "\n")
    }
    
    // Tests that when converting a catalog with no technology root a warning is raised (r93371988)
    func testWarnsWhenTutorialsTableOfContentsPageIsMissing() async throws {
        func diagnosticsFromConverting(_ catalogContent: [any File]) async throws -> [Diagnostic] {
            let catalog = Folder(name: "unit-test.docc", content: catalogContent)
            let testDataProvider = try TestFileSystem(folders: [catalog, Folder.emptyHTMLTemplateDirectory])
            let engine = DiagnosticEngine()
            let action = try ConvertAction(
                documentationBundleURL: catalog.absoluteURL,
                outOfProcessResolver: nil,
                analyze: false,
                outputLocation: URL(fileURLWithPath: "/output"),
                htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
                emitDigest: false,
                currentPlatforms: nil,
                outputFileManager: testDataProvider,
                temporaryDirectory: URL(fileURLWithPath: "/tmp"),
                diagnosticEngine: engine
            )
            _ = try await action.perform(logHandle: .none)
            return engine.diagnostics
        }
        
        let onlyTutorialArticleDiagnostics = try await diagnosticsFromConverting([
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
            TextFile(name: "Article.tutorial", utf8Content: """
                @Article(time: 20) {
                   @Intro(title: "Slothy Tutorials") {
                      This is an abstract for the intro.
                   }
                }
                """
            ),
        ])
        XCTAssert(onlyTutorialArticleDiagnostics.contains(where: {
            $0.identifier == "MissingTableOfContentsPage"
        }))
        
        let tutorialTableOfContentDiagnostics = try await diagnosticsFromConverting([
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
            TextFile(name: "table-of-contents.tutorial", utf8Content: """
                """
            ),
            TextFile(name: "article.tutorial", utf8Content: """
                @Article(time: 20) {
                   @Intro(title: "Slothy Tutorials") {
                      This is an abstract for the intro.
                   }
                }
                """
            ),
        ])
        XCTAssert(tutorialTableOfContentDiagnostics.contains(where: {
            $0.identifier == "MissingTableOfContentsPage"
        }))
        
        let incompleteTutorialFile = try await diagnosticsFromConverting([
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
            TextFile(name: "article.tutorial", utf8Content: """
                @Chapter(name: "SlothCreator Essentials") {
                    @Image(source: "chapter1-slothcreatorEssentials.png", alt: "A wireframe of an app interface that has an outline of a sloth and four buttons below the sloth. The buttons display the following symbols, from left to right: snowflake, fire, wind, and lightning.")
                    
                    Create custom sloths and edit their attributes and powers using SlothCreator.
                    
                    @TutorialReference(tutorial: "doc:Creating-Custom-Sloths")
                }
                """
            ),
        ])
        XCTAssert(incompleteTutorialFile.contains(where: {
            $0.identifier == "org.swift.docc.missingTopLevelChild"
        }))
        XCTAssertFalse(incompleteTutorialFile.contains(where: {
            $0.identifier == "MissingTableOfContentsPage"
        }))
    }
    
    func testWrittenDiagnosticsAfterConvert() async throws {
        let catalog = Folder(name: "unit-test.docc", content: [
            InfoPlist(displayName: "TestBundle", identifier: "com.test.example"),
            TextFile(name: "Documentation.md", utf8Content: """
            # ``ModuleThatDoesNotExist``

            This will result in two errors from two different phases of the build
            """)
        ])
        let testDataProvider = try TestFileSystem(folders: [
            catalog,
            Folder.emptyHTMLTemplateDirectory,
            Folder(name: "path", content: [
                Folder(name: "to", content: [])
            ])
        ])
        let targetDirectory = URL(fileURLWithPath: testDataProvider.currentDirectoryPath).appendingPathComponent("target", isDirectory: true)
        let diagnosticOutputFile = URL(fileURLWithPath: "/path/to/some-custom-diagnostics-file.json")
        let fileConsumer = DiagnosticFileWriter(outputPath: diagnosticOutputFile, fileManager: testDataProvider)
        
        let engine = DiagnosticEngine()
        engine.add(fileConsumer)
        
        let logStorage = LogHandle.LogStorage()
        let consoleConsumer = DiagnosticConsoleWriter(LogHandle.memory(logStorage), formattingOptions: [], baseURL: nil, highlight: false)
        engine.add(consoleConsumer)
        
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetDirectory,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: testDataProvider,
            temporaryDirectory: testDataProvider.uniqueTemporaryDirectory(),
            diagnosticEngine: engine
        )
        
        _ = try await action.perform(logHandle: .none)
        XCTAssertEqual(engine.diagnostics.count, 1)
        
        XCTAssert(testDataProvider.fileExists(atPath: diagnosticOutputFile.path))
        
        let diagnosticFileContent = try JSONDecoder().decode(DiagnosticFile.self, from: testDataProvider.contents(of: diagnosticOutputFile))
        XCTAssertEqual(diagnosticFileContent.diagnostics.count, 1)
        
        XCTAssertEqual(diagnosticFileContent.diagnostics.map(\.summary).sorted(), [
            "No symbol matched 'ModuleThatDoesNotExist'. Can't resolve 'ModuleThatDoesNotExist'."
        ].sorted())
        
        let logLines = logStorage.text.splitByNewlines
        XCTAssertEqual(logLines.filter { $0.hasPrefix("warning: No symbol matched 'ModuleThatDoesNotExist'. Can't resolve 'ModuleThatDoesNotExist'.") }.count, 1)
    }
    
    func testEncodedImagePaths() async throws {
        let catalog = Folder(name: "unit-test.docc", content: [
            TextFile(name: "Something.md", utf8Content: """
            # Something
            
            This article links to some assets
            
            ![Some alt text](image-name)
            """),
            
            // Image variants
            DataFile(name: "image-name.png", data: Data()),
            DataFile(name: "image-name~dark.png", data: Data()),
            DataFile(name: "image-name@2x.png", data: Data()),
            DataFile(name: "image-name~dark@2x.png", data: Data()),
        ])
    
        let fileSystem = try TestFileSystem(folders: [catalog])
        let targetURL = URL(fileURLWithPath: "/Output.doccarchive")
        
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: targetURL,
            htmlTemplateDirectory: Folder.emptyHTMLTemplateDirectory.absoluteURL,
            emitDigest: false,
            currentPlatforms: nil,
            inputFileManager: fileSystem,
            outputFileManager: fileSystem,
            temporaryDirectory: fileSystem.uniqueTemporaryDirectory()
        )
        
        let result = try await action.perform(logHandle: .none)
        XCTAssertEqual(result.outputs, [targetURL])
        
        XCTAssertEqual(fileSystem.dump(subHierarchyFrom: targetURL.path), """
        Output.doccarchive/
        ├╴data/
        │ ╰╴documentation/
        │   ╰╴something.json
        ├╴downloads/
        │ ╰╴unit-test/
        ├╴images/
        │ ╰╴unit-test/
        │   ├╴image-name.png
        │   ├╴image-name@2x.png
        │   ├╴image-name~dark.png
        │   ╰╴image-name~dark@2x.png
        ├╴index/
        │ ╰╴index.json
        ├╴link-hierarchy.json
        ├╴linkable-entities.json
        ├╴metadata.json
        ╰╴videos/
          ╰╴unit-test/
        """)
        
        XCTAssert(fileSystem.fileExists(atPath: targetURL.appendingPathComponent("images/unit-test/image-name.png").path))
        let pageURL = targetURL.appendingPathComponent("data/documentation/something.json")
        XCTAssert(fileSystem.fileExists(atPath: pageURL.path))
        
        let renderNode = try JSONDecoder().decode(RenderNode.self, from: fileSystem.contentsOfURL(pageURL))
        
        XCTAssertEqual(renderNode.references.keys.sorted(), ["image-name"])
        let imageReference = try XCTUnwrap(renderNode.references["image-name"] as? ImageReference)
        
        XCTAssertEqual(imageReference.altText, "Some alt text")
        XCTAssertEqual(imageReference.asset.variants.values.map(\.absoluteString).sorted(), [
            "/images/unit-test/image-name.png",
            "/images/unit-test/image-name@2x.png",
            "/images/unit-test/image-name~dark.png",
            "/images/unit-test/image-name~dark@2x.png"
        ])
    }
    
    func testStaticHTMLOutputCreatesSameNavigatorIndexAsJSONOutput() async throws {
        let catalog = Folder(name: "unit-test.docc", content: [
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-struct-id", kind: .struct, pathComponents: ["SomeStruct"]),
            ])),
        ])
        
        func navigatorIndex(outputFormat: Docc.Convert.OutputFormat) async throws -> RenderIndex {
            let fileSystem = try TestFileSystem(folders: [catalog])
            let action = try ConvertAction(
                documentationBundleURL: catalog.absoluteURL,
                outOfProcessResolver: nil,
                analyze: false,
                outputLocation: URL(fileURLWithPath: "/output"),
                htmlTemplateDirectory: nil,
                emitDigest: false,
                currentPlatforms: nil,
                outputFileManager: fileSystem,
                temporaryDirectory: fileSystem.uniqueTemporaryDirectory(),
                outputFormat: outputFormat
            )
            _ = try await action.perform(logHandle: .none)
            return try JSONDecoder().decode(RenderIndex.self, from: fileSystem.contentsOfURL(URL(fileURLWithPath: "/output/index/index.json")))
        }
        
        let staticHTMLIndex = try await navigatorIndex(outputFormat: .experimentalHTML)
        XCTAssertEqual(staticHTMLIndex.interfaceLanguages["swift"]?.first?.children?.map(\.title), ["Structures", "SomeStruct"])
        let jsonIndex = try await navigatorIndex(outputFormat: .json)
        XCTAssertEqual(staticHTMLIndex, jsonIndex)
    }
    
    func testStaticHTMLIncludesCustomHeadersAndFooters() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-struct-id", kind: .struct, pathComponents: ["SomeStruct"]),
            ]))
            
            TextFile(name: "header.html", utf8Content: """
            <header id="custom-header">
              <p>Some custom header</p>
            </header>
            """)
            
            TextFile(name: "footer.html", utf8Content: """
            <footer id="custom-footer">
              <p>Some custom footer</p>
            </footer>
            """)
        }
        
        let fileSystem = try TestFileSystem(folders: [catalog])
        let action = try ConvertAction(
            documentationBundleURL: catalog.absoluteURL,
            outOfProcessResolver: nil,
            analyze: false,
            outputLocation: URL(fileURLWithPath: "/output"),
            htmlTemplateDirectory: nil,
            emitDigest: false,
            currentPlatforms: nil,
            outputFileManager: fileSystem,
            temporaryDirectory: fileSystem.uniqueTemporaryDirectory(),
            outputFormat: .experimentalHTML,
            experimentalEnableCustomTemplates: true
        )
        _ = try await action.perform(logHandle: .none)
        
        let data = try fileSystem.contentsOfURL(URL(fileURLWithPath: "/output/documentation/modulename/index.html"))
        XCTAssertEqual(String(decoding: data, as: UTF8.self),  """
        <!DOCTYPE html>
        <html lang=en-US><head><meta charset=utf-8><meta content="width=device-width,initial-scale=1,viewport-fit=cover" name=viewport><link href=../../reference.css rel=stylesheet><title>ModuleName</title><script src=../../navigator.js defer></script><body><header id="custom-header">
          <p>Some custom header</p>
        </header><header><h2>Documentation</h2><span>Language: Swift</span></header><div class=full-width-container><main><article><section id=hero class=module><hgroup><p>Framework<h1>Module<wbr>Name</h1></hgroup></section><section id=Topics><h2><a href=#Topics>Topics</a></h2><h3 id=Structures><a href=#Structures>Structures</a></h3><ul><li><a href=somestruct/><code>struct <b>Some<wbr>Struct</b></code></a></ul></section></article></main></div><footer><fieldset role=radiogroup><legend>Select a color scheme preference</legend><label><input name=color-scheme type=radio value=light>Light</label><label><input name=color-scheme type=radio value=dark>Dark</label><label><input checked name=color-scheme type=radio value=auto>Auto</label></fieldset></footer><footer id="custom-footer">
          <p>Some custom footer</p>
        </footer>
        """)
    }
    
    func testStaticHTMLIncludesFaviconLinksWhenFoundInTemplate() async throws {
        let catalog = Folder(name: "unit-test.docc") {
            JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                makeSymbol(id: "some-struct-id", kind: .struct, pathComponents: ["SomeStruct"]),
            ]))
        }
        
        for withICO in [true, false] {
            for withSVG in [true, false] {
                let fileSystem = try TestFileSystem(folders: [
                    catalog,
                    Folder(name: "path") {
                        Folder(name: "to") {
                            Folder(name: "template") {
                                TextFile(name: "index.html", utf8Content: "<html>Some template</html>")
                                if withICO {
                                    DataFile(name: "favicon.ico", data: Data())
                                }
                                if withSVG {
                                    DataFile(name: "favicon.svg", data: Data())
                                }
                            }
                        }
                    }
                ])
                let action = try ConvertAction(
                    documentationBundleURL: catalog.absoluteURL,
                    outOfProcessResolver: nil,
                    analyze: false,
                    outputLocation: URL(fileURLWithPath: "/output"),
                    htmlTemplateDirectory: URL(fileURLWithPath: "/path/to/template"),
                    emitDigest: false,
                    currentPlatforms: nil,
                    outputFileManager: fileSystem,
                    temporaryDirectory: fileSystem.uniqueTemporaryDirectory(),
                    outputFormat: .experimentalHTML,
                    experimentalEnableCustomTemplates: true
                )
                _ = try await action.perform(logHandle: .none)
                
                let data = try fileSystem.contentsOfURL(URL(fileURLWithPath: "/output/documentation/modulename/index.html"))
                
                var expectedFaviconLinks = ""
                if withICO {
                    expectedFaviconLinks.append("<link href=../../favicon.ico rel=icon>")
                }
                if withSVG {
                    expectedFaviconLinks.append("<link href=../../favicon.svg rel=mask-icon color=#333333>")
                }
                
                XCTAssertEqual(String(decoding: data, as: UTF8.self),  """
                <!DOCTYPE html>
                <html lang=en-US><head><meta charset=utf-8><meta content="width=device-width,initial-scale=1,viewport-fit=cover" name=viewport>\(expectedFaviconLinks)<link href=../../reference.css rel=stylesheet><title>ModuleName</title><script src=../../navigator.js defer></script><body><header><h2>Documentation</h2><span>Language: Swift</span></header><div class=full-width-container><main><article><section id=hero class=module><hgroup><p>Framework<h1>Module<wbr>Name</h1></hgroup></section><section id=Topics><h2><a href=#Topics>Topics</a></h2><h3 id=Structures><a href=#Structures>Structures</a></h3><ul><li><a href=somestruct/><code>struct <b>Some<wbr>Struct</b></code></a></ul></section></article></main></div><footer><fieldset role=radiogroup><legend>Select a color scheme preference</legend><label><input name=color-scheme type=radio value=light>Light</label><label><input name=color-scheme type=radio value=dark>Dark</label><label><input checked name=color-scheme type=radio value=auto>Auto</label></fieldset></footer>
                """)
                
                XCTAssertEqual(fileSystem.fileExists(atPath: "/output/favicon.ico"), withICO)
                XCTAssertEqual(fileSystem.fileExists(atPath: "/output/favicon.svg"), withSVG)
            }
        }
    }
    
    func testStaticHTMLIncludesCustomFaviconFromCatalog() async throws {
        for withICO in [true, false] {
            let catalog = Folder(name: "unit-test.docc") {
                JSONFile(symbolGraph: makeSymbolGraph(moduleName: "ModuleName", symbols: [
                    makeSymbol(id: "some-struct-id", kind: .struct, pathComponents: ["SomeStruct"]),
                ]))
                if withICO {
                    DataFile(name: "favicon.ico", data: Data())
                }
            }
            
            let fileSystem = try TestFileSystem(folders: [
                catalog,
                Folder(name: "path") {
                    Folder(name: "to") {
                        Folder(name: "template") {
                            TextFile(name: "index.html", utf8Content: "<html>Some template</html>")
                        }
                    }
                }
            ])
            let action = try ConvertAction(
                documentationBundleURL: catalog.absoluteURL,
                outOfProcessResolver: nil,
                analyze: false,
                outputLocation: URL(fileURLWithPath: "/output"),
                htmlTemplateDirectory: URL(fileURLWithPath: "/path/to/template"),
                emitDigest: false,
                currentPlatforms: nil,
                outputFileManager: fileSystem,
                temporaryDirectory: fileSystem.uniqueTemporaryDirectory(),
                outputFormat: .experimentalHTML,
                experimentalEnableCustomTemplates: true
            )
            _ = try await action.perform(logHandle: .none)
            
            let data = try fileSystem.contentsOfURL(URL(fileURLWithPath: "/output/documentation/modulename/index.html"))
            
            let expectedFaviconLink = withICO ? "<link href=../../favicon.ico rel=icon>" : ""
            
            XCTAssertEqual(String(decoding: data, as: UTF8.self),  """
            <!DOCTYPE html>
            <html lang=en-US><head><meta charset=utf-8><meta content="width=device-width,initial-scale=1,viewport-fit=cover" name=viewport>\(expectedFaviconLink)<link href=../../reference.css rel=stylesheet><title>ModuleName</title><script src=../../navigator.js defer></script><body><header><h2>Documentation</h2><span>Language: Swift</span></header><div class=full-width-container><main><article><section id=hero class=module><hgroup><p>Framework<h1>Module<wbr>Name</h1></hgroup></section><section id=Topics><h2><a href=#Topics>Topics</a></h2><h3 id=Structures><a href=#Structures>Structures</a></h3><ul><li><a href=somestruct/><code>struct <b>Some<wbr>Struct</b></code></a></ul></section></article></main></div><footer><fieldset role=radiogroup><legend>Select a color scheme preference</legend><label><input name=color-scheme type=radio value=light>Light</label><label><input name=color-scheme type=radio value=dark>Dark</label><label><input checked name=color-scheme type=radio value=auto>Auto</label></fieldset></footer>
            """)
            
            XCTAssertEqual(fileSystem.fileExists(atPath: "/output/favicon.ico"), withICO)
            XCTAssertFalse(fileSystem.fileExists(atPath: "/output/favicon.svg"))
        }
    }

    #endif
}

private extension LinkDestinationSummary {
    // A convenience initializer for test data.
    init(
        kind: DocumentationNode.Kind,
        relativePresentationURL: URL,
        referenceIdentifier: String,
        title: String,
        language: SourceLanguage,
        abstract: String?,
        usr: String? = nil,
        availableLanguages: Set<SourceLanguage>,
        topicImages: [TopicImage]?,
        references: [any RenderReference]?,
        redirects: [URL]?
    ) {
        self.init(
            kind: kind,
            language: language,
            relativePresentationURL: relativePresentationURL,
            referenceIdentifier: .init(referenceIdentifier),
            title: title,
            abstract: abstract.map { [.text($0)] },
            availableLanguages: availableLanguages,
            isDeprecated: false,
            isBeta: false,
            usr: usr,
            subheadingDeclarationFragments: nil,
            redirects: redirects,
            topicImages: topicImages,
            references: references,
            variants: []
        )
    }
}

private extension ImageReference {
    // A convenience initializer for test data.
    init(name: String, altText: String?, userInterfaceStyle: UserInterfaceStyle, displayScale: DisplayScale) {
        var asset = DataAsset()
        asset.register(
            URL(string: "/images/\(name)")!,
            with: DataTraitCollection(userInterfaceStyle: userInterfaceStyle, displayScale: displayScale)
        )
        self.init(
            identifier: RenderReferenceIdentifier(name),
            altText: altText,
            imageAsset: asset
        )
    }
}

extension File {
    /// A URL of the file node if it was located in the root of the file system.
    var absoluteURL: URL { return URL(string: "/\(name)")! }
}

extension Folder {
    /// Recreates a disk-based directory as a `Folder`.
    static func createFromDisk(url: URL) throws -> Folder {
        var content = [any File]()
        if let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]) {
            for case let fileURL as URL in enumerator {
                if FileManager.default.fileExists(atPath: fileURL.path), fileURL.hasDirectoryPath {
                    content.append(try createFromDisk(url: fileURL))
                } else {
                    if fileURL.lastPathComponent == "Info.plist",
                       let infoPlistData = FileManager.default.contents(atPath: fileURL.path),
                       let infoPlist = try? PropertyListSerialization.propertyList(from: infoPlistData, options: [], format: nil) as? [String: Any],
                       let displayName = infoPlist["CFBundleDisplayName"] as? String,
                       let identifier = infoPlist["CFBundleIdentifier"] as? String {
                        content.append(InfoPlist(displayName: displayName, identifier: identifier))
                    } else {
                        content.append(CopyOfFile(original: fileURL, newName: fileURL.lastPathComponent))
                    }
                }
            }
        }
        return Folder(name: url.lastPathComponent, content: content)
    }
}

private extension ConvertAction {
    @_disfavoredOverload
    func perform(logHandle: LogHandle) async throws -> (ActionResult, DocumentationContext) {
        var logHandle = logHandle
        return try await perform(logHandle: &logHandle)
    }
}
