// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue76861/a.go
module issue76861

import "C" as c

export function issue76861() {
    c::issue76861()
}
