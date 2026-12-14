// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/token/serialize.go
module token

import slices

struct SerializedFile {
    export name: string,
    export base: integer,
    export size: integer,
    export lines: [integer],
    export infos: [LineInfo],
}

struct SerializedFileSet {
    export base: integer,
    export files: [SerializedFile],
}

// FileSet.read calls decode to deserialize a file set into s; s must not be nil.
export function (mutable s: &FileSet).read(decode: (any) -> Error) -> Error {
    let mutable ss = SerializedFileSet {}
    {
        let err = decode(&ss)
        if err != nil {
            return err
        }
    }
    s.mutex.lock()
    s.base_field = ss.base
    for f in ss.files {
        s.tree.add(&File { name_field: f.name, base_field: f.base, size_field: f.size, lines_field: f.lines, infos: f.infos })
    }
    s.last.store(nil)
    s.mutex.unlock()
    return nil
}

// FileSet.write calls encode to serialize the file set s.
export function (mutable s: &FileSet).write(encode: (any) -> Error) -> Error {
    let mutable ss = SerializedFileSet {}
    s.mutex.lock()
    ss.base = s.base_field
    let mutable files: [SerializedFile] = nil
    for f in s.tree.all() {
        f.mutex.lock()
        files = files.appending(SerializedFile {
            name: f.name_field,
            base: f.base_field,
            size: f.size_field,
            lines: slices::clone(f.lines_field),
            infos: slices::clone(f.infos),
        })
        f.mutex.unlock()
    }
    ss.files = files
    s.mutex.unlock()
    return encode(ss)
}
