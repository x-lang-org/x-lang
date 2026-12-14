// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !linux

// Translated from go1.27.5 src/runtime/cgroup_stubs.go
module runtime

function default_gomaxprocs_init() {
}

function default_gomaxprocs_update_godebug() {
}

function default_gomaxprocs(ncpu: int32) -> int32 {
    let mutable procs = ncpu
    if procs <= 0 {
        procs = get_cpu_count()
    }
    return procs
}
