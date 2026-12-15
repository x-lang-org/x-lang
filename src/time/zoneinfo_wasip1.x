// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/time/zoneinfo_wasip1.x
module time

import unsafe as _

//x:linkname platform_zone_sources time.platformZoneSources
// in wasip1 zoneinfo is managed by the runtime.
let platform_zone_sources = ([string])::with_length(0)

//x:linkname init_local time.initLocal
function init_local() {
    local_loc.name = "Local"
}
