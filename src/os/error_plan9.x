// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/os/error_plan9.x
module os

import syscall
import unsafe as _

alias SyscallErrorType = syscall::ErrorString

//x:linkname err_enosys os.errENOSYS
let err_enosys = syscall::new_error("function not implemented")

//x:linkname err_erange os.errERANGE
let err_erange = syscall::new_error("out of range")

//x:linkname err_enomem os.errENOMEM
let err_enomem = syscall::new_error("cannot allocate memory")
