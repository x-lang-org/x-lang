// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux

// Translated from go1.27.5 src/runtime/set_vma_name_linux.go
module runtime

import internal.runtime.atomic
import internal.runtime.syscall.linux
import unsafe

//go:linkname pr_set_vma_unsupported runtime.prSetVMAUnsupported
let mutable pr_set_vma_unsupported: atomic::Bool

//go:linkname set_vma_name_supported runtime.setVMANameSupported
function set_vma_name_supported() -> boolean {
    return not pr_set_vma_unsupported.load()
}

//go:linkname set_vma_name runtime.setVMAName
// set_vma_name calls prctl(PR_SET_VMA, PR_SET_VMA_ANON_NAME, start, len, name)
function set_vma_name(start: unsafe::Pointer, length: uintptr, name: string) {
    if debug.decoratemappings == 0 or not set_vma_name_supported() {
        return
    }
    let mutable sys_name: [byte; 80] = ([byte; 80])::zero()
    let n = sys_name[..].copy_from(" Go: ")
    sys_name[n..<79].copy_from(name)
    let (_, _, err) = linux::syscall6(linux::SYS_PRCTL, linux::PR_SET_VMA, linux::PR_SET_VMA_ANON_NAME, start as uintptr, length, (&sys_name[0]) as unsafe::Pointer as uintptr, 0)
    if err == EINVAL {
        pr_set_vma_unsupported.store(true)
    }
}
