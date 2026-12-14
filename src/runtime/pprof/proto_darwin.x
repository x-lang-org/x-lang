// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/pprof/proto_darwin.go
module pprof

import errors
import unsafe as _

// ProfileBuilder.read_mapping adds a mapping entry for the text region of the running process.
// It uses the mach_vm_region region system call to add mapping entries for the
// text region of the running process. Note that currently no attempt is
// made to obtain the buildID information.
function (mutable b: &ProfileBuilder).read_mapping() {
    if not mach_vm_info(b.add_mapping) {
        b.add_mapping_entry(0, 0, 0, "", "", true)
    }
}

//go:linkname read_main_module_mapping runtime/pprof.readMainModuleMapping
function read_main_module_mapping() -> (uint64, uint64, string, string, Error) {
    let mutable start: uint64 = 0
    let mutable end: uint64 = 0
    let mutable exe: string = ""
    let mutable build_id: string = ""
    let mutable first = true
    let ok = mach_vm_info(function(lo: uint64, hi: uint64, off: uint64, file: string, build: string) {
        if first {
            (start, end) = (lo, hi)
            (exe, build_id) = (file, build)
        }
        first = false
    })
    if not ok {
        return (0, 0, "", "", errors::new("machVMInfo failed"))
    }
    return (start, end, exe, build_id, nil)
}
