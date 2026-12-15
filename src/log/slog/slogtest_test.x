// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/log/slog/slogtest_test.x
module slog_test

import bytes
import encoding.json
import fmt
import io
import log.slog
import strings
import testing
import testing.slogtest

export function test_slogtest(mutable t: &testing::T) {
    for test in (([struct { name: string, new: (io::Writer) -> slog::Handler, parse: ([byte]) -> ({string: any}, Error) }]) { struct { name: string, new: (io::Writer) -> slog::Handler, parse: ([byte]) -> ({string: any}, Error) } { name: "JSON", new: function(w: io::Writer) -> slog::Handler {
        return slog::new_json_handler(w, nil)
    }, parse: parse_json }, struct { name: string, new: (io::Writer) -> slog::Handler, parse: ([byte]) -> ({string: any}, Error) } { name: "Text", new: function(w: io::Writer) -> slog::Handler {
        return slog::new_text_handler(w, nil)
    }, parse: parse_text } }) {
        t.run(test.name, function(mutable t: &testing::T) {
            let mutable buf = bytes::Buffer {}
            let h = test.new(&buf)
            let results = function() -> [{string: any}] {
                let (ms, err) = parse_lines(buf.bytes(), test.parse)
                if err != nil {
                    t.fatal(err)
                }
                return ms
            }
            {
                let err = slogtest::test_handler(h, results)
                if err != nil {
                    t.fatal(err)
                }
            }
        })
    }
}

function parse_lines(src: [byte], parse: ([byte]) -> ({string: any}, Error)) -> ([{string: any}], Error) {
    let mutable records: [{string: any}] = nil
    for line in bytes::split_seq(src, ['\n']) {
        if line.length() == 0 {
            continue
        }
        let (m, err) = parse(line)
        if err != nil {
            return (nil, fmt::errorf("%s: %w", line as string, err))
        }
        records = records.appending(m)
    }
    return (records, nil)
}

function parse_json(bs: [byte]) -> ({string: any}, Error) {
    let mutable m: {string: any} = nil
    {
        let err = json::unmarshal(bs, &m)
        if err != nil {
            return (nil, err)
        }
    }
    return (m, nil)
}

// parse_text parses the output of a single call to TextHandler.Handle.
// It can parse the output of the tests in this package,
// but it doesn't handle quoted keys or values.
// It doesn't need to handle all cases, because slogtest deliberately
// uses simple inputs so handler writers can focus on testing
// handler behavior, not parsing.
function parse_text(bs: [byte]) -> ({string: any}, Error) {
    let top = ({string: any})::new()
    let mutable s = bytes::trim_space(bs) as string
    while s.length() > 0 {
        let (kv, rest, _) = strings::cut(s, " ")
        let (k, value, found) = strings::cut(kv, "=")
        if not found {
            return (nil, fmt::errorf("no '=' in %q", kv))
        }
        let keys = strings::split(k, ".")
        let mutable m = top
        for key in keys[..<keys.length() - 1] {
            let (x, mutable ok) = m[key]
            let mutable m2: {string: any} = nil
            if not ok {
                m2 = ({string: any})::new()
                m[key] = m2
            } else {
                (m2, ok) = try_as<{string: any}>(x)
                if not ok {
                    return (nil, fmt::errorf("value for %q in composite key %q is not map[string]any", key, k))
                }
            }
            m = m2
        }
        m[keys[keys.length() - 1]] = value
        s = rest
    }
    return (top, nil)
}
