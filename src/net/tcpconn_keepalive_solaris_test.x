// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build solaris && !illumos

// Translated from go1.27.5 src/net/tcpconn_keepalive_solaris_test.go
module net

import internal.syscall.unix
import syscall
import testing
import time

function get_current_keep_alive_settings(fd: FdType) -> (KeepAliveConfig, Error) {
    let mutable cfg = KeepAliveConfig {}
    let mutable err: Error = nil
    let mutable tcp_keep_alive: integer = 0
    (tcp_keep_alive, err) = syscall::getsockopt_int(fd, syscall::SOL_SOCKET, syscall::SO_KEEPALIVE)
    if err != nil {
        return (cfg, err)
    }
    let mutable tcp_keep_alive_idle: integer = 0
    let mutable tcp_keep_alive_interval: integer = 0
    let mutable tcp_keep_alive_idle_time: time::Duration = 0
    let mutable tcp_keep_alive_interval_time: time::Duration = 0
    let mutable tcp_keep_alive_count: integer = 0
    if unix::support_tcp_keep_alive_idle_intvl_cnt() {
        (tcp_keep_alive_idle, err) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, SYSCALL_TCP_KEEPIDLE)
        if err != nil {
            return (cfg, err)
        }
        tcp_keep_alive_idle_time = (tcp_keep_alive_idle as time::Duration) * time::SECOND
        (tcp_keep_alive_interval, err) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, SYSCALL_TCP_KEEPINTVL)
        if err != nil {
            return (cfg, err)
        }
        tcp_keep_alive_interval_time = (tcp_keep_alive_interval as time::Duration) * time::SECOND
        (tcp_keep_alive_count, err) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, SYSCALL_TCP_KEEPCNT)
        if err != nil {
            return (cfg, err)
        }
    } else {
        (tcp_keep_alive_idle, err) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, syscall::TCP_KEEPALIVE_THRESHOLD)
        if err != nil {
            return (cfg, err)
        }
        tcp_keep_alive_idle_time = (tcp_keep_alive_idle as time::Duration) * time::MILLISECOND
        (tcp_keep_alive_interval, err) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, syscall::TCP_KEEPALIVE_ABORT_THRESHOLD)
        if err != nil {
            return (cfg, err)
        }
        tcp_keep_alive_interval_time = (tcp_keep_alive_interval as time::Duration) * time::MILLISECOND
        tcp_keep_alive_count = 1
    }
    cfg = KeepAliveConfig {
        enable: tcp_keep_alive != 0,
        idle: tcp_keep_alive_idle_time,
        interval: tcp_keep_alive_interval_time,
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
    if unix::support_tcp_keep_alive_idle_intvl_cnt() {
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
    } else {
        cfg.interval = cfg.interval * (cfg.count as time::Duration)
        if cfg.interval == -1 or cfg.count == -1 {
            cfg.interval = old_cfg.interval
        }
        cfg.count = 1
        tcp_keep_alive_abort_threshold = cfg.interval
    }
    let (tcp_keep_alive, mutable err) = syscall::getsockopt_int(fd, syscall::SOL_SOCKET, syscall::SO_KEEPALIVE)
    if err != nil {
        t.common.fatal(err)
    }
    if (tcp_keep_alive != 0) != cfg.enable {
        t.common.fatalf("SO_KEEPALIVE: got %t; want %t", tcp_keep_alive != 0, cfg.enable)
    }
    let mutable tcp_keep_alive_threshold: integer = 0
    (tcp_keep_alive_threshold, err) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, syscall::TCP_KEEPALIVE_THRESHOLD)
    if err != nil {
        t.common.fatal(err)
    }
    if (tcp_keep_alive_threshold as time::Duration) * time::MILLISECOND != cfg.idle {
        t.common.fatalf("TCP_KEEPIDLE: got %dms; want %v", tcp_keep_alive_threshold, cfg.idle)
    }
    let mutable tcp_keep_alive_abort_interval: integer = 0
    (tcp_keep_alive_abort_interval, err) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, syscall::TCP_KEEPALIVE_ABORT_THRESHOLD)
    if err != nil {
        t.common.fatal(err)
    }
    if (tcp_keep_alive_abort_interval as time::Duration) * time::MILLISECOND != tcp_keep_alive_abort_threshold {
        t.common.fatalf("TCP_KEEPALIVE_ABORT_THRESHOLD: got %dms; want %v", tcp_keep_alive_abort_interval, tcp_keep_alive_abort_threshold)
    }
    if unix::support_tcp_keep_alive_idle_intvl_cnt() {
        let (tcp_keep_alive_idle, mutable err) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, SYSCALL_TCP_KEEPIDLE)
        if err != nil {
            t.common.fatal(err)
        }
        if (tcp_keep_alive_idle as time::Duration) * time::SECOND != cfg.idle {
            t.common.fatalf("TCP_KEEPIDLE: got %ds; want %v", tcp_keep_alive_idle, cfg.idle)
        }
        let mutable tcp_keep_alive_interval: integer = 0
        (tcp_keep_alive_interval, err) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, SYSCALL_TCP_KEEPINTVL)
        if err != nil {
            t.common.fatal(err)
        }
        if (tcp_keep_alive_interval as time::Duration) * time::SECOND != cfg.interval {
            t.common.fatalf("TCP_KEEPINTVL: got %ds; want %v", tcp_keep_alive_interval, cfg.interval)
        }
        let mutable tcp_keep_alive_count: integer = 0
        (tcp_keep_alive_count, err) = syscall::getsockopt_int(fd, syscall::IPPROTO_TCP, SYSCALL_TCP_KEEPCNT)
        if err != nil {
            t.common.fatal(err)
        }
        if tcp_keep_alive_count != cfg.count {
            t.common.fatalf("TCP_KEEPCNT: got %d; want %d", tcp_keep_alive_count, cfg.count)
        }
    } else {
        if cfg.count != 1 {
            t.common.fatalf("TCP_KEEPCNT: got %d; want 1", cfg.count)
        }
    }
}
