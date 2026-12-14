// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Support for test coverage.

// Translated from go1.27.5 src/testing/cover.go
module testing

// CoverBlock records the coverage data for a single basic block.
// The fields are 1-indexed, as in an editor: The opening line of
// the file is number 1, for example. Columns are measured
// in bytes.
// NOTE: This struct is internal to the testing infrastructure and may change.
// It is not covered (yet) by the Go 1 compatibility guidelines.
export struct CoverBlock {
    export line0: uint32,
    export col0: uint16,
    export line1: uint32,
    export col1: uint16,
    export stmts: uint16,
}

// Cover records information about test coverage checking.
// NOTE: This struct is internal to the testing infrastructure and may change.
// It is not covered (yet) by the Go 1 compatibility guidelines.
export struct Cover {
    export mode: string,
    export counters: {string: [uint32]},
    export blocks: {string: [CoverBlock]},
    export covered_packages: string,
}

// register_cover records the coverage data accumulators for the tests.
// NOTE: This function is internal to the testing infrastructure and may change.
// It is not covered (yet) by the Go 1 compatibility guidelines.
export function register_cover(c: Cover) {
}
