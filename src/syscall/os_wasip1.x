// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/os_wasip1.go
module syscall

import unsafe as _

//go:linkname proc_exit syscall.ProcExit
//go:wasmimport wasi_snapshot_preview1 proc_exit
export extern function proc_exit(code: int32)
