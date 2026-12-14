// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/web/http_test.go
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
        t.common.fatal("parse httptest url:", err)
    }
    let mutable res: &Response = nil
    (res, err) = get(INSECURE, u)
    if err != nil {
        t.common.error("http get:", err)
    }
    let mutable b: [byte] = nil
    (b, err) = io::read_all(res.body)
    if err != nil {
        t.common.error("read response body:", err)
    }
    let got_user_agent = bytes::trim_space(b) as string
    if got_user_agent != USER_AGENT {
        t.common.errorf("User-Agent: %s, want %s", got_user_agent, USER_AGENT)
    }
}
