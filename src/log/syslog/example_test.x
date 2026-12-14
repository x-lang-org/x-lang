// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows && !plan9

// Translated from go1.27.5 src/log/syslog/example_test.go
module syslog_test

import fmt
import log
import log.syslog

export function example_dial() {
    let (mutable sys_log, err) = syslog::dial("tcp", "localhost:1234", syslog::LOG_WARNING | syslog::LOG_DAEMON, "demotag")
    if err != nil {
        log::fatal(err)
    }
    fmt::fprintf(sys_log, "This is a daemon warning with demotag.")
    sys_log.emerg("And this is a daemon emergency with demotag.")
}
