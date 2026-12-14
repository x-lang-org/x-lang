// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/fs/stat.go
module fs

// A StatFS is a file system with a Stat method.
export interface StatFS extends FS {
    function stat(name: string) -> (FileInfo, Error)
}

// stat returns a `FileInfo` describing the named file from the file system.
// If fsys implements `StatFS`, Stat calls fsys.Stat.
// Otherwise, Stat opens the `File` to stat it.
export function stat(fsys: FS, name: string) -> (FileInfo, Error) {
    {
        let (fsys, ok) = try_as<StatFS>(fsys)
        if ok {
            return fsys.stat(name)
        }
    }
    let (file, err) = fsys.open(name)
    if err != nil {
        return (nil, err)
    }
    defer file.close()
    return file.stat()
}
