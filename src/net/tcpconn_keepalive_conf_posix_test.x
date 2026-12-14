// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin || dragonfly || freebsd || illumos || linux || netbsd || windows

// Translated from go1.27.5 src/net/tcpconn_keepalive_conf_posix_test.go
module net

import time

let test_configs: [KeepAliveConfig] = [
    KeepAliveConfig { enable: true, idle: 5 * time::SECOND, interval: 3 * time::SECOND, count: 10 },
    KeepAliveConfig { enable: true, idle: 0, interval: 0, count: 0 },
    KeepAliveConfig { enable: true, idle: -1, interval: -1, count: -1 },
    KeepAliveConfig { enable: true, idle: -1, interval: 3 * time::SECOND, count: 10 },
    KeepAliveConfig { enable: true, idle: 5 * time::SECOND, interval: -1, count: 10 },
    KeepAliveConfig { enable: true, idle: 5 * time::SECOND, interval: 3 * time::SECOND, count: -1 },
    KeepAliveConfig { enable: true, idle: -1, interval: -1, count: 10 },
    KeepAliveConfig { enable: true, idle: -1, interval: 3 * time::SECOND, count: -1 },
    KeepAliveConfig { enable: true, idle: 5 * time::SECOND, interval: -1, count: -1 },
    KeepAliveConfig { enable: true, idle: 0, interval: 3 * time::SECOND, count: 10 },
    KeepAliveConfig { enable: true, idle: 5 * time::SECOND, interval: 0, count: 10 },
    KeepAliveConfig { enable: true, idle: 5 * time::SECOND, interval: 3 * time::SECOND, count: 0 },
    KeepAliveConfig { enable: true, idle: 0, interval: 0, count: 10 },
    KeepAliveConfig { enable: true, idle: 0, interval: 3 * time::SECOND, count: 0 },
    KeepAliveConfig { enable: true, idle: 5 * time::SECOND, interval: 0, count: 0 }
]
