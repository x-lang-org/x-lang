// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/port_test.go
module net

import testing

let parse_port_tests: [struct { service: string, port: integer, needs_lookup: boolean }] = [
    struct { service: string, port: integer, needs_lookup: boolean } { service: "", port: 0, needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "-1073741825", port: -1 << 30, needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "-1073741824", port: -1 << 30, needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "-1073741823", port: -((1 << 30) - 1), needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "-123456789", port: -123456789, needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "-1", port: -1, needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "-0", port: 0, needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "0", port: 0, needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "+0", port: 0, needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "+1", port: 1, needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "65535", port: 65535, needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "65536", port: 65536, needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "123456789", port: 123456789, needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "1073741822", port: (1 << 30) - 2, needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "1073741823", port: (1 << 30) - 1, needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "1073741824", port: (1 << 30) - 1, needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "1073741825", port: (1 << 30) - 1, needs_lookup: false },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "abc", port: 0, needs_lookup: true },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "9pfs", port: 0, needs_lookup: true },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "123badport", port: 0, needs_lookup: true },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "bad123port", port: 0, needs_lookup: true },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "badport123", port: 0, needs_lookup: true },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "123456789badport", port: 0, needs_lookup: true },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "-2147483649badport", port: 0, needs_lookup: true },
    struct { service: string, port: integer, needs_lookup: boolean } { service: "2147483649badport", port: 0, needs_lookup: true }
]

export function test_parse_port(mutable t: &testing::T) {
    for tt in parse_port_tests {
        {
            let (port, needs_lookup) = parse_port(tt.service)
            if port != tt.port or needs_lookup != tt.needs_lookup {
                t.common.errorf("parsePort(%q) = %d, %t; want %d, %t", tt.service, port, needs_lookup, tt.port, tt.needs_lookup)
            }
        }
    }
}
