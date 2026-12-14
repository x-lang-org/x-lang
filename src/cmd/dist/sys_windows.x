// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/dist/sys_windows.go
module main

import syscall
import unsafe

let mutable modkernel32 = syscall::new_lazy_dll("kernel32.dll")

//go:linkname proc_get_system_info cmd/dist.procGetSystemInfo
let mutable proc_get_system_info = modkernel32.new_proc("GetSystemInfo")

// see https://learn.microsoft.com/en-us/windows/win32/api/sysinfoapi/ns-sysinfoapi-system_info
struct Systeminfo {
    w_processor_architecture: uint16,
    w_reserved: uint16,
    dw_page_size: uint32,
    lp_minimum_application_address: uintptr,
    lp_maximum_application_address: uintptr,
    dw_active_processor_mask: uintptr,
    dw_number_of_processors: uint32,
    dw_processor_type: uint32,
    dw_allocation_granularity: uint32,
    w_processor_level: uint16,
    w_processor_revision: uint16,
}

export const PROCESSOR_ARCHITECTURE_AMD64 = 9

export const PROCESSOR_ARCHITECTURE_INTEL = 0

export const PROCESSOR_ARCHITECTURE_ARM64 = 12

export const PROCESSOR_ARCHITECTURE_IA64 = 6

let mutable sysinfo: Systeminfo

function sysinit() {
    syscall::syscall(proc_get_system_info.addr(), 1, (&sysinfo) as unsafe::Pointer as uintptr, 0, 0)
    when sysinfo.w_processor_architecture is {
        PROCESSOR_ARCHITECTURE_AMD64 => {
            gohostarch = "amd64"
        }
        PROCESSOR_ARCHITECTURE_INTEL => {
            gohostarch = "386"
        }
        PROCESSOR_ARCHITECTURE_ARM64 => {
            gohostarch = "arm64"
        }
        _ => {
            fatalf("unknown processor architecture")
        }
    }
}
