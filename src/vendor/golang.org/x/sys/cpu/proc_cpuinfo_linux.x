// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && arm64

// X 0.0.1 — src/vendor/golang.org/x/sys/cpu/proc_cpuinfo_linux.x
module cpu

import errors
import io
import os
import strings
import unsafe as _

//x:linkname read_linux_proc_cpu_info vendor/golang.org/x/sys/cpu.readLinuxProcCPUInfo
function read_linux_proc_cpu_info() -> Error {
    let (mutable f, mutable err) = os::open("/proc/cpuinfo")
    if err != nil {
        return err
    }
    defer f.close()
    let buf: [byte; 1 << 10] = ([byte; 1024])::zero()
    let (n, _re_0_1) = io::read_full(f, buf[..])
    err = _re_0_1
    if err != nil and err != io::err_unexpected_eof {
        return err
    }
    let mutable in = buf[..<n] as string
    const FEATURES = "\nFeatures	: "
    let i = strings::index(in, FEATURES)
    if i == -1 {
        return errors::new("no CPU features found")
    }
    in = in[i + FEATURES.length()..]
    {
        let i = strings::index(in, "\n")
        if i != -1 {
            in = in[..<i]
        }
    }
    let mutable m = ({string: &boolean})::new()
    init_options()
    for o in options {
        m[o.name] = o.feature
    }
    m["evtstrm"] = &arm64.has_evtstrm
    for f in strings::fields(in) {
        {
            let (mutable p, ok) = m[f]
            if ok {
                *p = true
            }
        }
    }
    return nil
}
