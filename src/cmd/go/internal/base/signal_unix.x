// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || js || wasip1

// Translated from go1.27.5 src/cmd/go/internal/base/signal_unix.go
module base

import os
import syscall

let signals_to_ignore: [os::Signal] = [os::interrupt, syscall::SIGQUIT]

// signal_trace is the signal to send to make a Go program
// crash with a stack trace.
export let signal_trace: os::Signal = syscall::SIGQUIT
