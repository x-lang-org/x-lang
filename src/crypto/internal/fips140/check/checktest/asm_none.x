// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (!386 && !amd64 && !arm && !arm64 && !loong64) || purego

// Translated from go1.27.5 src/crypto/internal/fips140/check/checktest/asm_none.go
module checktest

import unsafe

//go:linkname ptr_static_data crypto/internal/fips140/check/checktest.PtrStaticData
export function ptr_static_data() -> &uint32 {
    return nil
}

//go:linkname ptr_static_text crypto/internal/fips140/check/checktest.PtrStaticText
export function ptr_static_text() -> unsafe::Pointer {
    return nil
}
