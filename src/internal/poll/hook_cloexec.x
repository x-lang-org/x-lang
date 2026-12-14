// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || freebsd || linux || netbsd || openbsd || solaris

// Translated from go1.27.5 src/internal/poll/hook_cloexec.go
module poll

import syscall
import unsafe as _

//go:linkname accept4_func internal/poll.Accept4Func
// accept4_func is used to hook the accept4 call.
export let accept4_func: (integer, integer) -> (integer, syscall::Sockaddr, Error) = syscall::accept4
