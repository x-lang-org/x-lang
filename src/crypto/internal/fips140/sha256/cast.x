// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/sha256/cast.go
module sha256

import bytes
import crypto.internal.fips140
import errors

function init() {
    fips140::cast("SHA2-256", function() -> Error {
        let input: [byte] = [0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f, 0x10]
        let want: [byte] = [
            0x5d, 0xfb, 0xab, 0xee, 0xdf, 0x31, 0x8b, 0xf3, 0x3c, 0x09, 0x27, 0xc4, 0x3d, 0x76, 0x30,
            0xf5, 0x1b, 0x82, 0xf3, 0x51, 0x74, 0x03, 0x01, 0x35, 0x4f, 0xa3, 0xd7, 0xfc, 0x51, 0xf0,
            0x13, 0x2e
        ]
        let mutable h = new()
        h.write(input)
        {
            let got = h.sum(nil)
            if not bytes::equal(got, want) {
                return errors::new("unexpected result")
            }
        }
        return nil
    })
}
