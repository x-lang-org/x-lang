// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/sgutil/insert_ordered_map_test.go
module sgutil

import slices
import testing

export function test_insert_map_basic(mutable t: &testing::T) {
    let mutable im = &InsertMap<string, integer> {}
    if im.contains("A") {
        t.common.error("empty map should not contain key A")
    }
    {
        let val = im.get("A")
        if val != 0 {
            t.common.errorf("empty map Get(A) should return 0, got %d", val)
        }
    }
    im.put("A", 1)
    im.put("B", 2)
    im.put("C", 3)
    if not im.contains("A") or not im.contains("B") or not im.contains("C") {
        t.common.error("map should contain keys A, B, and C")
    }
    if im.contains("D") {
        t.common.error("map should not contain key D")
    }
    {
        let val = im.get("A")
        if val != 1 {
            t.common.errorf("Get(A) expected 1, got %d", val)
        }
    }
    {
        let val = im.get("B")
        if val != 2 {
            t.common.errorf("Get(B) expected 2, got %d", val)
        }
    }
    {
        let val = im.get("C")
        if val != 3 {
            t.common.errorf("Get(C) expected 3, got %d", val)
        }
    }
    {
        let val = im.get("D")
        if val != 0 {
            t.common.errorf("Get(D) expected 0, got %d", val)
        }
    }
    {
        let cmp = im.compare("A", "B")
        if cmp != -1 {
            t.common.errorf("Compare(A, B) expected -1, got %d", cmp)
        }
    }
    {
        let cmp = im.compare("B", "A")
        if cmp != 1 {
            t.common.errorf("Compare(B, A) expected 1, got %d", cmp)
        }
    }
    {
        let cmp = im.compare("A", "A")
        if cmp != 0 {
            t.common.errorf("Compare(A, A) expected 0, got %d", cmp)
        }
    }
    {
        let cmp = im.compare("A", "D")
        if cmp != -1 {
            t.common.errorf("Compare(A, D) expected -1, got %d", cmp)
        }
    }
    {
        let cmp = im.compare("D", "A")
        if cmp != 1 {
            t.common.errorf("Compare(D, A) expected 1, got %d", cmp)
        }
    }
    {
        let cmp = im.compare("D", "E")
        if cmp != 0 {
            t.common.errorf("Compare(D, E) expected 0, got %d", cmp)
        }
    }
}

export function test_insert_map_update(mutable t: &testing::T) {
    let mutable im = &InsertMap<string, integer> {}
    im.put("A", 1)
    im.put("B", 2)
    im.put("A", 10)
    {
        let val = im.get("A")
        if val != 10 {
            t.common.errorf("Get(A) after update expected 10, got %d", val)
        }
    }
    {
        let cmp = im.compare("A", "B")
        if cmp != -1 {
            t.common.errorf("Compare(A, B) after update expected -1, got %d", cmp)
        }
    }
    if im.v.length() != 2 {
        t.common.errorf("expected internal slice length 2, got %d. Slice content: %v", im.v.length(), im.v)
    }
}

export function test_insert_map_iterators(mutable t: &testing::T) {
    let mutable im = &InsertMap<string, integer> {}
    im.put("A", 1)
    im.put("B", 2)
    im.put("C", 3)
    let mutable keys: [string] = nil
    for k in im.keys() {
        keys = keys.appending(k)
    }
    let expected_keys = ["A", "B", "C"]
    if not slices::equal(keys, expected_keys) {
        t.common.errorf("Keys() got %v, expected %v", keys, expected_keys)
    }
    let mutable values: [integer] = nil
    for v in im.values() {
        values = values.appending(v)
    }
    let expected_values = [1, 2, 3]
    if not slices::equal(values, expected_values) {
        t.common.errorf("Values() got %v, expected %v", values, expected_values)
    }
    let mutable all_keys: [string] = nil
    let mutable all_values: [integer] = nil
    for (k, v) in im.all() {
        all_keys = all_keys.appending(k)
        all_values = all_values.appending(v)
    }
    if not slices::equal(all_keys, expected_keys) {
        t.common.errorf("All() keys got %v, expected %v", all_keys, expected_keys)
    }
    if not slices::equal(all_values, expected_values) {
        t.common.errorf("All() values got %v, expected %v", all_values, expected_values)
    }
}
