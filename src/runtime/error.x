// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/error.x
module runtime

import internal.abi
import internal.bytealg
import internal.runtime.sys
import unsafe as _

// ErrorValue identifies a runtime error used in panic.
// The Go runtime triggers panics for a variety of cases, as described by the
// Go Language Spec, such as out-of-bounds slice/array access, close of nil
// channels, type assertion failures, etc.
// When these cases occur, the Go runtime panics with an error that implements
// Error. This can be useful when recovering from panics to distinguish between
// custom application panics and fundamental runtime panics.
// Packages outside of the Go standard library should not implement Error.
export interface ErrorValue extends Error {
    function runtime_error()
}

// A TypeAssertionError explains a failed type assertion.
export struct TypeAssertionError {
    interface: &Type,
    concrete: &Type,
    asserted: &Type,
    missing_method: string,
}

export function (&TypeAssertionError).runtime_error() {
}

export function (e: &TypeAssertionError).error() -> string {
    let mutable inter = "interface"
    if e.interface != nil {
        inter = to_r_type(e.interface).string()
    }
    let as = to_r_type(e.asserted).string()
    if e.concrete == nil {
        return "interface conversion: " + inter + " is nil, not " + as
    }
    let cs = to_r_type(e.concrete).string()
    if e.missing_method == "" {
        let mutable msg = "interface conversion: " + inter + " is " + cs + ", not " + as
        if cs == as {
            if to_r_type(e.concrete).pkgpath() != to_r_type(e.asserted).pkgpath() {
                msg += " (types from different packages)"
            } else {
                msg += " (types from different scopes)"
            }
        }
        return msg
    }
    return "interface conversion: " + cs + " is not " + as + ": missing method " + e.missing_method
}

// itoa converts val to a decimal representation. The result is
// written somewhere within buf and the location of the result is returned.
// buf must be at least 20 bytes.
//x:nosplit
function itoa(mutable buf: [byte], mutable val: uint64) -> [byte] {
    let mutable i = buf.length() - 1
    while val >= 10 {
        buf[i] = (val % 10 + '0') as byte
        i -= 1
        val /= 10
    }
    buf[i] = (val + '0') as byte
    return buf[i..]
}

// An errorString represents a runtime error described by a single string.
type ErrorString = string

export function (e: ErrorString).runtime_error() {
}

export function (e: ErrorString).error() -> string {
    return "runtime error: " + (e as string)
}

struct ErrorAddressString {
    msg: string,
    addr_field: uintptr,
}

export function (e: ErrorAddressString).runtime_error() {
}

export function (e: ErrorAddressString).error() -> string {
    return "runtime error: " + e.msg
}

// ErrorAddressString.addr returns the memory address where a fault occurred.
// The address provided is best-effort.
// The veracity of the result may depend on the platform.
// Errors providing this method will only be returned as
// a result of using [runtime/debug.SetPanicOnFault].
export function (e: ErrorAddressString).addr() -> uintptr {
    return e.addr_field
}

// PlainError represents a runtime error described a string without
// the prefix "runtime error: " after invoking errorString.Error().
// See Issue #14965.
type PlainError = string

export function (e: PlainError).runtime_error() {
}

export function (e: PlainError).error() -> string {
    return e as string
}

// A boundsError represents an indexing or slicing operation gone wrong.
struct BoundsError {
    x: int64,
    y: integer,
    signed: boolean,
    code: abi::BoundsErrorCode,
}

//x:linkname bounds_error_fmts runtime.boundsErrorFmts
// bounds_error_fmts provide error text for various out-of-bounds panics.
// Note: if you change these strings, you should adjust the size of the buffer
// in boundsError.Error below as well.
let bounds_error_fmts = ([string; 9]) { "index out of range [%x] with length %y", "slice bounds out of range [:%x] with length %y", "slice bounds out of range [:%x] with capacity %y", "slice bounds out of range [%x:%y]", "slice bounds out of range [::%x] with length %y", "slice bounds out of range [::%x] with capacity %y", "slice bounds out of range [:%x:%y]", "slice bounds out of range [%x:%y:]", "cannot convert slice with length %y to array or pointer to array with length %x" }

//x:linkname bounds_neg_error_fmts runtime.boundsNegErrorFmts
// bounds_neg_error_fmts are overriding formats if x is negative. In this case there's no need to report y.
let bounds_neg_error_fmts = ([string; 8]) { "index out of range [%x]", "slice bounds out of range [:%x]", "slice bounds out of range [:%x]", "slice bounds out of range [%x:]", "slice bounds out of range [::%x]", "slice bounds out of range [::%x]", "slice bounds out of range [:%x:]", "slice bounds out of range [%x::]" }

export function (e: BoundsError).runtime_error() {
}

//x:linkname append_int_str runtime.appendIntStr
function append_int_str(mutable b: [byte], mutable v: int64, signed: boolean) -> [byte] {
    if signed and v < 0 {
        b = b.appending('-')
        v = -v
    }
    let buf: [byte; 20] = ([byte; 20])::zero()
    b = b.extend(itoa(buf[..], v as uint64))
    return b
}

