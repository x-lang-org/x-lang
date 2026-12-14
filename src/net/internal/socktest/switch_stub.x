// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build plan9

// X 0.0.1 — src/net/internal/socktest/switch_stub.x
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
