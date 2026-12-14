// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !cmd_go_bootstrap && !compiler_bootstrap
// Package telemetry is a shim package around the golang.org/x/telemetry
// and golang.org/x/telemetry/counter packages that has code build tagged
// out for cmd_go_bootstrap so that the bootstrap Go command does not
// depend on net (which is a dependency of golang.org/x/telemetry/counter
// on Windows).

// Translated from go1.27.5 src/cmd/internal/telemetry/telemetry.go
module telemetry

import os
import cmd.internal.telemetry.counter
import "golang.org/x/telemetry"

let mutable open_counters_called: boolean = false

let mutable maybe_child_called: boolean = false

// maybe_parent does a once a day check to see if the weekly reports are
// ready to be processed or uploaded, and if so, starts the telemetry child to
// do so. It should only be called by cmd/go, and only after OpenCounters and MaybeChild
// have already been called.
export function maybe_parent() {
    if not counter::open_called() or not maybe_child_called {
        panic("MaybeParent must be called after OpenCounters and MaybeChild")
    }
    telemetry::start(telemetry::Config { upload: true, telemetry_dir: os::getenv("TEST_TELEMETRY_DIR") })
}

// maybe_child executes the telemetry child logic if the calling program is
// the telemetry child process, and does nothing otherwise. It is meant to be
// called as the first thing in a program that uses telemetry.OpenCounters but cannot
// call telemetry.OpenCounters immediately when it starts.
export function maybe_child() {
    maybe_child_called = true
    telemetry::maybe_child(telemetry::Config { upload: true, telemetry_dir: os::getenv("TEST_TELEMETRY_DIR") })
}

// mode returns the current telemetry mode.
// The telemetry mode is a global value that controls both the local collection
// and uploading of telemetry data. Possible mode values are:
// - "on":    both collection and uploading is enabled
// - "local": collection is enabled, but uploading is disabled
// - "off":   both collection and uploading are disabled
// When mode is "on", or "local", telemetry data is written to the local file
// system and may be inspected with the [gotelemetry] command.
// If an error occurs while reading the telemetry mode from the file system,
// Mode returns the default value "local".
// [gotelemetry]: https://pkg.go.dev/golang.org/x/telemetry/cmd/gotelemetry
export function mode() -> string {
    return telemetry::mode()
}

// set_mode sets the global telemetry mode to the given value.
// See the documentation of `mode` for a description of the supported mode
// values.
// An error is returned if the provided mode value is invalid, or if an error
// occurs while persisting the mode value to the file system.
export function set_mode(mode: string) -> Error {
    return telemetry::set_mode(mode)
}

// dir returns the telemetry directory.
export function dir() -> string {
    return telemetry::dir()
}
