// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.3 — src/crypto/tls/handshake_unix_test.x
module tls

import errors
import syscall

function init() {
    is_conn_refused = function(err: Error) -> boolean {
        return errors::is(err, syscall::ECONNREFUSED)
    }
}
