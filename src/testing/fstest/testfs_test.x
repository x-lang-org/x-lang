// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/fstest/testfs_test.go
module fstest

import errors
import internal.testenv
import io.fs
import os
import path.filepath
import slices
import strings
import testing

export function test_symlink(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let tmp = t.common.temp_dir()
    let tmpfs = os::dir_fs(tmp)
    {
        let err = os::write_file(filepath::join(tmp, "hello"), "hello, world\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::symlink(filepath::join(tmp, "hello"), filepath::join(tmp, "hello.link"))
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::symlink("hello", filepath::join(tmp, "hello_rel.link"))
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = test_fs(tmpfs, "hello", "hello.link")
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_dash(mutable t: &testing::T) {
    let m = { "a-b/a": &MapFile { "a-b/a" as [byte] } }
    {
        let err = test_fs(m, "a-b/a")
        if err != nil {
            t.common.error(err)
        }
    }
}

type ShuffledFS = MapFS

export function (fsys: ShuffledFS).open(name: string) -> (fs::File, Error) {
    let (f, err) = (fsys as MapFS).open(name)
    if err != nil {
        return (nil, err)
    }
    return (&ShuffledFile { file: f }, nil)
}

struct ShuffledFile {
    export file: fs::File,
}

export function (self_recv: ShuffledFile).close() -> Error {
    return self_recv.file.close()
}

export function (self_recv: ShuffledFile).read(p_0: [byte]) -> (integer, Error) {
    return self_recv.file.read(p_0)
}

export function (self_recv: ShuffledFile).stat() -> (fs::FileInfo, Error) {
    return self_recv.file.stat()
}

export function (f: &ShuffledFile).read_dir(n: integer) -> ([fs::DirEntry], Error) {
    let (dirents, err) = (assert_as<fs::ReadDirFile>(f.file)).read_dir(n)
    slices::sort_func(dirents, function(a: fs::DirEntry, b: fs::DirEntry) -> integer {
        return strings::compare(b.name(), a.name())
    })
    return (dirents, err)
}

export function test_shuffled_fs(mutable t: &testing::T) {
    let fsys = {
        "tmp/one": &MapFile { "1" as [byte] },
        "tmp/two": &MapFile { "2" as [byte] },
        "tmp/three": &MapFile { "3" as [byte] },
    }
    {
        let err = test_fs(fsys, "tmp/one", "tmp/two", "tmp/three")
        if err != nil {
            t.common.error(err)
        }
    }
}

// FailPermFS is a filesystem that always fails with fs.ErrPermission.
struct FailPermFS {}

export function (f: FailPermFS).open(name: string) -> (fs::File, Error) {
    if not fs::valid_path(name) {
        return (nil, &fs::PathError { op: "open", path: name, err: fs::err_invalid })
    }
    return (nil, &fs::PathError { op: "open", path: name, err: fs::err_permission })
}

export function test_test_fs_wrapped_errors(mutable t: &testing::T) {
    let err = test_fs(FailPermFS {})
    if err == nil {
        t.common.fatal("error expected")
    }
    t.common.logf("Error (expecting wrapped fs.ErrPermission):\n%v", err)
    if not errors::is(err, fs::err_permission) {
        t.common.errorf("error should be a wrapped ErrPermission: %#v", err)
    }
    // TestFS is expected to return a list of errors.
    // Enforce that the list can be extracted for browsing.
    interface Wrapper extends Error {
        function unwrap() -> [Error]
    }
    let (errs, ok) = errors::as_type<Wrapper>(err)
    if not ok {
        t.common.errorf("caller should be able to extract the errors as a list: %#v", err)
    } else {
        for err in errs.unwrap() {
            if not errors::is(err, fs::err_permission) {
                t.common.errorf("unexpected error: %v", err)
            }
        }
    }
}
