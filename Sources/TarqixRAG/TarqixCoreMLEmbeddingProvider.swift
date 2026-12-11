//
// TarqixCoreMLEmbeddingProvider.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import CoreML
import Foundation
import TarqixCore

/// The tokenizer must use the model's vocabulary and include its special tokens.
/// Supply a revision identifying both weights and tokenizer when building persistent indexes.
public actor TarqixCoreMLEmbeddingProvider: TarqixEmbeddingProvider {
    public enum Pooling: String, Sendable { case sentence, firstToken, maskedMean }
    public typealias Tokenizer = @Sendable (String) throws -> [Int32]

    public nonisolated let modelID: String
    public nonisolated let dimensions: Int
    public nonisolated let revision: String
    public nonisolated let normalization: String
    private let modelURL: URL?
    private let inputName: String
    private let outputName: String
    private let tokenizer: Tokenizer?
    private let paddingID: Int32
    private let pooling: Pooling
    private var loadedModel: MLModel?

    public init(
        modelID: String = "tarqix.coreml.embedding",
        dimensions: Int = 384,
        modelURL: URL? = nil,
        inputName: String = "input_ids",
        outputName: String = "embeddings",
        revision: String = "unspecified",
        tokenizer: Tokenizer? = nil,
        paddingID: Int32 = 0,
        pooling: Pooling = .sentence,
        normalize: Bool = true
    ) {
        self.modelID = modelID
        self.dimensions = dimensions
        self.modelURL = modelURL
        self.inputName = inputName
        self.outputName = outputName
        self.revision = "\(revision)/\(pooling.rawValue)/pad-\(paddingID)"
        self.tokenizer = tokenizer
        self.paddingID = paddingID
        self.pooling = pooling
        self.normalization = normalize ? "l2" : "none"
    }

    private func load() throws -> MLModel {
        if let loadedModel { return loadedModel }
        guard let modelURL, modelURL.isFileURL, dimensions > 0,
              FileManager.default.fileExists(atPath: modelURL.path) else {
            throw TarqixError.providerUnavailable(modelID)
        }
        let model = try MLModel(contentsOf: modelURL, configuration: MLModelConfiguration())
        let inputs = model.modelDescription.inputDescriptionsByName
        guard let input = inputs[inputName],
              model.modelDescription.outputDescriptionsByName[outputName]?.type == .multiArray,
              inputs.allSatisfy({ $0.value.isOptional || [inputName, "attention_mask", "token_type_ids"].contains($0.key) })
        else { throw TarqixError.invalidInput("Unsupported Core ML embedding schema.") }
        if input.type == .multiArray {
            guard tokenizer != nil, let constraint = input.multiArrayConstraint,
                  constraint.dataType == .int32, constraint.shape.count == 2,
                  constraint.shape[0] == 1, constraint.shape[1].intValue > 0 else {
                throw TarqixError.invalidInput("Expected an Int32 [1, sequence] input and matching tokenizer.")
            }
            for key in ["attention_mask", "token_type_ids"] where inputs[key] != nil {
                guard let auxiliary = inputs[key]?.multiArrayConstraint,
                      auxiliary.shape == constraint.shape, auxiliary.dataType == .int32 else {
                    throw TarqixError.invalidInput("Incompatible \(key) tensor.")
                }
            }
        } else if input.type != .string || pooling != .sentence || inputs.values.filter({ !$0.isOptional }).count != 1 {
            throw TarqixError.invalidInput("Unsupported Core ML feature type or pooling.")
        }
        loadedModel = model
        return model
    }

    public func isAvailable() async -> Bool { (try? load()) != nil }
    public func unload() { loadedModel = nil }

    static func tensors(ids: [Int32], length: Int, paddingID: Int32) throws -> (MLMultiArray, MLMultiArray, MLMultiArray) {
        guard !ids.isEmpty, ids.count <= length, paddingID >= 0, ids.allSatisfy({ $0 >= 0 }) else {
            throw TarqixError.invalidInput("Invalid token IDs or sequence too long. Rechunk the input.")
        }
        let shape: [NSNumber] = [1, NSNumber(value: length)]
        let tokens = try MLMultiArray(shape: shape, dataType: .int32)
        let mask = try MLMultiArray(shape: shape, dataType: .int32)
        let types = try MLMultiArray(shape: shape, dataType: .int32)
        for index in 0..<length {
            tokens[index] = NSNumber(value: index < ids.count ? ids[index] : paddingID)
            mask[index] = index < ids.count ? 1 : 0
            types[index] = 0
        }
        return (tokens, mask, types)
    }

    public func embed(_ text: String) async throws -> [Float] {
        try predict(text)
    }

    // Synchronous prediction keeps the cached, non-Sendable MLModel on this actor.
    private func predict(_ text: String) throws -> [Float] {
        try Task.checkCancellation()
        let model = try load()
        let inputs = model.modelDescription.inputDescriptionsByName
        var features: [String: MLFeatureValue] = [:]
        var count = 1
        if let constraint = inputs[inputName]?.multiArrayConstraint, let tokenizer {
            let ids = try tokenizer(text)
            count = ids.count
            let (tokens, mask, types) = try Self.tensors(ids: ids, length: constraint.shape[1].intValue, paddingID: paddingID)
            features[inputName] = MLFeatureValue(multiArray: tokens)
            if inputs["attention_mask"] != nil { features["attention_mask"] = MLFeatureValue(multiArray: mask) }
            if inputs["token_type_ids"] != nil { features["token_type_ids"] = MLFeatureValue(multiArray: types) }
        } else {
            features[inputName] = MLFeatureValue(string: text)
        }
        try Task.checkCancellation()
        let prediction = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: features))
        try Task.checkCancellation()
        guard let output = prediction.featureValue(for: outputName)?.multiArrayValue else {
            throw TarqixError.invalidInput("Missing Core ML embedding tensor.")
        }
        return try Self.pool(output, dimensions: dimensions, tokens: count, pooling: pooling, normalize: normalization == "l2")
    }

    static func pool(_ output: MLMultiArray, dimensions: Int, tokens: Int, pooling: Pooling, normalize: Bool) throws -> [Float] {
        let shape = output.shape.map(\.intValue)
        guard dimensions > 0, tokens > 0, shape.last == dimensions,
              pooling == .sentence ? (shape == [dimensions] || shape == [1, dimensions])
                : (shape.count == 3 && shape[0] == 1 && tokens <= shape[1]) else {
            throw TarqixError.invalidInput("Unexpected embedding shape or token count.")
        }
        let rows = pooling == .maskedMean ? tokens : 1
        var values = [Double](repeating: 0, count: dimensions)
        for row in 0..<rows {
            try Task.checkCancellation()
            for column in 0..<dimensions {
                let index = shape.count == 3 ? [0, row, column] : (shape.count == 2 ? [0, column] : [column])
                values[column] += output[index.map { NSNumber(value: $0) }].doubleValue / Double(rows)
            }
        }
        let norm = sqrt(values.reduce(0.0) { $0 + $1 * $1 })
        guard norm.isFinite, norm > 0 else { throw TarqixError.invalidInput("Invalid embedding magnitude.") }
        let result = values.map { Float(normalize ? $0 / norm : $0) }
        guard result.allSatisfy(\.isFinite) else { throw TarqixError.invalidInput("Embedding overflow.") }
        return result
    }
}
