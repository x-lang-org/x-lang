// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import os
import os.signal
import syscall
import "C" as c

function main() {
    let mutable ch = Channel<os::Signal>::new(1)
    signal::notify(ch, syscall::SIGUSR2)
    C::register_handler(C::int(syscall::SIGUSR1))
    syscall::kill(syscall::getpid(), syscall::SIGUSR1)
    ch.receive()
}
