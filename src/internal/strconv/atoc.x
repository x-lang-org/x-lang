// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/strconv/atoc.x
module strconv

// parse_complex converts the string s to a complex number
// with the precision specified by bitSize: 64 for complex64, or 128 for complex128.
// When bitSize=64, the result still has type complex128, but it will be
// convertible to complex64 without changing its value.
// The number represented by s must be of the form N, Ni, or N±Ni, where N stands
// for a floating-point number as recognized by `parse_float`, and i is the imaginary
// component. If the second N is unsigned, a + sign is required between the two components
// as indicated by the ±. If the second N is NaN, only a + sign is accepted.
// The form may be parenthesized and cannot contain any spaces.
// The resulting complex number consists of the two components converted by ParseFloat.
// The errors that ParseComplex returns have concrete type `&NumError`
// and include err.Num = s.
// If s is not syntactically well-formed, ParseComplex returns err.Err = ErrSyntax.
// If s is syntactically well-formed but either component is more than 1/2 ULP
// away from the largest floating point number of the given component's size,
// ParseComplex returns err.Err = ErrRange and c = ±Inf for the respective component.
export function parse_complex(mutable s: string, bit_size: integer) -> (complex64, Error) {
    let mutable size = 64
    if bit_size == 64 {
        size = 32
    }
    if s.length() >= 2 and s[0] == '(' and s[s.length() - 1] == ')' {
        s = s[1..<s.length() - 1]
    }
    let mutable pending: Error = nil
    let (re, mutable n, mutable err) = parse_float_prefix_inner(s, size)
    if err != nil {
        if err != ERR_RANGE {
            return (0, err)
        }
        pending = err
    }
    s = s[n..]
    if s.length() == 0 {
        return (complex(re, 0), pending)
    }
    when s[0] is {
        '+' => {
            if s.length() > 1 and s[1] != '+' {
                s = s[1..]
            }
        }
        '-' => {
        }
        'i' => {
            if s.length() == 1 {
                return (complex(0, re), pending)
            }
            {
                return (0, ERR_SYNTAX)
            }
        }
        _ => {
            return (0, ERR_SYNTAX)
        }
    }
    let (im, _re_0_1, _re_1_2) = parse_float_prefix_inner(s, size)
    n = _re_0_1
    err = _re_1_2
    if err != nil {
        if err != ERR_RANGE {
            return (0, err)
        }
        pending = err
    }
    s = s[n..]
    if s != "i" {
        return (0, ERR_SYNTAX)
    }
    return (complex(re, im), pending)
}
