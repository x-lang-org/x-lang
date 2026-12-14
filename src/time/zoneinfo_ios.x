// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ios

// Translated from go1.27.5 src/time/zoneinfo_ios.go
module time

import syscall
import unsafe as _

//go:linkname platform_zone_sources time.platformZoneSources
let mutable platform_zone_sources: [string]

//go:linkname goroot_zone_source time.gorootZoneSource
function goroot_zone_source(goroot: string) -> (string, boolean) {
    let mutable roots: [string] = nil
    if goroot != "" {
        roots = roots.appending(goroot + "/lib/time")
    }
    let (wd, err) = syscall::getwd()
    if err == nil {
        roots = roots.appending(wd)
    }
    for r in roots {
        let mutable st = syscall::Stat_t {}
        let (fd, err) = syscall::open(r, syscall::O_RDONLY, 0)
        if err != nil {
            continue
        }
        defer syscall::close(fd)
        {
            let err = syscall::fstat(fd, &st)
            if err == nil {
                return (r + "/zoneinfo.zip", true)
            }
        }
    }
    return ("", false)
}

//go:linkname init_local time.initLocal
function init_local() {
    local_loc = *utc
}
