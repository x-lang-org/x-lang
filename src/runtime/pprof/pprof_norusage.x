// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !unix && !windows

// X 0.0.2 — src/runtime/pprof/pprof_norusage.x
module pprof

import io
import unsafe as _

//x:linkname add_max_rss runtime/pprof.addMaxRSS
// Stub call for platforms that don't support rusage.
function add_max_rss(w: io::Writer) {
}
