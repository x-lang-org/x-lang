// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build illumos

// X 0.0.1 — src/net/tcpconn_keepalive_illumos_test.x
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
    const DEFAULT_TCP_KEEP_ALIVE_ABORT_THRESHOLD = 8 * time::MINUTE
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
    let mutable tcp_keep_alive_abort_threshold = DEFAULT_TCP_KEEP_ALIVE_ABORT_THRESHOLD
    when {
        cfg.interval == -1 and cfg.count == -1 => {
            cfg.interval = old_cfg.interval
            cfg.count = old_cfg.count
        }
        cfg.interval == -1 and cfg.count > 0 => {
            cfg.interval = DEFAULT_TCP_KEEP_ALIVE_ABORT_THRESHOLD / (cfg.count as time::Duration)
        }
        cfg.count == -1 and cfg.interval > 0 => {
            cfg.count = (DEFAULT_TCP_KEEP_ALIVE_ABORT_THRESHOLD / cfg.interval) as integer
        }
        cfg.interval > 0 and cfg.count > 0 => {
            tcp_keep_alive_abort_threshold = cfg.interval * (cfg.count as time::Duration)
        }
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
    let (tcp_keep_alive_threshold, _re_5_1) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, syscall::TCP_KEEPALIVE_THRESHOLD)
    err = _re_5_1
    if err != nil {
        t.fatal(err)
    }
    if (tcp_keep_alive_threshold as time::Duration) * time::MILLISECOND != cfg.idle {
        t.fatalf("TCP_KEEPALIVE_THRESHOLD: got %dms; want %v", tcp_keep_alive_threshold, cfg.idle)
    }
    let (tcp_keep_alive_interval, _re_6_1) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, SYSCALL_TCP_KEEPINTVL)
    err = _re_6_1
    if err != nil {
        t.fatal(err)
    }
    if (tcp_keep_alive_interval as time::Duration) * time::SECOND != cfg.interval {
        t.fatalf("TCP_KEEPINTVL: got %ds; want %v", tcp_keep_alive_interval, cfg.interval)
    }
    let (tcp_keep_alive_count, _re_7_1) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, SYSCALL_TCP_KEEPCNT)
    err = _re_7_1
    if err != nil {
        t.fatal(err)
    }
    if tcp_keep_alive_count != cfg.count {
        t.fatalf("TCP_KEEPCNT: got %d; want %d", tcp_keep_alive_count, cfg.count)
    }
    let (tcp_keep_alive_abort_interval, _re_8_1) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, syscall::TCP_KEEPALIVE_ABORT_THRESHOLD)
    err = _re_8_1
    if err != nil {
        t.fatal(err)
    }
    if (tcp_keep_alive_abort_interval as time::Duration) * time::MILLISECOND != tcp_keep_alive_abort_threshold {
        t.fatalf("TCP_KEEPALIVE_ABORT_THRESHOLD: got %dms; want %v", tcp_keep_alive_abort_interval, tcp_keep_alive_abort_threshold)
    }
}
