// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/cpu/export_test.go
module cpu

import unsafe as _

//go:linkname options internal/cpu.Options
export let options = options_inner
