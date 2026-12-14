// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !386 && !amd64 && !s390x && !arm && !arm64 && !loong64 && !ppc64 && !ppc64le && !mips && !mipsle && !wasm && !mips64 && !mips64le && !riscv64

// Translated from go1.27.5 src/internal/bytealg/compare_generic.go
module bytealg

import unsafe as _

//go:linkname compare internal/bytealg.Compare
export function compare(mutable a: [byte], mutable b: [byte]) -> integer {
    let mutable l = a.length()
    if b.length() < l {
        l = b.length()
    }
    if l == 0 or &a[0] == &b[0] {
        jump 'samebytes
    }
    {
        let mutable i = 0
        while i < l {
            let c1 = a[i]
            let c2 = b[i]
            if c1 < c2 {
                return -1
            }
            if c1 > c2 {
                return +1
            }
            i += 1
        }
    }
    label 'samebytes:
    if a.length() < b.length() {
        return -1
    }
    if a.length() > b.length() {
        return +1
    }
    return 0
}

//go:linkname compare_string internal/bytealg.CompareString
export function compare_string(a: string, b: string) -> integer {
    return runtime_cmpstring(a, b)
}

// runtime.cmpstring calls are emitted by the compiler.
// runtime.cmpstring should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gitee.com/zhaochuninhefei/gmgo
// - github.com/bytedance/gopkg
// - github.com/songzhibin97/gkit
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname runtime_cmpstring runtime.cmpstring
function runtime_cmpstring(a: string, b: string) -> integer {
    let mutable l = a.length()
    if b.length() < l {
        l = b.length()
    }
    {
        let mutable i = 0
        while i < l {
            let c1 = a[i]
            let c2 = b[i]
            if c1 < c2 {
                return -1
            }
            if c1 > c2 {
                return +1
            }
            i += 1
        }
    }
    if a.length() < b.length() {
        return -1
    }
    if a.length() > b.length() {
        return +1
    }
    return 0
}
