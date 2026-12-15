// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/io/fs/walk_test.x
module fs_test

import io.fs as .
import os
import path as pathpkg
import path.filepath
import slices
import testing
import testing.fstest

export struct Node {
    name: string,
    entries: [&Node],
    mark: integer,
}

let tree = &Node { name: "testdata", entries: [&Node { name: "a", entries: nil, mark: 0 }, &Node { name: "b", entries: ([&Node])::with_length(0), mark: 0 }, &Node { name: "c", entries: nil, mark: 0 }, &Node { name: "d", entries: [&Node { name: "x", entries: nil, mark: 0 }, &Node { name: "y", entries: ([&Node])::with_length(0), mark: 0 }, &Node { name: "z", entries: [&Node { name: "u", entries: nil, mark: 0 }, &Node { name: "v", entries: nil, mark: 0 }], mark: 0 }], mark: 0 }], mark: 0 }

function walk_tree(n: &Node, path: string, f: (string, &Node) -> unit) {
    f(path, n)
    for e in n.entries {
        walk_tree(e, pathpkg::join(path, e.name), f)
    }
}

function make_tree() -> FS {
    let mutable fsys = fstest::MapFS::new()
    walk_tree(tree, tree.name, function(path: string, n: &Node) {
        if n.entries == nil {
            fsys[path] = &fstest::MapFile {}
        } else {
            fsys[path] = &fstest::MapFile { mode: MODE_DIR }
        }
    })
    return fsys
}

// Assumes that each node name is unique. Good enough for a test.
// If clear is true, any incoming error is cleared before return. The errors
// are always accumulated, though.
function mark(entry: DirEntry, err: Error, mutable errors: &[Error], clear: boolean) -> Error {
    let name = entry.name()
    walk_tree(tree, tree.name, function(path: string, mutable n: &Node) {
        if n.name == name {
            n.mark += 1
        }
    })
    if err != nil {
        *errors = (*errors).appending(err)
        if clear {
            return nil
        }
        return err
    }
    return nil
}

export function test_walk_dir(mutable t: &testing::T) {
    t.chdir(t.temp_dir())
    let fsys = make_tree()
    let mutable errors = ([Error])::with_capacity(10)
    let clear = true
    let mark_fn = function(path: string, entry: DirEntry, err: Error) -> Error {
        return mark(entry, err, &errors, clear)
    }
    let err = walk_dir(fsys, ".", mark_fn)
    if err != nil {
        t.fatalf("no error expected, found: %s", err)
    }
    if errors.length() != 0 {
        t.fatalf("unexpected errors: %s", errors)
    }
    walk_tree(tree, tree.name, function(path: string, mutable n: &Node) {
        if n.mark != 1 {
            t.errorf("node %s mark = %d; expected 1", path, n.mark)
        }
        n.mark = 0
    })
}

export function test_walk_dir_symlink(mutable t: &testing::T) {
    let fsys: fstest::MapFS = {
        "link": &fstest::MapFile { data: "dir" as [byte], mode: MODE_SYMLINK },
        "dir/a": &fstest::MapFile {},
        "dir/b/c": &fstest::MapFile {},
        "dir/d": &fstest::MapFile { data: "b" as [byte], mode: MODE_SYMLINK },
    }
    let want_types: {string: FileMode} = { "link": MODE_DIR, "link/a": 0, "link/b": MODE_DIR, "link/b/c": 0, "link/d": MODE_SYMLINK }
    let mutable marks = ({string: integer})::new()
    let walk_fn = function(path: string, entry: DirEntry, err: Error) -> Error {
        marks[path] += 1
        {
            let (want, ok) = want_types[path]
            if not ok {
                t.errorf("Unexpected path %q in walk", path)
            } else {
                {
                    let got = entry.type()
                    if got != want {
                        t.errorf("%s entry type = %v; want %v", path, got, want)
                    }
                }
            }
        }
        if err != nil {
            t.errorf("Walking %s: %v", path, err)
        }
        return nil
    }
    let err = walk_dir(fsys, "link", walk_fn)
    if err != nil {
        t.fatalf("no error expected, found: %s", err)
    }
    for path in want_types.keys() {
        {
            let got = marks[path]
            if got != 1 {
                t.errorf("%s visited %d times; expected 1", path, got)
            }
        }
    }
}

export function test_issue51617(mutable t: &testing::T) {
    let dir = t.temp_dir()
    for sub in (([string]) { "a", filepath::join("a", "bad"), filepath::join("a", "next") }) {
        {
            let err = os::mkdir(filepath::join(dir, sub), 0o755)
            if err != nil {
                t.fatal(err)
            }
        }
    }
    let bad = filepath::join(dir, "a", "bad")
    {
        let err = os::chmod(bad, 0)
        if err != nil {
            t.fatal(err)
        }
    }
    defer os::chmod(bad, 0o700)
    let mutable saw: [string] = nil
    let err = walk_dir(os::dir_fs(dir), ".", function(path: string, d: DirEntry, err: Error) -> Error {
        if err != nil {
            return filepath::skip_dir
        }
        if d.is_dir() {
            saw = saw.appending(path)
        }
        return nil
    })
    if err != nil {
        t.fatal(err)
    }
    let want = [".", "a", "a/bad", "a/next"]
    if not slices::equal(saw, want) {
        t.errorf("got directories %v, want %v", saw, want)
    }
}
