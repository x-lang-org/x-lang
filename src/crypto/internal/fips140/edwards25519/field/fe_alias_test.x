// Copyright (c) 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/edwards25519/field/fe_alias_test.go
module field

import testing
import testing.quick
import unsafe as _

//go:linkname check_aliasing_one_arg crypto/internal/fips140/edwards25519/field.checkAliasingOneArg
function check_aliasing_one_arg(f: (&Element, &Element) -> &Element) -> (Element, Element) -> boolean {
    return function(mutable v: Element, mutable x: Element) -> boolean {
        let x1 = x
        let mutable v1 = x
        {
            let out = f(&v, &x)
            if out != &v and is_in_bounds(out) {
                return false
            }
        }
        {
            let out = f(&v1, &v1)
            if out != &v1 or v1 != v {
                return false
            }
        }
        return x == x1
    }
}

//go:linkname check_aliasing_two_args crypto/internal/fips140/edwards25519/field.checkAliasingTwoArgs
function check_aliasing_two_args(f: (&Element, &Element, &Element) -> &Element) -> (Element, Element, Element) -> boolean {
    return function(mutable v: Element, mutable x: Element, mutable y: Element) -> boolean {
        let x1 = x
        let y1 = y
        let mutable v1 = Element {}
        {
            let out = f(&v, &x, &y)
            if out != &v and is_in_bounds(out) {
                return false
            }
        }
        v1 = x
        {
            let out = f(&v1, &v1, &y)
            if out != &v1 or v1 != v {
                return false
            }
        }
        v1 = y
        {
            let out = f(&v1, &x, &v1)
            if out != &v1 or v1 != v {
                return false
            }
        }
        {
            let out = f(&v, &x, &x)
            if out != &v {
                return false
            }
        }
        v1 = x
        {
            let out = f(&v1, &v1, &x)
            if out != &v1 or v1 != v {
                return false
            }
        }
        v1 = x
        {
            let out = f(&v1, &x, &v1)
            if out != &v1 or v1 != v {
                return false
            }
        }
        v1 = x
        {
            let out = f(&v1, &v1, &v1)
            if out != &v1 or v1 != v {
                return false
            }
        }
        return x == x1 and y == y1
    }
}

//go:linkname test_aliasing crypto/internal/fips140/edwards25519/field.TestAliasing
// test_aliasing checks that receivers and arguments can alias each other without
// leading to incorrect results. That is, it ensures that it's safe to write
// v.Invert(v)
// or
// v.Add(v, v)
// without any of the inputs getting clobbered by the output being written.
export function test_aliasing(mutable t: &testing::T) {
    struct Target {
        name: string,
        one_arg_f: (&Element, &Element) -> &Element,
        two_args_f: (&Element, &Element, &Element) -> &Element,
    }
    for tt in [Target { name: "Absolute", one_arg_f: (&Element)::absolute }, Target { name: "Invert", one_arg_f: (&Element)::invert }, Target { name: "Negate", one_arg_f: (&Element)::negate }, Target { name: "Set", one_arg_f: (&Element)::set }, Target { name: "Square", one_arg_f: (&Element)::square }, Target { name: "SquareN", one_arg_f: function(mutable v: &Element, x: &Element) -> &Element {
        return v.square_n(x, 10)
    } }, Target { name: "Pow22523", one_arg_f: (&Element)::pow22523 }, Target { name: "Mult32", one_arg_f: function(mutable v: &Element, x: &Element) -> &Element {
        return v.mult32(x, 0xffffffff)
    } }, Target { name: "Multiply", two_args_f: (&Element)::multiply }, Target { name: "Add", two_args_f: (&Element)::add }, Target { name: "Subtract", two_args_f: (&Element)::subtract }, Target { name: "SqrtRatio", two_args_f: function(mutable v: &Element, x: &Element, y: &Element) -> &Element {
        let (r, _) = v.sqrt_ratio(x, y)
        return r
    } }, Target { name: "Select0", two_args_f: function(mutable v: &Element, x: &Element, y: &Element) -> &Element {
        return v.select(x, y, 0)
    } }, Target { name: "Select1", two_args_f: function(mutable v: &Element, x: &Element, y: &Element) -> &Element {
        return v.select(x, y, 1)
    } }] {
        let mutable err: Error = nil
        when {
            tt.one_arg_f != nil => {
                err = quick::check(check_aliasing_one_arg(tt.one_arg_f), quick_check_config(256))
            }
            tt.two_args_f != nil => {
                err = quick::check(check_aliasing_two_args(tt.two_args_f), quick_check_config(256))
            }
        }
        if err != nil {
            t.errorf("%v: %v", tt.name, err)
        }
    }
}
