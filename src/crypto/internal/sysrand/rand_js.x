// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/internal/sysrand/rand_js.x
module sysrand

import unsafe as _

// The maximum buffer size for crypto.getRandomValues is 65536 bytes.
// https://developer.mozilla.org/en-US/docs/Web/API/Crypto/getRandomValues#exceptions
const MAX_GET_RANDOM_READ = 64 << 10

//x:linkname get_random_values crypto/internal/sysrand.getRandomValues
//x:wasmimport gojs runtime.getRandomData
//x:noescape
extern function get_random_values(r: [byte])

//x:linkname read_inner crypto/internal/sysrand.read
// read_inner calls the JavaScript Crypto.getRandomValues() method.
// See https://developer.mozilla.org/en-US/docs/Web/API/Crypto/getRandomValues.
function read_inner(mutable b: [byte]) -> Error {
    while b.length() > 0 {
        let mutable size = b.length()
        if size > MAX_GET_RANDOM_READ {
            size = MAX_GET_RANDOM_READ
        }
        get_random_values(b[..<size])
        b = b[size..]
    }
    return nil
}
