// Copyright (c) 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/crypto/internal/fips140/edwards25519/scalar_alias_test.x
module edwards25519

import testing
import testing.quick

export function test_scalar_aliasing(mutable t: &testing::T) {
    let check_aliasing_one_arg = function(f: (&Scalar, &Scalar) -> &Scalar, mutable v: Scalar, mutable x: Scalar) -> boolean {
        let x1 = x
        let mutable v1 = x
        {
            let mutable out = f(&v, &x)
            if out != &v or not is_reduced(out.bytes()) {
                return false
            }
        }
        {
            let mutable out = f(&v1, &v1)
            if out != &v1 or v1 != v or not is_reduced(out.bytes()) {
                return false
            }
        }
        return x == x1
    }
    let check_aliasing_two_args = function(f: (&Scalar, &Scalar, &Scalar) -> &Scalar, mutable v: Scalar, mutable x: Scalar, mutable y: Scalar) -> boolean {
        let x1 = x
        let y1 = y
        let mutable v1 = Scalar {}
        {
            let mutable out = f(&v, &x, &y)
            if out != &v or not is_reduced(out.bytes()) {
                return false
            }
        }
        v1 = x
        {
            let mutable out = f(&v1, &v1, &y)
            if out != &v1 or v1 != v or not is_reduced(out.bytes()) {
                return false
            }
        }
        v1 = y
        {
            let mutable out = f(&v1, &x, &v1)
            if out != &v1 or v1 != v or not is_reduced(out.bytes()) {
                return false
            }
        }
        {
            let mutable out = f(&v, &x, &x)
            if out != &v or not is_reduced(out.bytes()) {
                return false
            }
        }
        v1 = x
        {
            let mutable out = f(&v1, &v1, &x)
            if out != &v1 or v1 != v or not is_reduced(out.bytes()) {
                return false
            }
        }
        v1 = x
        {
            let mutable out = f(&v1, &x, &v1)
            if out != &v1 or v1 != v or not is_reduced(out.bytes()) {
                return false
            }
        }
        v1 = x
        {
            let mutable out = f(&v1, &v1, &v1)
            if out != &v1 or v1 != v or not is_reduced(out.bytes()) {
                return false
            }
        }
        return x == x1 and y == y1
    }
    for (name, f) in (({string: any}) {
        "Negate": function(v: Scalar, x: Scalar) -> boolean {
            return check_aliasing_one_arg((&Scalar)::negate, v, x)
        },
        "Multiply": function(v: Scalar, x: Scalar, y: Scalar) -> boolean {
            return check_aliasing_two_args((&Scalar)::multiply, v, x, y)
        },
        "Add": function(v: Scalar, x: Scalar, y: Scalar) -> boolean {
            return check_aliasing_two_args((&Scalar)::add, v, x, y)
        },
        "Subtract": function(v: Scalar, x: Scalar, y: Scalar) -> boolean {
            return check_aliasing_two_args((&Scalar)::subtract, v, x, y)
        },
        "MultiplyAdd1": function(v: Scalar, x: Scalar, y: Scalar, mutable fixed: Scalar) -> boolean {
            return check_aliasing_two_args(function(mutable v: &Scalar, x: &Scalar, y: &Scalar) -> &Scalar {
                return v.multiply_add(&fixed, x, y)
            }, v, x, y)
        },
        "MultiplyAdd2": function(v: Scalar, x: Scalar, y: Scalar, mutable fixed: Scalar) -> boolean {
            return check_aliasing_two_args(function(mutable v: &Scalar, x: &Scalar, y: &Scalar) -> &Scalar {
                return v.multiply_add(x, &fixed, y)
            }, v, x, y)
        },
        "MultiplyAdd3": function(v: Scalar, x: Scalar, y: Scalar, mutable fixed: Scalar) -> boolean {
            return check_aliasing_two_args(function(mutable v: &Scalar, x: &Scalar, y: &Scalar) -> &Scalar {
                return v.multiply_add(x, y, &fixed)
            }, v, x, y)
        },
    }) {
        let err = quick::check(f, quick_check_config(32))
        if err != nil {
            t.errorf("%v: %v", name, err)
        }
    }
}
