// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/proxy_test.go
module http

import net.url
import os
import testing

let cache_keys_tests: [struct { proxy: string, scheme: string, addr: string, key: string }] = [struct { proxy: string, scheme: string, addr: string, key: string } {
    proxy: "",
    scheme: "http",
    addr: "foo.com",
    key: "|http|foo.com",
}, struct { proxy: string, scheme: string, addr: string, key: string } {
    proxy: "",
    scheme: "https",
    addr: "foo.com",
    key: "|https|foo.com",
}, struct { proxy: string, scheme: string, addr: string, key: string } {
    proxy: "http://foo.com",
    scheme: "http",
    addr: "foo.com",
    key: "http://foo.com|http|",
}, struct { proxy: string, scheme: string, addr: string, key: string } {
    proxy: "http://foo.com",
    scheme: "https",
    addr: "foo.com",
    key: "http://foo.com|https|foo.com",
}]

export function test_cache_keys(mutable t: &testing::T) {
    for tt in cache_keys_tests {
        let mutable proxy: &url::URL = nil
        if tt.proxy != "" {
            let (u, err) = url::parse(tt.proxy)
            if err != nil {
                t.common.fatal(err)
            }
            proxy = u
        }
        let mutable cm = ConnectMethod { proxy_url: proxy, target_scheme: tt.scheme, target_addr: tt.addr }
        {
            let got = cm.key().string()
            if got != tt.key {
                t.common.fatalf("{%q, %q, %q} cache key = %q; want %q", tt.proxy, tt.scheme, tt.addr, got, tt.key)
            }
        }
    }
}

export function reset_proxy_env() {
    for v in ["HTTP_PROXY", "http_proxy", "NO_PROXY", "no_proxy", "REQUEST_METHOD"] {
        os::unsetenv(v)
    }
    reset_cached_environment()
}

let proxy_auth_tests: [struct { proxy: string, key: string }] = [struct { proxy: string, key: string } { proxy: "", key: "" }, struct { proxy: string, key: string } { proxy: "http://bar.com", key: "" }, struct { proxy: string, key: string } { proxy: "http://foo@bar.com", key: "Basic Zm9vOg==" }, struct { proxy: string, key: string } { proxy: "http://foo:bar@bar.com", key: "Basic Zm9vOmJhcg==" }]

export function test_proxy_auth_keys(mutable t: &testing::T) {
    for tt in proxy_auth_tests {
        let mutable proxy: &url::URL = nil
        if tt.proxy != "" {
            let (u, err) = url::parse(tt.proxy)
            if err != nil {
                t.common.fatal(err)
            }
            proxy = u
        }
        let mutable cm = ConnectMethod { proxy_url: proxy }
        {
            let got = cm.proxy_auth()
            if got != tt.key {
                t.common.fatalf("{%q} proxyAuth key = %q; want %q", tt.proxy, got, tt.key)
            }
        }
    }
}
