// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build solaris && !illumos

// X 0.0.1 — src/net/tcpconn_keepalive_conf_solaris_test.x
module net

import testing
import time

const SYSCALL_TCP_KEEPIDLE = SYS_TCP_KEEPIDLE

const SYSCALL_TCP_KEEPCNT = SYS_TCP_KEEPCNT

const SYSCALL_TCP_KEEPINTVL = SYS_TCP_KEEPINTVL

alias FdType = integer

function maybe_skip_keep_alive_test(_: &testing::T) {
}

let test_configs: [KeepAliveConfig] = [
    KeepAliveConfig { enable: true, idle: 20 * time::SECOND, interval: 10 * time::SECOND, count: 10 },
    KeepAliveConfig { enable: true, idle: 0, interval: 0, count: 0 },
    KeepAliveConfig { enable: true, idle: -1, interval: -1, count: -1 },
    KeepAliveConfig { enable: true, idle: -1, interval: 10 * time::SECOND, count: 10 },
    KeepAliveConfig { enable: true, idle: 20 * time::SECOND, interval: -1, count: 10 },
    KeepAliveConfig { enable: true, idle: 20 * time::SECOND, interval: 10 * time::SECOND, count: -1 },
    KeepAliveConfig { enable: true, idle: -1, interval: -1, count: 10 },
    KeepAliveConfig { enable: true, idle: -1, interval: 10 * time::SECOND, count: -1 },
    KeepAliveConfig { enable: true, idle: 20 * time::SECOND, interval: -1, count: -1 },
    KeepAliveConfig { enable: true, idle: 0, interval: 10 * time::SECOND, count: 10 },
    KeepAliveConfig { enable: true, idle: 20 * time::SECOND, interval: 0, count: 10 },
    KeepAliveConfig { enable: true, idle: 20 * time::SECOND, interval: 10 * time::SECOND, count: 0 },
    KeepAliveConfig { enable: true, idle: 0, interval: 0, count: 10 },
    KeepAliveConfig { enable: true, idle: 0, interval: 10 * time::SECOND, count: 0 },
    KeepAliveConfig { enable: true, idle: 20 * time::SECOND, interval: 0, count: 0 }
]
