/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2023-2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/

public import Markdown
public import SymbolKit

/// Documentation about the response for an HTTP request symbol.
public struct HTTPResponse {
    /// The HTTP status code of the response.
    public var statusCode: UInt
    /// The HTTP code description string.
    public var reason: String?
    /// The media type of the response.
    /// 
    /// Value might be undefined initially when first extracted from markdown.
    public var mediaType: String?
    /// The content that describe the response.
    public var contents: [any Markup]
    /// The symbol graph symbol representing this response.
    public var symbol: SymbolGraph.Symbol?
    
    /// Initialize a value to describe documentation about a dictionary key for a symbol.
    /// - Parameters:
    ///   - statusCode: The status code of the response.
    ///   - reason: The status reason message of the response.
    ///   - mediaType: The media type of the response.
    ///   - contents: The content that describe this response.
    ///   - symbol: The symbol data extracted from the symbol graph.
    public init(statusCode: UInt, reason: String?, mediaType: String?, contents: [any Markup], symbol: SymbolGraph.Symbol? = nil) {
        self.statusCode = statusCode
        self.reason = reason
        self.mediaType = mediaType
        self.contents = contents
        self.symbol = symbol
    }
}

extension HTTPResponse {
    /// Returns the standard reason for the given HTTP status code, for a response whose documentation doesn't specify a reason.
    ///
    /// - Parameter statusCode: The HTTP status code of the response.
    /// - Returns: The standard reason for the status code, or `nil` if the status code doesn't have one.
    static func defaultReason(forStatusCode statusCode: UInt) -> String? {
        defaultReasons[statusCode]
    }

    private static let defaultReasons: [UInt: String] = [
        100: "Continue",
        101: "Switching Protocols",
        200: "OK",
        201: "Created",
        202: "Accepted",
        203: "Non-Authoritative Information",
        204: "No Content",
        205: "Reset Content",
        206: "Partial Content",
        300: "Multiple Choices",
        301: "Moved Permanently",
        302: "Found",
        303: "See Other",
        304: "Not Modified",
        305: "Use Proxy",
        307: "Temporary Redirect",
        400: "Bad Request",
        401: "Unauthorized",
        402: "Payment Required",
        403: "Forbidden",
        404: "Not Found",
        405: "Method Not Allowed",
        406: "Not Acceptable",
        407: "Proxy Authentication Required",
        408: "Request Time-out",
        409: "Conflict",
        410: "Gone",
        411: "Length Required",
        412: "Precondition Failed",
        413: "Request Entity Too Large",
        414: "Request-URI Too Large",
        415: "Unsupported Media Type",
        416: "Requested range not satisfiable",
        417: "Expectation Failed",
        500: "Internal Server Error",
        501: "Not Implemented",
        502: "Bad Gateway",
        503: "Service Unavailable",
        504: "Gateway Time-out",
        505: "HTTP Version not supported"
    ]
}
