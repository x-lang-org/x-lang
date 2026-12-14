// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/under.go
module types2

import iter

// If typ is a type parameter, underIs returns the result of typ.underIs(f).
// Otherwise, underIs returns the result of f(typ.Underlying()).
function under_is(typ: Type, f: (Type) -> boolean) -> boolean {
    return all(typ, function(_: Type, u: Type) -> boolean {
        return f(u)
    })
}

// all reports whether f(t, u) is true for all (type/underlying type)
// pairs in the typeset of t. See `typeset` for details of sequence.
function all(t: Type, f: (Type, Type) -> boolean) -> boolean {
    {
        let (mutable p, _) = try_as<&TypeParam>(unalias(t))
        if p != nil {
            return p.typeset(f)
        }
    }
    return f(t, t.underlying())
}

// typeset is an iterator over the (type/underlying type) pairs of the
// specific type terms of the type set implied by t.
// If t is a type parameter, the implied type set is the type set of t's constraint.
// In this case, if there are no specific terms, the iterator produces (nil, nil).
// If t is not a type parameter, the implied type set consists of just t.
// In any case, typeset is guaranteed to produce at least one set of results.
function typeset(t: Type) -> iter::Seq2<Type, Type> {
    return function(yield: (Type, Type) -> boolean) {
        all(t, yield)
    }
}

// A typeError describes a type error.
struct TypeError {
    format_: string,
    args: [any],
}

let mutable empty_type_error = TypeError {}

function type_errorf(format: string, args: [any]...) -> &TypeError {
    if format == "" {
        return &empty_type_error
    }
    return &TypeError { format_: format, args: args }
}

// TypeError.format formats a type error as a string.
// check may be nil.
function (err: &TypeError).format(mutable check: &Checker) -> string {
    return check.sprintf(err.format_, err.args...)
}

// If t is a type parameter, cond is nil, and t's type set contains no channel types,
// commonUnder returns the common underlying type of all types in t's type set if
// it exists, or nil and a type error otherwise.
// If t is a type parameter, cond is nil, and there are channel types, t's type set
// must only contain channel types, they must all have the same element types,
// channel directions must not conflict, and commonUnder returns one of the most
// restricted channels. Otherwise, the function returns nil and a type error.
// If cond != nil, each pair (t, u) of type and underlying type in t's type set
// must satisfy the condition expressed by cond. If the result of cond is != nil,
// commonUnder returns nil and the type error reported by cond.
// Note that cond is called before any other conditions are checked; specifically
// cond may be called with (nil, nil) if the type set contains no specific types.
// If t is not a type parameter, commonUnder behaves as if t was a type parameter
// with the single type t in its type set.
function common_under(t: Type, cond: (Type, Type) -> &TypeError) -> (Type, &TypeError) {
    let mutable ct: Type = nil
    let mutable cu: Type = nil
    for (t, u) in typeset(t) {
        if cond != nil {
            {
                let err = cond(t, u)
                if err != nil {
                    return (nil, err)
                }
            }
        }
        if u == nil {
            return (nil, type_errorf("no specific type"))
        }
        if cu == nil {
            (ct, cu) = (t, u)
            continue
        }
        {
            let (chu, _) = try_as<&Chan>(cu)
            if chu != nil {
                {
                    let (ch, _) = try_as<&Chan>(u)
                    if ch != nil {
                        if not identical(chu.elem_field, ch.elem_field) {
                            return (nil, type_errorf("channels %s and %s have different element types", ct, t))
                        }
                        when {
                            chu.dir_field == ch.dir_field => {
                            }
                            chu.dir_field == SEND_RECV => {
                                (ct, cu) = (t, u)
                            }
                            ch.dir_field != SEND_RECV => {
                                return (nil, type_errorf("channels %s and %s have conflicting directions", ct, t))
                            }
                        }
                        continue
                    }
                }
            }
        }
        if not identical(cu, u) {
            return (nil, type_errorf("%s and %s have different underlying types", ct, t))
        }
    }
    return (cu, nil)
}
