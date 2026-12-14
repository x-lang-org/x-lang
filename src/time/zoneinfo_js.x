// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/time/zoneinfo_js.go
module time

import internal.strconv
import syscall.js
import unsafe as _

//go:linkname platform_zone_sources time.platformZoneSources
let platform_zone_sources = ["/usr/share/zoneinfo/", "/usr/share/lib/zoneinfo/", "/usr/lib/locale/TZ/"]

//go:linkname init_local time.initLocal
function init_local() {
    local_loc.name = "Local"
    let mutable z = Zone {}
    let d = js::global().get("Date").new()
    let mutable offset = d.call("getTimezoneOffset").int() * -1
    z.offset = offset * 60
    z.name = "UTC"
    if offset < 0 {
        z.name += "-"
        offset *= -1
    } else {
        z.name += "+"
    }
    z.name += strconv::itoa(offset / 60)
    let min = offset % 60
    if min != 0 {
        z.name += ":" + strconv::itoa(min)
    }
    local_loc.zone = [z]
}
