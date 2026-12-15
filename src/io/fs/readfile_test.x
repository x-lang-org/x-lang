// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/io/fs/readfile_test.x
module fs_test

import io.fs as .
import os
import testing
import testing.fstest
import time
import io.fs as fs_pkg

let test_fsys: fstest::MapFS = { "hello.txt": &fstest::MapFile { data: "hello, world" as [byte], mode: 0o456, mod_time: time::now(), sys: &sys_value }, "sub/goodbye.txt": &fstest::MapFile { data: "goodbye, world" as [byte], mode: 0o456, mod_time: time::now(), sys: &sys_value } }

let mutable sys_value: integer

struct ReadFileOnly {
    export read_file_fs: ReadFileFS,
}

export function (self_recv: ReadFileOnly).read_file(name: string) -> ([byte], Error) {
    return self_recv.read_file_fs.read_file(name)
}

export function (ReadFileOnly).open(name: string) -> (File, Error) {
    return (nil, err_not_exist)
}

struct OpenOnly {
    export fs: FS,
}

export function (self_recv: OpenOnly).open(name: string) -> (fs_pkg::File, Error) {
    return self_recv.fs.open(name)
}

export function test_read_file(mutable t: &testing::T) {
    let (mutable data, mutable err) = read_file(ReadFileOnly { read_file_fs: test_fsys }, "hello.txt")
    if data as string != "hello, world" or err != nil {
        t.fatalf("ReadFile(readFileOnly, \"hello.txt\") = %q, %v, want %q, nil", data, err, "hello, world")
    }
    (data, err) = read_file(OpenOnly { fs: test_fsys }, "hello.txt")
    if data as string != "hello, world" or err != nil {
        t.fatalf("ReadFile(openOnly, \"hello.txt\") = %q, %v, want %q, nil", data, err, "hello, world")
    }
    let (sub_1, _re_0_1) = sub(test_fsys, ".")
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    (data, err) = read_file(sub_1, "hello.txt")
    if data as string != "hello, world" or err != nil {
        t.fatalf("ReadFile(sub(.), \"hello.txt\") = %q, %v, want %q, nil", data, err, "hello, world")
    }
}

export function test_read_file_path(mutable t: &testing::T) {
    let fsys = os::dir_fs(t.temp_dir())
    let (_, err1) = read_file(fsys, "non-existent")
    let (_, err2) = read_file(Anon_readfile_test_1 { fs: fsys }, "non-existent")
    {
        let s1 = error_path(err1)
        let s2 = error_path(err2)
        if s1 != s2 {
            t.fatalf("s1: %s != s2: %s", s1, s2)
        }
    }
}

struct Anon_readfile_test_1 {
    export fs: FS,
}

export function (self_recv: Anon_readfile_test_1).open(name: string) -> (fs_pkg::File, Error) {
    return self_recv.fs.open(name)
}
