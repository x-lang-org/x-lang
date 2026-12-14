// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/tzdata_test.go
module time_test

import reflect
import testing
import time
import time.tzdata as _
import unsafe as _

let zones = ["Asia/Jerusalem", "America/Los_Angeles"]

//go:linkname test_embedded_tz_data time.TestEmbeddedTZData
export function test_embedded_tz_data(mutable t: &testing::T) {
    let undo = time::disable_platform_sources()
    defer undo()
    for zone in zones {
        let (ref, mutable err) = time::load_location(zone)
        if err != nil {
            t.errorf("LoadLocation(%q): %v", zone, err)
            continue
        }
        let mutable embedded: any = any::zero()
        (embedded, err) = time::load_from_embedded_tz_data(zone)
        if err != nil {
            t.errorf("LoadFromEmbeddedTZData(%q): %v", zone, err)
            continue
        }
        let mutable sample: &time::Location = nil
        (sample, err) = time::load_location_from_tz_data(zone, embedded as [byte])
        if err != nil {
            t.errorf("LoadLocationFromTZData failed for %q: %v", zone, err)
            continue
        }
        let v1 = reflect::value_of(ref).elem()
        let v2 = reflect::value_of(sample).elem()
        let typ = v1.type()
        let nf = typ.num_field()
        let mutable found = 0
        {
            let mutable i = 0
            while i < nf {
                let ft = typ.field(i)
                if ft.name != "name" and ft.name != "zone" {
                    i += 1
                    continue
                }
                found += 1
                if not equal(t, v1.field(i), v2.field(i)) {
                    t.errorf("zone %s: system and embedded tzdata field %s differs", zone, ft.name)
                }
                i += 1
            }
        }
        if found != 2 {
            t.errorf("test must be updated for change to time.Location struct")
        }
    }
}

// equal is a small version of reflect.DeepEqual that we use to
// compare the values of zoneinfo unexported fields.
function equal(mutable t: &testing::T, f1: reflect::Value, f2: reflect::Value) -> boolean {
    when f1.type().kind() is {
        reflect::SLICE => {
            if f1.len() != f2.len() {
                return false
            }
            {
                let mutable i = 0
                while i < f1.len() {
                    if not equal(t, f1.index(i), f2.index(i)) {
                        return false
                    }
                    i += 1
                }
            }
            return true
        }
        reflect::STRUCT => {
            let nf = f1.type().num_field()
            {
                let mutable i = 0
                while i < nf {
                    if not equal(t, f1.field(i), f2.field(i)) {
                        return false
                    }
                    i += 1
                }
            }
            return true
        }
        reflect::STRING => {
            return f1.string() == f2.string()
        }
        reflect::BOOL => {
            return f1.bool() == f2.bool()
        }
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return f1.int() == f2.int()
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return f1.uint() == f2.uint()
        }
        _ => {
            t.errorf("test internal error: unsupported kind %v", f1.type().kind())
            return true
        }
    }
}
