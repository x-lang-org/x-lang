// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js

// Translated from go1.27.5 src/cmd/internal/osinfo/os_js.go
module osinfo

import fmt
import syscall.js

// version returns the OS version name/number.
export function version() -> (string, Error) {
    {
        let (v, ok) = node()
        if ok {
            return ("Node.js " + v, nil)
        }
    }
    return ("", fmt::errorf("unrecognized environment"))
}

function node() -> (string, boolean) {
    let p = js::global().get("process")
    if p.is_undefined() {
        return ("", false)
    }
    let v = p.get("version")
    if v.is_undefined() {
        return ("", false)
    }
    return (v.string(), true)
}
