/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2021-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

package import Foundation

@_spi(ExternalLinks) // SPI to set `context.linkResolver.dependencyArchives`
public import SwiftDocC
private import Markdown
private import DocCHTML

#if canImport(os)
private import os
#endif

/// An action that converts a collection of documentation inputs into compiled documentation.
public struct ConvertAction: AsyncAction {
    private let signposter = ConvertActionConverter.signposter
    
    let rootURL: URL?
    let outputLocation: URL
    let htmlTemplateDirectory: URL?
    
    private let emitDigest: Bool
    private let outputFormat: Docc.Convert.OutputFormat
    let treatWarningsAsErrors: Bool
    let experimentalEnableCustomTemplates: Bool
    let enableCustomScripts: Bool
    private let experimentalModifyCatalogWithGeneratedCuration: Bool
    let buildLMDBIndex: Bool
    private let documentationCoverageOptions: DocumentationCoverageOptions
    let diagnosticEngine: DiagnosticEngine

    /// A configuration for how the action should transform the output for static hosting environments
    package enum TransformForStaticHostingOptions: Equatable {
        /// Transform the archive to support static hosting environments and minimal browsing without JavaScript enabled.
        case withContent
        /// Transform the archive to support static hosting environments but requiring JavaScript to render pages.
        case withoutContent
        /// Don't transform the archive to support static hosting environments.
        case noTransform
    }
    
    private let transformForStaticHostingOptions: TransformForStaticHostingOptions
    private let hostingBasePath: String?
    
    let sourceRepository: SourceRepository?
    
    private var inputFileManager: any ReadOnlyFileManagerProtocol
    private var outputFileManager: any FileManagerProtocol

    private let temporaryDirectory: URL
    
    private let diagnosticWriterOptions: (formatting: DiagnosticFormattingOptions, baseURL: URL)

