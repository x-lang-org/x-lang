// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !js && !plan9 && !wasip1 && !windows

// X 0.0.3 — src/net/internal/socktest/main_test.x
module socktest_test

import net.internal.socktest
import os
import sync
import syscall
import testing

let mutable sw: socktest::Switch

export function test_main(mutable m: &testing::M) {
    install_test_hooks()
    let st = m.run()
    for (s, _) in sw.sockets() {
        close_func(s)
    }
    uninstall_test_hooks()
    os::exit(st)
}

export function test_switch(t: &testing::T) {
    const N = 10
    let mutable wg = sync::WaitGroup {}
    wg.add(N)
    {
        let mutable i = 0
        while i < N {
            concurrently { function() {
                defer wg.done()
                for family in (([integer]) { syscall::AF_INET, syscall::AF_INET6 }) {
                    socket_func(family, syscall::SOCK_STREAM, syscall::IPPROTO_TCP)
                }
            }() }
            i += 1
        }
    }
    wg.wait()
}

export function test_socket(t: &testing::T) {
    for f in (([socktest::Filter]) { function(st: &socktest::Status) -> (socktest::AfterFilter, Error) {
        return (nil, nil)
    }, nil }) {
        sw.set(socktest::FILTER_SOCKET, f)
        for family in (([integer]) { syscall::AF_INET, syscall::AF_INET6 }) {
            socket_func(family, syscall::SOCK_STREAM, syscall::IPPROTO_TCP)
        }
    }
}
