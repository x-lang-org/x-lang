// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/vcweb/vcweb_test.x
module vcweb_test

import cmd.go.internal.vcweb
import io
import log
import net.http
import net.http.httptest
import os
import testing

export function test_help(mutable t: &testing::T) {
    let (s, mutable err) = vcweb::new_server(os::DEV_NULL, t.temp_dir(), log::default())
    if err != nil {
        t.fatal(err)
    }
    let mutable srv = httptest::new_server(s)
    defer srv.close()
    let (resp, _re_0_1) = http::get(srv.url + "/help")
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    defer resp.body.close()
    if resp.status_code != 200 {
        t.fatal(resp.status)
    }
    let (body, _re_1_1) = io::read_all(resp.body)
    err = _re_1_1
    if err != nil {
        t.fatal(err)
    }
    t.logf("%s", body)
}

export function test_overview(mutable t: &testing::T) {
    let (s, mutable err) = vcweb::new_server(os::DEV_NULL, t.temp_dir(), log::default())
    if err != nil {
        t.fatal(err)
    }
    let mutable srv = httptest::new_server(s)
    defer srv.close()
    let (resp, _re_2_1) = http::get(srv.url)
    err = _re_2_1
    if err != nil {
        t.fatal(err)
    }
    defer resp.body.close()
    if resp.status_code != 200 {
        t.fatal(resp.status)
    }
    let (body, _re_3_1) = io::read_all(resp.body)
    err = _re_3_1
    if err != nil {
        t.fatal(err)
    }
    t.logf("%s", body)
}
