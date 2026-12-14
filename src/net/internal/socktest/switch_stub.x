// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build plan9

// Translated from go1.27.5 src/net/internal/socktest/switch_stub.go
module socktest

// Sockets maps a socket descriptor to the status of socket.
export type Sockets = {integer: Status}

function family_string(family: integer) -> string {
    return "<nil>"
}

function type_string(sotype: integer) -> string {
    return "<nil>"
}

function protocol_string(proto: integer) -> string {
    return "<nil>"
}
