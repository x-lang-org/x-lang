// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/pbkdf2/cast.go
module pbkdf2

import bytes
import crypto.internal.fips140
import crypto.internal.fips140.check as _
import crypto.internal.fips140.sha256
import errors

function init() {
    fips140::cast("PBKDF2", function() -> Error {
        let salt: [byte] = [0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F, 0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19]
        let want: [byte] = [0xC7, 0x58, 0x76, 0xC0, 0x71, 0x1C, 0x29, 0x75, 0x2D, 0x3A, 0xA6, 0xDF, 0x29, 0x96]
        let (mk, err) = key(sha256::new, "password", salt, 2, 14)
        if err != nil {
            return err
        }
        if not bytes::equal(mk, want) {
            return errors::new("unexpected result")
        }
        return nil
    })
}
