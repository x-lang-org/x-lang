// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/log/slog/example_discard_test.x
module slog_test

import log.slog
import os

export function example_discard_handler() {
    let remove_time = function(groups: [string], a: slog::Attr) -> slog::Attr {
        if a.key == slog::TIME_KEY and groups.length() == 0 {
            return slog::Attr {}
        }
        return a
    }
    let mutable logger1 = slog::new(slog::new_text_handler(os::stdout, &slog::HandlerOptions { replace_attr: remove_time }))
    logger1.info("message 1")
    let mutable logger2 = slog::new(slog::discard_handler)
    logger2.info("message 2")
}
