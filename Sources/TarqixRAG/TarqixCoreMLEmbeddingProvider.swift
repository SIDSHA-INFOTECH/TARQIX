//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
//

import CoreML
import Foundation
import TarqixCore

/// Generic Core ML embedding adapter for compatible compiled `.mlmodelc` models.
public actor TarqixCoreMLEmbeddingProvider: TarqixEmbeddingProvider {
    public nonisolated let modelID: String
    public nonisolated let dimensions: Int
    private let modelURL: URL?
    private let inputName: String
    private let outputName: String
    private var loadedModel: MLModel?

    public init(
        modelID: String = "tarqix.coreml.embedding",
        dimensions: Int = 384,
        modelURL: URL? = nil,
        inputName: String = "input_ids",
        outputName: String = "embeddings"
    ) {
        self.modelID = modelID
        self.dimensions = dimensions
        self.modelURL = modelURL
        self.inputName = inputName
        self.outputName = outputName
    }

    public func isAvailable() async -> Bool {
        guard let modelURL else { return false }
        return FileManager.default.fileExists(atPath: modelURL.path)
    }

    public func embed(_ text: String) async throws -> [Float] {
        guard let modelURL, FileManager.default.fileExists(atPath: modelURL.path) else {
            throw TarqixError.providerUnavailable(modelID)
        }
        let config = MLModelConfiguration()
        config.computeUnits = .all
        let model = try MLModel(contentsOf: modelURL, configuration: config)

        let inputProvider = try MLDictionaryFeatureProvider(dictionary: [
            inputName: MLFeatureValue(string: text)
        ])
        let output = try await model.prediction(from: inputProvider)
        guard let multiArray = output.featureValue(for: outputName)?.multiArrayValue else {
            throw TarqixError.toolExecutionFailed(
                toolName: modelID,
                reason: "Missing MultiArray output '\(outputName)'."
            )
        }

        let count = multiArray.count
        var result = [Float](repeating: 0, count: count)
        for i in 0..<count {
            result[i] = multiArray[i].floatValue
        }
        return result
    }
}
