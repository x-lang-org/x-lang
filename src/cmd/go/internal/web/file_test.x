// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/web/file_test.go
module web

import errors
import io.fs
import os
import path.filepath
import testing
import net.url

export function test_get_file_url(mutable t: &testing::T) {
    const CONTENT = "Hello, file!\n"
    let (mutable f, mutable err) = os::create_temp("", "web-TestGetFileURL")
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove(f.name())
    {
        let (_, err) = f.write_string(CONTENT)
        if err != nil {
            t.common.error(err)
        }
    }
    {
        let err = f.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable u: &url::URL = nil
    (u, err) = url_from_file_path(f.name())
    if err != nil {
        t.common.fatal(err)
    }
    let mutable b: [byte] = nil
    (b, err) = get_bytes(u)
    if err != nil {
        t.common.fatalf("GetBytes(%v) = _, %v", u, err)
    }
    if b as string != CONTENT {
        t.common.fatalf("after writing %q to %s, GetBytes(%v) read %q", CONTENT, f.name(), u, b)
    }
}

export function test_get_nonexistent_file(mutable t: &testing::T) {
    let (path, mutable err) = filepath::abs("nonexistent")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable u: &url::URL = nil
    (u, err) = url_from_file_path(path)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable b: [byte] = nil
    (b, err) = get_bytes(u)
    if not errors::is(err, fs::err_not_exist) {
        t.common.fatalf("GetBytes(%v) = %q, %v; want _, fs.ErrNotExist", u, b, err)
    }
}