export function (e: BoundsError).error() -> string {
    let mutable fmt = bounds_error_fmts[e.code]
    if e.signed and e.x < 0 {
        fmt = bounds_neg_error_fmts[e.code]
    }
    let mutable b = ([byte])::with_capacity(100)
    b = b.extend("runtime error: ")
    {
        let mutable i = 0
        while i < fmt.length() {
            let c = fmt[i]
            if c != '%' {
                b = b.appending(c)
                i += 1
                continue
            }
            i += 1
            when fmt[i] is {
                'x' => {
                    b = append_int_str(b, e.x, e.signed)
                }
                'y' => {
                    b = append_int_str(b, e.y as int64, true)
                }
            }
            i += 1
        }
    }
    return b as string
}

interface Stringer {
    function string() -> string
}

// GoStringer matches values written in Go-syntax files that implement
// the conventional String method.
interface GoStringer {
    function String() -> string
}

// GoError matches values written in Go-syntax files that implement
// the conventional Error method.
interface GoError {
    function Error() -> string
}

// printpanicval prints an argument passed to panic.
// If panic is called with a value that has a String or Error method,
// it has already been converted into a string by preprintpanics.
// To ensure that the traceback can be unambiguously parsed even when
// the panic value contains "\ngoroutine" and other stack-like
// strings, newlines in the string representation of v are replaced by
// "\n\t".
function printpanicval(v: any) {
    {
        let v = v
        when v is {
            nil => {
                print("nil")
            }
            boolean as v => {
                print(v)
            }
            integer as v => {
                print(v)
            }
            int8 as v => {
                print(v)
            }
            int16 as v => {
                print(v)
            }
            int32 as v => {
                print(v)
            }
            int64 as v => {
                print(v)
            }
            uint as v => {
                print(v)
            }
            uint8 as v => {
                print(v)
            }
            uint16 as v => {
                print(v)
            }
            uint32 as v => {
                print(v)
            }
            uint64 as v => {
                print(v)
            }
            uintptr as v => {
                print(v)
            }
            float32 as v => {
                print(v)
            }
            float as v => {
                print(v)
            }
            complex32 as v => {
                print(v)
            }
            complex64 as v => {
                print(v)
            }
            string as v => {
                printindented(v)
            }
            _ => {
                printanycustomtype(v)
            }
        }
    }
}

// Invariant: each newline in the string representation is followed by a tab.
function printanycustomtype(mutable i: any) {
    let mutable eface = eface_of(&i)
    let typestring = to_r_type(eface.type).string()
    when eface.type.kind() is {
        abi::STRING => {
            print(typestring, "(\"")
            printindented(*(eface.data as &string))
            print("\")")
        }
        abi::BOOL => {
            print(typestring, "(", *(eface.data as &boolean), ")")
        }
        abi::INT => {
            print(typestring, "(", *(eface.data as &integer), ")")
        }
        abi::INT8 => {
            print(typestring, "(", *(eface.data as &int8), ")")
        }
        abi::INT16 => {
            print(typestring, "(", *(eface.data as &int16), ")")
        }
        abi::INT32 => {
            print(typestring, "(", *(eface.data as &int32), ")")
        }
        abi::INT64 => {
            print(typestring, "(", *(eface.data as &int64), ")")
        }
        abi::UINT => {
            print(typestring, "(", *(eface.data as &uint), ")")
        }
        abi::UINT8 => {
            print(typestring, "(", *(eface.data as &uint8), ")")
        }
        abi::UINT16 => {
            print(typestring, "(", *(eface.data as &uint16), ")")
        }
        abi::UINT32 => {
            print(typestring, "(", *(eface.data as &uint32), ")")
        }
        abi::UINT64 => {
            print(typestring, "(", *(eface.data as &uint64), ")")
        }
        abi::UINTPTR => {
            print(typestring, "(", *(eface.data as &uintptr), ")")
        }
        abi::FLOAT32 => {
            print(typestring, "(", *(eface.data as &float32), ")")
        }
        abi::FLOAT64 => {
            print(typestring, "(", *(eface.data as &float), ")")
        }
        abi::COMPLEX64 => {
            print(typestring, *(eface.data as &complex32))
        }
        abi::COMPLEX128 => {
            print(typestring, *(eface.data as &complex64))
        }
        _ => {
            print("(", typestring, ") ", eface.data)
        }
    }
}

// printindented prints s, replacing "\n" with "\n\t".
function printindented(mutable s: string) {
    loop {
        let mutable i = bytealg::index_byte_string(s, '\n')
        if i < 0 {
            break
        }
        i += "\n".length()
        print(s[..<i])
        print("\t")
        s = s[i..]
    }
    print(s)
}

// panicwrap generates a panic for a call to a wrapped value method
// with a nil pointer receiver.
// It is called from the generated wrapper code.
function panicwrap() {
    let pc = sys::get_caller_pc()
    let mutable name = func_name_for_print(funcname(findfunc(pc)))
    let mutable i = bytealg::index_byte_string(name, '(')
    if i < 0 {
        throw("panicwrap: no ( in " + name)
    }
    let pkg = name[..<i - 1]
    if i + 2 >= name.length() or name[i - 1..<i + 2] != ".(*" {
        throw("panicwrap: unexpected string after package name: " + name)
    }
    name = name[i + 2..]
    i = bytealg::index_byte_string(name, ')')
    if i < 0 {
        throw("panicwrap: no ) in " + name)
    }
    if i + 2 >= name.length() or name[i..<i + 2] != ")." {
        throw("panicwrap: unexpected string after type name: " + name)
    }
    let typ = name[..<i]
    let meth = name[i + 2..]
    panic(("value method " + pkg + "." + typ + "." + meth + " called using nil *" + typ + " pointer") as PlainError)
}
