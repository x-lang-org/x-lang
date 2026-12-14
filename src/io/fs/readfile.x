// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/fs/readfile.go
module fs

import io

// ReadFileFS is the interface implemented by a file system
// that provides an optimized implementation of `read_file`.
export interface ReadFileFS extends FS {
    function read_file(name: string) -> ([byte], Error)
}

// read_file reads the named file from the file system fsys and returns its contents.
// A successful call returns a nil error, not `io::eof`.
// (Because ReadFile reads the whole file, the expected EOF
// from the final Read is not treated as an error to be reported.)
// If fsys implements `ReadFileFS`, ReadFile calls fsys.ReadFile.
// Otherwise ReadFile calls fsys.Open and uses Read and Close
// on the returned `File`.
export function read_file(fsys: FS, name: string) -> ([byte], Error) {
    {
        let (fsys, ok) = try_as<ReadFileFS>(fsys)
        if ok {
            return fsys.read_file(name)
        }
    }
    let (file, err) = fsys.open(name)
    if err != nil {
        return (nil, err)
    }
    defer file.close()
    let mutable size: integer = 0
    {
        let (info, err) = file.stat()
        if err == nil {
            let size64 = info.size()
            if size64 as integer as int64 == size64 {
                size = size64 as integer
            }
        }
    }
    let mutable data = ([byte])::with_capacity(size + 1)
    loop {
        if data.length() >= data.capacity() {
            let d = data[..<data.capacity()].appending(0)
            data = d[..<data.length()]
        }
        let (n, mutable err) = file.read(data[data.length()..<data.capacity()])
        data = data[..<data.length() + n]
        if err != nil {
            if err == io::eof {
                err = nil
            }
            return (data, err)
        }
    }
}
