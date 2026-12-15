// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build openbsd

// X 0.0.2 — src/runtime/cgo/openbsd.x
module cgo

import unsafe as _

let mutable guard_local: uintptr

//x:linkname guard_local __guard_local
//x:cgo_export_dynamic __guard_local __guard_local
