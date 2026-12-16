/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2021-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

import XCTest
import Testing
@testable import DocCCommandLine
@testable import SwiftDocC
import DocCTestUtilities
import ArgumentParser

class ConvertSubcommandTests: XCTestCase {
    private let testBundleURL = Bundle.module.url(
        forResource: "LegacyBundle_DoNotUseInNewTests", withExtension: "docc", subdirectory: "Test Bundles")!
    
    private let testTemplateURL = Bundle.module.url(
        forResource: "Test Template", withExtension: nil, subdirectory: "Test Resources")!

    override func setUpWithError() throws {
        // By default, run all tests in a temporary directory to ensure that they are not affected
        // by the machine environment.
        let priorWorkingDirectory = FileManager.default.currentDirectoryPath
        let temporaryDirectory = try createTemporaryDirectory()
        _ = FileManager.default.changeCurrentDirectoryPath(temporaryDirectory.path)
        addTeardownBlock {
            _ = FileManager.default.changeCurrentDirectoryPath(priorWorkingDirectory)
        }

        // By default, send all warnings to `.none` instead of filling the
        // test console output with unrelated messages.
        Docc.Convert._errorLogHandle = .none

        // Set the documentation template to a well-defined default so that options parsing isn't
        // affected by other tests' changing it.
        let existingTemplate = ProcessInfo.processInfo.environment[TemplateOption.environmentVariableKey]
        SetEnvironmentVariable(TemplateOption.environmentVariableKey, testTemplateURL.path)
        addTeardownBlock {
            if let existingTemplate = existingTemplate {
                SetEnvironmentVariable(TemplateOption.environmentVariableKey, existingTemplate)
            } else {
                UnsetEnvironmentVariable(TemplateOption.environmentVariableKey)
            }
        }
    }

