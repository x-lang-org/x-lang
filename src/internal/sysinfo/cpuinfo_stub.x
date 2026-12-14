// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !(darwin || freebsd || linux || netbsd || openbsd)

// X 0.0.1 — src/internal/sysinfo/cpuinfo_stub.x
module sysinfo

function os_cpu_info_name() -> string {
    return ""
}
