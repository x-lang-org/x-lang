// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !unix

// X 0.0.3 — src/cmd/compile/internal/base/mapfile_read.x
module base

import io
import os

export function map_file(f: &os::File, offset: int64, length: int64) -> (string, Error) {
    let buf = ([byte])::with_length(length)
    let (_, err) = io::read_full(io::new_section_reader(f, offset, length), buf)
    if err != nil {
        return ("", err)
    }
    return (buf as string, nil)
}
