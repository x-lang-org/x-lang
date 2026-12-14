// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/cmd/bisect/go120.go
module main

import os
import os.exec
import time

function cmd_interrupt(mutable cmd: &exec::Cmd) {
    cmd.cancel = function() -> Error {
        cmd.process.signal(os::interrupt)
        return nil
    }
    cmd.wait_delay = 2 * time::SECOND
}
