// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build windows

// X 0.0.3 — src/os/exec/internal/fdtest/exists_windows.x
module fdtest

// exists is not implemented on windows and panics.
export function exists(fd: uintptr) -> boolean {
    panic("unimplemented")
}
