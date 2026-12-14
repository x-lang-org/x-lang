// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/mptcpsock_linux_test.go
module net

import bytes
import context
import errors
import syscall
import testing

function new_local_listener_mptcp(mutable t: &testing::T, env_var: boolean) -> Listener {
    let mutable lc = &ListenConfig {}
    if env_var {
        if not lc.multipath_tcp() {
            t.common.fatal("MultipathTCP Listen is not on despite GODEBUG=multipathtcp=1")
        }
    } else {
        if lc.multipath_tcp() {
            t.common.error("MultipathTCP should be off by default")
        }
        lc.set_multipath_tcp(true)
        if not lc.multipath_tcp() {
            t.common.fatal("MultipathTCP is not on after having been forced to on")
        }
    }
    let (ln, err) = lc.listen(context::background(), "tcp", "127.0.0.1:0")
    if err != nil {
        t.common.fatal(err)
    }
    return ln
}

function post_accept_mptcp(ls: &LocalServer, ch: Channel<Error>) {
    defer ch.close()
    if ls.cl.length() == 0 {
        ch.send(errors::new("no accepted stream"))
        return
    }
    let c = ls.cl[0]
    let (mutable tcp, ok) = try_as<&TCPConn>(c)
    if not ok {
        ch.send(errors::new("struct is not a TCPConn"))
        return
    }
    let (mptcp, err) = tcp.multipath_tcp()
    if err != nil {
        ch.send(err)
        return
    }
    if not mptcp {
        ch.send(errors::new("incoming connection is not with MPTCP"))
        return
    }
    if has_solmptcp and not is_using_mptcp_proto(tcp.conn.fd) {
        ch.send(errors::new("incoming connection is not an MPTCP proto"))
        return
    }
}

function dialer_mptcp(mutable t: &testing::T, addr: string, env_var: boolean) {
    let mutable d = &Dialer {}
    if env_var {
        if not d.multipath_tcp() {
            t.common.fatal("MultipathTCP Dialer is not on despite GODEBUG=multipathtcp=1")
        }
    } else {
        if d.multipath_tcp() {
            t.common.error("MultipathTCP should be off by default")
        }
        d.set_multipath_tcp(true)
        if not d.multipath_tcp() {
            t.common.fatal("MultipathTCP is not on after having been forced to on")
        }
    }
    let (c, mutable err) = d.dial("tcp", addr)
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    let (mutable tcp, ok) = try_as<&TCPConn>(c)
    if not ok {
        t.common.fatal("struct is not a TCPConn")
    }
    let snt = "MPTCP TEST" as [byte]
    {
        let (_, err) = c.write(snt)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let b = ([byte])::with_length(snt.length())
    {
        let (_, err) = c.read(b)
        if err != nil {
            t.common.fatal(err)
        }
    }
    if not bytes::equal(snt, b) {
        t.common.errorf("sent bytes (%s) are different from received ones (%s)", snt, b)
    }
    let mutable mptcp: boolean = false
    (mptcp, err) = tcp.multipath_tcp()
    if err != nil {
        t.common.fatal(err)
    }
    t.common.logf("outgoing connection from %s with mptcp: %t", addr, mptcp)
    if not mptcp {
        t.common.error("outgoing connection is not with MPTCP")
    }
    if has_solmptcp and not is_using_mptcp_proto(tcp.conn.fd) {
        t.common.error("outgoing connection is not an MPTCP proto")
    }
}

function can_create_mptcp_socket() -> boolean {
    let (fd, err) = syscall::socket(syscall::AF_INET, syscall::SOCK_STREAM, IPPROTO_MPTCP)
    if err != nil {
        return false
    }
    syscall::close(fd)
    return true
}

function test_multi_path_tcp_inner(mutable t: &testing::T, env_var: boolean) {
    if env_var {
        t.common.log("Test with GODEBUG=multipathtcp=1")
        t.setenv("GODEBUG", "multipathtcp=1")
    } else {
        t.common.log("Test with GODEBUG=multipathtcp=0")
        t.setenv("GODEBUG", "multipathtcp=0")
    }
    let ln = new_local_listener_mptcp(t, env_var)
    let mutable ls = (&StreamListener { listener: ln }).new_local_server()
    defer ls.teardown()
    {
        let g = ls.listener.addr().network()
        let w = "tcp"
        if g != w {
            t.common.fatalf("Network type mismatch: got %q, want %q", g, w)
        }
    }
    let generic_ch = Channel<Error>::new()
    let mptcp_ch = Channel<Error>::new()
    let handler = function(mutable ls: &LocalServer, ln: Listener) {
        ls.transponder(ln, generic_ch)
        post_accept_mptcp(ls, mptcp_ch)
    }
    {
        let err = ls.buildup(handler)
        if err != nil {
            t.common.fatal(err)
        }
    }
    dialer_mptcp(t, ln.addr().string(), env_var)
    {
        let err = generic_ch.receive()
        if err != nil {
            t.common.error(err)
        }
    }
    {
        let err = mptcp_ch.receive()
        if err != nil {
            t.common.error(err)
        }
    }
}

export function test_multi_path_tcp(mutable t: &testing::T) {
    if not can_create_mptcp_socket() {
        t.common.skip("Cannot create MPTCP sockets")
    }
    for env_var in [false, true] {
        test_multi_path_tcp_inner(t, env_var)
    }
}
