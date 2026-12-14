// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build openbsd

// Translated from go1.27.5 src/runtime/cgo/openbsd.go
module cgo

import unsafe as _

let mutable guard_local: uintptr

//go:linkname guard_local __guard_local
//go:cgo_export_dynamic __guard_local __guard_local
