// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/cryptotest/methods.go
module cryptotest

import fmt
import reflect
import slices
import testing

// no_extra_methods checks that the concrete type of *ms has no exported methods
// beyond the methods of the interface type of *ms, and any others specified in
// the allowed list.
// These methods are accessible through interface upgrades, so they end up part
// of the API even if undocumented per Hyrum's Law.
// ms must be a pointer to a non-nil interface.
export function no_extra_methods(mutable t: &testing::T, ms: any, allowed: [string]...) {
    t.common.helper()
    let (extra_methods, err) = extra_methods(ms)
    if err != nil {
        t.common.fatal(err)
    }
    for m in extra_methods {
        if slices::contains(allowed, m) {
            continue
        }
        t.common.errorf("unexpected method %q", m)
    }
}

function extra_methods(ip: any) -> ([string], Error) {
    let v = reflect::value_of(ip)
    if v.kind() != reflect::PTR or v.elem().kind() != reflect::INTERFACE or v.elem().is_nil() {
        return (nil, fmt::errorf("argument must be a pointer to a non-nil interface"))
    }
    let interface_type = v.elem().type()
    let concrete_type = v.elem().elem().type()
    let mutable interface_methods = ({string: boolean})::new()
    for i in 0..<interface_type.num_method() {
        interface_methods[interface_type.method(i).name] = true
    }
    let mutable extra_methods: [string] = nil
    for i in 0..<concrete_type.num_method() {
        let m = concrete_type.method(i)
        if not m.is_exported() {
            continue
        }
        if not interface_methods[m.name] {
            extra_methods = extra_methods.appending(m.name)
        }
    }
    return (extra_methods, nil)
}
