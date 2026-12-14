// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/example_logvaluer_secret_test.go
module slog_test

import log.slog
import os

// A token is a secret value that grants permissions.
export type Token = string

// Token.log_value implements slog.LogValuer.
// It avoids revealing the token.
export function (Token).log_value() -> slog::Value {
    return slog::string_value("REDACTED_TOKEN")
}

// This example demonstrates a Value that replaces itself
// with an alternative representation to avoid revealing secrets.
export function example_log_valuer_secret() {
    let t = "shhhh!" as Token
    let remove_time = function(groups: [string], a: slog::Attr) -> slog::Attr {
        if a.key == slog::TIME_KEY and groups.length() == 0 {
            return slog::Attr {}
        }
        return a
    }
    let mutable logger = slog::new(slog::new_text_handler(os::stdout, &slog::HandlerOptions { replace_attr: remove_time }))
    logger.info("permission granted", "user", "Perry", "token", t)
}
