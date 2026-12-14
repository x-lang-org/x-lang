// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/net/hook_windows.x
module net

import internal.syscall.windows
import syscall

let hosts_file_path = windows::get_system_directory() + "/Drivers/etc/hosts"

// Placeholders for socket system calls.
let wsa_socket_func: (int32, int32, int32, &syscall::WSAProtocolInfo, uint32, uint32) -> (syscall::Handle, Error) = windows::wsa_socket

let connect_func: (syscall::Handle, syscall::Sockaddr) -> Error = syscall::connect

let listen_func: (syscall::Handle, integer) -> Error = syscall::listen
