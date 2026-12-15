// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build plan9 || windows

// X 0.0.2 — src/cmd/go/internal/base/signal_notunix.x
module base

import os

let signals_to_ignore: [os::Signal] = [os::interrupt]

// signal_trace is the signal to send to make a Go program
// crash with a stack trace (no such signal in this case).
export let signal_trace: os::Signal = nil
