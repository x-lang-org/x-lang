// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build amd64 || arm64

// X 0.0.3 — src/runtime/badlinkname_linux.x
module runtime

import unsafe as _

//x:linkname vdso_clockgettime_sym runtime.vdsoClockgettimeSym
