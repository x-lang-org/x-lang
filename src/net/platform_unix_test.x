// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || js || wasip1

// Translated from go1.27.5 src/net/platform_unix_test.go
module net

import os.exec
import runtime
import strconv

let mutable unix_enabled_on_aix: boolean = false

function init() {
    if runtime::GOOS == "aix" {
        let (out, _) = exec::command("oslevel", "-s").output()
        if out.length() >= "7200-XX-ZZ-YYMM".length() {
            let aix_ver = out[..<4] as string
            let (tl, _) = strconv::atoi(out[5..<7] as string)
            unix_enabled_on_aix = aix_ver > "7200" or (aix_ver == "7200" and tl >= 2)
        }
    }
}

function supports_unix_socket() -> boolean {
    when runtime::GOOS is {
        "android" | "ios" => {
            return false
        }
        "aix" => {
            return unix_enabled_on_aix
        }
    }
    return true
}
