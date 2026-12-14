// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin

// X 0.0.1 — src/cmd/link/internal/ld/msync_darwin_libc.x
module ld

import unsafe as _

//x:linkname msync syscall.msync
extern function msync(b: [byte], flags: integer) -> Error
