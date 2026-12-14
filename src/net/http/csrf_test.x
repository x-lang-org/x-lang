// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/csrf_test.go
module http_test

import io
import net.http
import net.http.httptest
import strings
import testing

// httptest_new_request works around https://go.dev/issue/73151.
function httptest_new_request(method: string, target: string) -> &http::Request {
    let mutable req = httptest::new_request(method, target, nil)
    req.url.scheme = ""
    req.url.host = ""
    return req
}

let ok_handler = function(w: http::ResponseWriter, r: &http::Request) {
    w.write_header(http::STATUS_OK)
} as http::HandlerFunc

export function test_cross_origin_protection_sec_fetch_site(mutable t: &testing::T) {
    let mutable protection = http::new_cross_origin_protection()
    let handler = protection.handler(ok_handler)
    let tests: [struct { name: string, method: string, sec_fetch_site: string, origin: string, expected_status: integer }] = [struct { name: string, method: string, sec_fetch_site: string, origin: string, expected_status: integer } {
        name: "same-origin allowed",
        method: "POST",
        sec_fetch_site: "same-origin",
        origin: "",
        expected_status: http::STATUS_OK,
    }, struct { name: string, method: string, sec_fetch_site: string, origin: string, expected_status: integer } {
        name: "none allowed",
        method: "POST",
        sec_fetch_site: "none",
        origin: "",
        expected_status: http::STATUS_OK,
    }, struct { name: string, method: string, sec_fetch_site: string, origin: string, expected_status: integer } {
        name: "cross-site blocked",
        method: "POST",
        sec_fetch_site: "cross-site",
        origin: "",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, method: string, sec_fetch_site: string, origin: string, expected_status: integer } {
        name: "same-site blocked",
        method: "POST",
        sec_fetch_site: "same-site",
        origin: "",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, method: string, sec_fetch_site: string, origin: string, expected_status: integer } {
        name: "no header with no origin",
        method: "POST",
        sec_fetch_site: "",
        origin: "",
        expected_status: http::STATUS_OK,
    }, struct { name: string, method: string, sec_fetch_site: string, origin: string, expected_status: integer } {
        name: "no header with matching origin",
        method: "POST",
        sec_fetch_site: "",
        origin: "https://example.com",
        expected_status: http::STATUS_OK,
    }, struct { name: string, method: string, sec_fetch_site: string, origin: string, expected_status: integer } {
        name: "no header with mismatched origin",
        method: "POST",
        sec_fetch_site: "",
        origin: "https://attacker.example",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, method: string, sec_fetch_site: string, origin: string, expected_status: integer } {
        name: "no header with null origin",
        method: "POST",
        sec_fetch_site: "",
        origin: "null",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, method: string, sec_fetch_site: string, origin: string, expected_status: integer } {
        name: "GET allowed",
        method: "GET",
        sec_fetch_site: "cross-site",
        origin: "",
        expected_status: http::STATUS_OK,
    }, struct { name: string, method: string, sec_fetch_site: string, origin: string, expected_status: integer } {
        name: "HEAD allowed",
        method: "HEAD",
        sec_fetch_site: "cross-site",
        origin: "",
        expected_status: http::STATUS_OK,
    }, struct { name: string, method: string, sec_fetch_site: string, origin: string, expected_status: integer } {
        name: "OPTIONS allowed",
        method: "OPTIONS",
        sec_fetch_site: "cross-site",
        origin: "",
        expected_status: http::STATUS_OK,
    }, struct { name: string, method: string, sec_fetch_site: string, origin: string, expected_status: integer } {
        name: "PUT blocked",
        method: "PUT",
        sec_fetch_site: "cross-site",
        origin: "",
        expected_status: http::STATUS_FORBIDDEN,
    }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let req = httptest_new_request(tc.method, "https://example.com/")
            if tc.sec_fetch_site != "" {
                req.header.set("Sec-Fetch-Site", tc.sec_fetch_site)
            }
            if tc.origin != "" {
                req.header.set("Origin", tc.origin)
            }
            let w = httptest::new_recorder()
            handler.serve_http(w, req)
            if w.code != tc.expected_status {
                t.common.errorf("got status %d, want %d", w.code, tc.expected_status)
            }
        })
    }
}

