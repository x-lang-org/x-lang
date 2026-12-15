// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/syscall/os_wasip1.x
module syscall

import unsafe as _

//x:linkname proc_exit syscall.ProcExit
//x:wasmimport wasi_snapshot_preview1 proc_exit
export extern function proc_exit(code: int32)
