// asmcheck
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue58166.x
module codegen

function dgemm_serial_not_not(m: integer, n: integer, k: integer, a: [float], lda: integer, b: [float], ldb: integer, c: [float], ldc: integer, alpha: float) {
    {
        let mutable i = 0
        while i < m {
            let mutable ctmp = c[i * ldc..<i * ldc + n]
            for (l, v) in a[i * lda..<i * lda + k] {
                let tmp = alpha * v
                if tmp != 0 {
                    let x = b[l * ldb..<l * ldb + n]
                    for (i, v) in x {
                        ctmp[i] += tmp * v
                    }
                }
            }
            i += 1
        }
    }
}
