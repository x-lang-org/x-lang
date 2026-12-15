// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux || (darwin && !ios) || dragonfly || freebsd || solaris

// X 0.0.2 — src/net/sendfile_nonwindows.x
module net

// Always true except for workstation and client versions of Windows
function supports_sendfile() -> boolean {
    return true
}
