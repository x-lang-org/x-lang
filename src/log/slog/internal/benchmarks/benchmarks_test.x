// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/log/slog/internal/benchmarks/benchmarks_test.x
module benchmarks

import context
import flag
import internal.race
import io
import log.slog
import log.slog.internal
import testing

function init() {
    flag::bool_var(&internal::ignore_pc, "nopc", false, "do not invoke runtime.Callers")
}

export function benchmark_attrs(mutable b: &testing::B) {
    let ctx = context::background()
    for handler in (([struct { name: string, h: slog::Handler, skip_race: boolean }]) { struct { name: string, h: slog::Handler, skip_race: boolean } { name: "disabled", h: DisabledHandler {}, skip_race: false }, struct { name: string, h: slog::Handler, skip_race: boolean } { name: "async discard", h: new_async_handler(), skip_race: true }, struct { name: string, h: slog::Handler, skip_race: boolean } { name: "fastText discard", h: new_fast_text_handler(io::discard), skip_race: false }, struct { name: string, h: slog::Handler, skip_race: boolean } { name: "Text discard", h: slog::new_text_handler(io::discard, nil), skip_race: false }, struct { name: string, h: slog::Handler, skip_race: boolean } { name: "JSON discard", h: slog::new_json_handler(io::discard, nil), skip_race: false } }) {
        let mutable logger = slog::new(handler.h)
        b.run(handler.name, function(mutable b: &testing::B) {
            if handler.skip_race and race::ENABLED {
                b.skip("skipping benchmark in race mode")
            }
            for call in (([struct { name: string, f: () -> unit }]) { struct { name: string, f: () -> unit } { name: "5 args", f: function() {
                logger.log_attrs(nil, slog::LEVEL_INFO, TEST_MESSAGE, slog::string_val("string", test_string), slog::int_val("status", test_int), slog::duration("duration", test_duration), slog::time("time", test_time), slog::any_val("error", test_error))
            } }, struct { name: string, f: () -> unit } { name: "5 args ctx", f: function() {
                logger.log_attrs(ctx, slog::LEVEL_INFO, TEST_MESSAGE, slog::string_val("string", test_string), slog::int_val("status", test_int), slog::duration("duration", test_duration), slog::time("time", test_time), slog::any_val("error", test_error))
            } }, struct { name: string, f: () -> unit } { name: "10 args", f: function() {
                logger.log_attrs(nil, slog::LEVEL_INFO, TEST_MESSAGE, slog::string_val("string", test_string), slog::int_val("status", test_int), slog::duration("duration", test_duration), slog::time("time", test_time), slog::any_val("event", test_event), slog::string_val("string", test_string), slog::int_val("status", test_int), slog::duration("duration", test_duration), slog::time("time", test_time), slog::any_val("event", test_event))
            } }, struct { name: string, f: () -> unit } { name: "40 args", f: function() {
                logger.log_attrs(nil, slog::LEVEL_INFO, TEST_MESSAGE, slog::string_val("string", test_string), slog::int_val("status", test_int), slog::duration("duration", test_duration), slog::time("time", test_time), slog::any_val("error", test_error), slog::string_val("string", test_string), slog::int_val("status", test_int), slog::duration("duration", test_duration), slog::time("time", test_time), slog::any_val("event", test_event), slog::string_val("string", test_string), slog::int_val("status", test_int), slog::duration("duration", test_duration), slog::time("time", test_time), slog::any_val("event", test_event), slog::string_val("string", test_string), slog::int_val("status", test_int), slog::duration("duration", test_duration), slog::time("time", test_time), slog::any_val("event", test_event), slog::string_val("string", test_string), slog::int_val("status", test_int), slog::duration("duration", test_duration), slog::time("time", test_time), slog::any_val("event", test_event), slog::string_val("string", test_string), slog::int_val("status", test_int), slog::duration("duration", test_duration), slog::time("time", test_time), slog::any_val("event", test_event), slog::string_val("string", test_string), slog::int_val("status", test_int), slog::duration("duration", test_duration), slog::time("time", test_time), slog::any_val("event", test_event), slog::string_val("string", test_string), slog::int_val("status", test_int), slog::duration("duration", test_duration), slog::time("time", test_time), slog::any_val("event", test_event))
            } } }) {
                b.run(call.name, function(mutable b: &testing::B) {
                    b.report_allocs()
                    b.run_parallel(function(mutable pb: &testing::PB) {
                        while pb.next() {
                            call.f()
                        }
                    })
                })
            }
        })
    }
}
