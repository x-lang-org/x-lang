// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/hash/crc32/example_test.go
module crc32_test

import fmt
import hash.crc32
import unsafe as _

//go:linkname example_make_table hash/crc32.ExampleMakeTable
export function example_make_table() {
    let crc32q = crc32::make_table(0xD5828281)
    fmt::printf("%08x\n", crc32::checksum("Hello world" as [byte], crc32q))
}