    /// Initializes the action with the given validated options.
    /// 
    /// - Parameters:
    ///   - documentationBundleURL: The root of the documentation catalog to convert.
    ///   - outOfProcessResolver: An out-of-process resolver that
    ///   - analyze: `true` if the convert action should override the provided `diagnosticLevel` with `.information`, otherwise `false`.
    ///   - outputLocation: The location where the convert action will write the built documentation output.
    ///   - htmlTemplateDirectory: The location of the HTML template to use as a base for the built documentation output.
    ///   - emitDigest: Whether the conversion should create metadata files, such as linkable entities information.
    ///   - currentPlatforms: The current version and beta information for platforms that may be encountered while processing symbol graph files.
    ///   - buildIndex: Whether or not the convert action should emit an LMDB representation of the navigator index.
    /// 
    ///     A JSON representation is built and emitted regardless of this value.
    ///   - inputFileManager: The file manager that the convert action uses to read data from files.
    ///   - outputFileManager: The file manager that the convert action uses to create directories and write data to files.
    ///   - outputFormat: The format that the convert action will output the documentation in when writing to the output location.
    ///   - documentationCoverageOptions: Indicates whether or not to generate coverage output and at what level.
    ///   - catalogDiscoveryOptions: Options to configure how the converter discovers documentation catalogs.
    ///   - diagnosticLevel: The level above which diagnostics will be filtered out. This filter level is inclusive, i.e. if a level of `DiagnosticSeverity.information` is specified, diagnostics with a severity up to and including `.information` will be printed.
    ///   - diagnosticEngine: The engine that will collect and emit diagnostics during this action.
    ///   - diagnosticFilePath: The path to a file where the convert action should write diagnostic information.
    ///   - formatConsoleOutputForTools: `true` if the convert action should write diagnostics to the console in a format suitable for parsing by an IDE or other tool, otherwise `false`.
    ///   - inheritDocs: `true` if the convert action should retain the original documentation content for inherited symbols, otherwise `false`.
    ///   - treatWarningsAsErrors: `true` if the convert action should treat warnings as errors, otherwise `false`.
    ///   - diagnosticIDsWithWarningSeverity: A list of diagnostic identifiers that are explicitly lowered to a "warning" severity.
    ///   - diagnosticIDsWithErrorSeverity: A list of diagnostic identifiers that are explicitly raised to an "error" severity.
    ///   - experimentalEnableCustomTemplates: `true` if the convert action should enable support for custom "header.html" and "footer.html" template files, otherwise `false`.
    ///   - enableCustomScripts: `true` if the convert action should copy a "custom.js" file (and any JavaScript files that it can import) into the output's "custom-scripts" directory, otherwise `false`.
    ///   - experimentalModifyCatalogWithGeneratedCuration: `true` if the convert action should write documentation extension files containing markdown representations of DocC's automatic curation into the `documentationBundleURL`, otherwise `false`.
    ///   - featureFlags: A collection of feature flags that the convert action uses to enable or disable certain optional behaviors.
    ///   - transformForStaticHostingOptions: Options to configure how the convert action transforms the built documentation archive so that it supports a static hosting environment.
    ///   - allowArbitraryCatalogDirectories: `true` if the convert action should consider the root location as a documentation catalog if it doesn't discover another catalog, otherwise `false`.
    ///   - hostingBasePath: The base path where the built documentation archive will be hosted at.
    ///   - sourceRepository: The source repository where the documentation's sources are hosted.
    ///   - temporaryDirectory: The location where the convert action should write temporary files while converting the documentation.
    ///   - dependencies: A list of URLs to already built documentation archives that this documentation depends on.
    package init(
        documentationBundleURL: URL?,
        outOfProcessResolver: OutOfProcessReferenceResolver?,
        analyze: Bool,
        outputLocation: URL,
        htmlTemplateDirectory: URL?,
        emitDigest: Bool,
        currentPlatforms: [String : PlatformVersion]?,
        buildIndex: Bool = false,
        inputFileManager: (any ReadOnlyFileManagerProtocol)? = nil,
        outputFileManager: any FileManagerProtocol = FileManager.default,
        temporaryDirectory: URL,
        outputFormat: Docc.Convert.OutputFormat = .json,
        documentationCoverageOptions: DocumentationCoverageOptions = .noCoverage,
        catalogDiscoveryOptions: CatalogDiscoveryOptions = .init(),
        diagnosticLevel: String? = nil,
        diagnosticEngine: DiagnosticEngine? = nil,
        diagnosticFilePath: URL? = nil,
        formatConsoleOutputForTools: Bool = false,
        inheritDocs: Bool = false,
        treatWarningsAsErrors: Bool = false,
        diagnosticIDsWithWarningSeverity: Set<String> = [],
        diagnosticIDsWithErrorSeverity: Set<String> = [],
        experimentalEnableCustomTemplates: Bool = false,
        enableCustomScripts: Bool = true,
        experimentalModifyCatalogWithGeneratedCuration: Bool = false,
        featureFlags: FeatureFlags = .init(),
        transformForStaticHostingOptions: TransformForStaticHostingOptions = .noTransform,
        allowArbitraryCatalogDirectories: Bool = false,
        hostingBasePath: String? = nil,
        sourceRepository: SourceRepository? = nil,
        dependencies: [URL] = []
    ) throws {
        self.rootURL = documentationBundleURL
        self.outputLocation = outputLocation
        self.htmlTemplateDirectory = htmlTemplateDirectory
        self.emitDigest = emitDigest
        self.outputFormat = outputFormat
        self.buildLMDBIndex = buildIndex
        self.inputFileManager = inputFileManager ?? outputFileManager
        self.outputFileManager = outputFileManager
        self.temporaryDirectory = temporaryDirectory
        self.documentationCoverageOptions = documentationCoverageOptions
        self.transformForStaticHostingOptions = transformForStaticHostingOptions
        self.hostingBasePath = hostingBasePath
        self.sourceRepository = sourceRepository
        
        let filterLevel: DiagnosticSeverity
        if analyze {
            filterLevel = .information
        } else {
            filterLevel = DiagnosticSeverity(diagnosticLevel) ?? .warning
        }
        
        let formattingOptions: DiagnosticFormattingOptions
        if formatConsoleOutputForTools || diagnosticFilePath != nil {
            formattingOptions = [.formatConsoleOutputForTools]
        } else {
            formattingOptions = []
        }
        self.diagnosticWriterOptions = (
            formattingOptions,
            documentationBundleURL ?? URL(fileURLWithPath: outputFileManager.currentDirectoryPath)
        )
        
        self.treatWarningsAsErrors = treatWarningsAsErrors

        self.experimentalEnableCustomTemplates = experimentalEnableCustomTemplates
        self.enableCustomScripts = enableCustomScripts
        self.experimentalModifyCatalogWithGeneratedCuration = experimentalModifyCatalogWithGeneratedCuration
        
        let engine = diagnosticEngine ?? DiagnosticEngine(treatWarningsAsErrors: treatWarningsAsErrors)
        // Set these properties even if the caller passed a base diagnostic engine
        engine.filterLevel = filterLevel
        engine.diagnosticIDsWithWarningSeverity = diagnosticIDsWithWarningSeverity
        engine.diagnosticIDsWithErrorSeverity   = diagnosticIDsWithErrorSeverity
        if let diagnosticFilePath {
            engine.add(DiagnosticFileWriter(outputPath: diagnosticFilePath, fileManager: self.outputFileManager))
        }
        
        self.diagnosticEngine = engine
        
        var configuration = DocumentationContext.Configuration()
        configuration.featureFlags = featureFlags
        configuration.externalMetadata.diagnosticLevel = filterLevel
        configuration.externalMetadata.currentPlatforms = currentPlatforms

        // Inject user-set flags.
        configuration.externalMetadata.inheritDocs = inheritDocs
        
        switch documentationCoverageOptions.level {
        case .detailed, .brief:
            configuration.experimentalCoverageConfiguration.shouldStoreManuallyCuratedReferences = true
        case .none:
            break
        }
        
        if let outOfProcessResolver {
            configuration.externalDocumentationConfiguration.sources[outOfProcessResolver.id] = outOfProcessResolver
            configuration.externalDocumentationConfiguration.globalSymbolResolver = outOfProcessResolver
        }
        configuration.externalDocumentationConfiguration.dependencyArchives = dependencies
        
        let (inputs, dataProvider) = try signposter.withIntervalSignpost("Discover inputs", id: signposter.makeSignpostID()) { [fileManager = self.inputFileManager] in
            try DocumentationContext.InputsProvider(fileManager: fileManager)
            .inputsAndDataProvider(
                startingPoint: documentationBundleURL,
                allowArbitraryCatalogDirectories: allowArbitraryCatalogDirectories,
                options: catalogDiscoveryOptions
            )
        }

        self.configuration = configuration
        
        self.inputs = inputs
        self.dataProvider = dataProvider
    }
    
