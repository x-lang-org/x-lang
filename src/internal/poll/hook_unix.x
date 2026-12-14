// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm) || wasip1

// Translated from go1.27.5 src/internal/poll/hook_unix.go
module poll

import syscall
import unsafe as _

//go:linkname close_func internal/poll.CloseFunc
// close_func is used to hook the close call.
export let close_func: (integer) -> Error = syscall::close

//go:linkname accept_func internal/poll.AcceptFunc
// accept_func is used to hook the accept call.
export let accept_func: (integer) -> (integer, syscall::Sockaddr, Error) = syscall::accept
