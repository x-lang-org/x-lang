// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build armbe || arm64be || m68k || mips || mips64 || mips64p32 || ppc || ppc64 || s390 || s390x || shbe || sparc || sparc64

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/endian_big.go
module cpu

// IS_BIG_ENDIAN records whether the GOARCH's byte order is big endian.
export const IS_BIG_ENDIAN = true
