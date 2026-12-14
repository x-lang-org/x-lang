// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin || dragonfly || freebsd || linux || netbsd || solaris || windows

// Translated from go1.27.5 src/net/tcpconn_keepalive_test.go
module net

import runtime
import testing
import syscall

export function test_tcp_conn_keep_alive_config_dialer(mutable t: &testing::T) {
    maybe_skip_keep_alive_test(t)
    t.common.cleanup(function() {
        test_pre_hook_set_keep_alive = function(_: &NetFD) {
        }
    })
    let mutable err_hook: Error = nil
    let mutable old_cfg = KeepAliveConfig {}
    test_pre_hook_set_keep_alive = function(nfd: &NetFD) {
        (old_cfg, err_hook) = get_current_keep_alive_settings(nfd.pfd.sysfd)
    }
    let handler = function(ls: &LocalServer, ln: Listener) {
        loop {
            let (c, err) = ln.accept()
            if err != nil {
                return
            }
            c.close()
        }
    }
    let ln = new_local_listener(t, "tcp", &ListenConfig { keep_alive: -1 })
    let mutable ls = (&StreamListener { listener: ln }).new_local_server()
    defer ls.teardown()
    {
        let err = ls.buildup(handler)
        if err != nil {
            t.common.fatal(err)
        }
    }
    for cfg in test_configs {
        let mutable d = Dialer { keep_alive: DEFAULT_TCP_KEEP_ALIVE_IDLE, keep_alive_config: cfg }
        let (c, mutable err) = d.dial("tcp", ls.listener.addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        defer c.close()
        if err_hook != nil {
            t.common.fatal(err_hook)
        }
        let mutable sc: syscall::RawConn = nil
        (sc, err) = (assert_as<&TCPConn>(c)).syscall_conn()
        if err != nil {
            t.common.fatal(err)
        }
        {
            let err = sc.control(function(fd: uintptr) {
                verify_keep_alive_settings(t, fd as FdType, old_cfg, cfg)
            })
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
}

export function test_tcp_conn_keep_alive_config_listener(mutable t: &testing::T) {
    maybe_skip_keep_alive_test(t)
    t.common.cleanup(function() {
        test_pre_hook_set_keep_alive = function(_: &NetFD) {
        }
    })
    let mutable err_hook: Error = nil
    let mutable old_cfg = KeepAliveConfig {}
    test_pre_hook_set_keep_alive = function(nfd: &NetFD) {
        (old_cfg, err_hook) = get_current_keep_alive_settings(nfd.pfd.sysfd)
    }
    let ch = Channel<Conn>::new(1)
    let handler = function(ls: &LocalServer, ln: Listener) {
        let (c, err) = ln.accept()
        if err != nil {
            return
        }
        ch.send(c)
    }
    for cfg in test_configs {
        let ln = new_local_listener(t, "tcp", &ListenConfig { keep_alive: DEFAULT_TCP_KEEP_ALIVE_IDLE, keep_alive_config: cfg })
        let mutable ls = (&StreamListener { listener: ln }).new_local_server()
        defer ls.teardown()
        {
            let err = ls.buildup(handler)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let mutable d = Dialer { keep_alive: -1 }
        let (c, mutable err) = d.dial("tcp", ls.listener.addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        defer c.close()
        let cc = ch.receive()
        defer cc.close()
        if err_hook != nil {
            t.common.fatal(err_hook)
        }
        let mutable sc: syscall::RawConn = nil
        (sc, err) = (assert_as<&TCPConn>(cc)).syscall_conn()
        if err != nil {
            t.common.fatal(err)
        }
        {
            let err = sc.control(function(fd: uintptr) {
                verify_keep_alive_settings(t, fd as FdType, old_cfg, cfg)
            })
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
}

export function test_tcp_conn_keep_alive_config(mutable t: &testing::T) {
    maybe_skip_keep_alive_test(t)
    let handler = function(ls: &LocalServer, ln: Listener) {
        loop {
            let (c, err) = ln.accept()
            if err != nil {
                return
            }
            c.close()
        }
    }
    let mutable ls = new_local_server(t, "tcp")
    defer ls.teardown()
    {
        let err = ls.buildup(handler)
        if err != nil {
            t.common.fatal(err)
        }
    }
    for cfg in test_configs {
        let mutable d = Dialer { keep_alive: -1 }
        let (c, mutable err) = d.dial("tcp", ls.listener.addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        defer c.close()
        let mutable sc: syscall::RawConn = nil
        (sc, err) = (assert_as<&TCPConn>(c)).syscall_conn()
        if err != nil {
            t.common.fatal(err)
        }
        let mutable err_hook: Error = nil
        let mutable old_cfg = KeepAliveConfig {}
        {
            let err = sc.control(function(fd: uintptr) {
                (old_cfg, err_hook) = get_current_keep_alive_settings(fd as FdType)
            })
            if err != nil {
                t.common.fatal(err)
            }
        }
        if err_hook != nil {
            t.common.fatal(err_hook)
        }
        err = (assert_as<&TCPConn>(c)).set_keep_alive_config(cfg)
        if err != nil {
            if runtime::GOOS == "solaris" {
                if cfg.interval >= 0 and cfg.count >= 0 {
                    t.common.fatal(err)
                }
            } else {
                t.common.fatal(err)
            }
        }
        {
            let err = sc.control(function(fd: uintptr) {
                verify_keep_alive_settings(t, fd as FdType, old_cfg, cfg)
            })
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
}
