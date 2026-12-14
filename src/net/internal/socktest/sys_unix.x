// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm) || wasip1

// Translated from go1.27.5 src/net/internal/socktest/sys_unix.go
module socktest

import syscall

// Switch.socket wraps `syscall::socket`.
export function (mutable sw: &Switch).socket(family: integer, sotype: integer, proto: integer) -> (integer, Error) {
    let mutable s: integer = 0
    let mutable err: Error = nil
    sw.once.do(sw.init)
    let mutable so = &Status { cookie: cookie(family, sotype, proto) }
    sw.fmu.r_lock()
    let f = sw.fltab[FILTER_SOCKET]
    sw.fmu.r_unlock()
    let mutable af: AfterFilter = nil
    (af, err) = f.apply(so)
    if err != nil {
        return (-1, err)
    }
    (s, so.err) = syscall::socket(family, sotype, proto)
    {
        err = af.apply(so)
        if err != nil {
            if so.err == nil {
                syscall::close(s)
            }
            return (-1, err)
        }
    }
    sw.smu.lock()
    defer sw.smu.unlock()
    if so.err != nil {
        sw.stats_field.get_locked(so.cookie).open_failed += 1
        return (-1, so.err)
    }
    let nso = sw.add_locked(s, family, sotype, proto)
    sw.stats_field.get_locked(nso.cookie).opened += 1
    return (s, nil)
}

// Switch.close wraps syscall.Close.
export function (mutable sw: &Switch).close(s: integer) -> Error {
    let mutable err: Error = nil
    let mutable so = sw.sockso(s)
    if so == nil {
        return syscall::close(s)
    }
    sw.fmu.r_lock()
    let f = sw.fltab[FILTER_CLOSE]
    sw.fmu.r_unlock()
    let mutable af: AfterFilter = nil
    (af, err) = f.apply(so)
    if err != nil {
        return err
    }
    so.err = syscall::close(s)
    {
        err = af.apply(so)
        if err != nil {
            return err
        }
    }
    sw.smu.lock()
    defer sw.smu.unlock()
    if so.err != nil {
        sw.stats_field.get_locked(so.cookie).close_failed += 1
        return so.err
    }
    sw.sotab.remove(s)
    sw.stats_field.get_locked(so.cookie).closed += 1
    return nil
}

// Switch.connect wraps syscall.Connect.
export function (mutable sw: &Switch).connect(s: integer, sa: syscall::Sockaddr) -> Error {
    let mutable err: Error = nil
    let mutable so = sw.sockso(s)
    if so == nil {
        return syscall::connect(s, sa)
    }
    sw.fmu.r_lock()
    let f = sw.fltab[FILTER_CONNECT]
    sw.fmu.r_unlock()
    let mutable af: AfterFilter = nil
    (af, err) = f.apply(so)
    if err != nil {
        return err
    }
    so.err = syscall::connect(s, sa)
    {
        err = af.apply(so)
        if err != nil {
            return err
        }
    }
    sw.smu.lock()
    defer sw.smu.unlock()
    if so.err != nil {
        sw.stats_field.get_locked(so.cookie).connect_failed += 1
        return so.err
    }
    sw.stats_field.get_locked(so.cookie).connected += 1
    return nil
}

// Switch.listen wraps syscall.Listen.
export function (mutable sw: &Switch).listen(s: integer, backlog: integer) -> Error {
    let mutable err: Error = nil
    let mutable so = sw.sockso(s)
    if so == nil {
        return syscall::listen(s, backlog)
    }
    sw.fmu.r_lock()
    let f = sw.fltab[FILTER_LISTEN]
    sw.fmu.r_unlock()
    let mutable af: AfterFilter = nil
    (af, err) = f.apply(so)
    if err != nil {
        return err
    }
    so.err = syscall::listen(s, backlog)
    {
        err = af.apply(so)
        if err != nil {
            return err
        }
    }
    sw.smu.lock()
    defer sw.smu.unlock()
    if so.err != nil {
        sw.stats_field.get_locked(so.cookie).listen_failed += 1
        return so.err
    }
    sw.stats_field.get_locked(so.cookie).listened += 1
    return nil
}

// Switch.accept wraps syscall.Accept.
export function (mutable sw: &Switch).accept(s: integer) -> (integer, syscall::Sockaddr, Error) {
    let mutable ns: integer = 0
    let mutable sa: syscall::Sockaddr = nil
    let mutable err: Error = nil
    let mutable so = sw.sockso(s)
    if so == nil {
        return syscall::accept(s)
    }
    sw.fmu.r_lock()
    let f = sw.fltab[FILTER_ACCEPT]
    sw.fmu.r_unlock()
    let mutable af: AfterFilter = nil
    (af, err) = f.apply(so)
    if err != nil {
        return (-1, nil, err)
    }
    (ns, sa, so.err) = syscall::accept(s)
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

// Switch.getsockopt_int wraps syscall.GetsockoptInt.
export function (mutable sw: &Switch).getsockopt_int(s: integer, level: integer, opt: integer) -> (integer, Error) {
    let mutable soerr: integer = 0
    let mutable err: Error = nil
    let mutable so = sw.sockso(s)
    if so == nil {
        return syscall::getsockopt_int(s, level, opt)
    }
    sw.fmu.r_lock()
    let f = sw.fltab[FILTER_GETSOCKOPT_INT]
    sw.fmu.r_unlock()
    let mutable af: AfterFilter = nil
    (af, err) = f.apply(so)
    if err != nil {
        return (-1, err)
    }
    (soerr, so.err) = syscall::getsockopt_int(s, level, opt)
    so.socket_err = soerr as syscall::Errno
    {
        err = af.apply(so)
        if err != nil {
            return (-1, err)
        }
    }
    if so.err != nil {
        return (-1, so.err)
    }
    if opt == syscall::SO_ERROR and (so.socket_err == 0 as syscall::Errno or so.socket_err == syscall::EISCONN) {
        sw.smu.lock()
        sw.stats_field.get_locked(so.cookie).connected += 1
        sw.smu.unlock()
    }
    return (soerr, nil)
}
