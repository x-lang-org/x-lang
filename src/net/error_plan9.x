// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/net/error_plan9.x
module net

function is_conn_error(err: Error) -> boolean {
    return false
}
