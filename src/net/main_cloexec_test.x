// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || freebsd || linux || netbsd || openbsd || solaris

// Translated from go1.27.5 src/net/main_cloexec_test.go
module net

import internal.poll

function init() {
    extra_test_hook_installers = extra_test_hook_installers.appending(install_accept4_test_hook)
    extra_test_hook_uninstallers = extra_test_hook_uninstallers.appending(uninstall_accept4_test_hook)
}

// Placeholders for saving original socket system calls.
let orig_accept4 = poll::accept4_func

function install_accept4_test_hook() {
    poll::accept4_func = sw.accept4
}

function uninstall_accept4_test_hook() {
    poll::accept4_func = orig_accept4
}
