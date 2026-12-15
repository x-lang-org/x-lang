// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !ios && !android

// X 0.0.3 — src/time/zoneinfo_goroot.x
module time

import unsafe as _

//x:linkname goroot_zone_source_inner time.gorootZoneSource
function goroot_zone_source_inner(goroot: string) -> (string, boolean) {
    if goroot == "" {
        return ("", false)
    }
    return (goroot + "/lib/time/zoneinfo.zip", true)
}
