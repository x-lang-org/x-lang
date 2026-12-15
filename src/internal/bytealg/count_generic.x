// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !amd64 && !arm && !arm64 && !loong64 && !mips64le && !mips64 && !ppc64le && !ppc64 && !riscv64 && !s390x

// X 0.0.3 — src/internal/bytealg/count_generic.x
module bytealg

import unsafe as _

//x:linkname count internal/bytealg.Count
export function count(b: [byte], c: byte) -> integer {
    let mutable n = 0
    for x in b {
        if x == c {
            n += 1
        }
    }
    return n
}

//x:linkname count_string internal/bytealg.CountString
export function count_string(s: string, c: byte) -> integer {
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
