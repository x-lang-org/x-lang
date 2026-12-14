// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build solaris
// Package lif provides basic functions for the manipulation of
// logical network interfaces and interface addresses on Solaris.
//
// The package supports Solaris 11 or above.

// Translated from go1.27.5 src/vendor/golang.org/x/net/lif/lif.go
module lif

import syscall
import unsafe as _

struct Endpoint {
    af: integer,
    s: uintptr,
}

function (ep: &Endpoint).close() -> Error {
    return syscall::close(ep.s as integer)
}

//go:linkname new_endpoints golang.org/x/net/lif.newEndpoints
function new_endpoints(af: integer) -> ([Endpoint], Error) {
    let mutable last_err: Error = nil
    let mutable eps: [Endpoint] = nil
    let mutable afs = [syscall::AF_INET, syscall::AF_INET6]
    if af != syscall::AF_UNSPEC {
        afs = [af]
    }
    for af in afs {
        let (s, err) = syscall::socket(af, syscall::SOCK_DGRAM, 0)
        if err != nil {
            last_err = err
            continue
        }
        eps = eps.appending(Endpoint { af: af, s: s as uintptr })
    }
    if eps.length() == 0 {
        return (nil, last_err)
    }
    return (eps, nil)
}
