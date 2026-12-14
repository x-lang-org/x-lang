// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/backdoor.go
module cgotest

import unsafe as _

//go:linkname locked_os_thread runtime.lockedOSThread
// extern runtime_lockedOSThread
extern function locked_os_thread() -> boolean
