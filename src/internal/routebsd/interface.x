// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/internal/routebsd/interface.go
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
