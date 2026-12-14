// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !amd64 && !s390x && !ppc64le && !arm64 && !loong64

// Translated from go1.27.5 src/hash/crc32/crc32_otherarch.go
module crc32

function arch_available_ieee() -> boolean {
    return false
}

function arch_init_ieee() {
    panic("not available")
}

function arch_update_ieee(crc: uint32, p: [byte]) -> uint32 {
    panic("not available")
}

function arch_available_castagnoli() -> boolean {
    return false
}

function arch_init_castagnoli() {
    panic("not available")
}

function arch_update_castagnoli(crc: uint32, p: [byte]) -> uint32 {
    panic("not available")
}
