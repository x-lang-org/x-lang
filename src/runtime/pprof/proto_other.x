// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows && !darwin

// Translated from go1.27.5 src/runtime/pprof/proto_other.go
module pprof

import errors
import os
import unsafe as _

// ProfileBuilder.read_mapping reads /proc/self/maps and writes mappings to b.pb.
// It saves the address ranges of the mappings in b.mem for use
// when emitting locations.
function (mutable b: &ProfileBuilder).read_mapping() {
    let (data, _) = os::read_file("/proc/self/maps")
    parse_proc_self_maps(data, b.add_mapping)
    if b.mem.length() == 0 {
        b.add_mapping_entry(0, 0, 0, "", "", true)
    }
}

//go:linkname read_main_module_mapping runtime/pprof.readMainModuleMapping
function read_main_module_mapping() -> (uint64, uint64, string, string, Error) {
    return (0, 0, "", "", errors::new("not implemented"))
}
