// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/internal/socktest/sys_windows.go
module socktest

import internal.syscall.windows
import syscall

// Switch.wsa_socket wraps `syscall::wsa_socket`.
export function (mutable sw: &Switch).wsa_socket(family: int32, sotype: int32, proto: int32, protinfo: &syscall::WSAProtocolInfo, group: uint32, flags: uint32) -> (syscall::Handle, Error) {
    let mutable s: syscall::Handle = 0
    let mutable err: Error = nil
    sw.once.do(sw.init)
    let mutable so = &Status { cookie: cookie(family as integer, sotype as integer, proto as integer) }
    sw.fmu.r_lock()
    let (f, _) = sw.fltab[FILTER_SOCKET]
    sw.fmu.r_unlock()
    let mutable af: AfterFilter = nil
    (af, err) = f.apply(so)
    if err != nil {
        return (syscall::INVALID_HANDLE, err)
    }
    (s, so.err) = windows::wsa_socket(family, sotype, proto, protinfo, group, flags)
    {
        err = af.apply(so)
        if err != nil {
            if so.err == nil {
                syscall::closesocket(s)
            }
            return (syscall::INVALID_HANDLE, err)
        }
    }
    sw.smu.lock()
    defer sw.smu.unlock()
    if so.err != nil {
        sw.stats_field.get_locked(so.cookie).open_failed += 1
        return (syscall::INVALID_HANDLE, so.err)
    }
    let nso = sw.add_locked(s, family as integer, sotype as integer, proto as integer)
    sw.stats_field.get_locked(nso.cookie).opened += 1
    return (s, nil)
}

// Switch.closesocket wraps `syscall::closesocket`.
export function (mutable sw: &Switch).closesocket(s: syscall::Handle) -> Error {
    let mutable err: Error = nil
    let mutable so = sw.sockso(s)
    if so == nil {
        return syscall::closesocket(s)
    }
    sw.fmu.r_lock()
    let (f, _) = sw.fltab[FILTER_CLOSE]
    sw.fmu.r_unlock()
    let mutable af: AfterFilter = nil
    (af, err) = f.apply(so)
    if err != nil {
        return err
    }
    so.err = syscall::closesocket(s)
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

// Switch.connect wraps `syscall::connect`.
export function (mutable sw: &Switch).connect(s: syscall::Handle, sa: syscall::Sockaddr) -> Error {
    let mutable err: Error = nil
    let mutable so = sw.sockso(s)
    if so == nil {
        return syscall::connect(s, sa)
    }
    sw.fmu.r_lock()
    let (f, _) = sw.fltab[FILTER_CONNECT]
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

// Switch.connect_ex wraps `syscall::connect_ex`.
export function (mutable sw: &Switch).connect_ex(s: syscall::Handle, sa: syscall::Sockaddr, b: &byte, n: uint32, nwr: &uint32, o: &syscall::Overlapped) -> Error {
    let mutable err: Error = nil
    let mutable so = sw.sockso(s)
    if so == nil {
        return syscall::connect_ex(s, sa, b, n, nwr, o)
    }
    sw.fmu.r_lock()
    let (f, _) = sw.fltab[FILTER_CONNECT]
    sw.fmu.r_unlock()
    let mutable af: AfterFilter = nil
    (af, err) = f.apply(so)
    if err != nil {
        return err
    }
    so.err = syscall::connect_ex(s, sa, b, n, nwr, o)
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

// Switch.listen wraps `syscall::listen`.
export function (mutable sw: &Switch).listen(s: syscall::Handle, backlog: integer) -> Error {
    let mutable err: Error = nil
    let mutable so = sw.sockso(s)
    if so == nil {
        return syscall::listen(s, backlog)
    }
    sw.fmu.r_lock()
    let (f, _) = sw.fltab[FILTER_LISTEN]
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

// Switch.accept_ex wraps `syscall::accept_ex`.
export function (mutable sw: &Switch).accept_ex(ls: syscall::Handle, as: syscall::Handle, b: &byte, rxdatalen: uint32, laddrlen: uint32, raddrlen: uint32, rcvd: &uint32, overlapped: &syscall::Overlapped) -> Error {
    let mutable so = sw.sockso(ls)
    if so == nil {
        return syscall::accept_ex(ls, as, b, rxdatalen, laddrlen, raddrlen, rcvd, overlapped)
    }
    sw.fmu.r_lock()
    let (f, _) = sw.fltab[FILTER_ACCEPT]
    sw.fmu.r_unlock()
    let (af, mutable err) = f.apply(so)
    if err != nil {
        return err
    }
    so.err = syscall::accept_ex(ls, as, b, rxdatalen, laddrlen, raddrlen, rcvd, overlapped)
    {
        err = af.apply(so)
        if err != nil {
            return err
        }
    }
    sw.smu.lock()
    defer sw.smu.unlock()
    if so.err != nil {
        sw.stats_field.get_locked(so.cookie).accept_failed += 1
        return so.err
    }
    let nso = sw.add_locked(as, so.cookie.family(), so.cookie.type(), so.cookie.protocol())
    sw.stats_field.get_locked(nso.cookie).accepted += 1
    return nil
}
