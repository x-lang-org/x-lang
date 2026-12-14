// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/unsafeheader/unsafeheader_test.go
module unsafeheader_test

import bytes
import internal.unsafeheader
import reflect
import testing
import unsafe

// test_type_matches_reflect_type ensures that the name and layout of the
// unsafeheader types matches the corresponding Header types in the reflect
// package.
export function test_type_matches_reflect_type(mutable t: &testing::T) {
    t.run("Slice", function(t: &testing::T) {
        test_header_matches_reflect(t, unsafeheader::Slice {}, reflect::SliceHeader {})
    })
    t.run("String", function(t: &testing::T) {
        test_header_matches_reflect(t, unsafeheader::StringValue {}, reflect::StringHeader {})
    })
}

function test_header_matches_reflect(mutable t: &testing::T, header: any, reflect_header: any) {
    let h = reflect::type_of(header)
    let rh = reflect::type_of(reflect_header)
    {
        let mutable i = 0
        while i < h.num_field() {
            let f = h.field(i)
            let (rf, ok) = rh.field_by_name(f.name)
            if not ok {
                t.common.errorf("Field %d of %v is named %s, but no such field exists in %v", i, h, f.name, rh)
                i += 1
                continue
            }
            if not type_compatible(f.type, rf.type) {
                t.common.errorf("%v.%s has type %v, but %v.%s has type %v", h, f.name, f.type, rh, rf.name, rf.type)
            }
            if f.offset != rf.offset {
                t.common.errorf("%v.%s has offset %d, but %v.%s has offset %d", h, f.name, f.offset, rh, rf.name, rf.offset)
            }
            i += 1
        }
    }
    if h.num_field() != rh.num_field() {
        t.common.errorf("%v has %d fields, but %v has %d", h, h.num_field(), rh, rh.num_field())
    }
    if h.align() != rh.align() {
        t.common.errorf("%v has alignment %d, but %v has alignment %d", h, h.align(), rh, rh.align())
    }
}

let unsafe_pointer_type = reflect::type_of(nil as unsafe::Pointer)

let uintptr_type = reflect::type_of(0 as uintptr)

function type_compatible(t: reflect::Type, rt: reflect::Type) -> boolean {
    return t == rt or (t == unsafe_pointer_type and rt == uintptr_type)
}

// test_write_through_header ensures that the headers in the unsafeheader package
// can successfully mutate variables of the corresponding built-in types.
// This test is expected to fail under -race (which implicitly enables
// -d=checkptr) if the runtime views the header types as incompatible with the
// underlying built-in types.
export function test_write_through_header(mutable t: &testing::T) {
    t.run("Slice", function(mutable t: &testing::T) {
        let mutable s = ("Hello, checkptr!" as [byte])[..<5]
        let mutable alias: [byte] = nil
        let mutable hdr = (&alias) as unsafe::Pointer as &unsafeheader::Slice
        hdr.data = (&s[0]) as unsafe::Pointer
        hdr.cap = s.capacity()
        hdr.len = s.length()
        if not bytes::equal(alias, s) {
            t.common.errorf("alias of %T(%q) constructed via Slice = %T(%q)", s, s, alias, alias)
        }
        if alias.capacity() != s.capacity() {
            t.common.errorf("alias of %T with cap %d has cap %d", s, s.capacity(), alias.capacity())
        }
    })
    t.run("String", function(mutable t: &testing::T) {
        let mutable s = "Hello, checkptr!"
        let mutable alias: string = ""
        let mutable hdr = (&alias) as unsafe::Pointer as &unsafeheader::StringValue
        hdr.data = ((&s) as unsafe::Pointer as &unsafeheader::StringValue).data
        hdr.len = s.length()
        if alias != s {
            t.common.errorf("alias of %q constructed via String = %q", s, alias)
        }
    })
}
