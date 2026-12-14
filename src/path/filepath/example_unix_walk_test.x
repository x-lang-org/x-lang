// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows && !plan9

// Translated from go1.27.5 src/path/filepath/example_unix_walk_test.go
module filepath_test

import fmt
import io.fs
import os
import path.filepath

function prepare_test_dir_tree(tree: string) -> (string, Error) {
    let (tmp_dir, mutable err) = os::mkdir_temp("", "")
    if err != nil {
        return ("", fmt::errorf("error creating temp directory: %v\n", err))
    }
    err = os::mkdir_all(filepath::join(tmp_dir, tree), 0o755)
    if err != nil {
        os::remove_all(tmp_dir)
        return ("", err)
    }
    return (tmp_dir, nil)
}

export function example_walk() {
    let (tmp_dir, mutable err) = prepare_test_dir_tree("dir/to/walk/skip")
    if err != nil {
        fmt::printf("unable to create test dir tree: %v\n", err)
        return
    }
    defer os::remove_all(tmp_dir)
    os::chdir(tmp_dir)
    let sub_dir_to_skip = "skip"
    fmt::println("On Unix:")
    err = filepath::walk(".", function(path: string, info: fs::FileInfo, err: Error) -> Error {
        if err != nil {
            fmt::printf("prevent panic by handling failure accessing a path %q: %v\n", path, err)
            return err
        }
        if info.is_dir() and info.name() == sub_dir_to_skip {
            fmt::printf("skipping a dir without errors: %+v \n", info.name())
            return filepath::skip_dir
        }
        fmt::printf("visited file or dir: %q\n", path)
        return nil
    })
    if err != nil {
        fmt::printf("error walking the path %q: %v\n", tmp_dir, err)
        return
    }
}