    func testOptionsValidation() throws {
        let sourceURL = try createTemporaryDirectory(named: "documentation")
        try "".write(to: sourceURL.appendingPathComponent("Info.plist"), atomically: true, encoding: .utf8)
        
        // create template dir
        let rendererTemplateDirectory = try createTemporaryDirectory()
        try "".write(to: rendererTemplateDirectory.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)

        // Tests a single input.
        do {
            SetEnvironmentVariable(TemplateOption.environmentVariableKey, rendererTemplateDirectory.path)
            XCTAssertNoThrow(try Docc.Convert.parse([
                sourceURL.path,
            ]))
        }
        
        // Test no inputs.
        do {
            UnsetEnvironmentVariable(TemplateOption.environmentVariableKey)
            XCTAssertNoThrow(try Docc.Convert.parse([]))
        }
        
        // Test missing input folder throws
        do {
            SetEnvironmentVariable(TemplateOption.environmentVariableKey, rendererTemplateDirectory.path)
            XCTAssertThrowsError(try Docc.Convert.parse([
                URL(fileURLWithPath: "123").path,
            ]))
        }
        
        // Test input folder is file throws
        do {
            let sourceAsSingleFileURL = sourceURL.appendingPathComponent("file-name.txt")
            try "some text".write(to: sourceAsSingleFileURL, atomically: true, encoding: .utf8)
            defer {
                try? FileManager.default.removeItem(at: sourceAsSingleFileURL)
            }
            
            SetEnvironmentVariable(TemplateOption.environmentVariableKey, rendererTemplateDirectory.path)
            XCTAssertThrowsError(try Docc.Convert.parse([
                sourceAsSingleFileURL.path,
            ]))
        }
        
        
        // Test no template folder does not throw
        do {
            UnsetEnvironmentVariable(TemplateOption.environmentVariableKey)
            XCTAssertNoThrow(try Docc.Convert.parse([
                sourceURL.path,
            ]))
        }
        
        // Test default template
        do {
            UnsetEnvironmentVariable(TemplateOption.environmentVariableKey)
            let tempFolder = try createTemporaryDirectory()
            let doccExecutableLocation = tempFolder
                .appendingPathComponent("bin")
                .appendingPathComponent("docc-executable-name")
            let defaultTemplateDir = tempFolder
                .appendingPathComponent("share")
                .appendingPathComponent("docc")
                .appendingPathComponent("render", isDirectory: true)
            let originalDoccExecutableLocation = TemplateOption.doccExecutableLocation
            
            TemplateOption.doccExecutableLocation = doccExecutableLocation
            defer {
                TemplateOption.doccExecutableLocation = originalDoccExecutableLocation
            }
            try FileManager.default.createDirectory(at: defaultTemplateDir, withIntermediateDirectories: true, attributes: nil)
            defer {
                try? FileManager.default.removeItem(at: defaultTemplateDir)
            }
            try "".write(to: defaultTemplateDir.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
            
            let convert = try Docc.Convert.parse([
                testBundleURL.path,
            ])
            XCTAssertEqual(
                convert.templateOption.templateURL?.standardizedFileURL,
                defaultTemplateDir.standardizedFileURL
            )
            let action = try ConvertAction(fromConvertCommand: convert)
            XCTAssertEqual(
                action.htmlTemplateDirectory?.standardizedFileURL,
                defaultTemplateDir.standardizedFileURL
            )
        }
        
        // Test bad template folder throws
        do {
            SetEnvironmentVariable(TemplateOption.environmentVariableKey, URL(fileURLWithPath: "123").path)
            XCTAssertThrowsError(try Docc.Convert.parse([
                sourceURL.path,
            ]))
        }
        
        // Test default target folder.
        do {
            SetEnvironmentVariable(TemplateOption.environmentVariableKey, rendererTemplateDirectory.path)
            let parseResult = try Docc.Convert.parse([
                sourceURL.path,
            ])
            
            XCTAssertEqual(parseResult.outputURL, sourceURL.appendingPathComponent(".docc-build"))
        }
    }

    func testDefaultCurrentWorkingDirectory() {
        XCTAssertTrue(
            FileManager.default.changeCurrentDirectoryPath(testBundleURL.path),
            "The test env is invalid if the current working directory is not set to the current working directory"
        )

        do {
            // Passing no argument should default to the current working directory.
            let convert = try Docc.Convert.parse([])
            let convertAction = try ConvertAction(fromConvertCommand: convert)
            XCTAssertEqual(convertAction.rootURL?.absoluteURL, testBundleURL.absoluteURL)
        } catch {
            XCTFail("Failed to run docc convert without arguments.")
        }
    }

    func testInvalidTargetPathOptions() throws {
        let fakeRootPath = "/nonexistentrootfolder/subfolder"
        // Test throws on non-existing parent folder.
        for outputOption in ["-o", "--output-path"] {
            for path in ["/tmp/output", "/tmp", "/"] {
                XCTAssertThrowsError(try Docc.Convert.parse([
                    outputOption, fakeRootPath + path,
                    testBundleURL.path,
                ]), "Did not refuse target folder path '\(path)'")
            }
        }
    }

    func testAnalyzerIsTurnedOffByDefault() throws {
        let convertOptions = try Docc.Convert.parse([
            testBundleURL.path,
        ])
        
        XCTAssertFalse(convertOptions.diagnosticOptions.analyze)
    }
    
    func testInfoPlistFallbacks() throws {
        // Default to nil when not passed
        do {
            let convertOptions = try Docc.Convert.parse([
                testBundleURL.path,
            ])
            
            XCTAssertNil(convertOptions.infoPlistFallbacks.fallbackBundleDisplayName)
            XCTAssertNil(convertOptions.infoPlistFallbacks.fallbackBundleIdentifier)
            XCTAssertNil(convertOptions.infoPlistFallbacks.defaultCodeListingLanguage)
        }
        
        // Are set when passed (old name, to be removed rdar://72449411)
        do {
            let convertOptions = try Docc.Convert.parse([
                testBundleURL.path,
                "--display-name", "DisplayName",
                "--bundle-identifier", "com.example.test",
                "--default-code-listing-language", "swift",
            ])
            
            XCTAssertEqual(convertOptions.infoPlistFallbacks.fallbackBundleDisplayName, "DisplayName")
            XCTAssertEqual(convertOptions.infoPlistFallbacks.fallbackBundleIdentifier, "com.example.test")
            XCTAssertEqual(convertOptions.infoPlistFallbacks.defaultCodeListingLanguage, "swift")
        }
        
        // Are set when passed
        do {
            let convertOptions = try Docc.Convert.parse([
                testBundleURL.path,
                "--fallback-display-name", "DisplayName",
                "--fallback-bundle-identifier", "com.example.test",
                "--default-code-listing-language", "swift",
            ])
            
            XCTAssertEqual(convertOptions.infoPlistFallbacks.fallbackBundleDisplayName, "DisplayName")
            XCTAssertEqual(convertOptions.infoPlistFallbacks.fallbackBundleIdentifier, "com.example.test")
            XCTAssertEqual(convertOptions.infoPlistFallbacks.defaultCodeListingLanguage, "swift")
        }
    }
    
    func testAdditionalSymbolGraphFiles() throws {
        // Default to [] when not passed
        do {
            let convertOptions = try Docc.Convert.parse([
                testBundleURL.path,
            ])
            
            XCTAssertEqual(convertOptions.inputsAndOutputs.additionalSymbolGraphDirectory, nil)
        }
        
        // Is set when passed
        do {
            let convertOptions = try Docc.Convert.parse([
                testBundleURL.path,
                "--additional-symbol-graph-dir",
                "/path/to/folder-of-symbol-graph-files",
            ])
            
            XCTAssertEqual(
                convertOptions.inputsAndOutputs.additionalSymbolGraphDirectory,
                URL(fileURLWithPath: "/path/to/folder-of-symbol-graph-files")
            )
        }
        
        // Is recursively scanned to find symbol graph files set when passed
        do {
            let convertOptions = try Docc.Convert.parse([
                testBundleURL.path,
                "--additional-symbol-graph-dir",
                testBundleURL.path,
            ])

            XCTAssertEqual(convertOptions.catalogDiscoveryOptions.additionalSymbolGraphFiles.map { $0.lastPathComponent }.sorted(), [
                "FillIntroduced.symbols.json",
                "MyKit@SideKit.symbols.json",
                "mykit-iOS.symbols.json",
                "sidekit.symbols.json",
            ])
        }
    }
    
    func testEmitLMDBIndex() throws {
        let convertOptions = try Docc.Convert.parse([
            testBundleURL.path,
            "--emit-lmdb-index",
        ])
        
        XCTAssertTrue(convertOptions.featureFlags.emitLMDBIndex)
        
        let action = try ConvertAction(fromConvertCommand: convertOptions)
        
        XCTAssertTrue(action.buildLMDBIndex)
    }
    
    func testWithoutBundle() throws {
        let convertOptions = try Docc.Convert.parse([
            "--fallback-display-name", "DisplayName",
            "--fallback-bundle-identifier", "com.example.test",
            
            "--additional-symbol-graph-dir",
            testBundleURL.path,
        ])
        
        // Verify the options
        
        XCTAssertNil(convertOptions.inputsAndOutputs.documentationCatalog.url)
        
        XCTAssertEqual(convertOptions.infoPlistFallbacks.fallbackBundleDisplayName, "DisplayName")
        XCTAssertEqual(convertOptions.infoPlistFallbacks.fallbackBundleIdentifier, "com.example.test")
        
        XCTAssertEqual(
            convertOptions.inputsAndOutputs.additionalSymbolGraphDirectory,
            testBundleURL
        )
        
        // Verify the action
        
        let action = try ConvertAction(fromConvertCommand: convertOptions)
        XCTAssertNil(action.rootURL)
        
        XCTAssertEqual(convertOptions.catalogDiscoveryOptions.additionalSymbolGraphFiles.map { $0.lastPathComponent }.sorted(), [
            "FillIntroduced.symbols.json",
            "MyKit@SideKit.symbols.json",
            "mykit-iOS.symbols.json",
            "sidekit.symbols.json",
        ])
    }

    func testExperimentalEnableCustomTemplatesFlag() throws {
        let commandWithoutFlag = try Docc.Convert.parse([testBundleURL.path])
        let actionWithoutFlag = try ConvertAction(fromConvertCommand: commandWithoutFlag)
        XCTAssertFalse(commandWithoutFlag.featureFlags.experimentalEnableCustomTemplates)
        XCTAssertFalse(actionWithoutFlag.experimentalEnableCustomTemplates)

        let commandWithFlag = try Docc.Convert.parse([
            "--experimental-enable-custom-templates",
            testBundleURL.path,
        ])
        let actionWithFlag = try ConvertAction(fromConvertCommand: commandWithFlag)
        XCTAssertTrue(commandWithFlag.featureFlags.experimentalEnableCustomTemplates)
        XCTAssertTrue(actionWithFlag.experimentalEnableCustomTemplates)
    }
    
    func testExperimentalEnableDeviceFrameSupportFlag() throws {
        let commandWithoutFlag = try Docc.Convert.parse([testBundleURL.path])
        let actionWithoutFlag  = try ConvertAction(fromConvertCommand: commandWithoutFlag)
        XCTAssertFalse(commandWithoutFlag.featureFlags.enableExperimentalDeviceFrameSupport)
        XCTAssertFalse(actionWithoutFlag.configuration.featureFlags.isExperimentalDeviceFrameSupportEnabled)

        let commandWithFlag = try Docc.Convert.parse([
            "--enable-experimental-device-frame-support",
            testBundleURL.path,
        ])
        let actionWithFlag = try ConvertAction(fromConvertCommand: commandWithFlag)
        XCTAssertTrue(commandWithFlag.featureFlags.enableExperimentalDeviceFrameSupport)
        XCTAssertTrue(actionWithFlag.configuration.featureFlags.isExperimentalDeviceFrameSupportEnabled)
    }
    
    func testEnableExternalLinkSupportFlag() throws {
        // Default
        let commandWithoutFlag = try Docc.Convert.parse([testBundleURL.path])
        let actionWithoutFlag  = try ConvertAction(fromConvertCommand: commandWithoutFlag)
        XCTAssertFalse(commandWithoutFlag.featureFlags.enableLinkHierarchySerialization)
        XCTAssertFalse(actionWithoutFlag.configuration.featureFlags.isLinkHierarchySerializationEnabled)

        // Explicit enable
        let commandWithEnableFlag = try Docc.Convert.parse([
            "--enable-external-link-support",
            testBundleURL.path
        ])
        let actionWithEnableFlag  = try ConvertAction(fromConvertCommand: commandWithEnableFlag)
        XCTAssertTrue(commandWithEnableFlag.featureFlags.enableLinkHierarchySerialization)
        XCTAssertTrue(actionWithEnableFlag.configuration.featureFlags.isLinkHierarchySerializationEnabled)

        // Deprecated "experimental" enable
        let commandWithExperimentalEnableFlag = try Docc.Convert.parse([
            "--enable-experimental-external-link-support",
            testBundleURL.path
        ])
        let actionWithExperimentalEnableFlag  = try ConvertAction(fromConvertCommand: commandWithExperimentalEnableFlag)
        XCTAssertTrue(commandWithExperimentalEnableFlag.featureFlags.enableLinkHierarchySerialization)
        XCTAssertTrue(actionWithExperimentalEnableFlag.configuration.featureFlags.isLinkHierarchySerializationEnabled)
        
        // Redundant disable
        let commandWithDisableFlag = try Docc.Convert.parse([
            "--disable-external-link-support",
            testBundleURL.path,
        ])
        let actionWithDisableFlag = try ConvertAction(fromConvertCommand: commandWithDisableFlag)
        XCTAssertFalse(commandWithDisableFlag.featureFlags.enableLinkHierarchySerialization)
        XCTAssertFalse(actionWithDisableFlag.configuration.featureFlags.isLinkHierarchySerializationEnabled)
    }
    
    func testExperimentalEnableOverloadedSymbolPresentation() throws {
        let commandWithoutFlag = try Docc.Convert.parse([testBundleURL.path])
        let actionWithoutFlag  = try ConvertAction(fromConvertCommand: commandWithoutFlag)
        XCTAssertFalse(commandWithoutFlag.featureFlags.enableExperimentalOverloadedSymbolPresentation)
        XCTAssertFalse(actionWithoutFlag.configuration.featureFlags.isExperimentalOverloadedSymbolPresentationEnabled)

        let commandWithFlag = try Docc.Convert.parse([
            "--enable-experimental-overloaded-symbol-presentation",
            testBundleURL.path,
        ])
        let actionWithFlag = try ConvertAction(fromConvertCommand: commandWithFlag)
        XCTAssertTrue(commandWithFlag.featureFlags.enableExperimentalOverloadedSymbolPresentation)
        XCTAssertTrue(actionWithFlag.configuration.featureFlags.isExperimentalOverloadedSymbolPresentationEnabled)
    }
    
    func testLinkDependencyValidation() throws {
        let originalErrorLogHandle = Docc.Convert._errorLogHandle
        let originalDiagnosticFormattingOptions = Docc.Convert._diagnosticFormattingOptions
        defer {
            Docc.Convert._errorLogHandle = originalErrorLogHandle
            Docc.Convert._diagnosticFormattingOptions = originalDiagnosticFormattingOptions
        }
        Docc.Convert._diagnosticFormattingOptions = .formatConsoleOutputForTools
        
        let rendererTemplateDirectory = try createTemporaryDirectory()
        try "".write(to: rendererTemplateDirectory.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
        SetEnvironmentVariable(TemplateOption.environmentVariableKey, rendererTemplateDirectory.path)

        let dependencyDir = try createTemporaryDirectory()
            .appendingPathComponent("SomeDependency.doccarchive", isDirectory: true)
        let fileManager = FileManager.default
        
        let argumentsToParse = [
            testBundleURL.path,
            "--dependency",
            dependencyDir.path
        ]
        
        // The dependency doesn't exist
        do {
            let logStorage = LogHandle.LogStorage()
            Docc.Convert._errorLogHandle = .memory(logStorage)
            
            let command = try Docc.Convert.parse(argumentsToParse)
            XCTAssertEqual(command.linkResolutionOptions.dependencies, [])
            XCTAssertEqual(logStorage.text.trimmingCharacters(in: .newlines), """
            warning: No documentation archive exist at '\(dependencyDir.path)'.
            """)
        }
        // The dependency is a file instead of a directory
        do {
            let logStorage = LogHandle.LogStorage()
            Docc.Convert._errorLogHandle = .memory(logStorage)
            
            try "Some text".write(to: dependencyDir, atomically: true, encoding: .utf8)
            
            let command = try Docc.Convert.parse(argumentsToParse)
            XCTAssertEqual(command.linkResolutionOptions.dependencies, [])
            XCTAssertEqual(logStorage.text.trimmingCharacters(in: .newlines), """
            warning: Dependency at '\(dependencyDir.path)' is not a directory.
            """)
            
            try fileManager.removeItem(at: dependencyDir)
        }
        // The dependency doesn't have the necessary files
        do {
            let logStorage = LogHandle.LogStorage()
            Docc.Convert._errorLogHandle = .memory(logStorage)
            
            try fileManager.createDirectory(at: dependencyDir, withIntermediateDirectories: false)
            
            let command = try Docc.Convert.parse(argumentsToParse)
            XCTAssertEqual(command.linkResolutionOptions.dependencies, [])
            XCTAssertEqual(logStorage.text.trimmingCharacters(in: .newlines), """
            warning: Dependency at '\(dependencyDir.path)' doesn't contain a is not a 'linkable-entities.json' file.
            warning: Dependency at '\(dependencyDir.path)' doesn't contain a is not a 'link-hierarchy.json' file.
            """)
        }
        do {
            let logStorage = LogHandle.LogStorage()
            Docc.Convert._errorLogHandle = .memory(logStorage)
            
            try "".write(to: dependencyDir.appendingPathComponent("linkable-entities.json"), atomically: true, encoding: .utf8)
            try "".write(to: dependencyDir.appendingPathComponent("link-hierarchy.json"), atomically: true, encoding: .utf8)
            
            let command = try Docc.Convert.parse(argumentsToParse)
            XCTAssertEqual(command.linkResolutionOptions.dependencies, [dependencyDir])
            XCTAssertEqual(logStorage.text.trimmingCharacters(in: .newlines), "")
        }
    }
}

@Suite(.serialized) // These tests all modify global state on the Convert action and can only be run one at a time.
class ConvertSubcommandFlagParsingTests {
    private let originalTemplatePath: String?
    private let originalLogHandle: LogHandle
    
    init() throws {
        // By default, send all warnings to `.none` instead of filling the
        // test console output with unrelated messages.
        originalLogHandle = Docc.Convert._errorLogHandle
        Docc.Convert._errorLogHandle = .none
        
        // Set the documentation template to a well-defined default so that options parsing isn't
        // affected by other tests' changing it.
        originalTemplatePath = ProcessInfo.processInfo.environment[TemplateOption.environmentVariableKey]
        let testTemplate = try #require(Bundle.module.url(forResource: "Test Template", withExtension: nil, subdirectory: "Test Resources"))
        // Make a copy of the template to avoid validation warning.
        let indexHTML = try Data(contentsOf: testTemplate.appendingPathComponent("index.html"))
        try indexHTML.write(to: testTemplate.appendingPathComponent("index-template.html"), options: .atomic)
        SetEnvironmentVariable(TemplateOption.environmentVariableKey, testTemplate.path)
    }
    
    deinit {
        // Reset the log handle
        Docc.Convert._errorLogHandle = originalLogHandle
        
        // Reset the template
        if let originalTemplatePath {
            SetEnvironmentVariable(TemplateOption.environmentVariableKey, originalTemplatePath)
        } else {
            UnsetEnvironmentVariable(TemplateOption.environmentVariableKey)
        }
    }
    
    @Test
    func parsingTransformForStaticHostingFlagWithoutHTMLTemplate() throws {
        UnsetEnvironmentVariable(TemplateOption.environmentVariableKey)
        
        // Since there's no custom template set (and relative HTML template lookup isn't supported in the test harness),
        // we expect `transformForStaticHosting` to be false in every possible scenario of the flag, even when explicitly requested.
        
        let noFlagConvert = try Docc.Convert.parse([])
        #expect(noFlagConvert.hostingOptions.transformForStaticHosting == false)
        
        let enableFlagConvert = try Docc.Convert.parse(["--transform-for-static-hosting"])
        #expect(enableFlagConvert.hostingOptions.transformForStaticHosting == false)
        
        let disableFlagConvert = try Docc.Convert.parse(["--no-transform-for-static-hosting"])
        #expect(disableFlagConvert.hostingOptions.transformForStaticHosting == false)
    }
    
    @Test
    func parsingTransformForStaticHostingFlagWithHTMLTemplate() throws {
        // Since we've provided an HTML template, we expect `transformForStaticHosting` to be true by default, and when explicitly requested.
        // It should only be false when `--no-transform-for-static-hosting` is passed.
        
        let noFlagConvert = try Docc.Convert.parse([])
        #expect(noFlagConvert.hostingOptions.transformForStaticHosting)
        
        let enableFlagConvert = try Docc.Convert.parse(["--transform-for-static-hosting"])
        #expect(enableFlagConvert.hostingOptions.transformForStaticHosting)
        
        let disableFlagConvert = try Docc.Convert.parse(["--no-transform-for-static-hosting"])
        #expect(disableFlagConvert.hostingOptions.transformForStaticHosting == false)
    }
    
    @Test
    func parsingTreatWarningAsErrorsFlag() throws {
        let noFlagConvert = try Docc.Convert.parse([])
        #expect(noFlagConvert.diagnosticOptions.warningsAsErrors == false)
        
        let warningsAsErrorsConvert = try Docc.Convert.parse(["--warnings-as-errors"])
        #expect(warningsAsErrorsConvert.diagnosticOptions.warningsAsErrors)
    }
    
    @Test
    func parsingParameterValidationFeatureFlag() throws {
        // The feature is enabled when no flag is passed.
        let noFlagConvert = try Docc.Convert.parse([])
        #expect(noFlagConvert.featureFlags.enableParametersAndReturnsValidation)
        
        // It's allowed to pass the redundant "--enable-..." flag.
        let enabledFlagConvert = try Docc.Convert.parse(["--enable-parameters-and-returns-validation"])
        #expect(enabledFlagConvert.featureFlags.enableParametersAndReturnsValidation)
        
        // Passing the "--disable-..." flag turns of the feature.
        let disabledFlagConvert = try Docc.Convert.parse(["--disable-parameters-and-returns-validation"])
        #expect(disabledFlagConvert.featureFlags.enableParametersAndReturnsValidation == false)
    }
    
    @Test
    func parsingMentionedInFlag() throws {
        // The feature is enabled when no flag is passed.
        let noFlagConvert = try Docc.Convert.parse([])
        #expect(noFlagConvert.featureFlags.enableMentionedIn)
        
        // It's allowed to pass the previous "--enable-experimental-..." flag.
        let oldFlagConvert = try Docc.Convert.parse(["--enable-experimental-mentioned-in"])
        #expect(oldFlagConvert.featureFlags.enableMentionedIn)
        
        // It's allowed to pass the redundant "--enable-..." flag.
        let enabledFlagConvert = try Docc.Convert.parse(["--enable-mentioned-in"])
        #expect(enabledFlagConvert.featureFlags.enableMentionedIn)
        
        // Passing the "--disable-..." flag turns of the feature.
        let disabledFlagConvert = try Docc.Convert.parse(["--disable-mentioned-in"])
        #expect(disabledFlagConvert.featureFlags.enableMentionedIn == false)
    }

    @Test
    func parsingCodeBlockAnnotationsFlag() throws {
        // The feature is enabled when no flag is passed.
        let noFlagConvert = try Docc.Convert.parse([])
        #expect(noFlagConvert.featureFlags.enableCodeBlockAnnotations)

        // It's allowed to pass the previous "--enable-experimental-..." flag.
        let oldFlagConvert = try Docc.Convert.parse(["--enable-experimental-code-block-annotations"])
        #expect(oldFlagConvert.featureFlags.enableCodeBlockAnnotations)

        // It's allowed to pass the redundant "--enable-..." flag.
        let enabledFlagConvert = try Docc.Convert.parse(["--enable-code-block-annotations"])
        #expect(enabledFlagConvert.featureFlags.enableCodeBlockAnnotations)

        // Passing the "--disable-..." flag turns of the feature.
        let disabledFlagConvert = try Docc.Convert.parse(["--disable-code-block-annotations"])
        #expect(disabledFlagConvert.featureFlags.enableCodeBlockAnnotations == false)
    }

    @Test
    func parsingStaticHostingWithContentFlag() throws {
        // The feature is enabled when no flag is passed.
        let noFlagConvert = try Docc.Convert.parse([])
        #expect(noFlagConvert.hostingOptions.transformForStaticHosting)
        #expect(noFlagConvert.hostingOptions.omitContentFromStaticHostingOutput == false)
        #expect(noFlagConvert.hostingOptions.transformForStaticHostingOptions == .withContent)
        
        let disabledFlagConvert = try Docc.Convert.parse(["--transform-for-static-hosting-without-content"])
        #expect(disabledFlagConvert.hostingOptions.transformForStaticHosting)
        #expect(disabledFlagConvert.hostingOptions.omitContentFromStaticHostingOutput)
        #expect(disabledFlagConvert.hostingOptions.transformForStaticHostingOptions == .withoutContent)
        
        let redundantTransformFlagConvert = try Docc.Convert.parse(["--transform-for-static-hosting"])
        #expect(redundantTransformFlagConvert.hostingOptions.transformForStaticHosting          == noFlagConvert.hostingOptions.transformForStaticHosting)
        #expect(redundantTransformFlagConvert.hostingOptions.omitContentFromStaticHostingOutput == noFlagConvert.hostingOptions.omitContentFromStaticHostingOutput)
        #expect(redundantTransformFlagConvert.hostingOptions.transformForStaticHostingOptions   == noFlagConvert.hostingOptions.transformForStaticHostingOptions)
        
        let redundantExperimentalFlagConvert = try Docc.Convert.parse(["--experimental-transform-for-static-hosting-with-content"])
        #expect(redundantExperimentalFlagConvert.hostingOptions.transformForStaticHosting          == noFlagConvert.hostingOptions.transformForStaticHosting)
        #expect(redundantExperimentalFlagConvert.hostingOptions.omitContentFromStaticHostingOutput == noFlagConvert.hostingOptions.omitContentFromStaticHostingOutput)
        #expect(redundantExperimentalFlagConvert.hostingOptions.transformForStaticHostingOptions   == noFlagConvert.hostingOptions.transformForStaticHostingOptions)
    }
    
    @Test
    func warnsAboutUnsupportedCombinationOfStaticHostingFlags() throws {
        let originalErrorLogHandle = Docc.Convert._errorLogHandle
        let originalDiagnosticFormattingOptions = Docc.Convert._diagnosticFormattingOptions
        defer {
            Docc.Convert._errorLogHandle = originalErrorLogHandle
            Docc.Convert._diagnosticFormattingOptions = originalDiagnosticFormattingOptions
        }
        let logStorage = LogHandle.LogStorage()
        Docc.Convert._errorLogHandle = .memory(logStorage)
        Docc.Convert._diagnosticFormattingOptions = .formatConsoleOutputForTools
        
        // The feature is enabled when no flag is passed.
        let convert = try Docc.Convert.parse([
            "--transform-for-static-hosting-without-content",
            "--no-transform-for-static-hosting",
        ])
        #expect(convert.hostingOptions.transformForStaticHostingOptions == .noTransform)
        
        #expect(logStorage.text == """
        warning: Passing '--transform-for-static-hosting-without-content' has no effect when combined with '--no-transform-for-static-hosting'.
        
        """)
        
        let convertForStaticHostingWithoutContent = try Docc.Convert.parse([
            "--canonical-location", "https://example.com/canonical/base/path",
            "--transform-for-static-hosting-without-content",
        ])
        #expect(convertForStaticHostingWithoutContent.hostingOptions.transformForStaticHostingOptions == .withoutContent)
        #expect(convertForStaticHostingWithoutContent.hostingOptions.canonicalLocation == nil)
        #expect(logStorage.text.contains("Passing '--canonical-location' has no effect when combined with '--transform-for-static-hosting-without-content'."))
    }
    
    @Test
    func parsingExplicitDiagnosticSeverities() throws {
        // The feature is enabled when no flag is passed.
        let noFlagConvert = try Docc.Convert.parse([])
        #expect(noFlagConvert.diagnosticOptions.warningGroupsWithErrorSeverity == [])
        #expect(noFlagConvert.diagnosticOptions.warningGroupsWithWarningSeverity == [])
        
        // The flags can be used to specify explicit diagnostic severities
        let explicitlySetSeverities = try Docc.Convert.parse(["--Wwarning", "First", "--Wwarning", "Second", "--Werror", "Third"])
        #expect(explicitlySetSeverities.diagnosticOptions.warningGroupsWithErrorSeverity   == ["Third"])
        #expect(explicitlySetSeverities.diagnosticOptions.warningGroupsWithWarningSeverity == ["First", "Second"])
        
        let explicitlySetSeveritiesWithSingleDash = try Docc.Convert.parse(["-Wwarning", "First", "-Wwarning", "Second", "-Werror", "Third"])
        #expect(explicitlySetSeveritiesWithSingleDash.diagnosticOptions.warningGroupsWithErrorSeverity   == ["Third"])
        #expect(explicitlySetSeveritiesWithSingleDash.diagnosticOptions.warningGroupsWithWarningSeverity == ["First", "Second"])
        
        // It's allowed (but redundant) to repeat the same configuration
        let repeatedSeverity = try Docc.Convert.parse(["--Wwarning", "Something", "--Wwarning", "Something"])
        #expect(repeatedSeverity.diagnosticOptions.warningGroupsWithErrorSeverity   == [])
        #expect(repeatedSeverity.diagnosticOptions.warningGroupsWithWarningSeverity == ["Something", "Something"], "The duplication doesn't matter. Later stages turn this into a Set")
        
        // Specifying both an explicit warning severity and error severity for the same diagnostic raises a warning.
        let conflictingSeverity = try Docc.Convert.parse(["--Wwarning", "First", "--Werror", "First", "--Werror", "Second"])
        #expect(conflictingSeverity.diagnosticOptions.warningGroupsWithErrorSeverity   == ["Second"], "'First' is excluded from both lists")
        #expect(conflictingSeverity.diagnosticOptions.warningGroupsWithWarningSeverity == [],         "'First' is excluded from both lists")
    }
    
    @Test
    func parsingJSONOutputFormat() throws {
        // The default output format is JSON
        let noFlagConvert = try Docc.Convert.parse([])
        #expect(noFlagConvert.inputsAndOutputs.outputFormat == .json)
        
        // It's allowed (but redundant) to explicitly specify "json" as the output format
        let redundantJSONOutput = try Docc.Convert.parse(["--output-format", "json"])
        #expect(redundantJSONOutput.inputsAndOutputs.outputFormat == .json)
    }
    
    @Test(arguments: [
        "experimental-html-for-development",
        "experimental-html",
                     "html",
    ])
    func parsingHTMLOutputFormat(spelling: String) throws {
        let htmlOutput = try Docc.Convert.parse(["--output-format", spelling])
        #expect(htmlOutput.inputsAndOutputs.outputFormat == .experimentalHTML)
    }

    @Test
    func parsingCanonicalLocationAlongsideHostingBasePath() throws {
        let convert = try Docc.Convert.parse([
            "--canonical-location", "https://example.com/canonical/base/path",
            "--hosting-base-path", "/hosting/base/path",
        ])
        #expect(convert.hostingOptions.canonicalLocation?.absoluteString == "https://example.com/canonical/base/path")
        #expect(convert.hostingOptions.hostingBasePath == "/hosting/base/path")
    }

    @Test(arguments: [
        (location: "/canonical", message: "A relative URL isn't valid for '--canonical-location'. Canonical links identify the preferred published location independently of where the documentation is viewed. Provide an absolute HTTP or HTTPS URL with a scheme and host, for example 'https://example.com/canonical'."),
        (location: "https:///canonical", message: "A URL without a host doesn't identify where the documentation is published. Include a host in '--canonical-location', for example 'https://example.com/canonical'."),
        (location: "ftp://example.com", message: "Canonical links identify web pages served over HTTP or HTTPS. Use an 'http' or 'https' URL for '--canonical-location'."),
        (location: "https://[invalid", message: "The value 'https://[invalid' is not a valid URL for '--canonical-location'. Provide an absolute HTTP or HTTPS URL, for example 'https://example.com/canonical'."),
    ])
    func rejectsInvalidCanonicalLocation(location: String, message: String) throws {
        let error = try #require(throws: (any Error).self) {
            try Docc.Convert.parse(["--canonical-location", location])
        }
        #expect(Docc.Convert.message(for: error) == "The value '\(location)' is invalid for '--canonical-location <canonical-location>': \(message)")
    }
    
    @Test(arguments: [
        (location: "https://user@example.com", expectedLocation: "https://example.com", warningKinds: ["UserInfo"], expectedQuery: nil, expectedFragment: nil),
        (location: "https://:password@example.com", expectedLocation: "https://example.com", warningKinds: ["UserInfo"], expectedQuery: nil, expectedFragment: nil),
        (location: "https://user:password@example.com", expectedLocation: "https://example.com", warningKinds: ["UserInfo"], expectedQuery: nil, expectedFragment: nil),
        (location: "https://example.com?version=canonical", expectedLocation: "https://example.com", warningKinds: ["Query"], expectedQuery: "version=canonical", expectedFragment: nil),
        (location: "https://example.com#canonical", expectedLocation: "https://example.com", warningKinds: ["Fragment"], expectedQuery: nil, expectedFragment: "canonical"),
        (location: "https://@example.com?#", expectedLocation: "https://example.com", warningKinds: ["UserInfo", "Query", "Fragment"], expectedQuery: "", expectedFragment: ""),
        (location: "https://user:password@example.com:8443/canonical/documentation/?version=canonical#section",
         expectedLocation: "https://example.com:8443/canonical/",
         warningKinds: ["UserInfo", "Query", "Fragment", "DocumentationPath"], expectedQuery: "version=canonical", expectedFragment: "section"),
        (location: "http://example.com:8080/canonical", expectedLocation: "http://example.com:8080/canonical", warningKinds: [], expectedQuery: nil, expectedFragment: nil),
    ])
    func recoversFromUnexpectedCanonicalLocationComponents(location: String, expectedLocation: String, warningKinds: [String], expectedQuery: String?, expectedFragment: String?) throws {
        let originalErrorLogHandle = Docc.Convert._errorLogHandle
        let originalDiagnosticFormattingOptions = Docc.Convert._diagnosticFormattingOptions
        defer {
            Docc.Convert._errorLogHandle = originalErrorLogHandle
            Docc.Convert._diagnosticFormattingOptions = originalDiagnosticFormattingOptions
        }
        let logStorage = LogHandle.LogStorage()
        Docc.Convert._errorLogHandle = .memory(logStorage)
        Docc.Convert._diagnosticFormattingOptions = .formatConsoleOutputForTools
        
        var convert = try Docc.Convert.parse(["--canonical-location", location])
        #expect(convert.hostingOptions.canonicalLocation?.absoluteString == expectedLocation)
        let warningMessages = [
            "UserInfo": """
            warning: Username and password information in a canonical location is a security risk [CanonicalLocationValidation]
            Clear text username and password information in the canonical location could compromise those credentials. DocC writes canonical links without these credentials.
            
            """,
            "DocumentationPath": """
            warning: Redundant '/documentation' suffix in canonical location [CanonicalLocationValidation]
            Documentation pages have a '/documentation' prefix. DocC ignores this '/documentation' suffix to avoid writing canonical locations with '/documentation/documentation' paths.
            
            """,
        ]
        let expectedWarnings = try warningKinds.map { kind in
            if kind == "Query" {
                let query = try #require(expectedQuery)
                return """
                warning: Query '\(query)' provided for canonical location base [CanonicalLocationValidation]
                DocC uses the provided canonical location as a base and appends each page's path to compute each page's absolute canonical location. DocC writes canonical links without this query.

                """
            }
            if kind == "Fragment" {
                let fragment = try #require(expectedFragment)
                return """
                warning: Fragment '\(fragment)' provided for canonical location base [CanonicalLocationValidation]
                DocC removes the fragment because the canonical location is a base URL for all pages, not a link to a section of one page.

                """
            }
            return try #require(warningMessages[kind])
        }.joined()
        #expect(logStorage.text == expectedWarnings)
        
        try convert.hostingOptions.validate()
        #expect(convert.hostingOptions.canonicalLocation?.absoluteString == expectedLocation)
        #expect(logStorage.text == expectedWarnings)
    }
    
    @Test(arguments: [
        (path: "/canonical/base/path/documentation", expectedPath: "/canonical/base/path/"),
        (path: "/canonical/base/path/documentation/", expectedPath: "/canonical/base/path/"),
        (path: "/documentation", expectedPath: "/"),
        (path: "/canonical/base/path/Documentation", expectedPath: "/canonical/base/path/"),
        (path: "/canonical%20base/documentation", expectedPath: "/canonical%20base/"),
    ])
    func removesTrailingDocumentationInCanonicalLocationWithWarning(path: String, expectedPath: String) throws {
        let originalErrorLogHandle = Docc.Convert._errorLogHandle
        let originalDiagnosticFormattingOptions = Docc.Convert._diagnosticFormattingOptions
        defer {
            Docc.Convert._errorLogHandle = originalErrorLogHandle
            Docc.Convert._diagnosticFormattingOptions = originalDiagnosticFormattingOptions
        }
        let logStorage = LogHandle.LogStorage()
        Docc.Convert._errorLogHandle = .memory(logStorage)
        Docc.Convert._diagnosticFormattingOptions = .formatConsoleOutputForTools
        
        let location = "https://example.com\(path)"
        let convert = try Docc.Convert.parse(["--canonical-location", location])
        #expect(convert.hostingOptions.canonicalLocation?.absoluteString == "https://example.com\(expectedPath)")
        #expect(logStorage.text == ("""
        warning: Redundant '/documentation' suffix in canonical location [CanonicalLocationValidation]
        Documentation pages have a '/documentation' prefix. DocC ignores this '/documentation' suffix to avoid writing canonical locations with '/documentation/documentation' paths.
        
        """))
    }
    
    @Test
    func parsingExternalLinkSupportFlag() throws {
        // The feature is enabled when no flag is passed.
        let noFlagConvert = try Docc.Convert.parse([])
        #expect(noFlagConvert.featureFlags.enableLinkHierarchySerialization == false)
        
        // It's allowed to pass the previous "--enable-experimental-..." flag.
        let oldFlagConvert = try Docc.Convert.parse(["--enable-experimental-external-link-support"])
        #expect(oldFlagConvert.featureFlags.enableLinkHierarchySerialization == true)
        
        // It's allowed to pass the redundant "--enable-..." flag.
        let enabledFlagConvert = try Docc.Convert.parse(["--enable-external-link-support"])
        #expect(enabledFlagConvert.featureFlags.enableLinkHierarchySerialization == true)
        
        // Passing the "--disable-..." flag turns of the feature.
        let disabledFlagConvert = try Docc.Convert.parse(["--disable-external-link-support"])
        #expect(disabledFlagConvert.featureFlags.enableLinkHierarchySerialization == false)
    }
    
    // This test calls ``ConvertOptions.infoPlistFallbacks._unusedVersionForBackwardsCompatibility`` which is deprecated.
    // Deprecating the test silences the deprecation warning when running the tests. It doesn't skip the test.
    @available(*, deprecated) // We'll probably keep this deprecated property for a long time for backwards compatibility.
    @Test
    func parsingDeprecatedVersionFlag() throws {
        let noFlagConvert = try Docc.Convert.parse([])
        #expect(noFlagConvert.infoPlistFallbacks._unusedVersionForBackwardsCompatibility == nil)
        
        let enabledFlagConvert = try Docc.Convert.parse(["--fallback-bundle-version", "1.2.3"])
        #expect(enabledFlagConvert.infoPlistFallbacks._unusedVersionForBackwardsCompatibility == "1.2.3")
    }
}
