// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && gc

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue9400/stubs.go
module issue9400

import unsafe as _

//go:linkname baton cmd/cgo/internal/test/issue9400.Baton
export let mutable baton: int32

//go:linkname rewind_and_setgid cmd/cgo/internal/test/issue9400.RewindAndSetgid
export extern function rewind_and_setgid()
