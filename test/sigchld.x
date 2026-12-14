// run
//x:build !plan9 && !windows && !wasip1
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that a program can survive SIGCHLD.

// X 0.0.1 — test/sigchld.x
module main

import syscall

function main() {
    syscall::kill(syscall::getpid(), syscall::SIGCHLD)
    println("survived SIGCHLD")
}
