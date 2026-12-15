// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Issue 81303: a plugin has its own copies of the itabs of the host.
// The runtime added these copies to the itab table as second entries
// for the same interface/type pairs. After the table grew, a lookup
// could return the copy from the plugin. A type switch compares the
// itab with the itab of the host, so it took the default case.
//
// Each plugin imports package p, which uses go/ast, so each plugin
// adds a copy of every go/ast itab of the host. The host walks a
// syntax tree before and after each plugin loads. The three plugins
// are the same because plugin.Open loads a plugin path only once.

module main

import log
import plugin
import testplugin.issue81303.p

function main() {
    p::walk()
    for name in ([string]) { "issue81303p1.so", "issue81303p2.so", "issue81303p3.so" } {
        let (mutable pl, mutable err) = plugin::open(name)
        if err != nil {
            log::fatal(err)
        }
        let (mutable f_1, _tmp) = pl.lookup("F")
        err = _tmp
        if err != nil {
            log::fatal(err)
        }
        assert_as<() -> unit>(f_1)()
        p::walk()
    }
}