    let configuration: DocumentationContext.Configuration
    private let inputs: DocumentationContext.Inputs
    private let dataProvider: any DataProvider
    
    /// A block of extra work that tests perform to affect the time it takes to convert documentation
    var _extraTestWork: (() async -> Void)?

    /// Converts each eligible file from the source documentation bundle,
    /// saves the results in the given output alongside the template files.
    public func perform(logHandle: inout LogHandle) async throws -> ActionResult {
        try await perform(logHandle: &logHandle).0
    }
    
    func perform(logHandle: inout LogHandle) async throws -> (ActionResult, DocumentationContext) {
        // FIXME: Use `defer` again when the asynchronous defer-statement miscompilation (rdar://137774949) is fixed.
        let temporaryFolder = try Self.createUniqueDirectory(
            inside: temporaryDirectory,
            template: nil,
            fileManager: outputFileManager
        )
        
        do {
            let result = try await _perform(logHandle: &logHandle, temporaryFolder: temporaryFolder)

            diagnosticEngine.flush()
            try? outputFileManager.removeItem(at: temporaryFolder)
            return result
        } catch {
            diagnosticEngine.flush()
            try? outputFileManager.removeItem(at: temporaryFolder)
            throw error
        }
    }
    
    private func _perform(logHandle: inout LogHandle, temporaryFolder: URL) async throws -> (ActionResult, DocumentationContext) {
        let convertSignpostHandle = signposter.beginInterval("Convert", id: signposter.makeSignpostID())
        defer {
            signposter.endInterval("Convert", convertSignpostHandle)
        }
        
        // Populate the directory with the initial files
        switch outputFormat {
            case .json:
                if let htmlTemplateDirectory {
                    try inputFileManager.copyItem(
                        at: htmlTemplateDirectory,
                        to: temporaryFolder,
                        writingUsing: outputFileManager
                    )
                }
            case .experimentalHTML:
                for file in DocCHTML.StaticResources.allFiles {
                    try outputFileManager.createFile(at: temporaryFolder.appendingPathComponent(file.filename), contents: file.data)
                }
            if let htmlTemplateDirectory {
                for fileName in ["favicon.ico", "favicon.svg"] {
                    try? inputFileManager.copyItem(
                        at: htmlTemplateDirectory.appendingPathComponent(fileName, isDirectory: false),
                        to:       temporaryFolder.appendingPathComponent(fileName, isDirectory: false),
                        writingUsing: outputFileManager
                    )
                }
            }
        }

        // Add the default diagnostic console writer now that we know what log handle it should write to.
        if !diagnosticEngine.hasConsumer(matching: { $0 is DiagnosticConsoleWriter }) {
            diagnosticEngine.add(
                DiagnosticConsoleWriter(
                    logHandle,
                    formattingOptions: diagnosticWriterOptions.formatting,
                    baseURL: diagnosticWriterOptions.baseURL,
                    dataProvider: dataProvider
                )
            )
        }
        
        // The converter has already emitted its diagnostics to the diagnostic engine.
        // Track additional diagnostics separately to avoid repeating the converter's diagnostics.
        var postConversionDiagnostics: [Diagnostic] = []
        let totalTimeMetric = benchmark(begin: Benchmark.Duration(id: "convert-total-time"))
        
        // FIXME: Use `defer` here again when the miscompilation of this asynchronous defer-statement (rdar://137774949) is fixed.
//        defer {
//            diagnosticEngine.flush()
//        }
        
        // Run any extra work that the test may have injected
        await _extraTestWork?()
        
        // FIXME: Use `defer` here again when the miscompilation of this asynchronous defer-statement (rdar://137774949) is fixed.
//        let temporaryFolder = try createTempFolder(with: htmlTemplateDirectory)
//        defer {
//            try? outputFileManager.removeItem(at: temporaryFolder)
//        }

        let indexHTML: URL?
        if let htmlTemplateDirectory, outputFormat == .json {
            let indexHTMLUrl = temporaryFolder.appendingPathComponent(
                HTMLTemplate.indexFileName.rawValue,
                isDirectory: false
            )
            indexHTML = indexHTMLUrl

            let customHostingBasePathProvided = !(hostingBasePath?.isEmpty ?? true)
            if customHostingBasePathProvided {
                let data = try StaticHostableTransformer.indexHTMLData(
                    in: htmlTemplateDirectory,
                    with: hostingBasePath,
                    fileManager: inputFileManager
                )
                
                // A hosting base path was provided which means we need to replace the standard
                // 'index.html' file with the transformed one.
                try outputFileManager.createFile(at: indexHTMLUrl, contents: data)
            }
            
            let indexHTMLTemplateURL = temporaryFolder.appendingPathComponent(
                HTMLTemplate.templateFileName.rawValue,
                isDirectory: false
            )
            
            // Delete any existing 'index-template.html' file that
            // was copied into the temporary output directory with the
            // HTML template.
            try? outputFileManager.removeItem(at: indexHTMLTemplateURL)
        } else {
            indexHTML = nil
        }
        
        let coverageAction = CoverageAction(
            documentationCoverageOptions: documentationCoverageOptions,
            workingDirectory: temporaryFolder,
            fileManager: outputFileManager)

        let indexer = try Indexer(outputURL: temporaryFolder, fileManager: outputFileManager, bundleID: inputs.id)

        if enableCustomScripts, let error = findMultipleCustomScriptsEntryPoints(inputs: inputs) {
            diagnosticEngine.emit(error)
        }
        
        let registerInterval = signposter.beginInterval("Register", id: signposter.makeSignpostID())
        let context = try await DocumentationContext(inputs: inputs, dataProvider: dataProvider, diagnosticEngine: diagnosticEngine, configuration: configuration)
        signposter.endInterval("Register", registerInterval)
        
        if enableCustomScripts, inputs.customScriptsEntryPoint != nil {
            diagnosticEngine.emit(findDuplicateJavaScriptFileNames(inputs: inputs, context: context))
        }
        
        let outputConsumer = ConvertFileWritingConsumer(
            targetFolder: temporaryFolder,
            catalogRootFolder: rootURL,
            inputFileManager: inputFileManager,
            outputFileManager: outputFileManager,
            context: context,
            indexer: indexer,
            enableCustomTemplates: experimentalEnableCustomTemplates,
            enableCustomScripts: enableCustomScripts,
            // Don't transform for static hosting if the `FileWritingHTMLContentConsumer` will create per-page index.html files
            transformForStaticHostingIndexHTML: transformForStaticHostingOptions == .withoutContent ? indexHTML : nil,
            inputsID: inputs.id
        )
        
        let htmlConsumer: (any HTMLContentConsumer)?
        if outputFormat == .experimentalHTML {
            htmlConsumer = try FullPageHTMLContentConsumer(
                targetFolder: temporaryFolder,
                inputFileManager: inputFileManager,
                outputFileManager: outputFileManager,
                prettyPrint: shouldPrettyPrintOutputHTML,
                customHeader: experimentalEnableCustomTemplates ? inputs.customHeader : nil,
                customFooter: experimentalEnableCustomTemplates ? inputs.customFooter : nil,
                hasFaviconICO: inputs.customFavicon != nil || inputFileManager.fileExists(atPath: temporaryFolder.appendingPathComponent("favicon.ico", isDirectory: false).path),
                hasFaviconSVG: inputFileManager.fileExists(atPath: temporaryFolder.appendingPathComponent("favicon.svg", isDirectory: false).path),
                // Note: static HTML pages don't use the renderer, so they include the custom scripts themselves.
                includesCustomScripts: enableCustomScripts && inputs.customScriptsEntryPoint != nil
            )
        } else if transformForStaticHostingOptions == .withContent, let indexHTML {
            htmlConsumer = try FileWritingHTMLContentConsumer(
                targetFolder: temporaryFolder,
                inputFileManager: inputFileManager,
                outputFileManager: outputFileManager,
                htmlTemplate: indexHTML,
                customHeader: experimentalEnableCustomTemplates ? inputs.customHeader : nil,
                customFooter: experimentalEnableCustomTemplates ? inputs.customFooter : nil
            )
        } else {
            htmlConsumer = nil
        }

        if experimentalModifyCatalogWithGeneratedCuration, let catalogURL = rootURL {
            let writer = GeneratedCurationWriter(context: context, catalogURL: catalogURL, outputURL: catalogURL)
            let curation = try writer.generateDefaultCurationContents()
            for (url, updatedContent) in curation {
                guard let data = updatedContent.data(using: .utf8) else { continue }
                try? outputFileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: nil)
                try? outputFileManager.createFile(at: url, contents: data, options: .atomic)
            }
        }
        
