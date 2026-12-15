// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/io/fs/readlink_test.x
module fs_test

import io.fs as .
import testing
import testing.fstest

export function test_read_link(mutable t: &testing::T) {
    let test_fs: fstest::MapFS = {
        "foo": &fstest::MapFile { data: "bar" as [byte], mode: MODE_SYMLINK | 0o777 },
        "bar": &fstest::MapFile { data: "Hello, World!\n" as [byte], mode: 0o644 },
        "dir/parentlink": &fstest::MapFile { data: "../bar" as [byte], mode: MODE_SYMLINK | 0o777 },
        "dir/link": &fstest::MapFile { data: "file" as [byte], mode: MODE_SYMLINK | 0o777 },
        "dir/file": &fstest::MapFile { data: "Hello, World!\n" as [byte], mode: 0o644 },
    }
    let check = function(fsys: FS, name: string, want: string) {
        t.helper()
        let (got, err) = read_link(fsys, name)
        if got != want or err != nil {
            t.errorf("ReadLink(%q) = %q, %v; want %q, <nil>", name, got, err, want)
        }
    }
    check(test_fs, "foo", "bar")
    check(test_fs, "dir/parentlink", "../bar")
    check(test_fs, "dir/link", "file")
    let (sub_1, err) = sub(test_fs, "dir")
    if err != nil {
        t.fatal(err)
    }
    check(sub_1, "link", "file")
    check(sub_1, "parentlink", "../bar")
}

export function test_lstat(mutable t: &testing::T) {
    let test_fs: fstest::MapFS = {
        "foo": &fstest::MapFile { data: "bar" as [byte], mode: MODE_SYMLINK | 0o777 },
        "bar": &fstest::MapFile { data: "Hello, World!\n" as [byte], mode: 0o644 },
        "dir/parentlink": &fstest::MapFile { data: "../bar" as [byte], mode: MODE_SYMLINK | 0o777 },
        "dir/link": &fstest::MapFile { data: "file" as [byte], mode: MODE_SYMLINK | 0o777 },
        "dir/file": &fstest::MapFile { data: "Hello, World!\n" as [byte], mode: 0o644 },
    }
    let check = function(fsys: FS, name: string, want: FileMode) {
        t.helper()
        let (info, err) = lstat(fsys, name)
        let mutable got: FileMode = 0
        if err == nil {
            got = info.mode()
        }
        if got != want or err != nil {
            t.errorf("Lstat(%q) = %v, %v; want %v, <nil>", name, got, err, want)
        }
    }
    check(test_fs, "foo", MODE_SYMLINK | 0o777)
    check(test_fs, "bar", 0o644)
    let (sub_1, err) = sub(test_fs, "dir")
    if err != nil {
        t.fatal(err)
    }
    check(sub_1, "link", MODE_SYMLINK | 0o777)
}
