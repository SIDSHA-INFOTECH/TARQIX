//
//  TARQIX — Think. Reason. Execute.
//  Author: Sidharth Shah
//  Copyright © 2026 SidSha InfoTech. All rights reserved.
//  SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import SQLiteVecStore
import TarqixCore
import TarqixRAG

/// Optional `sqlite-vec` vector store backend powered by `SQLiteVecKit`.
public actor TarqixSQLiteVecStore {
    public let databaseURL: URL

    public init(databaseURL: URL) {
        self.databaseURL = databaseURL
    }
}
