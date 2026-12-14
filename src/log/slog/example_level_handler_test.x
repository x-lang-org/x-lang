// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/example_level_handler_test.go
module slog_test

import context
import log.slog
import os

// A LevelHandler wraps a Handler with an Enabled method
// that returns false for levels below a minimum.
export struct LevelHandler {
    level: slog::Leveler,
    handler_field: slog::Handler,
}

// new_level_handler returns a LevelHandler with the given level.
// All methods except Enabled delegate to h.
export function new_level_handler(level: slog::Leveler, mutable h: slog::Handler) -> &LevelHandler {
    {
        let (mutable lh, ok) = try_as<&LevelHandler>(h)
        if ok {
            h = lh.handler()
        }
    }
    return &LevelHandler { level: level, handler_field: h }
}

// LevelHandler.enabled implements Handler.Enabled by reporting whether
// level is at least as large as h's level.
export function (h: &LevelHandler).enabled(_: context::Context, level: slog::Level) -> boolean {
    return level >= h.level.level()
}

// LevelHandler.handle implements Handler.Handle.
export function (h: &LevelHandler).handle(ctx: context::Context, r: slog::Record) -> Error {
    return h.handler_field.handle(ctx, r)
}

// LevelHandler.with_attrs implements Handler.WithAttrs.
export function (h: &LevelHandler).with_attrs(attrs: [slog::Attr]) -> slog::Handler {
    return new_level_handler(h.level, h.handler_field.with_attrs(attrs))
}

// LevelHandler.with_group implements Handler.WithGroup.
export function (h: &LevelHandler).with_group(name: string) -> slog::Handler {
    return new_level_handler(h.level, h.handler_field.with_group(name))
}

// LevelHandler.handler returns the Handler wrapped by h.
export function (h: &LevelHandler).handler() -> slog::Handler {
    return h.handler_field
}

// This example shows how to Use a LevelHandler to change the level of an
// existing Handler while preserving its other behavior.
// This example demonstrates increasing the log level to reduce a logger's
// output.
// Another typical use would be to decrease the log level (to LevelDebug, say)
// during a part of the program that was suspected of containing a bug.
export function example_handler_level_handler() {
    let remove_time = function(groups: [string], a: slog::Attr) -> slog::Attr {
        if a.key == slog::TIME_KEY and groups.length() == 0 {
            return slog::Attr {}
        }
        return a
    }
    let th = slog::new_text_handler(os::stdout, &slog::HandlerOptions { replace_attr: remove_time })
    let mutable logger = slog::new(new_level_handler(slog::LEVEL_WARN, th))
    logger.info("not printed")
    logger.warn("printed")
}
