//
// TarqixEvaluationHarness.swift
//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: GPL-3.0-only
//

import Foundation

/// A single reproducible retrieval evaluation case.
public struct TarqixRetrievalEvalCase: Sendable, Equatable {
    public let query: String
    public let expectedDocumentIDs: Set<String>

    public init(query: String, expectedDocumentIDs: Set<String>) {
        self.query = query
        self.expectedDocumentIDs = expectedDocumentIDs
    }
}

/// Summary metrics produced by the Evaluation Harness.
public struct TarqixEvaluationReport: Sendable, Equatable {
    public let totalCases: Int
    public let recallAtK: Double
    public let precisionAtK: Double
    public let meanReciprocalRank: Double

    public init(
        totalCases: Int,
        recallAtK: Double,
        precisionAtK: Double,
        meanReciprocalRank: Double
    ) {
        self.totalCases = totalCases
        self.recallAtK = recallAtK
        self.precisionAtK = precisionAtK
        self.meanReciprocalRank = meanReciprocalRank
    }
}

/// Computes standard retrieval metrics (Recall@K, Precision@K, MRR).
public enum TarqixEvaluationMetrics {
    public static func evaluateRetrieval(
        cases: [TarqixRetrievalEvalCase],
        retrievedIDsPerCase: [[String]]
    ) -> TarqixEvaluationReport {
        guard !cases.isEmpty, cases.count == retrievedIDsPerCase.count else {
            return TarqixEvaluationReport(totalCases: 0, recallAtK: 0, precisionAtK: 0, meanReciprocalRank: 0)
        }

        var totalRecall = 0.0
        var totalPrecision = 0.0
        var totalMRR = 0.0

        for (evalCase, retrieved) in zip(cases, retrievedIDsPerCase) {
            let expected = evalCase.expectedDocumentIDs
            let hits = retrieved.filter { expected.contains($0) }

            let recall = expected.isEmpty ? 1.0 : Double(Set(hits).count) / Double(expected.count)
            let precision = retrieved.isEmpty ? 0.0 : Double(Set(hits).count) / Double(retrieved.count)
            totalRecall += recall
            totalPrecision += precision

            if let firstRank = retrieved.firstIndex(where: { expected.contains($0) }) {
                totalMRR += 1.0 / Double(firstRank + 1)
            }
        }

        let count = Double(cases.count)
        return TarqixEvaluationReport(
            totalCases: cases.count,
            recallAtK: totalRecall / count,
            precisionAtK: totalPrecision / count,
            meanReciprocalRank: totalMRR / count
        )
    }
}
