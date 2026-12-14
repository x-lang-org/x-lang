// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/port.go
module net

// parse_port parses service as a decimal integer and returns the
// corresponding value as port. It is the caller's responsibility to
// parse service as a non-decimal integer when needsLookup is true.
// Some system resolvers will return a valid port number when given a number
// over 65536 (see https://golang.org/issues/11715). Alas, the parser
// can't bail early on numbers > 65536. Therefore reasonably large/small
// numbers are parsed in full and rejected if invalid.
function parse_port(mutable service: string) -> (integer, boolean) {
    let mutable port: integer = 0
    if service == "" {
        return (0, false)
    }
    const MAX = ((1 << 32) - 1) as uint32
    const CUTOFF = (1 << 30) as uint32
    let mutable neg = false
    if service[0] == '+' {
        service = service[1..]
    } else if service[0] == '-' {
        neg = true
        service = service[1..]
    }
    let mutable n: uint32 = 0
    for d in service {
        if '0' <= d and d <= '9' {
            d -= '0'
        } else {
            return (0, true)
        }
        if n >= CUTOFF {
            n = MAX
            break
        }
        n *= 10
        let nn = n + (d as uint32)
        if nn < n or nn > MAX {
            n = MAX
            break
        }
        n = nn
    }
    if not neg and n >= CUTOFF {
        port = (CUTOFF - 1) as integer
    } else if neg and n > CUTOFF {
        port = CUTOFF as integer
    } else {
        port = n as integer
    }
    if neg {
        port = -port
    }
    return (port, false)
}
