// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/cpu/export_test.x
module cpu

import unsafe as _

//x:linkname options internal/cpu.Options
export let options = options_inner
