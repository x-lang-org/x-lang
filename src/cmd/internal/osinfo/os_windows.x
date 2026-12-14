// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build windows

// X 0.0.1 — src/cmd/internal/osinfo/os_windows.x
module osinfo

import fmt
import internal.syscall.windows

// version returns the OS version name/number.
export function version() -> (string, Error) {
    let (major, minor, build) = windows::version()
    return (fmt::sprintf("%d.%d.%d", major, minor, build), nil)
}
