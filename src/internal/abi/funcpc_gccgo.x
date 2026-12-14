// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// For bootstrapping with gccgo.
//go:build gccgo

// Translated from go1.27.5 src/internal/abi/funcpc_gccgo.go
module abi

import unsafe

export function func_pcabi0(mutable f: any) -> uintptr {
    let words = (&f) as unsafe::Pointer as &[unsafe::Pointer; 2]
    return *(words[1] as unsafe::Pointer as &uintptr)
}

export function func_pcabi_internal(mutable f: any) -> uintptr {
    let words = (&f) as unsafe::Pointer as &[unsafe::Pointer; 2]
    return *(words[1] as unsafe::Pointer as &uintptr)
}
