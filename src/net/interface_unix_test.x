// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || linux || netbsd || openbsd

// Translated from go1.27.5 src/net/interface_unix_test.go
module net

import fmt
import os
import os.exec
import runtime
import strings
import testing
import time

struct TestInterface {
    name: string,
    local: string,
    remote: string,
    setup_cmds: [&exec::Cmd],
    teardown_cmds: [&exec::Cmd],
}

function (ti: &TestInterface).setup() -> Error {
    for cmd in ti.setup_cmds {
        {
            let (out, err) = cmd.combined_output()
            if err != nil {
                return fmt::errorf("args=%v out=%q err=%v", cmd.args, out as string, err)
            }
        }
    }
    return nil
}

function (ti: &TestInterface).teardown() -> Error {
    for cmd in ti.teardown_cmds {
        {
            let (out, err) = cmd.combined_output()
            if err != nil {
                return fmt::errorf("args=%v out=%q err=%v ", cmd.args, out as string, err)
            }
        }
    }
    return nil
}

export function test_point_to_point_interface(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("avoid external network")
    }
    if runtime::GOOS == "darwin" or runtime::GOOS == "ios" {
        t.common.skipf("not supported on %s", runtime::GOOS)
    }
    if os::getuid() != 0 {
        t.common.skip("must be root")
    }
    let local = "169.254.0.1"
    let remote = "169.254.0.254"
    let ip = parse_ip(remote)
    {
        let mutable i = 0
        while i < 3 {
            let mutable ti = &TestInterface { local: local, remote: remote }
            {
                let err = ti.set_point_to_point(5963 + i)
                if err != nil {
                    t.common.skipf("test requires external command: %v", err)
                }
            }
            {
                let err = ti.setup()
                if err != nil {
                    {
                        let e = err.error()
                        if strings::contains(e, "No such device") and strings::contains(e, "gre0") {
                            t.common.skip("skipping test; no gre0 device. likely running in container?")
                        }
                    }
                    t.common.fatal(err)
                } else {
                    time::sleep(3 * time::MILLISECOND)
                }
            }
            let (ift, err) = interfaces()
            if err != nil {
                ti.teardown()
                t.common.fatal(err)
            }
            for ifi in ift {
                if ti.name != ifi.name {
                    continue
                }
                let (ifat, err) = ifi.addrs()
                if err != nil {
                    ti.teardown()
                    t.common.fatal(err)
                }
                for ifa in ifat {
                    if ip.equal((assert_as<&IPNet>(ifa)).ip) {
                        ti.teardown()
                        t.common.fatalf("got %v", ifa)
                    }
                }
            }
            {
                let err = ti.teardown()
                if err != nil {
                    t.common.fatal(err)
                } else {
                    time::sleep(3 * time::MILLISECOND)
                }
            }
            i += 1
        }
    }
}

export function test_interface_arrival_and_departure(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("avoid external network")
    }
    if os::getuid() != 0 {
        t.common.skip("must be root")
    }
    let local = "169.254.0.1"
    let remote = "169.254.0.254"
    let ip = parse_ip(remote)
    for vid in [1002, 1003, 1004, 1005] {
        let (ift1, mutable err) = interfaces()
        if err != nil {
            t.common.fatal(err)
        }
        let mutable ti = &TestInterface { local: local, remote: remote }
        {
            let err = ti.set_broadcast(vid)
            if err != nil {
                t.common.skipf("test requires external command: %v", err)
            }
        }
        {
            let err = ti.setup()
            if err != nil {
                t.common.fatal(err)
            } else {
                time::sleep(3 * time::MILLISECOND)
            }
        }
        let mutable ift2: [Interface] = nil
        (ift2, err) = interfaces()
        if err != nil {
            ti.teardown()
            t.common.fatal(err)
        }
        if ift2.length() <= ift1.length() {
            for ifi in ift1 {
                t.common.logf("before: %v", ifi)
            }
            for ifi in ift2 {
                t.common.logf("after: %v", ifi)
            }
            ti.teardown()
            t.common.fatalf("got %v; want gt %v", ift2.length(), ift1.length())
        }
        for ifi in ift2 {
            if ti.name != ifi.name {
                continue
            }
            let (ifat, err) = ifi.addrs()
            if err != nil {
                ti.teardown()
                t.common.fatal(err)
            }
            for ifa in ifat {
                if ip.equal((assert_as<&IPNet>(ifa)).ip) {
                    ti.teardown()
                    t.common.fatalf("got %v", ifa)
                }
            }
        }
        {
            let err = ti.teardown()
            if err != nil {
                t.common.fatal(err)
            } else {
                time::sleep(3 * time::MILLISECOND)
            }
        }
        let mutable ift3: [Interface] = nil
        (ift3, err) = interfaces()
        if err != nil {
            t.common.fatal(err)
        }
        if ift3.length() >= ift2.length() {
            for ifi in ift2 {
                t.common.logf("before: %v", ifi)
            }
            for ifi in ift3 {
                t.common.logf("after: %v", ifi)
            }
            t.common.fatalf("got %v; want lt %v", ift3.length(), ift2.length())
        }
    }
}

export function test_interface_arrival_and_departure_zone_cache(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("avoid external network")
    }
    if os::getuid() != 0 {
        t.common.skip("must be root")
    }
    (_, _) = listen("tcp", "[fe80::1%nonexistent]:0")
    let mutable ti = &TestInterface { local: "fe80::1" }
    {
        let err = ti.set_link_local(0)
        if err != nil {
            t.common.skipf("test requires external command: %v", err)
        }
    }
    {
        let err = ti.setup()
        if err != nil {
            {
                let e = err.error()
                if strings::contains(e, "Permission denied") {
                    t.common.skipf("permission denied, skipping test: %v", e)
                }
            }
            t.common.fatal(err)
        }
    }
    defer ti.teardown()
    time::sleep(3 * time::MILLISECOND)
    let (ln, err) = listen("tcp", "[fe80::1%" + ti.name + "]:0")
    if err != nil {
        t.common.fatal(err)
    }
    ln.close()
    {
        let err = ti.teardown()
        if err != nil {
            t.common.fatal(err)
        }
    }
}
