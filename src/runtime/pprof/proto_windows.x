// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/pprof/proto_windows.go
module pprof

import errors
import internal.syscall.windows
import os
import syscall
import unsafe as _

// ProfileBuilder.read_mapping adds memory mapping information to the profile.
function (mutable b: &ProfileBuilder).read_mapping() {
    let (snap, mutable err) = create_module_snapshot()
    if err != nil {
        b.add_mapping_entry(0, 0, 0, "", "", true)
        return
    }
    defer function() {
        _ = syscall::close_handle(snap)
    }()
    let mutable module_val = windows::ModuleEntry32 {}
    module_val.size = windows::SIZEOF_MODULE_ENTRY32 as uint32
    err = windows::module32_first(snap, &module_val)
    if err != nil {
        b.add_mapping_entry(0, 0, 0, "", "", true)
        return
    }
    while err == nil {
        let exe = syscall::utf16_to_string(module_val.exe_path[..])
        b.add_mapping_entry(module_val.mod_base_addr as uint64, (module_val.mod_base_addr as uint64) + (module_val.mod_base_size as uint64), 0, exe, pe_build_id(exe), false)
        err = windows::module32_next(snap, &module_val)
    }
}

//go:linkname read_main_module_mapping runtime/pprof.readMainModuleMapping
function read_main_module_mapping() -> (uint64, uint64, string, string, Error) {
    let mutable exe: string = ""
    let mutable err: Error = nil
    (exe, err) = os::executable()
    if err != nil {
        return (0, 0, "", "", err)
    }
    let mutable snap: syscall::Handle = 0
    (snap, err) = create_module_snapshot()
    if err != nil {
        return (0, 0, "", "", err)
    }
    defer function() {
        _ = syscall::close_handle(snap)
    }()
    let mutable module_val = windows::ModuleEntry32 {}
    module_val.size = windows::SIZEOF_MODULE_ENTRY32 as uint32
    err = windows::module32_first(snap, &module_val)
    if err != nil {
        return (0, 0, "", "", err)
    }
    return (module_val.mod_base_addr as uint64, (module_val.mod_base_addr as uint64) + (module_val.mod_base_size as uint64), exe, pe_build_id(exe), nil)
}

//go:linkname create_module_snapshot runtime/pprof.createModuleSnapshot
function create_module_snapshot() -> (syscall::Handle, Error) {
    loop {
        let (snap, err) = syscall::create_toolhelp32_snapshot(windows::TH32_CS_SNAPMODULE | windows::TH32_CS_SNAPMODULE32, syscall::getpid() as uint32)
        {
            let (errno, ok) = errors::as_type<syscall::Errno>(err)
            if ok and errno == windows::ERROR_BAD_LENGTH {
                continue
            }
        }
        return (snap, err)
    }
}
