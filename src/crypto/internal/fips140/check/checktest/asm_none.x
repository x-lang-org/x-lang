// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (!386 && !amd64 && !arm && !arm64 && !loong64) || purego

// X 0.0.2 — src/crypto/internal/fips140/check/checktest/asm_none.x
module checktest

import unsafe

//x:linkname ptr_static_data crypto/internal/fips140/check/checktest.PtrStaticData
export function ptr_static_data() -> &uint32 {
    return nil
}

//x:linkname ptr_static_text crypto/internal/fips140/check/checktest.PtrStaticText
export function ptr_static_text() -> unsafe::Pointer {
    return nil
}
