// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd
// Package routebsd supports reading interface addresses on BSD systems.
// This is a very stripped down version of x/net/route,
// for use by the net package in the standard library.

// Translated from go1.27.5 src/internal/routebsd/route.go
module routebsd

import errors
import syscall

let err_message_mismatch = errors::new("message mismatch")

let err_message_too_short = errors::new("message too short")

let err_invalid_message = errors::new("invalid message")

let err_invalid_addr = errors::new("invalid address")

// fetch_rib fetches a routing information base from the operating
// system.
// The arg is an interface index or 0 for all.
function fetch_rib(typ: integer, arg: integer) -> ([byte], Error) {
    let mutable try = 0
    loop {
        try += 1
        let (b, err) = syscall::route_rib(typ, arg)
        // If the sysctl failed because the data got larger
        // between the two sysctl calls, try a few times
        // before failing (issue #45736).
        const MAX_TRIES = 3
        if err == syscall::ENOMEM and try < MAX_TRIES {
            continue
        }
        return (b, err)
    }
}

// fetch_rib_messages fetches a list of addressing messages for an interface.
// The typ argument is something like syscall.NET_RT_IFLIST.
// The argument is an interface index or 0 for all.
export function fetch_rib_messages(typ: integer, arg: integer) -> ([Message], Error) {
    let (b, mutable err) = fetch_rib(typ, arg)
    if err != nil {
        return (nil, err)
    }
    let mutable ms: [Message] = nil
    (ms, err) = parse_rib(b)
    if err != nil {
        return (nil, err)
    }
    return (ms, nil)
}
