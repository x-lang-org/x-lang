// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This package is a lightly modified version of the mmap code
// in github.com/google/codesearch/index.
// The mmap package provides an abstraction for memory mapping files
// on different platforms.

// Translated from go1.27.5 src/cmd/go/internal/mmap/mmap.go
module mmap

import os

// Data is mmap'ed read-only data from a file.
// The backing file is never closed, so Data
// remains valid for the lifetime of the process.
export struct Data {
    f: &os::File,
    export data: [byte],
}

// mmap maps the given file into memory.
// The boolean result indicates whether the file was opened.
// If it is true, the caller should avoid attempting
// to write to the file on Windows, because Windows locks
// the open file, and writes to it will fail.
export function mmap(file: string) -> (Data, boolean, Error) {
    let (mutable f, mutable err) = os::open(file)
    if err != nil {
        return (Data {}, false, err)
    }
    let mutable data = Data {}
    (data, err) = mmap_file(f)
    {
        let cerr = f.close()
        if cerr != nil and err == nil {
            return (data, true, cerr)
        }
    }
    return (data, true, err)
}
