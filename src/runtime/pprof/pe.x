// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/pprof/pe.go
module pprof

import os
import unsafe as _

//go:linkname pe_build_id runtime/pprof.peBuildID
// pe_build_id returns a best effort unique ID for the named executable.
// It would be wasteful to calculate the hash of the whole file,
// instead use the binary name and the last modified time for the buildid.
function pe_build_id(file: string) -> string {
    let (s, err) = os::stat(file)
    if err != nil {
        return file
    }
    return file + s.mod_time().string()
}
