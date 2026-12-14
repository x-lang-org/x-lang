// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/cmd/internal/osinfo/os_wasip1.go
module osinfo

import errors
import fmt

// version returns the OS version name/number.
export function version() -> (string, Error) {
    return ("", fmt::errorf("unable to determine OS version: %w", errors::err_unsupported))
}
