// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build goexperiment.simd

module testdata_test

import reflect
import simd
import simd.testdata.iface
import testing

export function testi_face_foo(mutable t: &testing::T) {
    let mutable u_1 = simd::broadcast_float32s(4)
    let mutable v_1 = simd::broadcast_float32s(1)
    let mutable vc = iface::vc(v_1)
    let mutable uc = iface::vc(u_1)
    let mutable hv = iface::make_has_foo(vc)
    let mutable sum = hv.foo(uc)
    let mutable s = ([float32])::with_length(u_1.len())
    sum.data().store(s)
    if s[0] != 5 {
        t.errorf("(from Data()) expected 5, got %f", s[0])
    }
    sum.field.store(s)
    if s[0] != 5 {
        t.errorf("(from Field) expected 5, got %f", s[0])
    }
}

export function testi_face_bar(mutable t: &testing::T) {
    let mutable u_1 = simd::broadcast_float32s(4)
    let mutable v_1 = simd::broadcast_float32s(1)
    let mutable vc = iface::vc(v_1)
    let mutable uc = iface::vc(u_1)
    let mutable hv = iface::make_has_bar(vc)
    let mutable sum = hv.bar(uc)
    let mutable s = ([float32])::with_length(u_1.len())
    sum.data().store(s)
    if s[0] != 5 {
        t.errorf("(from Data()) expected 5, got %f", s[0])
    }
    sum.field.store(s)
    if s[0] != 5 {
        t.errorf("(from Field) expected 5, got %f", s[0])
    }
}

export function testi_face_embed_foo(mutable t: &testing::T) {
    let mutable u_1 = simd::broadcast_float32s(4)
    let mutable v_1 = simd::broadcast_float32s(1)
    let mutable vc = iface::vc(v_1)
    let mutable uc = iface::vc(u_1)
    let mutable hv = iface::make_has_embed_foo(vc)
    let mutable sum = hv.foo(uc)
    let mutable s = ([float32])::with_length(u_1.len())
    sum.data().store(s)
    if s[0] != 5 {
        t.errorf("(from Data()) expected 5, got %f", s[0])
    }
    sum.field.store(s)
    if s[0] != 5 {
        t.errorf("(from Field) expected 5, got %f", s[0])
    }
    let mutable rv = reflect::value_of(hv)
    let mutable rt = rv.type()
    t.logf("reflect.value is %v", rv)
    t.logf("reflect.type is %v", rt)
}

export function testi_face_embed_bar(mutable t: &testing::T) {
    let mutable u_1 = simd::broadcast_float32s(4)
    let mutable v_1 = simd::broadcast_float32s(1)
    let mutable vc = iface::vc(v_1)
    let mutable uc = iface::vc(u_1)
    let mutable hv = iface::make_has_embed_bar(vc)
    let mutable sum = hv.bar(uc)
    let mutable s = ([float32])::with_length(u_1.len())
    sum.data().store(s)
    if s[0] != 5 {
        t.errorf("(from Data()) expected 5, got %f", s[0])
    }
    sum.field.store(s)
    if s[0] != 5 {
        t.errorf("(from Field) expected 5, got %f", s[0])
    }
    let mutable rv = reflect::value_of(hv)
    let mutable rt = rv.type()
    t.logf("reflect.value is %v", rv)
    t.logf("reflect.type is %v", rt)
}

export function testi_face_vl(mutable t: &testing::T) {
    let mutable v_1: simd::Int8s = simd::Int8s {}
    {
        let (mutable a, mutable b) = (iface::VL, iface::generic[simd::Int8s](1))
        if a != b {
            t.errorf("expected iface.VL [%d] == iface.Generic[simd.Int8s](1) [%d], but not true", a, b)
        }
    }
    {
        let (mutable a_1, mutable b_1) = (iface::VL, v_1.len() + 1)
        if a_1 != b_1 {
            t.errorf("expected iface.VL [%d] == v.Len()+1 [%d], but not true", a_1, b_1)
        }
    }
}
