// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !(cgo && (aix || dragonfly || freebsd || (linux && !android) || netbsd || openbsd)) && !darwin

// Translated from go1.27.5 src/internal/testpty/pty_none.go
module testpty

import os

function open_inner() -> (&os::File, string, Error) {
    return (nil, "", err_not_supported)
}