        do {
            let processInterval = signposter.beginInterval("Process", id: signposter.makeSignpostID())
            try await ConvertActionConverter.convert(
                context: context,
                outputConsumer: outputConsumer,
                htmlContentConsumer: htmlConsumer,
                sourceRepository: sourceRepository,
                emitDigest: emitDigest,
                documentationCoverageOptions: documentationCoverageOptions
            )
            signposter.endInterval("Process", processInterval)
        }

        var didEncounterError = context.diagnosticEngine.diagnostics.containsAnyError
        let hasTutorial = context.knownPages.contains(where: {
            guard let kind = try? context.entity(with: $0).kind else { return false }
            return kind == .tutorial || kind == .tutorialArticle
        })
        // Warn the user if the catalog is a tutorial but does not contains a table of contents and provide template content to fix this issue.
        if context.tutorialTableOfContentsReferences.isEmpty, hasTutorial {
            let tableOfContentsFilename = CatalogTemplateKind.tutorialTopLevelFilename
            let source = rootURL?.appendingPathComponent(tableOfContentsFilename)
            var replacements = [Solution.Replacement]()
            if let tableOfContentsTemplate = CatalogTemplateKind.tutorialTemplateFiles(inputs.displayName)[tableOfContentsFilename] {
                replacements.append(
                    .init(
                        range: .init(line: 1, column: 1, source: source) ..< .init(line: 1, column: 1, source: source),
                        replacement: tableOfContentsTemplate
                    )
                )
            }
            postConversionDiagnostics.append(
                Diagnostic(
                    source: source,
                    severity: .warning,
                    identifier: "MissingTableOfContentsPage",
                    summary: "Missing tutorial table of contents (`@Tutorials`) page",
                    explanation: "`@Tutorial` and `@Article` pages require a `@Tutorials` table of content page to define your documentation's hierarchy and recommended reading order.",
                    solutions: [
                        Solution(
                            summary: "Create a `@Tutorials` table of contents page",
                            replacements: replacements
                        )
                    ]
                )
            )
        }
        
