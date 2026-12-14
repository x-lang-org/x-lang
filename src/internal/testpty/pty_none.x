// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !(cgo && (aix || dragonfly || freebsd || (linux && !android) || netbsd || openbsd)) && !darwin

// X 0.0.1 — src/internal/testpty/pty_none.x
module testpty

import os

function open_inner() -> (&os::File, string, Error) {
    return (nil, "", err_not_supported)
}
