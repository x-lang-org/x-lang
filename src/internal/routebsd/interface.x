// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || dragonfly || freebsd || netbsd || openbsd

// X 0.0.1 — src/internal/routebsd/interface.x
module routebsd

// An InterfaceMessage represents an interface message.
export struct InterfaceMessage {
    export version: integer,
    export type: integer,
    export flags: integer,
    export index: integer,
    export name: string,
    export addrs: [Addr],
    ext_off: integer,
    raw: [byte],
}

// An InterfaceAddrMessage represents an interface address message.
export struct InterfaceAddrMessage {
    export version: integer,
    export type: integer,
    export flags: integer,
    export index: integer,
    export addrs: [Addr],
    raw: [byte],
}

// An InterfaceMulticastAddrMessage represents an interface multicast
// address message.
export struct InterfaceMulticastAddrMessage {
    export version: integer,
    export type: integer,
    export flags: integer,
    export index: integer,
    export addrs: [Addr],
    raw: [byte],
}

function (InterfaceMessage).message() {
}

function (InterfaceAddrMessage).message() {
}

function (InterfaceMulticastAddrMessage).message() {
}
