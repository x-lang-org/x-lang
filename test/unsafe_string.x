// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/unsafe_string.x
module main

import unsafe

function main() {
    let mutable hello = ([byte; 5]) { 'm', 'o', 's', 'h', 'i' }
    if unsafe::string(&hello[0], hello.length() as uint64) != "moshi" {
        panic("unsafe.String convert error")
    }
}
