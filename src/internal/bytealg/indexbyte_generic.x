// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Avoid IndexByte and IndexByteString on Plan 9 because it uses
// SSE instructions on x86 machines, and those are classified as
// floating point instructions, which are illegal in a note handler.
//x:build !386 && (!amd64 || plan9) && !s390x && !arm && !arm64 && !loong64 && !ppc64 && !ppc64le && !mips && !mipsle && !mips64 && !mips64le && !riscv64 && !wasm

// X 0.0.3 — src/internal/bytealg/indexbyte_generic.x
module bytealg

import unsafe as _

//x:linkname index_byte internal/bytealg.IndexByte
export function index_byte(b: [byte], c: byte) -> integer {
    for (i, x) in b {
        if x == c {
            return i
        }
    }
    return -1
}

//x:linkname index_byte_string internal/bytealg.IndexByteString
export function index_byte_string(s: string, c: byte) -> integer {
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] == c {
                return i
            }
            i += 1
        }
    }
    return -1
}
