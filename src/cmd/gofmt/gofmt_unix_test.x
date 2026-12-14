// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/cmd/gofmt/gofmt_unix_test.go
module main

import os
import path.filepath
import strings
import testing
import time

export function test_permissions(mutable t: &testing::T) {
    if os::getuid() == 0 {
        t.common.skip("skipping permission test when running as root")
    }
    let dir = t.common.temp_dir()
    let fn = filepath::join(dir, "perm.go")
    {
        let err = os::write_file(filepath::join(fn), "  package main" as [byte], 0o400)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let past = time::now().add(-time::HOUR)
    {
        let err = os::chtimes(fn, past, past)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (mutable info, mutable err) = os::stat(fn)
    if err != nil {
        t.common.fatal(err)
    }
    defer function() {
        *write = false
    }()
    *write = true
    init_parser_mode()
    init_rewrite()
    const MAX_WEIGHT = 2 << 20
    let mutable buf = strings::Builder {}
    let mutable err_buf = strings::Builder {}
    let mutable s = new_sequencer(MAX_WEIGHT, &buf, &err_buf)
    s.add(file_weight(fn, info), function(r: &Reporter) -> Error {
        return process_file(fn, info, nil, r)
    })
    if s.get_exit_code() == 0 {
        t.common.fatal("rewrite of read-only file succeeded unexpectedly")
    }
    if err_buf.len() > 0 {
        t.common.log(err_buf)
    }
    (info, err) = os::stat(fn)
    if err != nil {
        t.common.fatal(err)
    }
    if not info.mod_time().equal(past) {
        t.common.errorf("after rewrite mod time is %v, want %v", info.mod_time(), past)
    }
}
