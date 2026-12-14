// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !linux

// Translated from go1.27.5 src/runtime/set_vma_name_stub.go
module runtime

import unsafe

//go:linkname set_vma_name runtime.setVMAName
// set_vma_name isn’t implemented
function set_vma_name(start: unsafe::Pointer, len: uintptr, name: string) {
}

//go:linkname set_vma_name_supported runtime.setVMANameSupported
function set_vma_name_supported() -> boolean {
    return false
}
