// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/example_custom_levels_test.go
module slog_test

import context
import log.slog
import os

// This example demonstrates using custom log levels and custom log level names.
// In addition to the default log levels, it introduces Trace, Notice, and
// Emergency levels. The ReplaceAttr changes the way levels are printed for both
// the standard log levels and the custom log levels.
export function example_handler_options_custom_levels() {
    const LEVEL_TRACE = (-8) as slog::Level
    const LEVEL_DEBUG = slog::LEVEL_DEBUG
    const LEVEL_INFO = slog::LEVEL_INFO
    const LEVEL_NOTICE = 2 as slog::Level
    const LEVEL_WARNING = slog::LEVEL_WARN
    const LEVEL_ERROR = slog::LEVEL_ERROR
    const LEVEL_EMERGENCY = 12 as slog::Level
    let th = slog::new_text_handler(os::stdout, &slog::HandlerOptions { level: LEVEL_TRACE, replace_attr: function(groups: [string], mutable a: slog::Attr) -> slog::Attr {
        if a.key == slog::TIME_KEY {
            return slog::Attr {}
        }
        if a.key == slog::LEVEL_KEY {
            a.key = "sev"
            let level = assert_as<slog::Level>(a.value.any())
            when {
                level < LEVEL_DEBUG => {
                    a.value = slog::string_value("TRACE")
                }
                level < LEVEL_INFO => {
                    a.value = slog::string_value("DEBUG")
                }
                level < LEVEL_NOTICE => {
                    a.value = slog::string_value("INFO")
                }
                level < LEVEL_WARNING => {
                    a.value = slog::string_value("NOTICE")
                }
                level < LEVEL_ERROR => {
                    a.value = slog::string_value("WARNING")
                }
                level < LEVEL_EMERGENCY => {
                    a.value = slog::string_value("ERROR")
                }
                _ => {
                    a.value = slog::string_value("EMERGENCY")
                }
            }
        }
        return a
    } })
    let mutable logger = slog::new(th)
    let ctx = context::background()
    logger.log(ctx, LEVEL_EMERGENCY, "missing pilots")
    logger.error("failed to start engines", "err", "missing fuel")
    logger.warn("falling back to default value")
    logger.log(ctx, LEVEL_NOTICE, "all systems are running")
    logger.info("initiating launch")
    logger.debug("starting background job")
    logger.log(ctx, LEVEL_TRACE, "button clicked")
}
