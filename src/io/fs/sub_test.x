// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/io/fs/sub_test.x
module fs_test

import errors
import io.fs as .
import testing
import io.fs as fs_pkg

struct SubOnly {
    export sub_fs: SubFS,
}

export function (self_recv: SubOnly).sub(dir: string) -> (fs_pkg::FS, Error) {
    return self_recv.sub_fs.sub(dir)
}

export function (SubOnly).open(name: string) -> (File, Error) {
    return (nil, err_not_exist)
}

export function test_sub(mutable t: &testing::T) {
    let check = function(desc: string, sub_1: FS, mutable err: Error) {
        t.helper()
        if err != nil {
            t.errorf("Sub(sub): %v", err)
            return
        }
        let (data, _re_0_1) = read_file(sub_1, "goodbye.txt")
        err = _re_0_1
        if data as string != "goodbye, world" or err != nil {
            t.errorf("ReadFile(%s, \"goodbye.txt\" = %q, %v, want %q, nil", desc, data as string, err, "goodbye, world")
        }
        let (dirs, _re_1_1) = read_dir(sub_1, ".")
        err = _re_1_1
        if err != nil or dirs.length() != 1 or dirs[0].name() != "goodbye.txt" {
            let mutable names: [string] = nil
            for d in dirs {
                names = names.appending(d.name())
            }
            t.errorf("ReadDir(%s, \".\") = %v, %v, want %v, nil", desc, names, err, ([string]) { "goodbye.txt" })
        }
    }
    let (mutable sub_1, mutable err) = sub(SubOnly { sub_fs: test_fsys }, "sub")
    check("subOnly", sub_1, err)
    (sub_1, err) = sub(OpenOnly { fs: test_fsys }, "sub")
    check("openOnly", sub_1, err)
    (_, err) = sub_1.open("nonexist")
    if err == nil {
        t.fatal("Open(nonexist): succeeded")
    }
    let (pe, ok) = try_as<&PathError>(err)
    if not ok {
        t.fatalf("Open(nonexist): error is %T, want *PathError", err)
    }
    if pe.path != "nonexist" {
        t.fatalf("Open(nonexist): err.Path = %q, want %q", pe.path, "nonexist")
    }
    (_, err) = sub_1.open("./")
    if not errors::is(err, err_invalid) {
        t.fatalf("Open(./): error is %v, want %v", err, err_invalid)
    }
}
