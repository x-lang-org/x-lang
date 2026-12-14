// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/file.go
module net

import os

type FileAddr = string

export function (FileAddr).network() -> string {
    return "file+net"
}

export function (f: FileAddr).string() -> string {
    return f as string
}

// file_conn returns a copy of the network connection corresponding to
// the open file f.
// It is the caller's responsibility to close f when finished.
// Closing c does not affect f, and closing f does not affect c.
export function file_conn(mutable f: &os::File) -> (Conn, Error) {
    let mutable c: Conn = nil
    let mutable err: Error = nil
    (c, err) = file_conn_inner(f)
    if err != nil {
        err = &OpError { op: "file", net: "file+net", source: nil, addr: f.name() as FileAddr, err: err }
    }
    return (c, err)
}

// file_listener returns a copy of the network listener corresponding
// to the open file f.
// It is the caller's responsibility to close ln when finished.
// Closing ln does not affect f, and closing f does not affect ln.
export function file_listener(mutable f: &os::File) -> (Listener, Error) {
    let mutable ln: Listener = nil
    let mutable err: Error = nil
    (ln, err) = file_listener_inner(f)
    if err != nil {
        err = &OpError { op: "file", net: "file+net", source: nil, addr: f.name() as FileAddr, err: err }
    }
    return (ln, err)
}

// file_packet_conn returns a copy of the packet network connection
// corresponding to the open file f.
// It is the caller's responsibility to close f when finished.
// Closing c does not affect f, and closing f does not affect c.
export function file_packet_conn(mutable f: &os::File) -> (PacketConn, Error) {
    let mutable c: PacketConn = nil
    let mutable err: Error = nil
    (c, err) = file_packet_conn_inner(f)
    if err != nil {
        err = &OpError { op: "file", net: "file+net", source: nil, addr: f.name() as FileAddr, err: err }
    }
    return (c, err)
}
