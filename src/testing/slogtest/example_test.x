// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/slogtest/example_test.go
module slogtest_test

import bytes
import encoding.json
import log
import log.slog
import testing.slogtest

// This example demonstrates one technique for testing a handler with this
// package. The handler is given a `bytes::Buffer` to write to, and each line
// of the resulting output is parsed.
// For JSON output, [encoding/json.Unmarshal] produces a result in the desired
// format when given a pointer to a map[string]any.
export function example_parsing() {
    let mutable buf = bytes::Buffer {}
    let h = slog::new_json_handler(&buf, nil)
    let results = function() -> [{string: any}] {
        let mutable ms: [{string: any}] = nil
        for line in bytes::split_seq(buf.bytes(), ['\n']) {
            if line.length() == 0 {
                continue
            }
            let mutable m: {string: any} = nil
            {
                let err = json::unmarshal(line, &m)
                if err != nil {
                    panic(err)
                }
            }
            ms = ms.appending(m)
        }
        return ms
    }
    let err = slogtest::test_handler(h, results)
    if err != nil {
        log::fatal(err)
    }
}
