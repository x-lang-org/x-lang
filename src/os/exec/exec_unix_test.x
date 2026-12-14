// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.1 — src/os/exec/exec_unix_test.x
module exec_test

import os
import syscall

let quit_signal: os::Signal = syscall::SIGQUIT

let pipe_signal: os::Signal = syscall::SIGPIPE
