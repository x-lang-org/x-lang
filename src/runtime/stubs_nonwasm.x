// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !wasm

// X 0.0.1 — src/runtime/stubs_nonwasm.x
module runtime

// pause is only used on wasm.
function pause(newsp: uintptr) {
    panic("unreachable")
}
