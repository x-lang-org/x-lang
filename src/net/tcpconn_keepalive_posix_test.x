// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix || darwin || dragonfly || freebsd || linux || netbsd || windows

// X 0.0.3 — src/net/tcpconn_keepalive_posix_test.x
module net

import syscall
import testing
import time

function get_current_keep_alive_settings(fd: FdType) -> (KeepAliveConfig, Error) {
    let mutable cfg = KeepAliveConfig {}
    let mutable err: Error = nil
    let (tcp_keep_alive, _re_0_1) = syscall::getsockopt_int(fd, syscall::SOL_SOCKET, syscall::SO_KEEPALIVE)
    err = _re_0_1
    if err != nil {
        return (cfg, err)
    }
    let (tcp_keep_alive_idle, _re_1_1) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, SYSCALL_TCP_KEEPIDLE)
    err = _re_1_1
    if err != nil {
        return (cfg, err)
    }
    let (tcp_keep_alive_interval, _re_2_1) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, SYSCALL_TCP_KEEPINTVL)
    err = _re_2_1
    if err != nil {
        return (cfg, err)
    }
    let (tcp_keep_alive_count, _re_3_1) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, SYSCALL_TCP_KEEPCNT)
    err = _re_3_1
    if err != nil {
        return (cfg, err)
    }
    cfg = KeepAliveConfig {
        enable: tcp_keep_alive != 0,
        idle: (tcp_keep_alive_idle as time::Duration) * time::SECOND,
        interval: (tcp_keep_alive_interval as time::Duration) * time::SECOND,
        count: tcp_keep_alive_count,
    }
    return (cfg, err)
}

function verify_keep_alive_settings(mutable t: &testing::T, fd: FdType, old_cfg: KeepAliveConfig, mutable cfg: KeepAliveConfig) {
    if cfg.idle == 0 {
        cfg.idle = DEFAULT_TCP_KEEP_ALIVE_IDLE
    }
    if cfg.interval == 0 {
        cfg.interval = DEFAULT_TCP_KEEP_ALIVE_INTERVAL
    }
    if cfg.count == 0 {
        cfg.count = DEFAULT_TCP_KEEP_ALIVE_COUNT
    }
    if cfg.idle == -1 {
        cfg.idle = old_cfg.idle
    }
    if cfg.interval == -1 {
        cfg.interval = old_cfg.interval
    }
    if cfg.count == -1 {
        cfg.count = old_cfg.count
    }
    let (tcp_keep_alive, mutable err) = syscall::getsockopt_int(fd, syscall::SOL_SOCKET, syscall::SO_KEEPALIVE)
    if err != nil {
        t.fatal(err)
    }
    if (tcp_keep_alive != 0) != cfg.enable {
        t.fatalf("SO_KEEPALIVE: got %t; want %t", tcp_keep_alive != 0, cfg.enable)
    }
    let (tcp_keep_alive_idle, _re_4_1) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, SYSCALL_TCP_KEEPIDLE)
    err = _re_4_1
    if err != nil {
        t.fatal(err)
    }
    if (tcp_keep_alive_idle as time::Duration) * time::SECOND != cfg.idle {
        t.fatalf("TCP_KEEPIDLE: got %ds; want %v", tcp_keep_alive_idle, cfg.idle)
    }
    let (tcp_keep_alive_interval, _re_5_1) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, SYSCALL_TCP_KEEPINTVL)
    err = _re_5_1
    if err != nil {
        t.fatal(err)
    }
    if (tcp_keep_alive_interval as time::Duration) * time::SECOND != cfg.interval {
        t.fatalf("TCP_KEEPINTVL: got %ds; want %v", tcp_keep_alive_interval, cfg.interval)
    }
    let (tcp_keep_alive_count, _re_6_1) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, SYSCALL_TCP_KEEPCNT)
    err = _re_6_1
    if err != nil {
        t.fatal(err)
    }
    if tcp_keep_alive_count != cfg.count {
        t.fatalf("TCP_KEEPCNT: got %d; want %d", tcp_keep_alive_count, cfg.count)
    }
}
