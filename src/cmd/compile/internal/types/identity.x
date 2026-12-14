// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types/identity.go
module types

const IDENT_IGNORE_TAGS = 1

const IDENT_STRICT = 2

// identical reports whether t1 and t2 are identical types, following the spec rules.
// Receiver parameter types are ignored. Named (defined) types are only equal if they
// are pointer-equal - i.e. there must be a unique types.Type for each specific named
// type. Also, a type containing a shape type is considered identical to another type
// (shape or not) if their underlying types are the same, or they are both pointers.
export function identical(t1: &Type, t2: &Type) -> boolean {
    return identical_inner(t1, t2, 0, nil)
}

// identical_ignore_tags is like Identical, but it ignores struct tags
// for struct identity.
export function identical_ignore_tags(t1: &Type, t2: &Type) -> boolean {
    return identical_inner(t1, t2, IDENT_IGNORE_TAGS, nil)
}

// identical_strict is like Identical, but matches types exactly, without the
// exception for shapes.
export function identical_strict(t1: &Type, t2: &Type) -> boolean {
    return identical_inner(t1, t2, IDENT_STRICT, nil)
}

struct TypePair {
    t1: &Type,
    t2: &Type,
}

function identical_inner(mutable t1: &Type, mutable t2: &Type, flags: integer, mutable assumed_equal: {TypePair: struct {}}) -> boolean {
    if t1 == t2 {
        return true
    }
    if t1 == nil or t2 == nil or t1.kind_field != t2.kind_field {
        return false
    }
    if t1.obj_field != nil or t2.obj_field != nil {
        if flags & IDENT_STRICT == 0 and (t1.has_shape() or t2.has_shape()) {
            when t1.kind_field is {
                TINT8 | TUINT8 | TINT16 | TUINT16 | TINT32 | TUINT32 | TINT64 | TUINT64 | TINT | TUINT | TUINTPTR | TCOMPLEX64 | TCOMPLEX128 | TFLOAT32 | TFLOAT64 | TBOOL | TSTRING | TPTR | TUNSAFEPTR => {
                    return true
                }
            }
            jump 'cont
        }
        when t1.kind_field is {
            TUINT8 => {
                return (t1 == types[TUINT8] or t1 == byte_type) and (t2 == types[TUINT8] or t2 == byte_type)
            }
            TINT32 => {
                return (t1 == types[TINT32] or t1 == rune_type) and (t2 == types[TINT32] or t2 == rune_type)
            }
            TINTER => {
                let is_unnamed_eface = function(mutable t: &Type) -> boolean {
                    return t.is_empty_interface() and t.sym() == nil
                }
                if flags & IDENT_STRICT != 0 {
                    return (t1 == any_type and is_unnamed_eface(t2) and not t2.has_shape()) or (t2 == any_type and is_unnamed_eface(t1) and not t1.has_shape())
                }
                return (t1 == any_type and is_unnamed_eface(t2)) or (t2 == any_type and is_unnamed_eface(t1))
            }
            _ => {
                return false
            }
        }
    }
    label 'cont:
    if assumed_equal == nil {
        assumed_equal = ({TypePair: struct {}})::new()
    } else {
        {
            let (_, ok) = assumed_equal[TypePair { t1: t1, t2: t2 }]
            if ok {
                return true
            }
        }
    }
    assumed_equal[TypePair { t1: t1, t2: t2 }] = struct {}
    when t1.kind_field is {
        TIDEAL => {
            return true
        }
        TINTER => {
            if t1.all_methods().length() != t2.all_methods().length() {
                return false
            }
            for (i, f1) in t1.all_methods() {
                let f2 = t2.all_methods()[i]
                if f1.sym != f2.sym or not identical_inner(f1.type, f2.type, flags, assumed_equal) {
                    return false
                }
            }
            return true
        }
        TSTRUCT => {
            if t1.num_fields() != t2.num_fields() {
                return false
            }
            for (i, f1) in t1.fields() {
                let f2 = t2.field(i)
                if f1.sym != f2.sym or f1.embedded != f2.embedded or not identical_inner(f1.type, f2.type, flags, assumed_equal) {
                    return false
                }
                if flags & IDENT_IGNORE_TAGS == 0 and f1.note != f2.note {
                    return false
                }
            }
            return true
        }
        TFUNC => {
            if t1.num_params() != t2.num_params() or t1.num_results() != t2.num_results() or t1.is_variadic() != t2.is_variadic() {
                return false
            }
            let fs1 = t1.params_results()
            let fs2 = t2.params_results()
            for (i, f1) in fs1 {
                if not identical_inner(f1.type, fs2[i].type, flags, assumed_equal) {
                    return false
                }
            }
            return true
        }
        TARRAY => {
            if t1.num_elem() != t2.num_elem() {
                return false
            }
        }
        TCHAN => {
            if t1.chan_dir() != t2.chan_dir() {
                return false
            }
        }
        TMAP => {
            if not identical_inner(t1.key(), t2.key(), flags, assumed_equal) {
                return false
            }
        }
    }
    return identical_inner(t1.elem(), t2.elem(), flags, assumed_equal)
}
