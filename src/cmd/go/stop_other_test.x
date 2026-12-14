// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !(unix || (js && wasm))

// Translated from go1.27.5 src/cmd/go/stop_other_test.go
module main_test

import os
import runtime

// quit_signal returns the appropriate signal to use to request that a process
// quit execution.
function quit_signal() -> os::Signal {
    if runtime::GOOS == "windows" {
        return os::kill
    }
    return os::interrupt
}
