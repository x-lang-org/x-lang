// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/example_logvaluer_group_test.go
module slog_test

import log.slog

export struct Name {
    export first: string,
    export last: string,
}

// Name.log_value implements slog.LogValuer.
// It returns a group containing the fields of
// the Name, so that they appear together in the log output.
export function (n: Name).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("first", n.first), slog::string_val("last", n.last))
}

export function example_log_valuer_group() {
    let n = Name { first: "Perry", last: "Platypus" }
    slog::info("mission accomplished", "agent", n)
}
