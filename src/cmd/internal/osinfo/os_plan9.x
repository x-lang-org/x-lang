// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build plan9

// X 0.0.3 — src/cmd/internal/osinfo/os_plan9.x
module osinfo

import os

// version returns the OS version name/number.
export function version() -> (string, Error) {
    let (b, err) = os::read_file("/dev/osversion")
    if err != nil {
        return ("", err)
    }
    return (b as string, nil)
}
