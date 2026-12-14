// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build 386 || (amd64 && !plan9) || s390x || arm || arm64 || loong64 || ppc64 || ppc64le || mips || mipsle || mips64 || mips64le || riscv64 || wasm

// Translated from go1.27.5 src/internal/bytealg/indexbyte_native.go
module bytealg

import unsafe as _

//go:linkname index_byte internal/bytealg.IndexByte
//go:noescape
export extern function index_byte(b: [byte], c: byte) -> integer

//go:linkname index_byte_string internal/bytealg.IndexByteString
//go:noescape
export extern function index_byte_string(s: string, c: byte) -> integer
