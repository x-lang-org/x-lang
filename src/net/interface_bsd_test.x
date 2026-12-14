// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/net/interface_bsd_test.go
module net

import errors
import fmt
import os.exec
import runtime

function (mutable ti: &TestInterface).set_broadcast(vid: integer) -> Error {
    if runtime::GOOS == "openbsd" {
        ti.name = fmt::sprintf("vether%d", vid)
    } else {
        ti.name = fmt::sprintf("vlan%d", vid)
    }
    let (xname, err) = exec::look_path("ifconfig")
    if err != nil {
        return err
    }
    ti.setup_cmds = ti.setup_cmds.appending(&exec::Cmd { path: xname, args: ["ifconfig", ti.name, "create"] })
    ti.teardown_cmds = ti.teardown_cmds.appending(&exec::Cmd { path: xname, args: ["ifconfig", ti.name, "destroy"] })
    return nil
}

function (mutable ti: &TestInterface).set_point_to_point(suffix: integer) -> Error {
    ti.name = fmt::sprintf("gif%d", suffix)
    let (xname, err) = exec::look_path("ifconfig")
    if err != nil {
        return err
    }
    ti.setup_cmds = ti.setup_cmds.appending(&exec::Cmd { path: xname, args: ["ifconfig", ti.name, "create"] })
    ti.setup_cmds = ti.setup_cmds.appending(&exec::Cmd { path: xname, args: ["ifconfig", ti.name, "inet", ti.local, ti.remote] })
    ti.teardown_cmds = ti.teardown_cmds.appending(&exec::Cmd { path: xname, args: ["ifconfig", ti.name, "destroy"] })
    return nil
}

function (ti: &TestInterface).set_link_local(suffix: integer) -> Error {
    return errors::new("not yet implemented for BSD")
}
