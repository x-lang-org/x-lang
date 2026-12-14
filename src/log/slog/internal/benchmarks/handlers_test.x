// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/internal/benchmarks/handlers_test.go
module benchmarks

import bytes
import context
import log.slog
import slices
import testing

export function test_handlers(mutable t: &testing::T) {
    let ctx = context::background()
    let mutable r = slog::new_record(test_time, slog::LEVEL_INFO, TEST_MESSAGE, 0)
    r.add_attrs(test_attrs...)
    t.run("text", function(mutable t: &testing::T) {
        let mutable b = bytes::Buffer {}
        let h = new_fast_text_handler(&b)
        {
            let err = h.handle(ctx, r)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let got = b.string()
        if got != WANT_TEXT {
            t.common.errorf("\ngot  %q\nwant %q", got, WANT_TEXT)
        }
    })
    t.run("async", function(mutable t: &testing::T) {
        let mutable h = new_async_handler()
        {
            let err = h.handle(ctx, r)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let got = h.ring_buffer[0]
        if not got.time.equal(r.time) or not slices::equal_func(attr_slice(got), attr_slice(r), slog::Attr::equal) {
            t.common.errorf("got %+v, want %+v", got, r)
        }
    })
}

function attr_slice(r: slog::Record) -> [slog::Attr] {
    let mutable as: [slog::Attr] = nil
    r.attrs(function(a: slog::Attr) -> boolean {
        as = as.appending(a)
        return true
    })
    return as
}
