// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/path_test.go
module os_test

import internal.testenv
import os as .
import path.filepath
import runtime
import syscall
import testing
import unsafe as _

//go:linkname is_readonly_error os.isReadonlyError
let mutable is_readonly_error = function(_: Error) -> boolean {
    return false
}

//go:linkname test_mkdir_all os.TestMkdirAll
export function test_mkdir_all(t: &testing::T) {
    test_maybe_rooted(t, function(mutable t: &testing::T, r: &Root) {
        let mutable mkdir_all = mkdir_all
        let mutable create = create
        if r != nil {
            mkdir_all = r.mkdir_all
            create = r.create
        }
        let path = "_TestMkdirAll_/dir/./dir2"
        let mutable err = mkdir_all(path, 0o777)
        if err != nil {
            t.fatalf("MkdirAll %q: %s", path, err)
        }
        err = mkdir_all(path, 0o777)
        if err != nil {
            t.fatalf("MkdirAll %q (second time): %s", path, err)
        }
        let fpath = path + "/file"
        let mutable f: &os::File = nil
        (f, err) = create(fpath)
        if err != nil {
            t.fatalf("create %q: %s", fpath, err)
        }
        defer f.close()
        err = mkdir_all(fpath, 0o777)
        if err == nil {
            t.fatalf("MkdirAll %q: no error", fpath)
        }
        let (mutable perr, mutable ok) = try_as<&PathError>(err)
        if not ok {
            t.fatalf("MkdirAll %q returned %T, not *PathError", fpath, err)
        }
        if filepath::clean(perr.path) != filepath::clean(fpath) {
            t.fatalf("MkdirAll %q returned wrong error path: %q not %q", fpath, filepath::clean(perr.path), filepath::clean(fpath))
        }
        let ffpath = fpath + "/subdir"
        err = mkdir_all(ffpath, 0o777)
        if err == nil {
            t.fatalf("MkdirAll %q: no error", ffpath)
        }
        (perr, ok) = try_as<&PathError>(err)
        if not ok {
            t.fatalf("MkdirAll %q returned %T, not *PathError", ffpath, err)
        }
        if filepath::clean(perr.path) != filepath::clean(fpath) {
            t.fatalf("MkdirAll %q returned wrong error path: %q not %q", ffpath, filepath::clean(perr.path), filepath::clean(fpath))
        }
        if runtime::GOOS == "windows" {
            let path = "_TestMkdirAll_\\dir\\.\\dir2\\"
            let err = mkdir_all(path, 0o777)
            if err != nil {
                t.fatalf("MkdirAll %q: %s", path, err)
            }
        }
    })
}

//go:linkname test_mkdir_all_abs_path os.TestMkdirAllAbsPath
export function test_mkdir_all_abs_path(mutable t: &testing::T) {
    t.parallel()
    let tmp_dir = t.temp_dir()
    let path = filepath::join(tmp_dir, "/a/b/c")
    {
        let err = mkdir_all(path, 0o777)
        if err != nil {
            t.fatal(err)
        }
    }
    let (st, err) = stat(path)
    if err != nil {
        t.fatal(err)
    }
    if not st.is_dir() {
        t.fatalf("after MkdirAll(%q, 0o777), %q is not a directory", path, path)
    }
}

//go:linkname test_mkdir_all_with_symlink os.TestMkdirAllWithSymlink
export function test_mkdir_all_with_symlink(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    t.parallel()
    let tmp_dir = t.temp_dir()
    let dir = tmp_dir + "/dir"
    {
        let err = mkdir(dir, 0o755)
        if err != nil {
            t.fatalf("Mkdir %s: %s", dir, err)
        }
    }
    let link = tmp_dir + "/link"
    {
        let err = symlink("dir", link)
        if err != nil {
            t.fatalf("Symlink %s: %s", link, err)
        }
    }
    let path = link + "/foo"
    {
        let err = mkdir_all(path, 0o755)
        if err != nil {
            t.errorf("MkdirAll %q: %s", path, err)
        }
    }
}

//go:linkname test_mkdir_all_at_slash os.TestMkdirAllAtSlash
export function test_mkdir_all_at_slash(mutable t: &testing::T) {
    when runtime::GOOS is {
        "android" | "ios" | "plan9" | "windows" => {
            t.skipf("skipping on %s", runtime::GOOS)
        }
    }
    if testenv::builder() == "" {
        t.skipf("skipping non-hermetic test outside of Go builders")
    }
    remove_all("/_go_os_test")
    const DIR = "/_go_os_test/dir"
    let err = mkdir_all(DIR, 0o777)
    if err != nil {
        let (path_err, ok) = try_as<&PathError>(err)
        if ok and (path_err.err == syscall::EACCES or is_readonly_error(path_err.err)) {
            t.skipf("could not create %v: %v", DIR, err)
        }
        t.fatalf("MkdirAll \"/_go_os_test/dir\": %v, %s", err, path_err.err)
    }
    remove_all("/_go_os_test")
}
