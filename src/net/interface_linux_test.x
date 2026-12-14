// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/interface_linux_test.go
module net

import fmt
import os.exec
import testing

function (mutable ti: &TestInterface).set_broadcast(suffix: integer) -> Error {
    ti.name = fmt::sprintf("gotest%d", suffix)
    let (xname, err) = exec::look_path("ip")
    if err != nil {
        return err
    }
    ti.setup_cmds = ti.setup_cmds.appending(&exec::Cmd { path: xname, args: ["ip", "link", "add", ti.name, "type", "dummy"] })
    ti.setup_cmds = ti.setup_cmds.appending(&exec::Cmd { path: xname, args: ["ip", "address", "add", ti.local, "peer", ti.remote, "dev", ti.name] })
    ti.teardown_cmds = ti.teardown_cmds.appending(&exec::Cmd { path: xname, args: ["ip", "address", "del", ti.local, "peer", ti.remote, "dev", ti.name] })
    ti.teardown_cmds = ti.teardown_cmds.appending(&exec::Cmd { path: xname, args: ["ip", "link", "delete", ti.name, "type", "dummy"] })
    return nil
}

function (mutable ti: &TestInterface).set_link_local(suffix: integer) -> Error {
    ti.name = fmt::sprintf("gotest%d", suffix)
    let (xname, err) = exec::look_path("ip")
    if err != nil {
        return err
    }
    ti.setup_cmds = ti.setup_cmds.appending(&exec::Cmd { path: xname, args: ["ip", "link", "add", ti.name, "type", "dummy"] })
    ti.setup_cmds = ti.setup_cmds.appending(&exec::Cmd { path: xname, args: ["ip", "address", "add", ti.local, "dev", ti.name] })
    ti.teardown_cmds = ti.teardown_cmds.appending(&exec::Cmd { path: xname, args: ["ip", "address", "del", ti.local, "dev", ti.name] })
    ti.teardown_cmds = ti.teardown_cmds.appending(&exec::Cmd { path: xname, args: ["ip", "link", "delete", ti.name, "type", "dummy"] })
    return nil
}

function (mutable ti: &TestInterface).set_point_to_point(suffix: integer) -> Error {
    ti.name = fmt::sprintf("gotest%d", suffix)
    let (xname, err) = exec::look_path("ip")
    if err != nil {
        return err
    }
    ti.setup_cmds = ti.setup_cmds.appending(&exec::Cmd { path: xname, args: ["ip", "tunnel", "add", ti.name, "mode", "gre", "local", ti.local, "remote", ti.remote] })
    ti.setup_cmds = ti.setup_cmds.appending(&exec::Cmd { path: xname, args: ["ip", "address", "add", ti.local, "peer", ti.remote, "dev", ti.name] })
    ti.teardown_cmds = ti.teardown_cmds.appending(&exec::Cmd { path: xname, args: ["ip", "address", "del", ti.local, "peer", ti.remote, "dev", ti.name] })
    ti.teardown_cmds = ti.teardown_cmds.appending(&exec::Cmd { path: xname, args: ["ip", "tunnel", "del", ti.name, "mode", "gre", "local", ti.local, "remote", ti.remote] })
    return nil
}

const NUM_OF_TEST_I_PV4_MC_ADDRS = 14

const NUM_OF_TEST_I_PV6_MC_ADDRS = 18

let igmp_interface_table: [Interface] = [
    Interface { name: "lo" }, Interface { name: "eth0" }, Interface { name: "eth1" },
    Interface { name: "eth2" }, Interface { name: "eth0.100" }, Interface { name: "eth0.101" },
    Interface { name: "eth0.102" }, Interface { name: "eth0.103" },
    Interface { name: "device1tap2" }
]

let igmp6_interface_table: [Interface] = [
    Interface { name: "lo" }, Interface { name: "eth0" }, Interface { name: "eth1" },
    Interface { name: "eth2" }, Interface { name: "eth0.100" }, Interface { name: "eth0.101" },
    Interface { name: "eth0.102" }, Interface { name: "eth0.103" },
    Interface { name: "device1tap2" }, Interface { name: "pan0" }
]

export function test_parse_proc_net(mutable t: &testing::T) {
    defer function() {
        {
            let p = recover()
            if p != nil {
                t.common.fatalf("panicked: %v", p)
            }
        }
    }()
    let mutable ifmat4: [Addr] = nil
    for ifi in igmp_interface_table {
        let ifmat = parse_proc_net_igmp("testdata/igmp", &ifi)
        ifmat4 = ifmat4.extend(ifmat)
    }
    if ifmat4.length() != NUM_OF_TEST_I_PV4_MC_ADDRS {
        t.common.fatalf("got %d; want %d", ifmat4.length(), NUM_OF_TEST_I_PV4_MC_ADDRS)
    }
    let mutable ifmat6: [Addr] = nil
    for ifi in igmp6_interface_table {
        let ifmat = parse_proc_net_igmp6("testdata/igmp6", &ifi)
        ifmat6 = ifmat6.extend(ifmat)
    }
    if ifmat6.length() != NUM_OF_TEST_I_PV6_MC_ADDRS {
        t.common.fatalf("got %d; want %d", ifmat6.length(), NUM_OF_TEST_I_PV6_MC_ADDRS)
    }
}
