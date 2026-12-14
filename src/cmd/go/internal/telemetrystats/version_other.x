// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !cmd_go_bootstrap && !unix && !windows

// Translated from go1.27.5 src/cmd/go/internal/telemetrystats/version_other.go
module telemetrystats

import cmd.internal.telemetry.counter

function increment_version_counters() {
    counter::inc("go/platform:version-not-supported")
}
