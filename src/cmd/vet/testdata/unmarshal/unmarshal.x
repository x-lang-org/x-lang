// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file contains tests for the unmarshal checker.

module unmarshal

import encoding.json

function _() {
    struct T {
        a: integer,
    }
    let mutable v: T = T {}
    json::unmarshal(([byte])::with_length(0), v)
}
