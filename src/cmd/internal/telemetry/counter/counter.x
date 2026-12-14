// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !cmd_go_bootstrap && !compiler_bootstrap

// Translated from go1.27.5 src/cmd/internal/telemetry/counter/counter.go
module counter

import flag
import os
import "golang.org/x/telemetry/counter"

let mutable open_called_inner: boolean = false

export function open_called() -> boolean {
    return open_called_inner
}

// open opens the counter files for writing if telemetry is supported
// on the current platform (and does nothing otherwise).
export function open() {
    open_called_inner = true
    counter::open_dir(os::getenv("TEST_TELEMETRY_DIR"))
}

// inc increments the counter with the given name.
export function inc(name: string) {
    counter::inc(name)
}

// new returns a counter with the given name.
export function new(name: string) -> &counter::Counter {
    return counter::new(name)
}

// new_stack returns a new stack counter with the given name and depth.
export function new_stack(name: string, depth: integer) -> &counter::StackCounter {
    return counter::new_stack(name, depth)
}

// count_flags creates a counter for every flag that is set
// and increments the counter. The name of the counter is
// the concatenation of prefix and the flag name.
export function count_flags(prefix: string, flag_set: flag::FlagSet) {
    counter::count_flags(prefix, flag_set)
}

// count_flag_value creates a counter for the flag value
// if it is set and increments the counter. The name of the
// counter is the concatenation of prefix, the flagName, ":",
// and value.String() for the flag's value.
export function count_flag_value(prefix: string, mutable flag_set: flag::FlagSet, flag_name: string) {
    flag_set.visit(function(f: &flag::Flag) {
        if f.name == flag_name {
            counter::new(prefix + f.name + ":" + f.value.string()).inc()
        }
    })
}
