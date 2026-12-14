// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/os/exec/exec_unix_test.go
module exec_test

import os
import syscall

let quit_signal: os::Signal = syscall::SIGQUIT

let pipe_signal: os::Signal = syscall::SIGPIPE
