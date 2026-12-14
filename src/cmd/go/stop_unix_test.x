// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm)

// Translated from go1.27.5 src/cmd/go/stop_unix_test.go
module main_test

import os
import syscall

function quit_signal() -> os::Signal {
    return syscall::SIGQUIT
}
