// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/hook_windows.go
module poll

import syscall
import unsafe as _

//go:linkname close_func internal/poll.CloseFunc
// close_func is used to hook the close call.
export let close_func: (syscall::Handle) -> Error = syscall::closesocket

//go:linkname accept_func internal/poll.AcceptFunc
// accept_func is used to hook the accept call.
export let accept_func: (syscall::Handle, syscall::Handle, &byte, uint32, uint32, uint32, &uint32, &syscall::Overlapped) -> Error = syscall::accept_ex

//go:linkname connect_ex_func internal/poll.ConnectExFunc
// connect_ex_func is used to hook the ConnectEx call.
export let connect_ex_func: (syscall::Handle, syscall::Sockaddr, &byte, uint32, &uint32, &syscall::Overlapped) -> Error = syscall::connect_ex
