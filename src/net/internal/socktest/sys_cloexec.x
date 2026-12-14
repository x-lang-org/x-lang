// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || freebsd || linux || netbsd || openbsd || solaris

// Translated from go1.27.5 src/net/internal/socktest/sys_cloexec.go
module socktest

import syscall

// Switch.accept4 wraps syscall.Accept4.
export function (mutable sw: &Switch).accept4(s: integer, flags: integer) -> (integer, syscall::Sockaddr, Error) {
    let mutable ns: integer = 0
    let mutable sa: syscall::Sockaddr = nil
    let mutable err: Error = nil
    let mutable so = sw.sockso(s)
    if so == nil {
        return syscall::accept4(s, flags)
    }
    sw.fmu.r_lock()
    let f = sw.fltab[FILTER_ACCEPT]
    sw.fmu.r_unlock()
    let mutable af: AfterFilter = nil
    (af, err) = f.apply(so)
    if err != nil {
        return (-1, nil, err)
    }
    (ns, sa, so.err) = syscall::accept4(s, flags)
    {
        err = af.apply(so)
        if err != nil {
            if so.err == nil {
                syscall::close(ns)
            }
            return (-1, nil, err)
        }
    }
    sw.smu.lock()
    defer sw.smu.unlock()
    if so.err != nil {
        sw.stats_field.get_locked(so.cookie).accept_failed += 1
        return (-1, nil, so.err)
    }
    let nso = sw.add_locked(ns, so.cookie.family(), so.cookie.type(), so.cookie.protocol())
    sw.stats_field.get_locked(nso.cookie).accepted += 1
    return (ns, sa, nil)
}
