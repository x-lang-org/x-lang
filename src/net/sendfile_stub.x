// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !(linux || (darwin && !ios) || dragonfly || freebsd || solaris || windows)

// Translated from go1.27.5 src/net/sendfile_stub.go
module net

import io

let mutable test_hook_supports_sendfile: () -> boolean = nil

function supports_sendfile() -> boolean {
    return false
}

function send_file(c: &NetFD, r: io::Reader) -> (int64, Error, boolean) {
    return (0, nil, false)
}
