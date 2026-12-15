// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import os
import os.exec
import os.signal
import syscall
import "C" as c

function main() {
    let mutable ch = Channel<os::Signal>::new(1)
    signal::notify(ch, syscall::SIGUSR1)
    {
        let mutable err = exec::command("true").run()
        if err != nil {
            fmt::fprintf(os::stderr, "Unexpected error from `true`: %v", err)
            os::exit(1)
        }
    }
    syscall::kill(syscall::getpid(), syscall::SIGUSR1)
    ch.receive()
}
