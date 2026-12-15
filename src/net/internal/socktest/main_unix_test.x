// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !js && !plan9 && !wasip1 && !windows

// X 0.0.3 — src/net/internal/socktest/main_unix_test.x
module socktest_test

import syscall

let mutable socket_func: (integer, integer, integer) -> (integer, Error)

let mutable close_func: (integer) -> Error

function install_test_hooks() {
    socket_func = sw.socket
    close_func = sw.close
}

function uninstall_test_hooks() {
    socket_func = syscall::socket
    close_func = syscall::close
}
