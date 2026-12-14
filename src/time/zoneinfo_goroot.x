// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !ios && !android

// Translated from go1.27.5 src/time/zoneinfo_goroot.go
module time

import unsafe as _

//go:linkname goroot_zone_source time.gorootZoneSource
function goroot_zone_source(goroot: string) -> (string, boolean) {
    if goroot == "" {
        return ("", false)
    }
    return (goroot + "/lib/time/zoneinfo.zip", true)
}
