// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/file_test.go
module os_test

import internal.testenv
import io.fs
import os as .
import path.filepath
import testing

export function test_dir_fs_read_link(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let root = t.common.temp_dir()
    let subdir = filepath::join(root, "dir")
    {
        let err = mkdir(subdir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let links = {
        filepath::join(root, "parent-link"): filepath::join("..", "foo"),
        filepath::join(root, "sneaky-parent-link"): filepath::join("dir", "..", "..", "foo"),
        filepath::join(root, "abs-link"): filepath::join(root, "foo"),
        filepath::join(root, "rel-link"): "foo",
        filepath::join(root, "rel-sub-link"): filepath::join("dir", "foo"),
        filepath::join(subdir, "parent-link"): filepath::join("..", "foo"),
    }
    for (newname, oldname) in links {
        {
            let err = symlink(oldname, newname)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    let fsys = dir_fs(root)
    let want = {
        "rel-link": "foo",
        "rel-sub-link": filepath::join("dir", "foo"),
        "dir/parent-link": filepath::join("..", "foo"),
        "parent-link": filepath::join("..", "foo"),
        "sneaky-parent-link": filepath::join("dir", "..", "..", "foo"),
        "abs-link": filepath::join(root, "foo"),
    }
    for (name, want) in want {
        let (got, err) = fs::read_link(fsys, name)
        if got != want or err != nil {
            t.common.errorf("fs.ReadLink(fsys, %q) = %q, %v; want %q, <nil>", name, got, err, want)
        }
    }
    const NONESUCH = "dir/nonesuch"
    let (_, err) = fs::read_link(fsys, NONESUCH)
    if err == nil {
        t.common.fatal("fs.ReadLink of nonexistent file succeeded")
    }
    let (pe, ok) = try_as<&PathError>(err)
    if not ok {
        t.common.fatalf("fs.ReadLink error type = %T; want *PathError", err)
    }
    if pe.path != NONESUCH {
        t.common.errorf("fs.ReadLink(%q) error path = %q; want %q", NONESUCH, pe.path, NONESUCH)
    }
}

export function test_dir_fs_lstat(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let root = t.common.temp_dir()
    let subdir = filepath::join(root, "dir")
    {
        let err = mkdir(subdir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = symlink("dir", filepath::join(root, "link"))
        if err != nil {
            t.common.fatal(err)
        }
    }
    let fsys = dir_fs(root)
    let want = { "link": fs::MODE_SYMLINK, "dir": fs::MODE_DIR }
    for (name, want) in want {
        let (info, err) = fs::lstat(fsys, name)
        let mutable got: fs::FileMode = 0
        if info != nil {
            got = info.mode().type()
        }
        if got != want or err != nil {
            t.common.errorf("fs.Lstat(fsys, %q).Mode().Type() = %v, %v; want %v, <nil>", name, got, err, want)
        }
    }
    const NONESUCH = "dir/nonesuch"
    let (_, err) = fs::lstat(fsys, NONESUCH)
    if err == nil {
        t.common.fatal("fs.Lstat of nonexistent file succeeded")
    }
    let (pe, ok) = try_as<&PathError>(err)
    if not ok {
        t.common.fatalf("fs.Lstat error type = %T; want *PathError", err)
    }
    if pe.path != NONESUCH {
        t.common.errorf("fs.Lstat(%q) error path = %q; want %q", NONESUCH, pe.path, NONESUCH)
    }
}

export function test_dir_fs_walk_dir(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let root = t.common.temp_dir()
    let subdir = filepath::join(root, "dir")
    {
        let err = mkdir(subdir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = symlink("dir", filepath::join(root, "link"))
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = write_file(filepath::join(root, "dir", "a"), nil, 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let fsys = dir_fs(root)
    t.run("SymlinkRoot", function(mutable t: &testing::T) {
        let want_types = { "link": fs::MODE_DIR, "link/a": 0 }
        let mutable marks = ({string: integer})::new()
        let err = fs::walk_dir(fsys, "link", function(path: string, entry: fs::DirEntry, err: Error) -> Error {
            marks[path] += 1
            {
                let (want, ok) = want_types[path]
                if not ok {
                    t.common.errorf("Unexpected path %q in walk", path)
                } else {
                    {
                        let got = entry.type()
                        if got != want {
                            t.common.errorf("%s entry type = %v; want %v", path, got, want)
                        }
                    }
                }
            }
            if err != nil {
                t.common.errorf("%s: %v", path, err)
            }
            return nil
        })
        if err != nil {
            t.common.fatal(err)
        }
        for path in want_types.keys() {
            {
                let got = marks[path]
                if got != 1 {
                    t.common.errorf("%s visited %d times; expected 1", path, got)
                }
            }
        }
    })
    t.run("SymlinkPresent", function(mutable t: &testing::T) {
        let want_types = { ".": fs::MODE_DIR, "dir": fs::MODE_DIR, "dir/a": 0, "link": fs::MODE_SYMLINK }
        let mutable marks = ({string: integer})::new()
        let err = fs::walk_dir(fsys, ".", function(path: string, entry: fs::DirEntry, err: Error) -> Error {
            marks[path] += 1
            {
                let (want, ok) = want_types[path]
                if not ok {
                    t.common.errorf("Unexpected path %q in walk", path)
                } else {
                    {
                        let got = entry.type()
                        if got != want {
                            t.common.errorf("%s entry type = %v; want %v", path, got, want)
                        }
                    }
                }
            }
            if err != nil {
                t.common.errorf("%s: %v", path, err)
            }
            return nil
        })
        if err != nil {
            t.common.fatal(err)
        }
        for path in want_types.keys() {
            {
                let got = marks[path]
                if got != 1 {
                    t.common.errorf("%s visited %d times; expected 1", path, got)
                }
            }
        }
    })
}
