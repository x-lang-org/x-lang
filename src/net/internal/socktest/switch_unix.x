// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm) || wasip1

// Translated from go1.27.5 src/net/internal/socktest/switch_unix.go
module socktest

// Sockets maps a socket descriptor to the status of socket.
export type Sockets = {integer: Status}

function (mutable sw: &Switch).sockso(s: integer) -> &Status {
    sw.smu.r_lock()
    defer sw.smu.r_unlock()
    let (mutable so, ok) = sw.sotab[s]
    if not ok {
        return nil
    }
    return &so
}

// Switch.add_locked returns a new Status without locking.
// sw.smu must be held before call.
function (mutable sw: &Switch).add_locked(s: integer, family: integer, sotype: integer, proto: integer) -> &Status {
    sw.once.do(sw.init)
    let mutable so = Status { cookie: cookie(family, sotype, proto) }
    sw.sotab[s] = so
    return &so
}
