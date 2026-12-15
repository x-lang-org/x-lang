// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix || js || wasip1

// X 0.0.2 — src/cmd/go/internal/doc/signal_unix.x
module doc

import os
import syscall

let signals_to_ignore: [os::Signal] = [os::interrupt, syscall::SIGQUIT]