export function test_cross_origin_protection_trusted_origin_bypass(mutable t: &testing::T) {
    let mutable protection = http::new_cross_origin_protection()
    let err = protection.add_trusted_origin("https://trusted.example")
    if err != nil {
        t.common.fatalf("AddTrustedOrigin: %v", err)
    }
    let handler = protection.handler(ok_handler)
    let tests: [struct { name: string, origin: string, sec_fetch_site: string, expected_status: integer }] = [struct { name: string, origin: string, sec_fetch_site: string, expected_status: integer } {
        name: "trusted origin without sec-fetch-site",
        origin: "https://trusted.example",
        sec_fetch_site: "",
        expected_status: http::STATUS_OK,
    }, struct { name: string, origin: string, sec_fetch_site: string, expected_status: integer } {
        name: "trusted origin with cross-site",
        origin: "https://trusted.example",
        sec_fetch_site: "cross-site",
        expected_status: http::STATUS_OK,
    }, struct { name: string, origin: string, sec_fetch_site: string, expected_status: integer } {
        name: "untrusted origin without sec-fetch-site",
        origin: "https://attacker.example",
        sec_fetch_site: "",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, origin: string, sec_fetch_site: string, expected_status: integer } {
        name: "untrusted origin with cross-site",
        origin: "https://attacker.example",
        sec_fetch_site: "cross-site",
        expected_status: http::STATUS_FORBIDDEN,
    }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let req = httptest_new_request("POST", "https://example.com/")
            req.header.set("Origin", tc.origin)
            if tc.sec_fetch_site != "" {
                req.header.set("Sec-Fetch-Site", tc.sec_fetch_site)
            }
            let w = httptest::new_recorder()
            handler.serve_http(w, req)
            if w.code != tc.expected_status {
                t.common.errorf("got status %d, want %d", w.code, tc.expected_status)
            }
        })
    }
}

export function test_cross_origin_protection_pattern_bypass(mutable t: &testing::T) {
    let mutable protection = http::new_cross_origin_protection()
    protection.add_insecure_bypass_pattern("/bypass/")
    protection.add_insecure_bypass_pattern("/only/{foo}")
    protection.add_insecure_bypass_pattern("/no-trailing")
    protection.add_insecure_bypass_pattern("/yes-trailing/")
    protection.add_insecure_bypass_pattern("PUT /put-only/")
    protection.add_insecure_bypass_pattern("GET /get-only/")
    protection.add_insecure_bypass_pattern("POST /post-only/")
    let handler = protection.handler(ok_handler)
    let tests: [struct { name: string, path: string, sec_fetch_site: string, expected_status: integer }] = [struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "bypass path without sec-fetch-site",
        path: "/bypass/",
        sec_fetch_site: "",
        expected_status: http::STATUS_OK,
    }, struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "bypass path with cross-site",
        path: "/bypass/",
        sec_fetch_site: "cross-site",
        expected_status: http::STATUS_OK,
    }, struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "non-bypass path without sec-fetch-site",
        path: "/api/",
        sec_fetch_site: "",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "non-bypass path with cross-site",
        path: "/api/",
        sec_fetch_site: "cross-site",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "redirect to bypass path without ..",
        path: "/foo/../bypass/bar",
        sec_fetch_site: "",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "redirect to bypass path with trailing slash",
        path: "/bypass",
        sec_fetch_site: "",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "redirect to non-bypass path with ..",
        path: "/foo/../api/bar",
        sec_fetch_site: "",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "redirect to non-bypass path with trailing slash",
        path: "/api",
        sec_fetch_site: "",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "wildcard bypass",
        path: "/only/123",
        sec_fetch_site: "",
        expected_status: http::STATUS_OK,
    }, struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "non-wildcard",
        path: "/only/123/foo",
        sec_fetch_site: "",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "no trailing slash exact match",
        path: "/no-trailing",
        sec_fetch_site: "",
        expected_status: http::STATUS_OK,
    }, struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "no trailing slash with slash",
        path: "/no-trailing/",
        sec_fetch_site: "",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "yes trailing slash exact match",
        path: "/yes-trailing/",
        sec_fetch_site: "",
        expected_status: http::STATUS_OK,
    }, struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "yes trailing slash without slash",
        path: "/yes-trailing",
        sec_fetch_site: "",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "method-specific hit",
        path: "/post-only/",
        sec_fetch_site: "",
        expected_status: http::STATUS_OK,
    }, struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "method-specific miss (PUT)",
        path: "/put-only/",
        sec_fetch_site: "",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, path: string, sec_fetch_site: string, expected_status: integer } {
        name: "method-specific miss (GET)",
        path: "/get-only/",
        sec_fetch_site: "",
        expected_status: http::STATUS_FORBIDDEN,
    }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let req = httptest_new_request("POST", "https://example.com" + tc.path)
            req.header.set("Origin", "https://attacker.example")
            if tc.sec_fetch_site != "" {
                req.header.set("Sec-Fetch-Site", tc.sec_fetch_site)
            }
            let w = httptest::new_recorder()
            handler.serve_http(w, req)
            if w.code != tc.expected_status {
                t.common.errorf("got status %d, want %d", w.code, tc.expected_status)
            }
        })
    }
}

