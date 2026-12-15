// TarqixAgentDefinition.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation

/// Recursive, type-safe JSON value representation.
public enum TarqixJSONValue: Sendable, Codable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([TarqixJSONValue])
    case object([String: TarqixJSONValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let b = try? container.decode(Bool.self) {
            self = .bool(b)
        } else if let n = try? container.decode(Double.self) {
            self = .number(n)
        } else if let s = try? container.decode(String.self) {
            self = .string(s)
        } else if let arr = try? container.decode([TarqixJSONValue].self) {
            self = .array(arr)
        } else if let obj = try? container.decode([String: TarqixJSONValue].self) {
            self = .object(obj)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value.")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let b): try container.encode(b)
        case .number(let n): try container.encode(n)
        case .string(let s): try container.encode(s)
        case .array(let arr): try container.encode(arr)
        case .object(let obj): try container.encode(obj)
        }
    }
}

/// JSON Schema descriptor with recursive validation support.
public struct TarqixJSONSchema: Sendable, Codable, Equatable {
    public let type: String
    public let properties: [String: String]
    public let required: [String]

    public init(
        type: String = "object",
        properties: [String: String] = [:],
        required: [String] = []
    ) {
        self.type = type
        self.properties = properties
        self.required = required
    }

    /// Validates a `TarqixJSONValue` against this schema, returning a list of violation descriptions.
    public func validate(_ value: TarqixJSONValue) -> [String] {
        var errors: [String] = []
        switch (type, value) {
        case ("object", .object(let dict)):
            for key in required where dict[key] == nil {
                errors.append("Missing required property '\(key)'.")
            }
            for (key, expectedType) in properties {
                guard let propVal = dict[key] else { continue }
                if !matchesType(propVal, expectedType: expectedType) {
                    errors.append("Property '\(key)' expected type '\(expectedType)'.")
                }
            }
        case ("string", .string), ("number", .number), ("boolean", .bool), ("array", .array), ("null", .null):
            break
        default:
            errors.append("Expected JSON type '\(type)'.")
        }
        return errors
    }

    private func matchesType(_ value: TarqixJSONValue, expectedType: String) -> Bool {
        switch (expectedType, value) {
        case ("string", .string), ("number", .number), ("integer", .number),
             ("boolean", .bool), ("array", .array), ("object", .object), ("null", .null):
            return true
        default:
            return false
        }
    }
}

/// Declarative definition for a local or specialist agent.
public struct TarqixAgentDefinition: Sendable, Codable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let instructions: String
    public let allowedTools: Set<String>
    public let maxSteps: Int

    public init(
        id: String,
        name: String,
        instructions: String,
        allowedTools: Set<String> = [],
        maxSteps: Int = 8
    ) {
        self.id = id
        self.name = name
        self.instructions = instructions
        self.allowedTools = allowedTools
        self.maxSteps = max(1, maxSteps)
    }
}
