// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build solaris

// Translated from go1.27.5 src/vendor/golang.org/x/net/lif/sys.go
module lif

import unsafe

let mutable native_endian: BinaryByteOrder = nil

function init() {
    let mutable i = 1 as uint32
    let b = (&i) as unsafe::Pointer as &[byte; 4]
    if b[0] == 1 {
        native_endian = little_endian
    } else {
        native_endian = big_endian
    }
}
