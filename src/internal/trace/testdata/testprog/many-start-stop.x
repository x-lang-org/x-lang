// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests simply starting and stopping tracing multiple times.
//
// This is useful for finding bugs in trace state reset.

//x:build ignore

module main

import bytes
import log
import os
import runtime
import runtime.trace

function main() {
    {
        let mutable i = 0
        while i < 10 {
            let mutable buf: bytes::Buffer = bytes::Buffer {}
            {
                let mutable err = trace::start(&buf)
                if err != nil {
                    log::fatalf("failed to start tracing: %v", err)
                }
            }
            runtime::gc()
            trace::stop()
            i += 1
        }
    }
    {
        let mutable err_1 = trace::start(os::stdout)
        if err_1 != nil {
            log::fatalf("failed to start tracing: %v", err_1)
        }
    }
    runtime::gc()
    trace::stop()
}
