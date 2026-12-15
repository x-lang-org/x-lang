// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix || js || wasip1

// X 0.0.2 — src/net/hook_unix.x
module net

import syscall

let test_hook_canceled_dial = function() {
}

let hosts_file_path = "/etc/hosts"

// Placeholders for socket system calls.
let socket_func: (integer, integer, integer) -> (integer, Error) = syscall::socket

let connect_func: (integer, syscall::Sockaddr) -> Error = syscall::connect

let listen_func: (integer, integer) -> Error = syscall::listen

let getsockopt_int_func: (integer, integer, integer) -> (integer, Error) = syscall::getsockopt_int
