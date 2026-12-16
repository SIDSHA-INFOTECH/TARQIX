//
// TarqixCoreTests.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Testing
@testable import TarqixCore

@Suite("TarqixCore Foundation Tests")
struct TarqixCoreTests {
    @Test("OfflineFirst configuration uses localOnly routing")
    func offlineFirstPreset() {
        let config = TarqixConfiguration.offlineFirst
        #expect(config.routingPolicy == .localOnly)
        #expect(config.maxExecutionSteps >= 1)
        #expect(config.maxToolCalls >= 1)
    }

    @Test("TarqixError provides descriptive messages")
    func errorDescriptions() {
        let error = TarqixError.duplicateToolRegistration("create_task")
        #expect(error.errorDescription?.contains("create_task") == true)
    }

    @Test("TarqixJSONSchema validates required fields and property types")
    func jsonSchemaValidation() {
        let schema = TarqixJSONSchema(
            properties: ["title": "string", "count": "number"],
            required: ["title"]
        )
        let valid = TarqixJSONValue.object(["title": .string("Review"), "count": .number(2)])
        #expect(schema.validate(valid).isEmpty)

        let invalid = TarqixJSONValue.object(["count": .string("bad")])
        let errors = schema.validate(invalid)
        #expect(errors.count == 2)
    }

    @Test("TarqixJSONSchema enforces recursive objects, arrays, and integer fractional rejection")
    func recursiveSchemaAndIntegerValidation() {
        let nested = TarqixJSONSchema(
            type: "object",
            schemaProperties: [
                "count": TarqixJSONSchema(type: "integer", minimum: 1, maximum: 10),
                "tags": TarqixJSONSchema(type: "array", items: [TarqixJSONSchema(type: "string", minLength: 2)]),
                "meta": TarqixJSONSchema(
                    type: "object",
                    schemaProperties: ["env": TarqixJSONSchema(type: "string", enumValues: [.string("prod"), .string("dev")])],
                    required: ["env"],
                    additionalProperties: false
                )
            ],
            required: ["count", "meta"]
        )

        let valid = TarqixJSONValue.object([
            "count": .number(3),
            "tags": .array([.string("swift"), .string("ai")]),
            "meta": .object(["env": .string("prod")])
        ])
        #expect(nested.validate(valid).isEmpty)

        let fractional = TarqixJSONValue.object([
            "count": .number(3.5),
            "tags": .array([.string("x")]),
            "meta": .object(["env": .string("staging"), "extra": .bool(true)])
        ])
        let errors = nested.validate(fractional)
        #expect(errors.count == 4)
    }
}
