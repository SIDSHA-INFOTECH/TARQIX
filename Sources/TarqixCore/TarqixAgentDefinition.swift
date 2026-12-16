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

/// JSON Schema descriptor with bounded recursive validation support.
/// Supports Draft 2020-12 / JSON Schema subset: `type`, `properties`, `required`,
/// `items`, `enum`, `minimum`, `maximum`, `minLength`, `maxLength`, and `additionalProperties`.
public struct TarqixJSONSchema: Sendable, Codable, Equatable {
    public static let defaultMaxDepth = 16
    public static let defaultMaxProperties = 64
    public static let defaultMaxArrayLength = 256

    public let type: String
    public let schemaProperties: [String: TarqixJSONSchema]
    public let required: [String]
    public let items: [TarqixJSONSchema]?
    public let enumValues: [TarqixJSONValue]?
    public let minimum: Double?
    public let maximum: Double?
    public let minLength: Int?
    public let maxLength: Int?
    public let additionalProperties: Bool?

    private enum CodingKeys: String, CodingKey {
        case type
        case schemaProperties = "properties"
        case required
        case items
        case enumValues = "enum"
        case minimum
        case maximum
        case minLength
        case maxLength
        case additionalProperties
    }

    public init(
        type: String = "object",
        schemaProperties: [String: TarqixJSONSchema] = [:],
        required: [String] = [],
        items: [TarqixJSONSchema]? = nil,
        enumValues: [TarqixJSONValue]? = nil,
        minimum: Double? = nil,
        maximum: Double? = nil,
        minLength: Int? = nil,
        maxLength: Int? = nil,
        additionalProperties: Bool? = nil
    ) {
        self.type = type
        self.schemaProperties = schemaProperties
        self.required = required
        self.items = items
        self.enumValues = enumValues
        self.minimum = minimum
        self.maximum = maximum
        self.minLength = minLength
        self.maxLength = maxLength
        self.additionalProperties = additionalProperties
    }

    /// Backward-compatible convenience initializer for flat `[String: String]` type maps.
    public init(
        type: String = "object",
        properties: [String: String],
        required: [String] = []
    ) {
        self.init(
            type: type,
            schemaProperties: properties.mapValues { TarqixJSONSchema(type: $0) },
            required: required
        )
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decodeIfPresent(String.self, forKey: .type) ?? "object"
        self.schemaProperties = try container.decodeIfPresent([String: TarqixJSONSchema].self, forKey: .schemaProperties) ?? [:]
        self.required = try container.decodeIfPresent([String].self, forKey: .required) ?? []
        if let singleItem = try? container.decodeIfPresent(TarqixJSONSchema.self, forKey: .items) {
            self.items = [singleItem]
        } else {
            self.items = try container.decodeIfPresent([TarqixJSONSchema].self, forKey: .items)
        }
        self.enumValues = try container.decodeIfPresent([TarqixJSONValue].self, forKey: .enumValues)
        self.minimum = try container.decodeIfPresent(Double.self, forKey: .minimum)
        self.maximum = try container.decodeIfPresent(Double.self, forKey: .maximum)
        self.minLength = try container.decodeIfPresent(Int.self, forKey: .minLength)
        self.maxLength = try container.decodeIfPresent(Int.self, forKey: .maxLength)
        self.additionalProperties = try container.decodeIfPresent(Bool.self, forKey: .additionalProperties)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        if !schemaProperties.isEmpty {
            try container.encode(schemaProperties, forKey: .schemaProperties)
        }
        if !required.isEmpty {
            try container.encode(required, forKey: .required)
        }
        if let items {
            if items.count == 1, let single = items.first {
                try container.encode(single, forKey: .items)
            } else {
                try container.encode(items, forKey: .items)
            }
        }
        try container.encodeIfPresent(enumValues, forKey: .enumValues)
        try container.encodeIfPresent(minimum, forKey: .minimum)
        try container.encodeIfPresent(maximum, forKey: .maximum)
        try container.encodeIfPresent(minLength, forKey: .minLength)
        try container.encodeIfPresent(maxLength, forKey: .maxLength)
        try container.encodeIfPresent(additionalProperties, forKey: .additionalProperties)
    }

    /// Validates a `TarqixJSONValue` against this schema within depth and size limits.
    public func validate(
        _ value: TarqixJSONValue,
        maxDepth: Int = defaultMaxDepth,
        maxProperties: Int = defaultMaxProperties,
        maxArrayLength: Int = defaultMaxArrayLength
    ) -> [String] {
        validateNode(value, path: "$", depth: 0, maxDepth: maxDepth, maxProperties: maxProperties, maxArrayLength: maxArrayLength)
    }

