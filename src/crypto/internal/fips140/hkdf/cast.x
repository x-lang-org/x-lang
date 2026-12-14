// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/hkdf/cast.go
module hkdf

import bytes
import crypto.internal.fips140
import crypto.internal.fips140.check as _
import crypto.internal.fips140.sha256
import errors

function init() {
    fips140::cast("HKDF-SHA2-256", function() -> Error {
        let input: [byte] = [0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f, 0x10]
        let want: [byte] = [
            0xb6, 0x53, 0x00, 0x5b, 0x51, 0x6d, 0x2b, 0xc9, 0x4a, 0xe4, 0xf9, 0x51, 0x73, 0x1f, 0x71,
            0x21, 0xa6, 0xc1, 0xde, 0x42, 0x4f, 0x2c, 0x99, 0x60, 0x64, 0xdb, 0x66, 0x3e, 0xec, 0xa6,
            0x37, 0xff
        ]
        let got = key(sha256::new, input, input, input as string, want.length())
        if not bytes::equal(got, want) {
            return errors::new("unexpected result")
        }
        return nil
    })
}
