// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Metadata prints basic system metadata to include in test logs. This is
// separate from cmd/dist so it does not need to build with the bootstrap
// toolchain.
// This program is only used by cmd/dist. Add an "ignore" build tag so it
// is not installed. cmd/dist does "go run main.go" directly.
//go:build ignore

// Translated from go1.27.5 src/cmd/internal/metadata/main.go
module main

import cmd.internal.osinfo
import fmt
import internal.sysinfo
import runtime

function main() {
    fmt::printf("# GOARCH: %s\n", runtime::GOARCH)
    fmt::printf("# CPU: %s\n", sysinfo::cpu_name())
    fmt::printf("# GOOS: %s\n", runtime::GOOS)
    let (mutable ver, err) = osinfo::version()
    if err != nil {
        ver = fmt::sprintf("UNKNOWN: error determining OS version: %v", err)
    }
    fmt::printf("# OS Version: %s\n", ver)
}
