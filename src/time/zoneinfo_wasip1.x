// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/zoneinfo_wasip1.go
module time

// in wasip1 zoneinfo is managed by the runtime.
let platform_zone_sources = []

function init_local() {
    local_loc.name = "Local"
}
