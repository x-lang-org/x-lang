// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/auth/auth_test.go
module auth

import net.http
import reflect
import testing

export function test_credential_cache(mutable t: &testing::T) {
    let test_cases: [NetrcLine] = [
        NetrcLine { machine: "api.github.com", login: "user", password: "pwd" },
        NetrcLine { machine: "test.host", login: "user2", password: "pwd2" },
        NetrcLine { machine: "oneline", login: "user3", password: "pwd3" },
        NetrcLine { machine: "hasmacro.too", login: "user4", password: "pwd4" },
        NetrcLine { machine: "hasmacro.too", login: "user5", password: "pwd5" }
    ]
    for tc in test_cases {
        let mutable want = http::Request { header: http::Header::new() }
        want.set_basic_auth(tc.login, tc.password)
        store_credential(tc.machine, want.header)
        let got = &http::Request { header: http::Header::new() }
        let ok = load_credential(got, tc.machine)
        if not ok or not reflect::deep_equal(got.header, want.header) {
            t.common.errorf("loadCredential(%q):\nhave %q\nwant %q", tc.machine, got.header, want.header)
        }
    }
    let extra_cases: [NetrcLine] = [
        NetrcLine { machine: "https://api.github.com/foo", login: "user", password: "pwd" },
        NetrcLine { machine: "https://api.github.com/foo/bar/baz", login: "user", password: "pwd" },
        NetrcLine { machine: "https://example.com/abc", login: "", password: "" },
        NetrcLine { machine: "https://example.com/?/../api.github.com/", login: "", password: "" },
        NetrcLine { machine: "https://example.com/?/../api.github.com", login: "", password: "" },
        NetrcLine { machine: "https://example.com/../api.github.com/", login: "", password: "" },
        NetrcLine { machine: "https://example.com/../api.github.com", login: "", password: "" }
    ]
    for tc in extra_cases {
        let mutable want = http::Request { header: http::Header::new() }
        if tc.login != "" {
            want.set_basic_auth(tc.login, tc.password)
        }
        let got = &http::Request { header: http::Header::new() }
        load_credential(got, tc.machine)
        if not reflect::deep_equal(got.header, want.header) {
            t.common.errorf("loadCredential(%q):\nhave %q\nwant %q", tc.machine, got.header, want.header)
        }
    }
}

export function test_credential_cache_delete(mutable t: &testing::T) {
    let mutable want = http::Request { header: http::Header::new() }
    want.set_basic_auth("user", "pwd")
    store_credential("api.github.com", want.header)
    let mutable got = &http::Request { header: http::Header::new() }
    let mutable ok = load_credential(got, "api.github.com")
    if not ok or not reflect::deep_equal(got.header, want.header) {
        t.common.errorf("parseNetrc:\nhave %q\nwant %q", got.header, want.header)
    }
    want = http::Request { header: http::Header::new() }
    store_credential("api.github.com", want.header)
    got = &http::Request { header: http::Header::new() }
    ok = load_credential(got, "api.github.com")
    if ok {
        t.common.errorf("loadCredential:\nhave %q\nwant %q", got.header, want.header)
    }
}

export function test_credential_cache_trailing_slash(mutable t: &testing::T) {
    let mutable want = http::Request { header: http::Header::new() }
    want.set_basic_auth("user", "pwd")
    store_credential("api.github.com/foo", want.header)
    let got = &http::Request { header: http::Header::new() }
    let mutable ok = load_credential(got, "api.github.com/foo/bar")
    if not ok or not reflect::deep_equal(got.header, want.header) {
        t.common.errorf("parseNetrc:\nhave %q\nwant %q", got.header, want.header)
    }
    let got2 = &http::Request { header: http::Header::new() }
    ok = load_credential(got2, "https://api.github.com/foo/bar/")
    if not ok or not reflect::deep_equal(got2.header, want.header) {
        t.common.errorf("parseNetrc:\nhave %q\nwant %q", got2.header, want.header)
    }
}
