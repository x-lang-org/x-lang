// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package sysinfo implements high level hardware information gathering
// that can be used for debugging or information purposes.

// Translated from go1.27.5 src/internal/sysinfo/sysinfo.go
module sysinfo

import internal.cpu
import sync

export let cpu_name = sync::once_value(function() -> string {
    {
        let name = cpu::name()
        if name != "" {
            return name
        }
    }
    {
        let name = os_cpu_info_name()
        if name != "" {
            return name
        }
    }
    return ""
})
