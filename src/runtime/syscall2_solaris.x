// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/syscall2_solaris.x
module runtime

import unsafe as _

//x:cgo_import_dynamic libc_chdir chdir "libc.so"
//x:cgo_import_dynamic libc_chroot chroot "libc.so"
//x:cgo_import_dynamic libc_close close "libc.so"
//x:cgo_import_dynamic libc_execve execve "libc.so"
//x:cgo_import_dynamic libc_fcntl fcntl "libc.so"
//x:cgo_import_dynamic libc_forkx forkx "libc.so"
//x:cgo_import_dynamic libc_gethostname gethostname "libc.so"
//x:cgo_import_dynamic libc_getpid getpid "libc.so"
//x:cgo_import_dynamic libc_ioctl ioctl "libc.so"
//x:cgo_import_dynamic libc_setgid setgid "libc.so"
//x:cgo_import_dynamic libc_setgroups setgroups "libc.so"
//x:cgo_import_dynamic libc_setrlimit setrlimit "libc.so"
//x:cgo_import_dynamic libc_setsid setsid "libc.so"
//x:cgo_import_dynamic libc_setuid setuid "libc.so"
//x:cgo_import_dynamic libc_setpgid setpgid "libc.so"
//x:cgo_import_dynamic libc_syscall syscall "libc.so"
//x:cgo_import_dynamic libc_wait4 wait4 "libc.so"
//x:cgo_import_dynamic libc_issetugid issetugid "libc.so"
//x:linkname libc_chdir libc_chdir
//x:linkname libc_chroot libc_chroot
//x:linkname libc_close libc_close
//x:linkname libc_execve libc_execve
//x:linkname libc_fcntl libc_fcntl
//x:linkname libc_forkx libc_forkx
//x:linkname libc_gethostname libc_gethostname
//x:linkname libc_getpid libc_getpid
//x:linkname libc_ioctl libc_ioctl
//x:linkname libc_setgid libc_setgid
//x:linkname libc_setgroups libc_setgroups
//x:linkname libc_setrlimit libc_setrlimit
//x:linkname libc_setsid libc_setsid
//x:linkname libc_setuid libc_setuid
//x:linkname libc_setpgid libc_setpgid
//x:linkname libc_syscall libc_syscall
//x:linkname libc_wait4 libc_wait4
//x:linkname libc_issetugid libc_issetugid
