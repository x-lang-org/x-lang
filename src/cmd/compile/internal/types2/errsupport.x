// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements support functions for error messages.

// Translated from go1.27.5 src/cmd/compile/internal/types2/errsupport.go
module types2

// Checker.lookup_error returns a case-specific error when a lookup of selector sel in the
// given type fails but an object with alternative spelling (case folding) is found.
// If structLit is set, the error message is specifically for struct literal fields.
function (mutable check: &Checker).lookup_error(typ: Type, sel: string, obj: Object, struct_lit: boolean) -> string {
    const OK = 0
    const MISSING = 1
    const MISSPELLED = 2
    const UNEXPORTED = 3
    const INACCESSIBLE = 4
    let mutable e = MISSING
    let mutable alt: string = ""
    if obj != nil {
        alt = obj.name()
        if obj.pkg() == check.pkg {
            assert(alt != sel)
            e = MISSPELLED
        } else if is_exported(sel) {
            if is_exported(alt) {
                e = MISSPELLED
            } else if tail(sel) == tail(alt) {
                e = UNEXPORTED
            }
        } else if is_exported(alt) {
            if tail(sel) == tail(alt) {
                e = MISSPELLED
            }
        } else if sel == alt {
            e = INACCESSIBLE
        }
    }
    if struct_lit {
        when e is {
            MISSING => {
                return check.sprintf("unknown field %s in struct literal of type %s", sel, typ)
            }
            MISSPELLED => {
                return check.sprintf("unknown field %s in struct literal of type %s, but does have %s", sel, typ, alt)
            }
            UNEXPORTED => {
                return check.sprintf("unknown field %s in struct literal of type %s, but does have unexported %s", sel, typ, alt)
            }
            INACCESSIBLE => {
                return check.sprintf("cannot refer to unexported field %s in struct literal of type %s", alt, typ)
            }
        }
    } else {
        let mutable what = "object"
        when obj is {
            &Var => {
                what = "field"
            }
            &Func => {
                what = "method"
            }
        }
        when e is {
            MISSING => {
                return check.sprintf("type %s has no field or method %s", typ, sel)
            }
            MISSPELLED => {
                return check.sprintf("type %s has no field or method %s, but does have %s %s", typ, sel, what, alt)
            }
            UNEXPORTED => {
                return check.sprintf("type %s has no field or method %s, but does have unexported %s %s", typ, sel, what, alt)
            }
            INACCESSIBLE => {
                return check.sprintf("cannot refer to unexported %s %s", what, alt)
            }
        }
    }
    panic("unreachable")
}

// tail returns the string s without its first (UTF-8) character.
// If s.length() == 0, the result is s.
function tail(s: string) -> string {
    for (i, _) in s {
        if i > 0 {
            return s[i..]
        }
    }
    return s
}
