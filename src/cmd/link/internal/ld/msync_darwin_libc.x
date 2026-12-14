// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin

// Translated from go1.27.5 src/cmd/link/internal/ld/msync_darwin_libc.go
module ld

import unsafe as _

//go:linkname msync syscall.msync
extern function msync(b: [byte], flags: integer) -> Error
