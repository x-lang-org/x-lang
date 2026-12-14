// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/dnsclient_test.go
module net

import testing

function check_distribution(mutable t: &testing::T, data: [&SRV], margin: float) {
    let mutable sum = 0
    for srv in data {
        sum += srv.weight as integer
    }
    let mutable results = ({string: integer})::new()
    let count = 10000
    {
        let mutable j = 0
        while j < count {
            let d = ([&SRV])::with_length(data.length())
            d.copy_from(data)
            (d as ByPriorityWeight).shuffle_by_weight()
            let key = d[0].target
            results[key] = results[key] + 1
            j += 1
        }
    }
    let actual = results[data[0].target]
    let expected = (count as float) * (data[0].weight as float) / (sum as float)
    let mutable diff = (actual as float) - expected
    t.logf("actual: %v diff: %v e: %v m: %v", actual, diff, expected, margin)
    if diff < 0 {
        diff = -diff
    }
    if diff > expected * margin {
        t.errorf("missed target weight: expected %v, %v", expected, actual)
    }
}

function test_uniformity(t: &testing::T, size: integer, margin: float) {
    let mutable data = ([&SRV])::with_length(size)
    {
        let mutable i = 0
        while i < size {
            data[i] = &SRV { target: ('a' + (i as character)) as string, weight: 1 }
            i += 1
        }
    }
    check_distribution(t, data, margin)
}

export function test_dnssrv_uniformity(t: &testing::T) {
    test_uniformity(t, 2, 0.05)
    test_uniformity(t, 3, 0.10)
    test_uniformity(t, 10, 0.20)
    test_weighting_inner(t, 0.05)
}

function test_weighting_inner(t: &testing::T, margin: float) {
    let data: [&SRV] = [&SRV { target: "a", weight: 60 }, &SRV { target: "b", weight: 30 }, &SRV { target: "c", weight: 10 }]
    check_distribution(t, data, margin)
}

export function test_weighting(t: &testing::T) {
    test_weighting_inner(t, 0.05)
}
