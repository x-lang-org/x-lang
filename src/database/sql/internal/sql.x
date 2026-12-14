// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package internal contains internal symbols shared between
// database/sql and database/sql/driver.

// X 0.0.1 — src/database/sql/internal/sql.x
module internal

// ScanContext is database/sql/driver.ScanContext.
// We define it here so driver.ScanContext can be opaque to users but
// visible to database/sql.
export struct ScanContext {
    v: any,
}

export function new_scan_context(v: any) -> ScanContext {
    return ScanContext { v: v }
}

export function scan_context_value(c: ScanContext) -> any {
    return c.v
}
