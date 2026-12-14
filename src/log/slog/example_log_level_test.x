// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/example_log_level_test.go
module slog_test

import log
import log.slog
import os

// This example shows how to use slog.SetLogLoggerLevel to change the minimal level
// of the internal default handler for slog package before calling slog.SetDefault.
export function example_set_log_logger_level_log() {
    defer log::set_flags(log::flags())
    log::set_flags(0)
    defer log::set_output(log::writer())
    log::set_output(os::stdout)
    log::print("log debug")
    slog::debug("debug")
    slog::info("info")
    let current_log_level = slog::set_log_logger_level(slog::LEVEL_DEBUG)
    defer slog::set_log_logger_level(current_log_level)
    log::print("log debug")
    slog::debug("debug")
    slog::info("info")
}

// This example shows how to use slog.SetLogLoggerLevel to change the minimal level
// of the internal writer that uses the custom handler for log package after
// calling slog.SetDefault.
export function example_set_log_logger_level_slog() {
    let current_log_level = slog::set_log_logger_level(slog::LEVEL_ERROR)
    defer slog::set_log_logger_level(current_log_level)
    defer slog::set_default(slog::default())
    let remove_time = function(groups: [string], a: slog::Attr) -> slog::Attr {
        if a.key == slog::TIME_KEY and groups.length() == 0 {
            return slog::Attr {}
        }
        return a
    }
    slog::set_default(slog::new(slog::new_text_handler(os::stdout, &slog::HandlerOptions { replace_attr: remove_time })))
    log::print("error")
}
