// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !amd64 && !s390x && !ppc64le && !arm64 && !loong64

// Translated from go1.27.5 src/hash/crc32/crc32_otherarch.go
module crc32

import unsafe as _

//go:linkname arch_available_ieee hash/crc32.archAvailableIEEE
function arch_available_ieee() -> boolean {
    return false
}

//go:linkname arch_init_ieee hash/crc32.archInitIEEE
function arch_init_ieee() {
    panic("not available")
}

//go:linkname arch_update_ieee hash/crc32.archUpdateIEEE
function arch_update_ieee(crc: uint32, p: [byte]) -> uint32 {
    panic("not available")
}

//go:linkname arch_available_castagnoli hash/crc32.archAvailableCastagnoli
function arch_available_castagnoli() -> boolean {
    return false
}

//go:linkname arch_init_castagnoli hash/crc32.archInitCastagnoli
function arch_init_castagnoli() {
    panic("not available")
}

//go:linkname arch_update_castagnoli hash/crc32.archUpdateCastagnoli
function arch_update_castagnoli(crc: uint32, p: [byte]) -> uint32 {
    panic("not available")
}
