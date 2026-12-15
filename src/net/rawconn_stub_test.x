// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build js || plan9 || wasip1

// X 0.0.3 — src/net/rawconn_stub_test.x
module net

import errors
import syscall

function read_raw_conn(c: syscall::RawConn, b: [byte]) -> (integer, Error) {
    return (0, errors::new("not supported"))
}

function write_raw_conn(c: syscall::RawConn, b: [byte]) -> Error {
    return errors::new("not supported")
}

function control_raw_conn(c: syscall::RawConn, addr: Addr) -> Error {
    return errors::new("not supported")
}

function control_on_conn_setup(network: string, address: string, c: syscall::RawConn) -> Error {
    return nil
}
