// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build 386 || amd64 || amd64p32 || alpha || arm || arm64 || loong64 || mipsle || mips64le || mips64p32le || nios2 || ppc64le || riscv || riscv64 || sh || wasm

// X 0.0.2 — src/vendor/golang.org/x/sys/cpu/endian_little.x
module cpu

// IS_BIG_ENDIAN records whether the GOARCH's byte order is big endian.
export const IS_BIG_ENDIAN = false
