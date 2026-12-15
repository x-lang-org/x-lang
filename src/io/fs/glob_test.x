// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/io/fs/glob_test.x
module fs_test

import io.fs as .
import os
import path
import slices
import strings
import testing
import io.fs as fs_pkg

let glob_tests: [struct { fs: FS, pattern: string, result: string }] = [
    struct { fs: fs_pkg::FS, pattern: string, result: string } { fs: os::dir_fs("."), pattern: "glob.go", result: "glob.go" },
    struct { fs: fs_pkg::FS, pattern: string, result: string } { fs: os::dir_fs("."), pattern: "gl?b.go", result: "glob.go" },
    struct { fs: fs_pkg::FS, pattern: string, result: string } { fs: os::dir_fs("."), pattern: "gl\\ob.go", result: "glob.go" },
    struct { fs: fs_pkg::FS, pattern: string, result: string } { fs: os::dir_fs("."), pattern: "*", result: "glob.go" },
    struct { fs: fs_pkg::FS, pattern: string, result: string } { fs: os::dir_fs(".."), pattern: "*/glob.go", result: "fs/glob.go" }
]

export function test_glob(mutable t: &testing::T) {
    for tt in glob_tests {
        let (matches, err) = glob(tt.fs, tt.pattern)
        if err != nil {
            t.errorf("Glob error for %q: %s", tt.pattern, err)
            continue
        }
        if not slices::contains(matches, tt.result) {
            t.errorf("Glob(%#q) = %#v want %v", tt.pattern, matches, tt.result)
        }
    }
    for pattern in (([string]) { "no_match", "../*/no_match", "\\*" }) {
        let (matches, err) = glob(os::dir_fs("."), pattern)
        if err != nil {
            t.errorf("Glob error for %q: %s", pattern, err)
            continue
        }
        if matches.length() != 0 {
            t.errorf("Glob(%#q) = %#v want []", pattern, matches)
        }
    }
}

export function test_glob_error(mutable t: &testing::T) {
    let bad = ["[]", "nonexist/[]"]
    for pattern in bad {
        let (_, err) = glob(os::dir_fs("."), pattern)
        if err != path::err_bad_pattern {
            t.errorf("Glob(fs, %#q) returned err=%v, want path.ErrBadPattern", pattern, err)
        }
    }
}

export function test_cve202230630(mutable t: &testing::T) {
    let (_, err) = glob(os::dir_fs("."), "/*" + strings::repeat("/", 10001))
    if err != path::err_bad_pattern {
        t.fatalf("Glob returned err=%v, want %v", err, path::err_bad_pattern)
    }
}

struct GlobOnly {
    export glob_fs: GlobFS,
}

export function (self_recv: GlobOnly).glob(pattern: string) -> ([string], Error) {
    return self_recv.glob_fs.glob(pattern)
}

export function (GlobOnly).open(name: string) -> (File, Error) {
    return (nil, err_not_exist)
}

export function test_glob_method(mutable t: &testing::T) {
    let check = function(desc: string, names: [string], err: Error) {
        t.helper()
        if err != nil or names.length() != 1 or names[0] != "hello.txt" {
            t.errorf("Glob(%s) = %v, %v, want %v, nil", desc, names, err, ([string]) { "hello.txt" })
        }
    }
    let (mutable names, mutable err) = glob(GlobOnly { glob_fs: test_fsys }, "*.txt")
    check("readDirOnly", names, err)
    (names, err) = glob(OpenOnly { fs: test_fsys }, "*.txt")
    check("openOnly", names, err)
}