        // Finalize the indexing process and collect encountered diagnostics.
        let finalizeNavigationIndexMetric = benchmark(begin: Benchmark.Duration(id: "finalize-navigation-index"))

        // Always emit a JSON representation of the index but only emit the LMDB
        // index if the user has explicitly opted in with the `--emit-lmdb-index` flag.
        let indexerProblems = signposter.withIntervalSignpost("Finalize navigator index") {
            indexer.finalize(emitJSON: true, emitLMDB: buildLMDBIndex)
        }
        postConversionDiagnostics.append(contentsOf: indexerProblems)

        benchmark(end: finalizeNavigationIndexMetric)
        
        // Output the diagnostics encountered during the convert process to the user.
        diagnosticEngine.emit(postConversionDiagnostics)

        // Stop the "total time" metric here. The moveOutput time isn't very interesting to include in the benchmark.
        // New tasks and computations should be added above this line so that they're included in the benchmark.
        benchmark(end: totalTimeMetric)

        if !didEncounterError {
            let coverageResults = try await coverageAction.perform(logHandle: &logHandle)
            postConversionDiagnostics.append(contentsOf: coverageResults.diagnostics)
        }
        
        didEncounterError = didEncounterError || postConversionDiagnostics.containsAnyError
        
        // We should generally only replace the current build output if we didn't encounter errors during conversion.
        // However, if the `emitDigest` flag is true, we should replace the current output with our digest of diagnostics.
        // FIXME: We no longer output a diagnostics file in the output. We can remove the `emitDigest` check below.
        if !didEncounterError || emitDigest {
            try moveOutput(from: temporaryFolder, to: outputLocation)
        }

