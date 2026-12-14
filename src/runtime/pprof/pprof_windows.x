// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/pprof/pprof_windows.go
module pprof

import fmt
import internal.syscall.windows
import io
import syscall
import unsafe

//go:linkname add_max_rss runtime/pprof.addMaxRSS
function add_max_rss(w: io::Writer) {
    let mutable m = windows::PROCESS_MEMORY_COUNTERS {}
    let (p, _) = syscall::get_current_process()
    let err = windows::get_process_memory_info(p, &m, unsafe::sizeof(m) as uint32)
    if err == nil {
        fmt::fprintf(w, "# MaxRSS = %d\n", m.peak_working_set_size)
    }
}
