// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/trace/main_test.go
module main

import testing

export function test_listen_addr(mutable t: &testing::T) {
    let tests: [struct { name: string, addr: string, want_addr: string, want_err: boolean }] = [
        struct { name: string, addr: string, want_addr: string, want_err: boolean } { name: "empty host", addr: ":8080", want_addr: "localhost:8080" },
        struct { name: string, addr: string, want_addr: string, want_err: boolean } { name: "with host", addr: "localhost:8080", want_addr: "localhost:8080" },
        struct { name: string, addr: string, want_addr: string, want_err: boolean } { name: "with IP", addr: "127.0.0.1:8080", want_addr: "127.0.0.1:8080" },
        struct { name: string, addr: string, want_addr: string, want_err: boolean } { name: "unspecified host", addr: "0.0.0.0:8080", want_addr: "0.0.0.0:8080" },
        struct { name: string, addr: string, want_addr: string, want_err: boolean } { name: "host only", addr: "127.0.0.1", want_err: true },
        struct { name: string, addr: string, want_addr: string, want_err: boolean } { name: "port only", addr: "8080", want_err: true }
    ]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let (got, err) = listen_addr(tt.addr)
            if tt.want_err and err == nil {
                t.common.errorf("listenAddr(%q) got nil err want non-nil", tt.addr)
            } else if not tt.want_err and err != nil {
                t.common.errorf("listenAddr(%q) got err %v want nil", tt.addr, err)
            } else if got != tt.want_addr {
                t.common.errorf("listenAddr(%q) = %q, want %q", tt.addr, got, tt.want_addr)
            }
        })
    }
}

export function test_addr_url(mutable t: &testing::T) {
    let tests: [struct { name: string, addr: string, want_url: string, want_simplified: boolean }] = [struct { name: string, addr: string, want_url: string, want_simplified: boolean } {
        name: "empty host",
        addr: ":8080",
        want_url: "http://localhost:8080",
        want_simplified: true,
    }, struct { name: string, addr: string, want_url: string, want_simplified: boolean } {
        name: "with host",
        addr: "localhost:8080",
        want_url: "http://localhost:8080",
        want_simplified: false,
    }, struct { name: string, addr: string, want_url: string, want_simplified: boolean } {
        name: "with ip",
        addr: "10.10.10.10:8080",
        want_url: "http://10.10.10.10:8080",
        want_simplified: false,
    }, struct { name: string, addr: string, want_url: string, want_simplified: boolean } {
        name: "unspecified ipv4",
        addr: "0.0.0.0:8080",
        want_url: "http://localhost:8080",
        want_simplified: true,
    }, struct { name: string, addr: string, want_url: string, want_simplified: boolean } {
        name: "unspecified ipv6",
        addr: "[::]:8080",
        want_url: "http://localhost:8080",
        want_simplified: true,
    }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let (got_url, got_simplified, err) = addr_url(tt.addr)
            if err != nil {
                t.common.fatalf("addrURL(%q) got err %v want nil", tt.addr, err)
            }
            if got_url != tt.want_url {
                t.common.errorf("addrURL(%q) = %q, want %q", tt.addr, got_url, tt.want_url)
            }
            if got_simplified != tt.want_simplified {
                t.common.errorf("addrURL(%q) simplified = %v, want %v", tt.addr, got_simplified, tt.want_simplified)
            }
        })
    }
}
