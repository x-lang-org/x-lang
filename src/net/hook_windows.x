// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/hook_windows.go
module net

import internal.syscall.windows
import syscall

let hosts_file_path = windows::get_system_directory() + "/Drivers/etc/hosts"

// Placeholders for socket system calls.
let wsa_socket_func: (int32, int32, int32, &syscall::WSAProtocolInfo, uint32, uint32) -> (syscall::Handle, Error) = windows::wsa_socket

let connect_func: (syscall::Handle, syscall::Sockaddr) -> Error = syscall::connect

let listen_func: (syscall::Handle, integer) -> Error = syscall::listen
