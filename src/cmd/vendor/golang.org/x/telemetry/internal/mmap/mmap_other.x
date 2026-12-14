// Copyright 2022 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (js && wasm) || wasip1 || plan9

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/telemetry/internal/mmap/mmap_other.go
module mmap

import io
import os

// mmap_file on other systems doesn't mmap the file. It just reads everything.
function mmap_file(f: &os::File) -> (&Data, Error) {
    let (b, err) = io::read_all(f)
    if err != nil {
        return (nil, err)
    }
    return (&Data { f: f, data: b, windows: nil }, nil)
}

function munmap_file(_: &Data) -> Error {
    return nil
}
