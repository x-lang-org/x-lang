// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !js && !plan9 && !wasip1 && !windows

// Translated from go1.27.5 src/net/internal/socktest/main_unix_test.go
module socktest_test

import syscall

let mutable socket_func: (integer, integer, integer) -> (integer, Error) = nil

let mutable close_func: (integer) -> Error = nil

function install_test_hooks() {
    socket_func = sw.socket
    close_func = sw.close
}

function uninstall_test_hooks() {
    socket_func = syscall::socket
    close_func = syscall::close
}
