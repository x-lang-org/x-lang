// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !linux

// X 0.0.1 — src/runtime/set_vma_name_stub.x
module runtime

import unsafe

//x:linkname set_vma_name runtime.setVMAName
// set_vma_name isn’t implemented
function set_vma_name(start: unsafe::Pointer, len: uintptr, name: string) {
}

//x:linkname set_vma_name_supported_inner runtime.setVMANameSupported
function set_vma_name_supported_inner() -> boolean {
    return false
}
