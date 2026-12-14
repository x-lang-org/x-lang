// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || js || wasip1

// Translated from go1.27.5 src/cmd/test2json/signal_unix.go
module main

import os
import syscall

let signals_to_ignore: [os::Signal] = [os::interrupt, syscall::SIGQUIT]
