// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !freebsd && !linux && !solaris

// Translated from go1.27.5 src/os/zero_copy_stub.go
module os

import io

function (f: &File).write_to_inner(w: io::Writer) -> (int64, boolean, Error) {
    return (0, false, nil)
}

function (f: &File).read_from_inner(r: io::Reader) -> (int64, boolean, Error) {
    return (0, false, nil)
}
