// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin && cgo && !internal

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue21897.go
module cgotest

import "C" as c
import runtime.debug
import testing
import unsafe

function test21897(t: &testing::T) {
    defer debug::set_gc_percent(debug::set_gc_percent(1))
    {
        let mutable i = 0
        while i < 10000 {
            test_cf_number_ref()
            test_cf_date_ref()
            test_cf_boolean_ref()
            byte_slice_sink = ([byte])::with_length(1024)
            i += 1
        }
    }
}

let mutable byte_slice_sink: [byte] = nil

function test_cf_number_ref() {
    let mutable v: int64 = 0
    x_cf_number_ref = c::cf_number_create(c::k_cf_allocator_system_default, c::k_cf_number_s_int64_type, (&v) as unsafe::Pointer)
}

let mutable x_cf_number_ref: c::CFNumberRef = any::zero()

function test_cf_date_ref() {
    x_cf_date_ref = c::cf_date_create(c::k_cf_allocator_system_default, 0)
}

let mutable x_cf_date_ref: c::CFDateRef = any::zero()

function test_cf_boolean_ref() {
    x_cf_boolean_ref = c::k_cf_boolean_false
}

let mutable x_cf_boolean_ref: c::CFBooleanRef = any::zero()
