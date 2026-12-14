// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/server_internal_test.go
module http2

import errors
import fmt
import strings
import testing

export function test_check_valid_http2_request(mutable t: &testing::T) {
    let tests: [struct { h: Header, want: Error }] = [
        struct { h: Header, want: Error } { h: { "Te": ["trailers"] }, want: nil },
        struct { h: Header, want: Error } { h: { "Te": ["trailers", "bogus"] }, want: errors::new("request header \"TE\" may only be \"trailers\" in HTTP/2") },
        struct { h: Header, want: Error } { h: { "Foo": [""] }, want: nil },
        struct { h: Header, want: Error } { h: { "Connection": [""] }, want: errors::new("request header \"Connection\" is not valid in HTTP/2") },
        struct { h: Header, want: Error } { h: { "Proxy-Connection": [""] }, want: errors::new("request header \"Proxy-Connection\" is not valid in HTTP/2") },
        struct { h: Header, want: Error } { h: { "Keep-Alive": [""] }, want: errors::new("request header \"Keep-Alive\" is not valid in HTTP/2") },
        struct { h: Header, want: Error } { h: { "Upgrade": [""] }, want: errors::new("request header \"Upgrade\" is not valid in HTTP/2") }
    ]
    for (i, tt) in tests {
        let got = check_valid_http2_request_headers(tt.h)
        if not equal_error(got, tt.want) {
            t.common.errorf("%d. checkValidHTTP2Request = %v; want %v", i, got, tt.want)
        }
    }
}

// test_canonical_header_cache_growth verifies that the canonical header cache
// size is capped to a reasonable level.
export function test_canonical_header_cache_growth(mutable t: &testing::T) {
    for size in [1, (1 << 20) - 10] {
        let base = strings::repeat("X", size)
        let mutable sc = &ServerConn_inner { serve_g: new_goroutine_lock() }
        let mutable count = 0
        let mutable added = 0
        while added < 10 * MAX_CACHED_CANONICAL_HEADERS_KEYS_SIZE {
            let h = fmt::sprintf("%v-%v", base, count)
            let c = sc.canonical_header(h)
            if h.length() != c.length() {
                t.common.errorf("sc.canonicalHeader(%q) = %q, want same length", h, c)
            }
            count += 1
            added += h.length()
        }
        let mutable total = 0
        for (k, v) in sc.canon_header {
            total += k.length() + v.length() + 100
        }
        if total > MAX_CACHED_CANONICAL_HEADERS_KEYS_SIZE {
            t.common.errorf("after adding %v ~%v-byte headers, canonHeader cache is ~%v bytes, want <%v", count, size, total, MAX_CACHED_CANONICAL_HEADERS_KEYS_SIZE)
        }
    }
}
