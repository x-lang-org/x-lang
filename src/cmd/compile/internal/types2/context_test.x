// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/context_test.go
module types2

import testing

export function test_context_hash_collisions(mutable t: &testing::T) {
    if DEBUG {
        t.common.skip("hash collisions are expected, and would fail debug assertions")
    }
    let mutable nullary_p: Type = nil
    let mutable nullary_q: Type = nil
    let mutable unary_p: Type = nil
    {
        let tparam = new_type_param(new_type_name(nopos, nil, "P", nil), &empty_interface)
        nullary_p = new_signature_type(nil, nil, [tparam], nil, nil, false)
    }
    {
        let tparam = new_type_param(new_type_name(nopos, nil, "Q", nil), &empty_interface)
        nullary_q = new_signature_type(nil, nil, [tparam], nil, nil, false)
    }
    {
        let tparam = new_type_param(new_type_name(nopos, nil, "P", nil), &empty_interface)
        let params = new_tuple(new_param(nopos, nil, "_", tparam))
        unary_p = new_signature_type(nil, nil, [tparam], params, nil, false)
    }
    let mutable ctxt = new_context()
    let inst = new_signature_type(nil, nil, nil, nil, nil, false)
    {
        let got = ctxt.update("", nullary_p, [typ[INT]], inst)
        if got != inst {
            t.common.error("bad")
        }
    }
    {
        let got = ctxt.lookup("", unary_p, [typ[INT]])
        if got != nil {
            t.common.error("bad")
        }
    }
    {
        let got = ctxt.lookup("", nullary_q, [typ[INT]])
        if got != inst {
            t.common.error("bad")
        }
    }
    {
        let got = ctxt.lookup("", nullary_q, [typ[STRING]])
        if got != nil {
            t.common.error("bad")
        }
    }
}
