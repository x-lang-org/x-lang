// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/pprof/pprof_windows.x
module pprof

import fmt
import internal.syscall.windows
import io
import syscall
import unsafe

//x:linkname add_max_rss runtime/pprof.addMaxRSS
function add_max_rss(w: io::Writer) {
    let mutable m = windows::PROCESS_MEMORY_COUNTERS {}
    let (p, _) = syscall::get_current_process()
    let err = windows::get_process_memory_info(p, &m, unsafe::sizeof(m) as uint32)
    if err == nil {
        fmt::fprintf(w, "# MaxRSS = %d\n", m.peak_working_set_size)
    }
}
