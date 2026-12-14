// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin && !ios

// Translated from go1.27.5 src/internal/cpu/cpu_darwin.go
module cpu

import unsafe as _

//go:linkname sysctlbyname_int32 internal/cpu.sysctlbynameInt32
// Pushed from runtime.
//go:noescape
extern function sysctlbyname_int32(name: [byte]) -> (int32, int32)

//go:linkname sysctlbyname_bytes internal/cpu.sysctlbynameBytes
// Pushed from runtime.
//go:noescape
extern function sysctlbyname_bytes(name: [byte], out: [byte]) -> int32

// sysctl_enabled should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/gopkg
// - github.com/songzhibin97/gkit
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname sysctl_enabled internal/cpu.sysctlEnabled
function sysctl_enabled(name: [byte]) -> boolean {
    let (ret, value) = sysctlbyname_int32(name)
    if ret < 0 {
        return false
    }
    return value > 0
}

//go:linkname darwin_kernel_version_check internal/cpu.darwinKernelVersionCheck
// darwin_kernel_version_check reports if Darwin kernel version is at
// least major.minor.patch.
// Code borrowed from x/sys/cpu.
function darwin_kernel_version_check(major: integer, minor: integer, patch: integer) -> boolean {
    let release: [byte; 256] = ([byte; 256])::zero()
    let ret = sysctlbyname_bytes("kern.osrelease\x00" as [byte], release[..])
    if ret < 0 {
        return false
    }
    let mutable mmp: [integer; 3] = ([integer; 3])::zero()
    let mutable c = 0
    label 'loop:
    for b in release[..] {
        when {
            b >= '0' and b <= '9' => {
                mmp[c] = 10 * mmp[c] + ((b - '0') as integer)
            }
            b == '.' => {
                c += 1
                if c > 2 {
                    return false
                }
            }
            b == 0 => {
                break 'loop
            }
            _ => {
                return false
            }
        }
    }
    if c != 2 {
        return false
    }
    return mmp[0] > major or (mmp[0] == major and (mmp[1] > minor or (mmp[1] == minor and mmp[2] >= patch)))
}
