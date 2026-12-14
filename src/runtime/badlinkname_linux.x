// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64 || arm64

// Translated from go1.27.5 src/runtime/badlinkname_linux.go
module runtime

import unsafe as _

//go:linkname vdso_clockgettime_sym runtime.vdsoClockgettimeSym
