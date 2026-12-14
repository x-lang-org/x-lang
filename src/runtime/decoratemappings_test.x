// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/decoratemappings_test.go
module runtime_test

import os
import regexp
import runtime
import testing
import unsafe as _

//go:linkname validate_map_labels runtime.validateMapLabels
function validate_map_labels(mutable t: &testing::T, labels: [string]) {
    let mutable regions = {
        "allspans array": false,
        "gc bits": false,
        "heap": false,
        "heap index": false,
        "heap reservation": false,
        "immortal metadata": false,
        "page alloc": false,
        "page alloc index": false,
        "page summary": false,
        "scavenge index": false,
    }
    for label in labels {
        {
            let (_, ok) = regions[label]
            if not ok {
                t.logf("unexpected region label found: \"%s\"", label)
            }
        }
        regions[label] = true
    }
    for (label, found) in regions {
        if not found {
            t.logf("region label missing: \"%s\"", label)
        }
    }
}

//go:linkname test_decorate_mappings runtime.TestDecorateMappings
export function test_decorate_mappings(mutable t: &testing::T) {
    if runtime::GOOS != "linux" {
        t.skip("decoratemappings is only supported on Linux")
    }
    let mutable labels: [string] = nil
    {
        let (raw_maps, err) = os::read_file("/proc/self/maps")
        if err != nil {
            t.fatalf("failed to read /proc/self/maps: %v", err)
        } else {
            t.logf("maps:%s\n", raw_maps as string)
            let matches = regexp::must_compile("[^[]+ \\[anon: Go: (.+)\\]\n").find_all_submatch(raw_maps, -1)
            for match_pair in matches {
                labels = labels.appending(match_pair[1] as string)
            }
        }
    }
    t.logf("DebugDecorateMappings: %v", *runtime::debug_decorate_mappings)
    if *runtime::debug_decorate_mappings != 0 and runtime::set_vma_name_supported() {
        validate_map_labels(t, labels)
    } else {
        if labels.length() > 0 {
            t.errorf("unexpected mapping labels present: %v", labels)
        } else {
            t.skip("mapping labels absent as expected")
        }
    }
}
