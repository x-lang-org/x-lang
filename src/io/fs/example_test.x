// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/io/fs/example_test.x
module fs_test

import fmt
import io.fs
import log
import os
import testing.fstest

export function example_glob() {
    let fsys: fstest::MapFS = {
        "file.txt": &fstest::MapFile {},
        "file.go": &fstest::MapFile {},
        "dir/file.txt": &fstest::MapFile {},
        "dir/file.go": &fstest::MapFile {},
        "dir/subdir/x.go": &fstest::MapFile {},
    }
    let patterns = ["*.txt", "*.go", "dir/*.go", "dir/*/x.go"]
    for pattern in patterns {
        let (matches, err) = fs::glob(fsys, pattern)
        if err != nil {
            log::fatal(err)
        }
        fmt::printf("%q matches: %v\n", pattern, matches)
    }
}

export function example_read_file() {
    let fsys: fstest::MapFS = { "hello.txt": &fstest::MapFile { data: "Hello, World!\n" as [byte] } }
    let (data, err) = fs::read_file(fsys, "hello.txt")
    if err != nil {
        log::fatal(err)
    }
    fmt::print(data as string)
}

export function example_valid_path() {
    let paths = [".", "x", "x/y/z", "", "..", "/x", "x/", "x//y", "x/./y", "x/../y"]
    for path in paths {
        fmt::printf("ValidPath(%q) = %t\n", path, fs::valid_path(path))
    }
}

export function example_walk_dir() {
    let root = "/usr/local/go/bin"
    let file_system = os::dir_fs(root)
    fs::walk_dir(file_system, ".", function(path: string, d: fs::DirEntry, err: Error) -> Error {
        if err != nil {
            log::fatal(err)
        }
        fmt::println(path)
        return nil
    })
}
