// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64 || arm || arm64 || loong64 || mips64le || mips64 || ppc64le || ppc64 || riscv64 || s390x

// Translated from go1.27.5 src/internal/bytealg/count_native.go
module bytealg

import unsafe as _

//go:linkname count internal/bytealg.Count
//go:noescape
export extern function count(b: [byte], c: byte) -> integer

//go:linkname count_string internal/bytealg.CountString
//go:noescape
export extern function count_string(s: string, c: byte) -> integer

//go:linkname count_generic internal/bytealg.countGeneric
// A backup implementation to use by assembly.
function count_generic(b: [byte], c: byte) -> integer {
    let mutable n = 0
    for x in b {
        if x == c {
            n += 1
        }
    }
    return n
}

//go:linkname count_generic_string internal/bytealg.countGenericString
function count_generic_string(s: string, c: byte) -> integer {
    let mutable n = 0
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] == c {
                n += 1
            }
            i += 1
        }
    }
    return n
}
