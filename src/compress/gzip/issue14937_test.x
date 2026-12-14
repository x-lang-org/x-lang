// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/gzip/issue14937_test.go
module gzip

import internal.testenv
import io.fs
import os
import path.filepath
import runtime
import strings
import testing

// test_gzip_files_have_zero_m_times checks that every .gz file in the tree
// has a zero MTIME. This is a requirement for the Debian maintainers
// to be able to have deterministic packages.
// To patch a .gz file, use the following command:
// $ dd if=/dev/zero bs=1 seek=4 count=4 conv=notrunc of=filename.gz
// See https://golang.org/issue/14937.
export function test_gzip_files_have_zero_m_times(mutable t: &testing::T) {
    if testenv::builder() == "" {
        t.common.skip("skipping test on non-builder")
    }
    testenv::must_have_source(t)
    let (goroot, mutable err) = filepath::eval_symlinks(runtime::goroot())
    if err != nil {
        t.common.fatal("error evaluating GOROOT: ", err)
    }
    let mutable files: [string] = nil
    err = filepath::walk_dir(goroot, function(path: string, info: fs::DirEntry, err: Error) -> Error {
        if err != nil {
            return err
        }
        if not info.is_dir() and strings::has_suffix(path, ".gz") {
            files = files.appending(path)
        }
        return nil
    })
    if err != nil {
        if os::is_not_exist(err) {
            t.common.skipf("skipping: GOROOT directory not found: %s", runtime::goroot())
        }
        t.common.fatal("error collecting list of .gz files in GOROOT: ", err)
    }
    if files.length() == 0 {
        t.common.fatal("expected to find some .gz files under GOROOT")
    }
    for path in files {
        check_zero_m_time(t, path)
    }
}

function check_zero_m_time(mutable t: &testing::T, path: string) {
    let (mutable f, mutable err) = os::open(path)
    if err != nil {
        t.common.error(err)
        return
    }
    defer f.close()
    let mutable gz: &Reader = nil
    (gz, err) = new_reader(f)
    if err != nil {
        t.common.errorf("cannot read gzip file %s: %s", path, err)
        return
    }
    defer gz.close()
    if not gz.header.mod_time.is_zero() {
        t.common.errorf("gzip file %s has non-zero mtime (%s)", path, gz.header.mod_time)
    }
}