        // Log the output size.
        benchmark(
            add: Benchmark.ArchiveOutputSize(
                archiveDirectory: outputLocation,
                fileManager: outputFileManager
            )
        )
        benchmark(
            add: Benchmark.DataDirectoryOutputSize(
                dataDirectory: outputLocation.appendingPathComponent(
                    NodeURLGenerator.Path.dataFolderName,
                    isDirectory: true
                ),
                fileManager: outputFileManager
            )
        )
        benchmark(
            add: Benchmark.IndexDirectoryOutputSize(
                indexDirectory: outputLocation.appendingPathComponent(
                    NodeURLGenerator.Path.indexFolderName,
                    isDirectory: true
                ),
                fileManager: outputFileManager
            )
        )
        
        if Benchmark.main.isEnabled {
            // Write the benchmark files directly in the target directory.
            let outputConsumer = ConvertFileWritingConsumer(
                targetFolder: outputLocation,
                catalogRootFolder: rootURL,
                inputFileManager: inputFileManager,
                outputFileManager: outputFileManager,
                context: context,
                indexer: nil,
                transformForStaticHostingIndexHTML: nil,
                inputsID: inputs.id
            )

            try outputConsumer.consume(benchmarks: Benchmark.main)
        }

        return (ActionResult(didEncounterError: didEncounterError, outputs: [outputLocation]), context)
    }
    
    func createTempFolder(with templateURL: URL?) throws -> URL {
        return try Self.createUniqueDirectory(inside: temporaryDirectory, template: templateURL, fileManager: outputFileManager)
    }

    func moveOutput(from: URL, to: URL) throws {
        try signposter.withIntervalSignpost("Move output") {
            try Self.moveOutput(from: from, to: to, fileManager: outputFileManager)
        }
    }
    
    /// Returns an error if the catalog has more than one `custom.js` file, or `nil` if it has at most one.
    ///
    /// The catalog's `custom.js` file is the entry point of its custom scripts, so DocC can't choose one if there are several.
    private func findMultipleCustomScriptsEntryPoints(inputs: DocumentationContext.Inputs) -> Diagnostic? {
        let entryPoints = inputs.miscResourceURLs
            .filter(DocumentationCatalogFileTypes.isCustomScriptsEntryPoint)
            .sorted(by: \.path)
        guard entryPoints.count > 1 else {
            return nil
        }
        let startOfFile = SourceLocation(line: 1, column: 1, source: nil)
        let fileName = DocumentationCatalogFileTypes.customScriptsEntryPointFileName
        return Diagnostic(
            source: nil,
            // This is an error (instead of a warning) because running the wrong `custom.js` file can severely impact the website's behavior.
            severity: .error,
            identifier: "org.swift.docc.MultipleCustomScriptsEntryPoints",
            summary: "Multiple '\(fileName)' files; a documentation catalog can only have one",
            explanation: """
            DocC runs the catalog's '\(fileName)' file, the entry point of its custom scripts, on every documentation page. \
            Rename or remove all but one of the '\(fileName)' files.
            """,
            notes: entryPoints.map { entryPoint in
                Diagnostic.Note(source: entryPoint, range: startOfFile..<startOfFile, message: "Duplicate '\(fileName)' file")
            }
        )
    }
    
    /// Returns a warning for each JavaScript file that DocC copies into the archive and that shares its name with other files in the catalog,
    /// or an empty array if no copied JavaScript file shares its name.
    ///
    /// When the catalog has a `custom.js` file, DocC also copies the catalog's other JavaScript files into the archive's custom scripts directory
    /// so `custom.js` can import them. Because that directory is flat, only one file with each name is copied.
    private func findDuplicateJavaScriptFileNames(inputs: DocumentationContext.Inputs, context: DocumentationContext) -> [Diagnostic] {
        // The JavaScript files that DocC copies into the archive. DocC registers assets by file name (including
        // the extension), so when several files share a name, only one of them is registered and copied.
        let copiedScripts = context.registeredScriptAssets(for: inputs.id)
            .flatMap(\.variants.values)
            .sorted(by: \.lastPathComponent)
        // All the catalog's files, grouped by file name (including the extension).
        let catalogFilesByName = Dictionary(grouping: inputs.miscResourceURLs, by: \.lastPathComponent)
        
        let startOfFile = SourceLocation(line: 1, column: 1, source: nil)
        return copiedScripts.compactMap { copiedScript in
            let fileName = copiedScript.lastPathComponent
            let uncopiedFilesWithSameName = catalogFilesByName[fileName, default: []]
                .filter { $0 != copiedScript }
                .sorted(by: \.path)
            guard !uncopiedFilesWithSameName.isEmpty else {
                return nil
            }
            return Diagnostic(
                source: copiedScript,
                severity: .warning,
                identifier: "org.swift.docc.DuplicateJavaScriptFileName",
                summary: "Multiple JavaScript files named '\(fileName)'; only this one is copied into the documentation archive",
                explanation: """
                DocC copies the catalog's JavaScript files into a single directory in the documentation archive, so `custom.js` can import them. \
                Rename the other files named '\(fileName)' so that they're copied too.
                """,
                notes: uncopiedFilesWithSameName.map { uncopiedFile in
                    Diagnostic.Note(
                        source: uncopiedFile,
                        range: startOfFile..<startOfFile,
                        message: "This file isn't copied because another JavaScript file has the same name."
                    )
                }
            )
        }
    }
}
