// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/vcweb/vcweb_test.go
module vcweb_test

import cmd.go.internal.vcweb
import io
import log
import net.http
import net.http.httptest
import os
import testing

export function test_help(mutable t: &testing::T) {
    let (s, mutable err) = vcweb::new_server(os::DEV_NULL, t.common.temp_dir(), log::default())
    if err != nil {
        t.common.fatal(err)
    }
    let mutable srv = httptest::new_server(s)
    defer srv.close()
    let mutable resp: &http::Response = nil
    (resp, err) = http::get(srv.url + "/help")
    if err != nil {
        t.common.fatal(err)
    }
    defer resp.body.close()
    if resp.status_code != 200 {
        t.common.fatal(resp.status)
    }
    let mutable body: [byte] = nil
    (body, err) = io::read_all(resp.body)
    if err != nil {
        t.common.fatal(err)
    }
    t.common.logf("%s", body)
}

export function test_overview(mutable t: &testing::T) {
    let (s, mutable err) = vcweb::new_server(os::DEV_NULL, t.common.temp_dir(), log::default())
    if err != nil {
        t.common.fatal(err)
    }
    let mutable srv = httptest::new_server(s)
    defer srv.close()
    let mutable resp: &http::Response = nil
    (resp, err) = http::get(srv.url)
    if err != nil {
        t.common.fatal(err)
    }
    defer resp.body.close()
    if resp.status_code != 200 {
        t.common.fatal(resp.status)
    }
    let mutable body: [byte] = nil
    (body, err) = io::read_all(resp.body)
    if err != nil {
        t.common.fatal(err)
    }
    t.common.logf("%s", body)
}