export function test_cross_origin_protection_set_deny_handler(mutable t: &testing::T) {
    let mutable protection = http::new_cross_origin_protection()
    let handler = protection.handler(ok_handler)
    let mutable req = httptest_new_request("POST", "https://example.com/")
    req.header.set("Sec-Fetch-Site", "cross-site")
    let mutable w = httptest::new_recorder()
    handler.serve_http(w, req)
    if w.code != http::STATUS_FORBIDDEN {
        t.common.errorf("got status %d, want %d", w.code, http::STATUS_FORBIDDEN)
    }
    let custom_err_handler = function(w: http::ResponseWriter, r: &http::Request) {
        w.write_header(http::STATUS_TEAPOT)
        io::write_string(w, "custom error")
    } as http::HandlerFunc
    protection.set_deny_handler(custom_err_handler)
    w = httptest::new_recorder()
    handler.serve_http(w, req)
    if w.code != http::STATUS_TEAPOT {
        t.common.errorf("got status %d, want %d", w.code, http::STATUS_TEAPOT)
    }
    if not strings::contains(w.body.string(), "custom error") {
        t.common.errorf("expected custom error message, got: %q", w.body.string())
    }
    req = httptest_new_request("GET", "https://example.com/")
    w = httptest::new_recorder()
    handler.serve_http(w, req)
    if w.code != http::STATUS_OK {
        t.common.errorf("got status %d, want %d", w.code, http::STATUS_OK)
    }
    protection.set_deny_handler(nil)
    req = httptest_new_request("POST", "https://example.com/")
    req.header.set("Sec-Fetch-Site", "cross-site")
    w = httptest::new_recorder()
    handler.serve_http(w, req)
    if w.code != http::STATUS_FORBIDDEN {
        t.common.errorf("got status %d, want %d", w.code, http::STATUS_FORBIDDEN)
    }
}

export function test_cross_origin_protection_add_trusted_origin_errors(mutable t: &testing::T) {
    let mutable protection = http::new_cross_origin_protection()
    let tests: [struct { name: string, origin: string, want_err: boolean }] = [
        struct { name: string, origin: string, want_err: boolean } { name: "valid origin", origin: "https://example.com", want_err: false },
        struct { name: string, origin: string, want_err: boolean } { name: "valid origin with port", origin: "https://example.com:8080", want_err: false },
        struct { name: string, origin: string, want_err: boolean } { name: "http origin", origin: "http://example.com", want_err: false },
        struct { name: string, origin: string, want_err: boolean } { name: "missing scheme", origin: "example.com", want_err: true },
        struct { name: string, origin: string, want_err: boolean } { name: "missing host", origin: "https://", want_err: true },
        struct { name: string, origin: string, want_err: boolean } { name: "trailing slash", origin: "https://example.com/", want_err: true },
        struct { name: string, origin: string, want_err: boolean } { name: "with path", origin: "https://example.com/path", want_err: true },
        struct { name: string, origin: string, want_err: boolean } { name: "with query", origin: "https://example.com?query=value", want_err: true },
        struct { name: string, origin: string, want_err: boolean } { name: "with fragment", origin: "https://example.com#fragment", want_err: true },
        struct { name: string, origin: string, want_err: boolean } { name: "invalid url", origin: "https://ex ample.com", want_err: true },
        struct { name: string, origin: string, want_err: boolean } { name: "empty string", origin: "", want_err: true },
        struct { name: string, origin: string, want_err: boolean } { name: "null", origin: "null", want_err: true }
    ]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let err = protection.add_trusted_origin(tc.origin)
            if (err != nil) != tc.want_err {
                t.common.errorf("AddTrustedOrigin(%q) error = %v, wantErr %v", tc.origin, err, tc.want_err)
            }
        })
    }
}

