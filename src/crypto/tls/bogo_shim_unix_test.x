// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix && !wasm

// Translated from go1.27.5 src/crypto/tls/bogo_shim_unix_test.go
module tls

import os
import syscall

function pause_process() {
    let pid = os::getpid()
    let (mutable process, _) = os::find_process(pid)
    process.signal(syscall::SIGSTOP)
}
