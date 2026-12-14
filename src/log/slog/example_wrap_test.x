// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/example_wrap_test.go
module slog_test

import context
import fmt
import log.slog
import os
import path.filepath
import runtime
import time

// infof is an example of a user-defined logging function that wraps slog.
// The log record contains the source position of the caller of Infof.
export function infof(mutable logger: &slog::Logger, format: string, args: [any]...) {
    if not logger.enabled(context::background(), slog::LEVEL_INFO) {
        return
    }
    let pcs: [uintptr; 1] = ([uintptr; 1])::zero()
    runtime::callers(2, pcs[..])
    let r = slog::new_record(time::now(), slog::LEVEL_INFO, fmt::sprintf(format, args...), pcs[0])
    _ = logger.handler().handle(context::background(), r)
}

export function example_wrapping() {
    let replace = function(groups: [string], a: slog::Attr) -> slog::Attr {
        if a.key == slog::TIME_KEY and groups.length() == 0 {
            return slog::Attr {}
        }
        if a.key == slog::SOURCE_KEY {
            let mutable source = assert_as<&slog::Source>(a.value.any())
            source.file = filepath::base(source.file)
        }
        return a
    }
    let logger = slog::new(slog::new_text_handler(os::stdout, &slog::HandlerOptions { add_source: true, replace_attr: replace }))
    infof(logger, "message, %s", "formatted")
}
