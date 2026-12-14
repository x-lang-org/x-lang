// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file contains support functions for exportdata.

// Translated from go1.27.5 src/internal/exportdata/support.go
module exportdata

import bufio
import io
import strconv
import strings

// Copy of cmd/internal/archive.ReadHeader.
function read_archive_header(b: &bufio::Reader, name: string) -> integer {
    // architecture-independent object file output
    const HEADER_SIZE = 60
    let buf: [byte; HEADER_SIZE] = ([byte; 60])::zero()
    {
        let (_, err) = io::read_full(b, buf[..])
        if err != nil {
            return -1
        }
    }
    let aname = strings::trim(buf[0..<16] as string, " ")
    if not strings::has_prefix(aname, name) {
        return -1
    }
    let asize = strings::trim(buf[48..<58] as string, " ")
    let (i, _) = strconv::atoi(asize)
    return i
}