    private func validateNode(
        _ value: TarqixJSONValue,
        path: String,
        depth: Int,
        maxDepth: Int,
        maxProperties: Int,
        maxArrayLength: Int
    ) -> [String] {
        guard depth <= maxDepth else {
            return ["\(path): Maximum nesting depth (\(maxDepth)) exceeded."]
        }

        var errors: [String] = []
        if let enumValues, !enumValues.contains(value) {
            errors.append("\(path): Value is not in allowed enum set.")
        }

        switch (type, value) {
        case ("object", .object(let dict)):
            if dict.count > maxProperties {
                errors.append("\(path): Object property count (\(dict.count)) exceeds limit (\(maxProperties)).")
            }
            for key in required where dict[key] == nil {
                errors.append("\(path): Missing required property '\(key)'.")
            }
            if additionalProperties == false {
                for key in dict.keys where schemaProperties[key] == nil {
                    errors.append("\(path): Unexpected additional property '\(key)'.")
                }
            }
            for (key, propSchema) in schemaProperties {
                guard let propVal = dict[key] else { continue }
                errors.append(contentsOf: propSchema.validateNode(
                    propVal,
                    path: "\(path).\(key)",
                    depth: depth + 1,
                    maxDepth: maxDepth,
                    maxProperties: maxProperties,
                    maxArrayLength: maxArrayLength
                ))
            }
        case ("array", .array(let array)):
            if array.count > maxArrayLength {
                errors.append("\(path): Array length (\(array.count)) exceeds limit (\(maxArrayLength)).")
            }
            if let itemSchema = items?.first {
                for (index, element) in array.enumerated() {
                    errors.append(contentsOf: itemSchema.validateNode(
                        element,
                        path: "\(path)[\(index)]",
                        depth: depth + 1,
                        maxDepth: maxDepth,
                        maxProperties: maxProperties,
                        maxArrayLength: maxArrayLength
                    ))
                }
            }
        case ("string", .string(let text)):
            if let minLength, text.count < minLength {
                errors.append("\(path): String length (\(text.count)) is less than minLength (\(minLength)).")
            }
            if let maxLength, text.count > maxLength {
                errors.append("\(path): String length (\(text.count)) exceeds maxLength (\(maxLength)).")
            }
        case ("number", .number(let n)):
            if let minimum, n < minimum {
                errors.append("\(path): Number \(n) is less than minimum \(minimum).")
            }
            if let maximum, n > maximum {
                errors.append("\(path): Number \(n) exceeds maximum \(maximum).")
            }
        case ("integer", .number(let n)):
            guard n.isFinite && n.rounded(.towardZero) == n else {
                errors.append("\(path): Expected integer, got fractional number \(n).")
                break
            }
            if let minimum, n < minimum {
                errors.append("\(path): Integer \(n) is less than minimum \(minimum).")
            }
            if let maximum, n > maximum {
                errors.append("\(path): Integer \(n) exceeds maximum \(maximum).")
            }
        case ("boolean", .bool), ("null", .null):
            break
        default:
            errors.append("\(path): Expected JSON type '\(type)'.")
        }
        return errors
    }
}

/// Explicit tool authorization policy for a `TarqixAgentDefinition`.
/// Enterprise configurations fail closed (`.denyAll`) when no tools are explicitly allowed.
public enum TarqixAgentPermissionMode: Sendable, Codable, Equatable {
    case denyAll
    case allowlist(Set<String>)
    case allowAll

    public func allows(toolName: String) -> Bool {
        switch self {
        case .denyAll:
            return false
        case .allowlist(let tools):
            return tools.contains(toolName)
        case .allowAll:
            return true
        }
    }
}

/// Declarative definition for a local or specialist agent.
public struct TarqixAgentDefinition: Sendable, Codable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let instructions: String
    public let permissionMode: TarqixAgentPermissionMode
    public let allowedTools: Set<String>
    public let allowedSkills: Set<String>
    public let allowedRAGNamespaces: Set<String>?
    public let maxSteps: Int
    public let allowCloudFallback: Bool
    public let maxTokens: Int?

    public init(
        id: String,
        name: String,
        instructions: String,
        permissionMode: TarqixAgentPermissionMode? = nil,
        allowedTools: Set<String> = [],
        allowedSkills: Set<String> = [],
        allowedRAGNamespaces: Set<String>? = nil,
        maxSteps: Int = 8,
        allowCloudFallback: Bool = false,
        maxTokens: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.instructions = instructions
        let resolvedMode: TarqixAgentPermissionMode
        if let permissionMode {
            resolvedMode = permissionMode
        } else if !allowedTools.isEmpty {
            resolvedMode = .allowlist(allowedTools)
        } else {
            resolvedMode = .denyAll
        }
        self.permissionMode = resolvedMode
        switch resolvedMode {
        case .allowlist(let tools):
            self.allowedTools = tools
        case .denyAll, .allowAll:
            self.allowedTools = allowedTools
        }
        self.allowedSkills = allowedSkills
        self.allowedRAGNamespaces = allowedRAGNamespaces
        self.maxSteps = max(1, maxSteps)
        self.allowCloudFallback = allowCloudFallback
        self.maxTokens = maxTokens
    }

    public func allows(toolName: String) -> Bool {
        permissionMode.allows(toolName: toolName)
    }
}
