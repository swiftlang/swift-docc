/*
 This source file is part of the Swift.org open source project

 Copyright (c) 2026 Apple Inc. and the Swift project authors
 Licensed under Apache License v2.0 with Runtime Library Exception

 See https://swift.org/LICENSE.txt for license information
 See https://swift.org/CONTRIBUTORS.txt for Swift project authors
*/


import DocCCommon
import Markdown
import Testing
import SymbolKit

struct ConditionalConformanceTests {
    @Test func conformsWhen() async throws {
        let constraints = [Constraint(kind: .conformance, leftTypeName: "Element", rightTypeName: "Hashable")]
        
        let conditionalConformance = try #require(ConditionalConformance(conformanceConstraints: constraints, availabilityConstraints: nil, options: .init(isLeaf: true, parentName: nil, selfName: "Array")))
        
        let text = conditionalConformance.conformanceText.map { $0.format() }.joined()
        let string = conditionalConformance.conformancePrefix + " " + text

        #expect(string == "Conforms when `Element` conforms to `Hashable`.")
    }
    
    @Test func availableWhen() async throws {
        let constraints = [Constraint(kind: .sameShape, leftTypeName: "Element", rightTypeName: "Hashable")]
        
        let conditionalConformance = try #require(ConditionalConformance(conformanceConstraints: nil, availabilityConstraints: constraints, options: .init(isLeaf: true, parentName: nil, selfName: "something")))
        
        let text = conditionalConformance.conformanceText.map { $0.format() }.joined()
        let string = conditionalConformance.availabilityPrefix + " " + text

        #expect(string == "Available when `Element` is the same shape as `Hashable`.")
    }
    
    @Test func multipleConstraintsForRightType() async throws {
        let constraints = [Constraint(kind: .conformance, leftTypeName: "Element", rightTypeName: "Sendable"), Constraint(kind: .conformance, leftTypeName: "Element", rightTypeName: "Hashable")]
        
        let conditionalConformance = try #require(ConditionalConformance(conformanceConstraints: nil, availabilityConstraints: constraints, options: .init(isLeaf: true, parentName: nil, selfName: "something")))
        
        let text = conditionalConformance.conformanceText.map { $0.format() }.joined()
        let string = conditionalConformance.availabilityPrefix + " " + text

        #expect(string == "Available when `Element` conforms to `Sendable` and `Hashable`.")
    }
    
    @Test func multipleConstraints() async throws {
        let constraints = [Constraint(kind: .sameShape, leftTypeName: "Key", rightTypeName: "Copyable"), Constraint(kind: .sameShape, leftTypeName: "Key", rightTypeName: "Escapable"), Constraint(kind: .conformance, leftTypeName: "Value", rightTypeName: "Copyable"), Constraint(kind: .conformance, leftTypeName: "Value", rightTypeName: "Escapable")]
        
        let conditionalConformance = try #require(ConditionalConformance(conformanceConstraints: constraints, availabilityConstraints: nil, options: .init(isLeaf: true, parentName: nil, selfName: "Something")))
        
        let text = conditionalConformance.conformanceText.map { $0.format() }.joined()
        let string = conditionalConformance.conformancePrefix + " " + text

        #expect(string == "Conforms when `Key` is the same shape as `Copyable`, `Key` is the same shape as `Escapable`, `Value` conforms to `Copyable`, and `Value` conforms to `Escapable`.")
    }
}
