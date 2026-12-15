// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build 386 || amd64 || s390x || arm || arm64 || loong64 || ppc64 || ppc64le || mips || mipsle || wasm || mips64 || mips64le || riscv64

// X 0.0.2 — src/internal/bytealg/compare_native.x
module bytealg

import unsafe as _

//x:linkname compare internal/bytealg.Compare
//x:noescape
export extern function compare(a: [byte], b: [byte]) -> integer

//x:linkname compare_string internal/bytealg.CompareString
export function compare_string(a: string, b: string) -> integer {
    return abigen_runtime_cmpstring(a, b)
}

//x:linkname abigen_runtime_cmpstring runtime.cmpstring
extern function abigen_runtime_cmpstring(a: string, b: string) -> integer
