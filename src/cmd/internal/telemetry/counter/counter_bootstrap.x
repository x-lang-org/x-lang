// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cmd_go_bootstrap || compiler_bootstrap

// Translated from go1.27.5 src/cmd/internal/telemetry/counter/counter_bootstrap.go
module counter

import flag

struct DummyCounter {}

export function (dc: DummyCounter).inc() {
}

export function open() {
}

export function inc(name: string) {
}

export function new(name: string) -> DummyCounter {
    return DummyCounter {}
}

export function new_stack(name: string, depth: integer) -> DummyCounter {
    return DummyCounter {}
}

export function count_flags(name: string, flag_set: flag::FlagSet) {
}

export function count_flag_value(prefix: string, flag_set: flag::FlagSet, flag_name: string) {
}
