// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/proflabel.go
module runtime

import unsafe

//go:linkname label_sync runtime.labelSync
let mutable label_sync: uintptr

// runtime_set_prof_label should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/cloudwego/localsession
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname runtime_set_prof_label runtime/pprof.runtime_setProfLabel
function runtime_set_prof_label(labels: unsafe::Pointer) {
    if RACEENABLED {
        racereleasemerge((&label_sync) as unsafe::Pointer)
    }
    getg().labels = labels
}

// runtime_get_prof_label should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/cloudwego/localsession
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname runtime_get_prof_label runtime/pprof.runtime_getProfLabel
function runtime_get_prof_label() -> unsafe::Pointer {
    return getg().labels
}
