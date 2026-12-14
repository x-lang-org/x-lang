// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/os/exec/internal/fdtest/exists_windows.go
module fdtest

// exists is not implemented on windows and panics.
export function exists(fd: uintptr) -> boolean {
    panic("unimplemented")
}
