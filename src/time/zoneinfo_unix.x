// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix && !ios && !android
// Parse "zoneinfo" time zone file.
// This is a fairly standard file format used on OS X, Linux, BSD, Sun, and others.
// See tzfile(5), https://en.wikipedia.org/wiki/Zoneinfo,
// and ftp://munnari.oz.au/pub/oldtz/

// Translated from go1.27.5 src/time/zoneinfo_unix.go
module time

import syscall
import unsafe as _

//go:linkname platform_zone_sources time.platformZoneSources
// Many systems use /usr/share/zoneinfo, Solaris 2 has
// /usr/share/lib/zoneinfo, IRIX 6 has /usr/lib/locale/TZ,
// NixOS has /etc/zoneinfo.
let platform_zone_sources = ["/usr/share/zoneinfo/", "/usr/share/lib/zoneinfo/", "/usr/lib/locale/TZ/", "/etc/zoneinfo"]

//go:linkname init_local time.initLocal
function init_local() {
    let (mutable tz, ok) = syscall::getenv("TZ")
    when {
        not ok => {
            let (z, err) = load_location_inner("localtime", ["/etc"])
            if err == nil {
                local_loc = *z
                local_loc.name = "Local"
                return
            }
        }
        tz != "" => {
            if tz[0] == ':' {
                tz = tz[1..]
            }
            if tz != "" and tz[0] == '/' {
                {
                    let (z, err) = load_location_inner(tz, [""])
                    if err == nil {
                        local_loc = *z
                        if tz == "/etc/localtime" {
                            local_loc.name = "Local"
                        } else {
                            local_loc.name = tz
                        }
                        return
                    }
                }
            } else if tz != "" and tz != "UTC" {
                {
                    let (z, err) = load_location_inner(tz, platform_zone_sources)
                    if err == nil {
                        local_loc = *z
                        return
                    }
                }
            }
        }
    }
    local_loc.name = "UTC"
}
