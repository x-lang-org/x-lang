// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.3 — src/syscall/badlinkname_unix.x
module syscall

import unsafe as _

//x:linkname getsockopt syscall.getsockopt
//x:linkname setsockopt syscall.setsockopt
