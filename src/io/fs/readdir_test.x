// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/fs/readdir_test.go
module fs_test

import errors
import io.fs as .
import os
import testing
import testing.fstest
import time

struct ReadDirOnly {
    export read_dir_fs: ReadDirFS,
}

export function (self_recv: ReadDirOnly).read_dir(name: string) -> ([fs::DirEntry], Error) {
    return self_recv.read_dir_fs.read_dir(name)
}

export function (ReadDirOnly).open(name: string) -> (File, Error) {
    return (nil, err_not_exist)
}

export function test_read_dir(mutable t: &testing::T) {
    let check = function(desc: string, dirs: [DirEntry], err: Error) {
        t.helper()
        if err != nil or dirs.length() != 2 or dirs[0].name() != "hello.txt" or dirs[1].name() != "sub" {
            let mutable names: [string] = nil
            for d in dirs {
                names = names.appending(d.name())
            }
            t.errorf("ReadDir(%s) = %v, %v, want %v, nil", desc, names, err, ([string]) { "hello.txt", "sub" })
        }
    }
    let (mutable dirs, mutable err) = read_dir(ReadDirOnly { read_dir_fs: test_fsys }, ".")
    check("readDirOnly", dirs, err)
    (dirs, err) = read_dir(OpenOnly { fs: test_fsys }, ".")
    check("openOnly", dirs, err)
    let mutable sub: fs::FS = nil
    (sub, err) = sub(test_fsys, ".")
    if err != nil {
        t.fatal(err)
    }
    (dirs, err) = read_dir(sub, ".")
    check("sub(.)", dirs, err)
}

export function test_file_info_to_dir_entry(mutable t: &testing::T) {
    let test_fs = { "notadir.txt": &fstest::MapFile { data: "hello, world" as [byte], mode: 0, mod_time: time::now(), sys: &sys_value }, "adir": &fstest::MapFile { data: nil, mode: os::MODE_DIR, mod_time: time::now(), sys: &sys_value } }
    let tests: [struct { path: string, want_mode: FileMode, want_dir: boolean }] = [struct { path: string, want_mode: fs::FileMode, want_dir: boolean } { path: "notadir.txt", want_mode: 0, want_dir: false }, struct { path: string, want_mode: fs::FileMode, want_dir: boolean } { path: "adir", want_mode: os::MODE_DIR, want_dir: true }]
    for test in tests {
        t.run(test.path, function(mutable t: &testing::T) {
            let (fi, err) = stat(test_fs, test.path)
            if err != nil {
                t.fatal(err)
            }
            let dir_entry = file_info_to_dir_entry(fi)
            {
                let g = dir_entry.type()
                let w = test.want_mode
                if g != w {
                    t.errorf("FileMode mismatch: got=%v, want=%v", g, w)
                }
            }
            {
                let g = dir_entry.name()
                let w = test.path
                if g != w {
                    t.errorf("Name mismatch: got=%v, want=%v", g, w)
                }
            }
            {
                let g = dir_entry.is_dir()
                let w = test.want_dir
                if g != w {
                    t.errorf("IsDir mismatch: got=%v, want=%v", g, w)
                }
            }
        })
    }
}

function error_path(err: Error) -> string {
    let (perr, ok) = errors::as_type<&PathError>(err)
    if not ok {
        return ""
    }
    return perr.path
}

export function test_read_dir_path(mutable t: &testing::T) {
    let fsys = os::dir_fs(t.temp_dir())
    let (_, err1) = read_dir(fsys, "non-existent")
    let (_, err2) = read_dir(Anon_readdir_test_0 { fs: fsys }, "non-existent")
    {
        let s1 = error_path(err1)
        let s2 = error_path(err2)
        if s1 != s2 {
            t.fatalf("s1: %s != s2: %s", s1, s2)
        }
    }
}

struct Anon_readdir_test_0 {
    export fs: FS,
}

export function (self_recv: Anon_readdir_test_0).open(name: string) -> (fs::File, Error) {
    return self_recv.fs.open(name)
}
