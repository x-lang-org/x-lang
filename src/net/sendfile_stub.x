// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !(linux || (darwin && !ios) || dragonfly || freebsd || solaris || windows)

// X 0.0.1 — src/net/sendfile_stub.x
module net

import io

let mutable test_hook_supports_sendfile: () -> boolean

function supports_sendfile() -> boolean {
    return false
}

function send_file(c: &NetFD, r: io::Reader) -> (int64, Error, boolean) {
    return (0, nil, false)
}
