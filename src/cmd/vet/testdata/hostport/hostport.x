// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file contains tests for the hostport checker.

module hostport

import fmt
import net

function _(mutable host: string, mutable port: integer) {
    let mutable addr = fmt::sprintf("%s:%d", host, port)
    net::dial("tcp", addr)
}
