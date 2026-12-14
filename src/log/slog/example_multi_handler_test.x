// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/example_multi_handler_test.go
module slog_test

import bytes
import log.slog
import os

export function example_multi_handler() {
    let remove_time = function(groups: [string], a: slog::Attr) -> slog::Attr {
        if a.key == slog::TIME_KEY and groups.length() == 0 {
            return slog::Attr {}
        }
        return a
    }
    let mutable text_buf = bytes::Buffer {}
    let mutable json_buf = bytes::Buffer {}
    let text_handler = slog::new_text_handler(&text_buf, &slog::HandlerOptions { replace_attr: remove_time })
    let json_handler = slog::new_json_handler(&json_buf, &slog::HandlerOptions { replace_attr: remove_time })
    let multi_handler = slog::new_multi_handler(text_handler, json_handler)
    let mutable logger = slog::new(multi_handler)
    logger.info("login", slog::string_val("name", "whoami"), slog::int_val("id", 42))
    os::stdout.write_string(text_buf.string())
    os::stdout.write_string(json_buf.string())
}
