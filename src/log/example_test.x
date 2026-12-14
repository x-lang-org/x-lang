// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/example_test.go
module log_test

import bytes
import fmt
import log

export function example_logger() {
    let mutable buf = bytes::Buffer {}
    let mutable logger = log::new(&buf, "logger: ", log::LSHORTFILE)
    logger.print("Hello, log file!")
    fmt::print(&buf)
}

export function example_logger_output() {
    let mutable buf = bytes::Buffer {}
    let mutable logger = log::new(&buf, "INFO: ", log::LSHORTFILE)
    let infof = function(info: string) {
        logger.output(2, info)
    }
    infof("Hello world")
    fmt::print(&buf)
}
