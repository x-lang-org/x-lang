// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || freebsd || netbsd || openbsd

// X 0.0.3 — src/internal/sysinfo/cpuinfo_bsd.x
module sysinfo

import syscall

function os_cpu_info_name() -> string {
    let (cpu, _) = syscall::sysctl("machdep.cpu.brand_string")
    return cpu
}
