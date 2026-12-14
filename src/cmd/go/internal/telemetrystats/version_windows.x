// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !cmd_go_bootstrap && windows

// Translated from go1.27.5 src/cmd/go/internal/telemetrystats/version_windows.go
module telemetrystats

import fmt
import internal.syscall.windows
import cmd.internal.telemetry.counter

function increment_version_counters() {
    let (major, minor, build) = windows::version()
    counter::inc(fmt::sprintf("go/platform/host/windows/major-version:%d", major))
    counter::inc(fmt::sprintf("go/platform/host/windows/version:%d-%d", major, minor))
    counter::inc(fmt::sprintf("go/platform/host/windows/build:%d", build))
}
