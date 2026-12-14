// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cmd_go_bootstrap || compiler_bootstrap

// Translated from go1.27.5 src/cmd/internal/telemetry/telemetry_bootstrap.go
module telemetry

export function maybe_parent() {
}

export function maybe_child() {
}

export function mode() -> string {
    return ""
}

export function set_mode(mode: string) -> Error {
    return nil
}

export function dir() -> string {
    return ""
}
