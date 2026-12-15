// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import os
import os.signal
import syscall
import "C" as c

function main() {
    let mutable c = Channel<os::Signal>::new(1)
    signal::notify(c, syscall::SIGUSR1)
    defer signal::stop(c)
    syscall::kill(syscall::getpid(), syscall::SIGUSR1)
    c.receive()
}
