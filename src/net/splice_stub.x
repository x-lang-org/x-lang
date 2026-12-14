// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !linux

// Translated from go1.27.5 src/net/splice_stub.go
module net

import io

function splice_from(_: &NetFD, _: io::Reader) -> (int64, Error, boolean) {
    return (0, nil, false)
}

function splice_to(_: io::Writer, _: &NetFD) -> (int64, Error, boolean) {
    return (0, nil, false)
}
