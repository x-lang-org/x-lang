// errorcheck
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that misplaced directives are diagnosed.
//x:build wasm

// X 0.0.1 — test/wasmexport.x
module p

//x:wasmexport F
export function f() {
}

export type S = int32

//x:wasmexport M
export function (S).m() {
}
