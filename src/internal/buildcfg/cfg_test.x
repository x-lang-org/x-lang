// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/buildcfg/cfg_test.go
module buildcfg

import os
import testing

export function test_config_flags(mutable t: &testing::T) {
    os::setenv("GOAMD64", "v1")
    if goamd64_inner() != 1 {
        t.common.errorf("Wrong parsing of GOAMD64=v1")
    }
    os::setenv("GOAMD64", "v4")
    if goamd64_inner() != 4 {
        t.common.errorf("Wrong parsing of GOAMD64=v4")
    }
    error = nil
    os::setenv("GOAMD64", "1")
    {
        goamd64_inner()
        if error == nil {
            t.common.errorf("Wrong parsing of GOAMD64=1")
        }
    }
    os::setenv("GORISCV64", "rva20u64")
    if goriscv64_inner() != 20 {
        t.common.errorf("Wrong parsing of RISCV64=rva20u64")
    }
    os::setenv("GORISCV64", "rva22u64")
    if goriscv64_inner() != 22 {
        t.common.errorf("Wrong parsing of RISCV64=rva22u64")
    }
    os::setenv("GORISCV64", "rva23u64")
    if goriscv64_inner() != 23 {
        t.common.errorf("Wrong parsing of RISCV64=rva23u64")
    }
    error = nil
    os::setenv("GORISCV64", "rva22")
    {
        _ = goriscv64_inner()
        if error == nil {
            t.common.errorf("Wrong parsing of RISCV64=rva22")
        }
    }
    error = nil
    os::setenv("GOARM64", "v7.0")
    {
        _ = goarm64_inner()
        if error == nil {
            t.common.errorf("Wrong parsing of GOARM64=7.0")
        }
    }
    error = nil
    os::setenv("GOARM64", "8.0")
    {
        _ = goarm64_inner()
        if error == nil {
            t.common.errorf("Wrong parsing of GOARM64=8.0")
        }
    }
    error = nil
    os::setenv("GOARM64", "v8.0,lsb")
    {
        _ = goarm64_inner()
        if error == nil {
            t.common.errorf("Wrong parsing of GOARM64=v8.0,lsb")
        }
    }
    os::setenv("GOARM64", "v8.0,lse")
    if goarm64_inner().version != "v8.0" or goarm64_inner().lse != true or goarm64_inner().crypto != false {
        t.common.errorf("Wrong parsing of GOARM64=v8.0,lse")
    }
    os::setenv("GOARM64", "v8.0,crypto")
    if goarm64_inner().version != "v8.0" or goarm64_inner().lse != false or goarm64_inner().crypto != true {
        t.common.errorf("Wrong parsing of GOARM64=v8.0,crypto")
    }
    os::setenv("GOARM64", "v8.0,crypto,lse")
    if goarm64_inner().version != "v8.0" or goarm64_inner().lse != true or goarm64_inner().crypto != true {
        t.common.errorf("Wrong parsing of GOARM64=v8.0,crypto,lse")
    }
    os::setenv("GOARM64", "v8.0,lse,crypto")
    if goarm64_inner().version != "v8.0" or goarm64_inner().lse != true or goarm64_inner().crypto != true {
        t.common.errorf("Wrong parsing of GOARM64=v8.0,lse,crypto")
    }
    os::setenv("GOARM64", "v9.0")
    if goarm64_inner().version != "v9.0" or goarm64_inner().lse != true or goarm64_inner().crypto != false {
        t.common.errorf("Wrong parsing of GOARM64=v9.0")
    }
}

export function test_goarm64_features_supports(mutable t: &testing::T) {
    let (g, _) = parse_goarm64("v9.3")
    if not g.supports("v9.3") {
        t.common.errorf("Wrong goarm64Features.Supports for v9.3, v9.3")
    }
    if g.supports("v9.4") {
        t.common.errorf("Wrong goarm64Features.Supports for v9.3, v9.4")
    }
    if not g.supports("v8.8") {
        t.common.errorf("Wrong goarm64Features.Supports for v9.3, v8.8")
    }
    if g.supports("v8.9") {
        t.common.errorf("Wrong goarm64Features.Supports for v9.3, v8.9")
    }
    if g.supports(",lse") {
        t.common.errorf("Wrong goarm64Features.Supports for v9.3, ,lse")
    }
}

export function test_gogoarch_tags(mutable t: &testing::T) {
    let old_goarch = goarch
    let old_goarm64 = goarm64
    goarch = "arm64"
    os::setenv("GOARM64", "v9.5")
    goarm64 = goarm64_inner()
    let tags = gogoarch_tags()
    let want = [
        "arm64.v9.0", "arm64.v9.1", "arm64.v9.2", "arm64.v9.3", "arm64.v9.4", "arm64.v9.5",
        "arm64.v8.0", "arm64.v8.1", "arm64.v8.2", "arm64.v8.3", "arm64.v8.4", "arm64.v8.5",
        "arm64.v8.6", "arm64.v8.7", "arm64.v8.8", "arm64.v8.9"
    ]
    if tags.length() != want.length() {
        t.common.errorf("Wrong number of tags for GOARM64=v9.5")
    } else {
        for (i, v) in tags {
            if v != want[i] {
                t.common.error("Wrong tags for GOARM64=v9.5")
                break
            }
        }
    }
    goarch = old_goarch
    goarm64 = old_goarm64
}

let good_fips = ["v1.0.0", "v1.0.1", "v1.2.0", "v1.2.3"]

let bad_fips = ["v1.0.0-fips", "v1.0.0+fips", "1.0.0", "x1.0.0"]

export function test_is_fips_version(mutable t: &testing::T) {
    for s in good_fips {
        if not is_fips_version(s) {
            t.common.errorf("isFIPSVersion(%q) = false, want true", s)
        }
    }
    // truncated
    const V = "v1.2.3"
    {
        let mutable i = 0
        while i < V.length() {
            if is_fips_version(V[..<i]) {
                t.common.errorf("isFIPSVersion(%q) = true, want false", V[..<i])
            }
            i += 1
        }
    }
    for s in bad_fips {
        if is_fips_version(s) {
            t.common.errorf("isFIPSVersion(%q) = true, want false", s)
        }
    }
}
