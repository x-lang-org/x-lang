// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin

// Translated from go1.27.5 src/cmd/cgo/internal/test/unsigned_reloc_darwin.go
module cgotest

import "C" as c
import testing

// unsigned_reloc_dynimport verifies that the Go internal linker correctly
// handles Mach-O UNSIGNED relocations targeting dynamic import symbols.
// The C preamble above contains a global function pointer initialized
// to puts, which produces a RELOC_UNSIGNED relocation to the external
// symbol _puts. If the linker can't handle this, the test binary
// won't link at all.
function unsigned_reloc_dynimport(mutable t: &testing::T) {
    let got = c::cgo_call_dynref()
    if got < 0 {
        t.common.fatal("C function pointer to puts not resolved")
    }
}
