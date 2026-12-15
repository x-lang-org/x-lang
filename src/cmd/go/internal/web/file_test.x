// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/web/file_test.x
module web

import errors
import io.fs
import os
import path.filepath
import testing

export function test_get_file_url(mutable t: &testing::T) {
    const CONTENT = "Hello, file!\n"
    let (mutable f, mutable err) = os::create_temp("", "web-TestGetFileURL")
    if err != nil {
        t.fatal(err)
    }
    defer os::remove(f.name())
    {
        let (_, err) = f.write_string(CONTENT)
        if err != nil {
            t.error(err)
        }
    }
    {
        let err = f.close()
        if err != nil {
            t.fatal(err)
        }
    }
    let (u, _re_0_1) = url_from_file_path(f.name())
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    let (b, _re_1_1) = get_bytes(u)
    err = _re_1_1
    if err != nil {
        t.fatalf("GetBytes(%v) = _, %v", u, err)
    }
    if b as string != CONTENT {
        t.fatalf("after writing %q to %s, GetBytes(%v) read %q", CONTENT, f.name(), u, b)
    }
}

export function test_get_nonexistent_file(mutable t: &testing::T) {
    let (path, mutable err) = filepath::abs("nonexistent")
    if err != nil {
        t.fatal(err)
    }
    let (u, _re_2_1) = url_from_file_path(path)
    err = _re_2_1
    if err != nil {
        t.fatal(err)
    }
    let (b, _re_3_1) = get_bytes(u)
    err = _re_3_1
    if not errors::is(err, fs::err_not_exist) {
        t.fatalf("GetBytes(%v) = %q, %v; want _, fs.ErrNotExist", u, b, err)
    }
}
