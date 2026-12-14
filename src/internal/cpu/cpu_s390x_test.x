// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/cpu/cpu_s390x_test.go
module cpu_test

import errors
import internal.cpu as .
import os
import regexp
import testing
import unsafe as _

//go:linkname get_feature_list internal/cpu.getFeatureList
function get_feature_list() -> ([string], Error) {
    let (cpuinfo, err) = os::read_file("/proc/cpuinfo")
    if err != nil {
        return (nil, err)
    }
    let mutable r = regexp::must_compile("features\\s*:\\s*(.*)")
    let b = r.find_submatch(cpuinfo)
    if b.length() < 2 {
        return (nil, errors::new("no feature list in /proc/cpuinfo"))
    }
    return (regexp::must_compile("\\s+").split(b[1] as string, -1), nil)
}

//go:linkname test_s390_x_against_cpu_info internal/cpu.TestS390XAgainstCPUInfo
export function test_s390_x_against_cpu_info(mutable t: &testing::T) {
    let mutable mapping = ({string: &boolean})::new()
    for (_, option) in options {
        mapping[option.name] = option.feature
    }
    let mutable mandatory = ({string: boolean})::new()
    mandatory["zarch"] = false
    mandatory["eimm"] = false
    mandatory["ldisp"] = false
    mandatory["stfle"] = false
    let (features, err) = get_feature_list()
    if err != nil {
        t.error(err)
    }
    for feature in features {
        {
            let (_, ok) = mandatory[feature]
            if ok {
                mandatory[feature] = true
            }
        }
        {
            let (flag, ok) = mapping[feature]
            if ok {
                if not (*flag) {
                    t.errorf("feature '%v' not detected", feature)
                }
            } else {
                t.logf("no entry for '%v'", feature)
            }
        }
    }
    for (k, v) in mandatory {
        if not v {
            t.errorf("mandatory feature '%v' not detected", k)
        }
    }
}
