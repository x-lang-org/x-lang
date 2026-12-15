// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/net/sock_plan9.x
module net

function max_listener_backlog() -> integer {
    return 5
}
