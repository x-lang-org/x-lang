// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/pprof/vminfo_darwin.go
module pprof

import internal.byteorder
import os
import unsafe

//go:linkname is_executable runtime/pprof.isExecutable
function is_executable(protection: int32) -> boolean {
    return protection & VM_PROT_EXECUTE != 0 and protection & VM_PROT_READ != 0
}

//go:linkname mach_vm_info runtime/pprof.machVMInfo
// mach_vm_info uses the mach_vm_region region system call to add mapping entries
// for the text region of the running process.
function mach_vm_info(add_mapping: (uint64, uint64, uint64, string, string) -> unit) -> boolean {
    let mutable added = false
    let mutable addr: uint64 = 0x1
    loop {
        let mutable mem_region_size: uint64 = 0
        let mutable info = MachVMRegionBasicInfoData {}
        let kr = mach_vm_region(&addr, &mem_region_size, (&info) as unsafe::Pointer)
        if kr != 0 {
            if kr == MACH_SEND_INVALID_DEST {
                return true
            }
            return added
        }
        if is_executable(info.protection) {
            add_mapping(addr, addr + mem_region_size, byteorder::le_uint64(info.offset[..]), region_filename(addr), "")
            added = true
        }
        addr += mem_region_size
    }
}

//go:linkname region_filename runtime/pprof.regionFilename
function region_filename(address: uint64) -> string {
    let buf = ([byte])::with_length(MAXPATHLEN)
    let r = proc_regionfilename(os::getpid(), address, unsafe::slice_data(buf), buf.capacity() as int64)
    if r == 0 {
        return ""
    }
    return buf[..<r] as string
}

// mach_vm_region and proc_regionfilename are implemented by
// the runtime package (runtime/sys_darwin.go).
//go:noescape
extern function mach_vm_region(address: &uint64, region_size: &uint64, info: unsafe::Pointer) -> int32

//go:noescape
extern function proc_regionfilename(pid: integer, address: uint64, buf: &byte, buflen: int64) -> int32
