// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js

// Translated from go1.27.5 src/net/file_stub.go
module net

import os
import syscall

function file_conn_inner(f: &os::File) -> (Conn, Error) {
    return (nil, syscall::ENOPROTOOPT)
}

function file_listener_inner(f: &os::File) -> (Listener, Error) {
    return (nil, syscall::ENOPROTOOPT)
}

function file_packet_conn_inner(f: &os::File) -> (PacketConn, Error) {
    return (nil, syscall::ENOPROTOOPT)
}
