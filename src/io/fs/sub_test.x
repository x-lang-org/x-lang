// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/fs/sub_test.go
module fs_test

import errors
import io.fs as .
import testing

struct SubOnly {
    export sub_fs: SubFS,
}

export function (self_recv: SubOnly).sub(dir: string) -> (fs::FS, Error) {
    return self_recv.sub_fs.sub(dir)
}

export function (SubOnly).open(name: string) -> (File, Error) {
    return (nil, err_not_exist)
}

export function test_sub(mutable t: &testing::T) {
    let check = function(desc: string, sub: FS, mutable err: Error) {
        t.common.helper()
        if err != nil {
            t.common.errorf("Sub(sub): %v", err)
            return
        }
        let mutable data: [byte] = nil
        (data, err) = read_file(sub, "goodbye.txt")
        if data as string != "goodbye, world" or err != nil {
            t.common.errorf("ReadFile(%s, \"goodbye.txt\" = %q, %v, want %q, nil", desc, data as string, err, "goodbye, world")
        }
        let mutable dirs: [fs::DirEntry] = nil
        (dirs, err) = read_dir(sub, ".")
        if err != nil or dirs.length() != 1 or dirs[0].name() != "goodbye.txt" {
            let mutable names: [string] = nil
            for d in dirs {
                names = names.appending(d.name())
            }
            t.common.errorf("ReadDir(%s, \".\") = %v, %v, want %v, nil", desc, names, err, ["goodbye.txt"])
        }
    }
    let (mutable sub, mutable err) = sub(SubOnly { sub_fs: test_fsys }, "sub")
    check("subOnly", sub, err)
    (sub, err) = sub(OpenOnly { fs: test_fsys }, "sub")
    check("openOnly", sub, err)
    (_, err) = sub.open("nonexist")
    if err == nil {
        t.common.fatal("Open(nonexist): succeeded")
    }
    let (pe, ok) = try_as<&PathError>(err)
    if not ok {
        t.common.fatalf("Open(nonexist): error is %T, want *PathError", err)
    }
    if pe.path != "nonexist" {
        t.common.fatalf("Open(nonexist): err.Path = %q, want %q", pe.path, "nonexist")
    }
    (_, err) = sub.open("./")
    if not errors::is(err, err_invalid) {
        t.common.fatalf("Open(./): error is %v, want %v", err, err_invalid)
    }
}
