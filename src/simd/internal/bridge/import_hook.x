// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd

// Translated from go1.27.5 src/simd/internal/bridge/import_hook.go
module bridge

// ZeroSized is used as the definition for type _simd in package simd, to create
// a hard dependence between the two packages before code transformation.
export struct ZeroSized {
    _pad0: [(&ZeroSized) -> &ZeroSized; 0],
}
