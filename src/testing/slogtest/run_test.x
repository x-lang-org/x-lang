// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/slogtest/run_test.go
module slogtest_test

import bytes
import encoding.json
import log.slog
import testing
import testing.slogtest

export function test_run(t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let new_handler = function(_: &testing::T) -> slog::Handler {
        buf.reset()
        return slog::new_json_handler(&buf, nil)
    }
    let result = function(mutable t: &testing::T) -> {string: any} {
        let mutable m = ({string: any})::new()
        {
            let err = json::unmarshal(buf.bytes(), &m)
            if err != nil {
                t.common.fatal(err)
            }
        }
        return m
    }
    slogtest::run(t, new_handler, result)
}
