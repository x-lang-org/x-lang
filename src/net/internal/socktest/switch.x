// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package socktest provides utilities for socket testing.

// Translated from go1.27.5 src/net/internal/socktest/switch.go
module socktest

import fmt
import sync

// A Switch represents a callpath point switch for socket system
// calls.
export struct Switch {
    once: sync::Once,
    fmu: sync::RWMutex,
    fltab: {FilterType: Filter},
    smu: sync::RWMutex,
    sotab: Sockets,
    stats_field: Stats,
}

function (mutable sw: &Switch).init() {
    sw.fltab = ({FilterType: Filter})::new()
    sw.sotab = Sockets::new()
    sw.stats_field = Stats::new()
}

// Switch.stats returns a list of per-cookie socket statistics.
export function (mutable sw: &Switch).stats() -> [Stat] {
    let mutable st: [Stat] = nil
    sw.smu.r_lock()
    for s in sw.stats_field.values() {
        let ns = *s
        st = st.appending(ns)
    }
    sw.smu.r_unlock()
    return st
}

// Switch.sockets returns mappings of socket descriptor to socket status.
export function (mutable sw: &Switch).sockets() -> Sockets {
    sw.smu.r_lock()
    let mutable tab = Sockets::with_capacity(sw.sotab.length())
    for (i, s) in sw.sotab {
        tab[i] = s
    }
    sw.smu.r_unlock()
    return tab
}

// A Cookie represents a 3-tuple of a socket; address family, socket
// type and protocol number.
export type Cookie = uint64

// Cookie.family returns an address family.
export function (c: Cookie).family() -> integer {
    return (c >> 48) as integer
}

// Cookie.type returns a socket type.
export function (c: Cookie).type() -> integer {
    return ((c << 16) >> 32) as integer
}

// Cookie.protocol returns a protocol number.
export function (c: Cookie).protocol() -> integer {
    return (c & 0xff) as integer
}

function cookie(family: integer, sotype: integer, proto: integer) -> Cookie {
    return ((family as Cookie) << 48) | (((sotype as Cookie) & 0xffffffff) << 16) | ((proto as Cookie) & 0xff)
}

// A Status represents the status of a socket.
export struct Status {
    export cookie: Cookie,
    export err: Error,
    export socket_err: Error,
}

export function (so: Status).string() -> string {
    return fmt::sprintf("(%s, %s, %s): syscallerr=%v socketerr=%v", family_string(so.cookie.family()), type_string(so.cookie.type()), protocol_string(so.cookie.protocol()), so.err, so.socket_err)
}

// A Stat represents a per-cookie socket statistics.
export struct Stat {
    export family: integer,
    export type: integer,
    export protocol: integer,
    export opened: uint64,
    export connected: uint64,
    export listened: uint64,
    export accepted: uint64,
    export closed: uint64,
    export open_failed: uint64,
    export connect_failed: uint64,
    export listen_failed: uint64,
    export accept_failed: uint64,
    export close_failed: uint64,
}

export function (st: Stat).string() -> string {
    return fmt::sprintf("(%s, %s, %s): opened=%d connected=%d listened=%d accepted=%d closed=%d openfailed=%d connectfailed=%d listenfailed=%d acceptfailed=%d closefailed=%d", family_string(st.family), type_string(st.type), protocol_string(st.protocol), st.opened, st.connected, st.listened, st.accepted, st.closed, st.open_failed, st.connect_failed, st.listen_failed, st.accept_failed, st.close_failed)
}

type Stats = {Cookie: &Stat}

function (mutable st: Stats).get_locked(c: Cookie) -> &Stat {
    let (mutable s, ok) = st[c]
    if not ok {
        s = &Stat { family: c.family(), type: c.type(), protocol: c.protocol() }
        st[c] = s
    }
    return s
}

// A FilterType represents a filter type.
export type FilterType = integer

export const FILTER_SOCKET: FilterType = 0

export const FILTER_CONNECT: FilterType = 1

export const FILTER_LISTEN: FilterType = 2

export const FILTER_ACCEPT: FilterType = 3

export const FILTER_GETSOCKOPT_INT: FilterType = 4

export const FILTER_CLOSE: FilterType = 5

// A Filter represents a socket system call filter.
// It will only be executed before a system call for a socket that has
// an entry in internal table.
// If the filter returns a non-nil error, the execution of system call
// will be canceled and the system call function returns the non-nil
// error.
// It can return a non-nil `AfterFilter` for filtering after the
// execution of the system call.
export type Filter = (&Status) -> (AfterFilter, Error)

function (f: Filter).apply(st: &Status) -> (AfterFilter, Error) {
    if f == nil {
        return (nil, nil)
    }
    return f(st)
}

// An AfterFilter represents a socket system call filter after an
// execution of a system call.
// It will only be executed after a system call for a socket that has
// an entry in internal table.
// If the filter returns a non-nil error, the system call function
// returns the non-nil error.
export type AfterFilter = (&Status) -> Error

function (f: AfterFilter).apply(st: &Status) -> Error {
    if f == nil {
        return nil
    }
    return f(st)
}

// Switch.set deploys the socket system call filter f for the filter type t.
export function (mutable sw: &Switch).set(t: FilterType, f: Filter) {
    sw.once.do(sw.init)
    sw.fmu.lock()
    sw.fltab[t] = f
    sw.fmu.unlock()
}
