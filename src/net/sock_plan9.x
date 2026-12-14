// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/sock_plan9.go
module net

function max_listener_backlog() -> integer {
    return 5
}
