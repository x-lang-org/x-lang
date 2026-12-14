// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/example_test.go
module slog_test

import context
import log.slog
import net.http
import os
import time

export function example_group() {
    let (mutable r, _) = http::new_request("GET", "localhost", nil)
    let mutable logger = slog::new(slog::new_text_handler(os::stdout, &slog::HandlerOptions { replace_attr: function(groups: [string], a: slog::Attr) -> slog::Attr {
        if a.key == slog::TIME_KEY and groups.length() == 0 {
            return slog::Attr {}
        }
        return a
    } }))
    logger.info("finished", slog::group("req", slog::string_val("method", r.method), slog::string_val("url", r.url.string())), slog::int_val("status", http::STATUS_OK), slog::duration("duration", time::SECOND))
}

export function example_group_attrs() {
    let (mutable r, _) = http::new_request("POST", "localhost", http::no_body)
    let mutable logger = slog::new(slog::new_text_handler(os::stdout, &slog::HandlerOptions { level: slog::LEVEL_DEBUG, replace_attr: function(groups: [string], a: slog::Attr) -> slog::Attr {
        if a.key == slog::TIME_KEY and groups.length() == 0 {
            return slog::Attr {}
        }
        return a
    } }))
    let mutable attrs: [slog::Attr] = [slog::string_val("method", r.method)]
    attrs = attrs.appending(slog::string_val("url", r.url.string()))
    if r.method == "POST" {
        attrs = attrs.appending(slog::int_val("content-length", r.content_length as integer))
    }
    logger.log_attrs(context::background(), slog::LEVEL_INFO, "finished", slog::int_val("status", http::STATUS_OK), slog::group_attrs("req", attrs...))
    logger.log_attrs(context::background(), slog::LEVEL_INFO, "finished", slog::int_val("status", http::STATUS_OK), slog::group_attrs("", attrs...))
}