export function test_cross_origin_protection_adding_bypasses_concurrently(mutable t: &testing::T) {
    let mutable protection = http::new_cross_origin_protection()
    let handler = protection.handler(ok_handler)
    let req = httptest_new_request("POST", "https://example.com/")
    req.header.set("Origin", "https://concurrent.example")
    req.header.set("Sec-Fetch-Site", "cross-site")
    let mutable w = httptest::new_recorder()
    handler.serve_http(w, req)
    if w.code != http::STATUS_FORBIDDEN {
        t.common.errorf("got status %d, want %d", w.code, http::STATUS_FORBIDDEN)
    }
    let start = Channel<struct {}>::new()
    let done = Channel<struct {}>::new()
    concurrently { function() {
        start.close()
        defer done.close()
        for _ in 0..<10 {
            let w = httptest::new_recorder()
            handler.serve_http(w, req)
        }
    }() }
    start.receive()
    protection.add_trusted_origin("https://concurrent.example")
    protection.add_insecure_bypass_pattern("/foo/")
    done.receive()
    w = httptest::new_recorder()
    handler.serve_http(w, req)
    if w.code != http::STATUS_OK {
        t.common.errorf("After concurrent bypass addition, got status %d, want %d", w.code, http::STATUS_OK)
    }
}

export function test_cross_origin_protection_server(mutable t: &testing::T) {
    let mutable protection = http::new_cross_origin_protection()
    protection.add_trusted_origin("https://trusted.example")
    protection.add_insecure_bypass_pattern("/bypass/")
    let handler = protection.handler(ok_handler)
    let mutable ts = httptest::new_server(handler)
    defer ts.close()
    let tests: [struct { name: string, method: string, url: string, origin: string, sec_fetch_site: string, expected_status: integer }] = [struct { name: string, method: string, url: string, origin: string, sec_fetch_site: string, expected_status: integer } {
        name: "cross-site",
        method: "POST",
        url: ts.url,
        origin: "https://attacker.example",
        sec_fetch_site: "cross-site",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, method: string, url: string, origin: string, sec_fetch_site: string, expected_status: integer } {
        name: "same-origin",
        method: "POST",
        url: ts.url,
        origin: "",
        sec_fetch_site: "same-origin",
        expected_status: http::STATUS_OK,
    }, struct { name: string, method: string, url: string, origin: string, sec_fetch_site: string, expected_status: integer } {
        name: "origin matches host",
        method: "POST",
        url: ts.url,
        origin: ts.url,
        sec_fetch_site: "",
        expected_status: http::STATUS_OK,
    }, struct { name: string, method: string, url: string, origin: string, sec_fetch_site: string, expected_status: integer } {
        name: "trusted origin",
        method: "POST",
        url: ts.url,
        origin: "https://trusted.example",
        sec_fetch_site: "",
        expected_status: http::STATUS_OK,
    }, struct { name: string, method: string, url: string, origin: string, sec_fetch_site: string, expected_status: integer } {
        name: "untrusted origin",
        method: "POST",
        url: ts.url,
        origin: "https://attacker.example",
        sec_fetch_site: "",
        expected_status: http::STATUS_FORBIDDEN,
    }, struct { name: string, method: string, url: string, origin: string, sec_fetch_site: string, expected_status: integer } {
        name: "bypass path",
        method: "POST",
        url: ts.url + "/bypass/",
        origin: "https://attacker.example",
        sec_fetch_site: "",
        expected_status: http::STATUS_OK,
    }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let (req, mutable err) = http::new_request(tc.method, tc.url, nil)
            if err != nil {
                t.common.fatalf("NewRequest: %v", err)
            }
            if tc.origin != "" {
                req.header.set("Origin", tc.origin)
            }
            if tc.sec_fetch_site != "" {
                req.header.set("Sec-Fetch-Site", tc.sec_fetch_site)
            }
            let mutable client = &http::Client {}
            let mutable resp: &http::Response = nil
            (resp, err) = client.do(req)
            if err != nil {
                t.common.fatalf("Do: %v", err)
            }
            defer resp.body.close()
            if resp.status_code != tc.expected_status {
                t.common.errorf("got status %d, want %d", resp.status_code, tc.expected_status)
            }
        })
    }
}
