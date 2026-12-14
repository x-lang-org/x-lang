// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !linux || !cgo

// Translated from go1.27.5 src/crypto/internal/sysrand/internal/seccomp/seccomp_unsupported.go
module seccomp

import errors

export function disable_getrandom() -> Error {
    return errors::new("disabling getrandom is not supported on this system")
}
