// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/web/http_test.x
module web

import bytes
import io
import net.http
import net.http.httptest
import net.url
import testing

export function test_user_agent(mutable t: &testing::T) {
    let mutable ts = httptest::new_server(function(w: http::ResponseWriter, mutable r: &http::Request) {
        w.write(r.user_agent() as [byte])
    } as http::HandlerFunc)
    defer ts.close()
    let (u, mutable err) = url::parse(ts.url)
    if err != nil {
        t.fatal("parse httptest url:", err)
    }
    let (res, _re_0_1) = get(INSECURE, u)
    err = _re_0_1
    if err != nil {
        t.error("http get:", err)
    }
    let (b, _re_1_1) = io::read_all(res.body)
    err = _re_1_1
    if err != nil {
        t.error("read response body:", err)
    }
    let got_user_agent = bytes::trim_space(b) as string
    if got_user_agent != USER_AGENT {
        t.errorf("User-Agent: %s, want %s", got_user_agent, USER_AGENT)
    }
}
