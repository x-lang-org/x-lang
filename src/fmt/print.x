// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/fmt/print.x
module fmt

import internal.fmtsort
import io
import os
import reflect
import strconv
import sync
import unicode.utf8

const COMMA_SPACE_STRING = ", "

const NIL_ANGLE_STRING = "<nil>"

const NIL_PAREN_STRING = "(nil)"

const NIL_STRING = "nil"

const MAP_STRING = "map["

const PERCENT_BANG_STRING = "%!"

const MISSING_STRING = "(MISSING)"

const BAD_INDEX_STRING = "(BADINDEX)"

const PANIC_STRING = "(PANIC="

const EXTRA_STRING = "%!(EXTRA "

const BAD_WIDTH_STRING = "%!(BADWIDTH)"

const BAD_PREC_STRING = "%!(BADPREC)"

const NO_VERB_STRING = "%!(NOVERB)"

const INV_REFLECT_STRING = "<invalid reflect.Value>"

// State represents the printer state passed to custom formatters.
// It provides access to the `io::Writer` interface plus information about
// the flags and options for the operand's format specifier.
export interface State {
    function write(b: [byte]) -> (integer, Error)
    function width() -> (integer, boolean)
    function precision() -> (integer, boolean)
    function flag(c: integer) -> boolean
}

// Formatter is implemented by any value that has a Format method.
// The implementation controls how `State` and character are interpreted,
// and may call `sprint` or [Fprint](f) etc. to generate its output.
export interface Formatter {
    function format(f: State, verb: character)
}

// Stringer is implemented by any value that has a String method,
// which defines the “native” format for that value.
// The String method is used to print values passed as an operand
// to any format that accepts a string or to an unformatted printer
// such as `print`.
export interface Stringer {
    function string() -> string
}

// GoStringer is implemented by any value that has a GoString method,
// which defines the Go syntax for that value.
// The GoString method is used to print values passed as an operand
// to a %#v format.
export interface GoStringer {
    function go_string() -> string
}

// format_string returns a string representing the fully qualified formatting
// directive captured by the `State`, followed by the argument verb. (`State` does not
// itself contain the verb.) The result has a leading percent sign followed by any
// flags, the width, and the precision. Missing flags, width, and precision are
// omitted. This function allows a `Formatter` to reconstruct the original
// directive triggering the call to Format.
export function format_string(state: State, verb: character) -> string {
    let tmp: [byte; 16] = ([byte; 16])::zero()
    let mutable b = tmp[..<0].appending('%')
    for c in " +-#0" {
        if state.flag(c as integer) {
            b = b.appending(c as byte)
        }
    }
    {
        let (w, ok) = state.width()
        if ok {
            b = strconv::append_int(b, w as int64, 10)
        }
    }
    {
        let (p, ok) = state.precision()
        if ok {
            b = b.appending('.')
            b = strconv::append_int(b, p as int64, 10)
        }
    }
    b = utf8::append_rune(b, verb)
    return b as string
}

// Use simple [byte] instead of bytes.Buffer to avoid large dependency.
type Buffer = [byte]

function (mutable b: &Buffer).write(p: [byte]) {
    *b = (*b).extend(p)
}

function (mutable b: &Buffer).write_string(s: string) {
    *b = (*b).extend(s)
}

function (mutable b: &Buffer).write_byte(c: byte) {
    *b = (*b).appending(c)
}

function (mutable b: &Buffer).write_rune(r: character) {
    *b = utf8::append_rune(*b, r)
}

// Pp is used to store a printer's state and is reused with sync.Pool to avoid allocations.
struct Pp {
    buf: Buffer,
    fmt: Fmt,
    reordered: boolean,
    good_arg_num: boolean,
    panicking: boolean,
    erroring: boolean,
    wrap_errs: boolean,
    wrapped_errs: [integer],
}

let mutable pp_free = sync::Pool { new: function() -> any {
    return &Pp {}
} }

// new_printer allocates a new pp struct or grabs a cached one.
function new_printer() -> &Pp {
    let mutable p = assert_as<&Pp>(pp_free.get())
    p.panicking = false
    p.erroring = false
    p.wrap_errs = false
    p.fmt.init(&p.buf)
    return p
}

// Pp.free saves used pp structs in ppFree; avoids an allocation per invocation.
function (mutable p: &Pp).free() {
    if p.buf.capacity() > 64 * 1024 {
        p.buf = nil
    } else {
        p.buf = p.buf[..<0]
    }
    if p.wrapped_errs.capacity() > 8 {
        p.wrapped_errs = nil
    }
    p.wrapped_errs = p.wrapped_errs[..<0]
    pp_free.put(p)
}

export function (p: &Pp).width() -> (integer, boolean) {
    return (p.fmt.wid, p.fmt.fmt_flags.wid_present)
}

export function (p: &Pp).precision() -> (integer, boolean) {
    return (p.fmt.prec, p.fmt.fmt_flags.prec_present)
}

export function (p: &Pp).flag(b: integer) -> boolean {
    when b is {
        '-' => {
            return p.fmt.fmt_flags.minus
        }
        '+' => {
            return p.fmt.fmt_flags.plus or p.fmt.fmt_flags.plus_v
        }
        '#' => {
            return p.fmt.fmt_flags.sharp or p.fmt.fmt_flags.sharp_v
        }
        ' ' => {
            return p.fmt.fmt_flags.space
        }
        '0' => {
            return p.fmt.fmt_flags.zero
        }
    }
    return false
}

// Pp.write implements `io::Writer` so we can call `fprintf` on a pp (through `State`), for
// recursive use in custom verbs.
export function (mutable p: &Pp).write(b: [byte]) -> (integer, Error) {
    p.buf.write(b)
    return (b.length(), nil)
}

// Pp.write_string implements `io::StringWriter` so that we can call `io::write_string`
// on a pp (through state), for efficiency.
export function (mutable p: &Pp).write_string(s: string) -> (integer, Error) {
    p.buf.write_string(s)
    return (s.length(), nil)
}

// fprintf formats according to a format specifier and writes to w.
// It returns the number of bytes written and any write error encountered.
export function fprintf(w: io::Writer, format: string, a: [any]...) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable p = new_printer()
    p.do_printf(format, a)
    (n, err) = w.write(p.buf)
    p.free()
    return (n, err)
}

// printf formats according to a format specifier and writes to standard output.
// It returns the number of bytes written and any write error encountered.
export function printf(format: string, a: [any]...) -> (integer, Error) {
    return fprintf(os::stdout, format, a...)
}

// sprintf formats according to a format specifier and returns the resulting string.
export function sprintf(format: string, a: [any]...) -> string {
    let mutable p = new_printer()
    p.do_printf(format, a)
    let s = p.buf as string
    p.free()
    return s
}

// appendf formats according to a format specifier, appends the result to the byte
// slice, and returns the updated slice.
export function appendf(mutable b: [byte], format: string, a: [any]...) -> [byte] {
    let mutable p = new_printer()
    p.do_printf(format, a)
    b = b.extend(p.buf)
    p.free()
    return b
}

// fprint formats using the default formats for its operands and writes to w.
// Spaces are added between operands when neither is a string.
// It returns the number of bytes written and any write error encountered.
export function fprint(w: io::Writer, a: [any]...) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable p = new_printer()
    p.do_print(a)
    (n, err) = w.write(p.buf)
    p.free()
    return (n, err)
}

// print formats using the default formats for its operands and writes to standard output.
// Spaces are added between operands when neither is a string.
// It returns the number of bytes written and any write error encountered.
export function print(a: [any]...) -> (integer, Error) {
    return fprint(os::stdout, a...)
}

// sprint formats using the default formats for its operands and returns the resulting string.
// Spaces are added between operands when neither is a string.
export function sprint(a: [any]...) -> string {
    let mutable p = new_printer()
    p.do_print(a)
    let s = p.buf as string
    p.free()
    return s
}

// append formats using the default formats for its operands, appends the result to
// the byte slice, and returns the updated slice.
// Spaces are added between operands when neither is a string.
export function append(mutable b: [byte], a: [any]...) -> [byte] {
    let mutable p = new_printer()
    p.do_print(a)
    b = b.extend(p.buf)
    p.free()
    return b
}

// fprintln formats using the default formats for its operands and writes to w.
// Spaces are always added between operands and a newline is appended.
// It returns the number of bytes written and any write error encountered.
export function fprintln(w: io::Writer, a: [any]...) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable p = new_printer()
    p.do_println(a)
    (n, err) = w.write(p.buf)
    p.free()
    return (n, err)
}

// println formats using the default formats for its operands and writes to standard output.
// Spaces are always added between operands and a newline is appended.
// It returns the number of bytes written and any write error encountered.
export function println(a: [any]...) -> (integer, Error) {
    return fprintln(os::stdout, a...)
}

// sprintln formats using the default formats for its operands and returns the resulting string.
// Spaces are always added between operands and a newline is appended.
export function sprintln(a: [any]...) -> string {
    let mutable p = new_printer()
    p.do_println(a)
    let s = p.buf as string
    p.free()
    return s
}

// appendln formats using the default formats for its operands, appends the result
// to the byte slice, and returns the updated slice. Spaces are always added
// between operands and a newline is appended.
export function appendln(mutable b: [byte], a: [any]...) -> [byte] {
    let mutable p = new_printer()
    p.do_println(a)
    b = b.extend(p.buf)
    p.free()
    return b
}

// get_field gets the i'th field of the struct value.
// If the field itself is a non-nil interface, return a value for
// the thing inside the interface, not the interface itself.
function get_field(v: reflect::Value, i: integer) -> reflect::Value {
    let mutable val = v.field(i)
    if val.kind() == reflect::INTERFACE and not val.is_nil() {
        val = val.elem()
    }
    return val
}

// too_large reports whether the magnitude of the integer is
// too large to be used as a formatting width or precision.
function too_large(x: integer) -> boolean {
    const MAX: integer = 1e6
    return x > MAX or x < -MAX
}

// parsenum_inner converts ASCII to integer.  num is 0 (and isnum is false) if no number present.
function parsenum_inner(s: string, start: integer, end: integer) -> (integer, boolean, integer) {
    let mutable num: integer = 0
    let mutable isnum: boolean = false
    let mutable newi: integer = 0
    if start >= end {
        return (0, false, end)
    }
    {
        newi = start
        while newi < end and '0' <= s[newi] and s[newi] <= '9' {
            if too_large(num) {
                return (0, false, end)
            }
            num = num * 10 + ((s[newi] - '0') as integer)
            isnum = true
            newi += 1
        }
    }
    return (num, isnum, newi)
}

function (mutable p: &Pp).unknown_type(v: reflect::Value) {
    if not v.is_valid() {
        p.buf.write_string(NIL_ANGLE_STRING)
        return
    }
    p.buf.write_byte('?')
    p.buf.write_string(v.type().string())
    p.buf.write_byte('?')
}

function (mutable p: &Pp).bad_verb(arg: any, value: reflect::Value, verb: character) {
    p.erroring = true
    p.buf.write_string(PERCENT_BANG_STRING)
    p.buf.write_rune(verb)
    p.buf.write_byte('(')
    when {
        arg != nil => {
            p.buf.write_string(reflect::type_of(arg).string())
            p.buf.write_byte('=')
            p.print_arg(arg, 'v')
        }
        value.is_valid() => {
            p.buf.write_string(value.type().string())
            p.buf.write_byte('=')
            p.print_value(value, 'v', 0)
        }
        _ => {
            p.buf.write_string(NIL_ANGLE_STRING)
        }
    }
    p.buf.write_byte(')')
    p.erroring = false
}

function (mutable p: &Pp).fmt_bool(arg: any, value: reflect::Value, v: boolean, verb: character) {
    when verb is {
        't' | 'v' => {
            p.fmt.fmt_boolean(v)
        }
        _ => {
            p.bad_verb(arg, value, verb)
        }
    }
}

// Pp.fmt0x64 formats a uint64 in hexadecimal and prefixes it with 0x or
// not, as requested, by temporarily setting the sharp flag.
function (mutable p: &Pp).fmt0x64(v: uint64, leading0x: boolean) {
    let sharp = p.fmt.fmt_flags.sharp
    p.fmt.fmt_flags.sharp = leading0x
    p.fmt.fmt_integer(v, 16, UNSIGNED, 'v', LDIGITS)
    p.fmt.fmt_flags.sharp = sharp
}

// Pp.fmt_integer formats a signed or unsigned integer.
function (mutable p: &Pp).fmt_integer(arg: any, value: reflect::Value, v: uint64, is_signed: boolean, verb: character) {
    when verb is {
        'v' => {
            if p.fmt.fmt_flags.sharp_v and not is_signed {
                p.fmt0x64(v, true)
            } else {
                p.fmt.fmt_integer(v, 10, is_signed, verb, LDIGITS)
            }
        }
        'd' => {
            p.fmt.fmt_integer(v, 10, is_signed, verb, LDIGITS)
        }
        'b' => {
            p.fmt.fmt_integer(v, 2, is_signed, verb, LDIGITS)
        }
        'o' | 'O' => {
            p.fmt.fmt_integer(v, 8, is_signed, verb, LDIGITS)
        }
        'x' => {
            p.fmt.fmt_integer(v, 16, is_signed, verb, LDIGITS)
        }
        'X' => {
            p.fmt.fmt_integer(v, 16, is_signed, verb, UDIGITS)
        }
        'c' => {
            p.fmt.fmt_c(v)
        }
        'q' => {
            p.fmt.fmt_qc(v)
        }
        'U' => {
            p.fmt.fmt_unicode(v)
        }
        _ => {
            p.bad_verb(arg, value, verb)
        }
    }
}

// Pp.fmt_float formats a float. The default precision for each verb
// is specified as last argument in the call to fmt_float.
function (mutable p: &Pp).fmt_float(arg: any, value: reflect::Value, v: float, size: integer, verb: character) {
    when verb is {
        'v' => {
            p.fmt.fmt_float(v, size, 'g', -1)
        }
        'b' | 'g' | 'G' | 'x' | 'X' => {
            p.fmt.fmt_float(v, size, verb, -1)
        }
        'f' | 'e' | 'E' => {
            p.fmt.fmt_float(v, size, verb, 6)
        }
        'F' => {
            p.fmt.fmt_float(v, size, 'f', 6)
        }
        _ => {
            p.bad_verb(arg, value, verb)
        }
    }
}

// Pp.fmt_complex formats a complex number v with
// r = real(v) and j = imag(v) as (r+ji) using
// fmtFloat for r and j formatting.
function (mutable p: &Pp).fmt_complex(arg: any, value: reflect::Value, v: complex64, size: integer, verb: character) {
    when verb is {
        'v' | 'b' | 'g' | 'G' | 'x' | 'X' | 'f' | 'F' | 'e' | 'E' => {
            let old_plus = p.fmt.fmt_flags.plus
            p.buf.write_byte('(')
            p.fmt_float(arg, value, v.real(), size / 2, verb)
            p.fmt.fmt_flags.plus = true
            p.fmt_float(arg, value, v.imag(), size / 2, verb)
            p.buf.write_string("i)")
            p.fmt.fmt_flags.plus = old_plus
        }
        _ => {
            p.bad_verb(arg, value, verb)
        }
    }
}

function (mutable p: &Pp).fmt_string(arg: any, value: reflect::Value, v: string, verb: character) {
    when verb is {
        'v' => {
            if p.fmt.fmt_flags.sharp_v {
                p.fmt.fmt_q(v)
            } else {
                p.fmt.fmt_s(v)
            }
        }
        's' => {
            p.fmt.fmt_s(v)
        }
        'x' => {
            p.fmt.fmt_sx(v, LDIGITS)
        }
        'X' => {
            p.fmt.fmt_sx(v, UDIGITS)
        }
        'q' => {
            p.fmt.fmt_q(v)
        }
        _ => {
            p.bad_verb(arg, value, verb)
        }
    }
}

function (mutable p: &Pp).fmt_bytes(v: [byte], verb: character, type_string: string) {
    when verb is {
        'v' | 'd' => {
            if p.fmt.fmt_flags.sharp_v {
                p.buf.write_string(type_string)
                if v == nil {
                    p.buf.write_string(NIL_PAREN_STRING)
                    return
                }
                p.buf.write_byte('{')
                for (i, c) in v {
                    if i > 0 {
                        p.buf.write_string(COMMA_SPACE_STRING)
                    }
                    p.fmt0x64(c as uint64, true)
                }
                p.buf.write_byte('}')
            } else {
                p.buf.write_byte('[')
                for (i, c) in v {
                    if i > 0 {
                        p.buf.write_byte(' ')
                    }
                    p.fmt.fmt_integer(c as uint64, 10, UNSIGNED, verb, LDIGITS)
                }
                p.buf.write_byte(']')
            }
        }
        's' => {
            p.fmt.fmt_bs(v)
        }
        'x' => {
            p.fmt.fmt_bx(v, LDIGITS)
        }
        'X' => {
            p.fmt.fmt_bx(v, UDIGITS)
        }
        'q' => {
            p.fmt.fmt_q(v as string)
        }
        _ => {
            p.print_value(reflect::value_of(v), verb, 0)
        }
    }
}

function (mutable p: &Pp).fmt_pointer(arg: any, value: reflect::Value, verb: character) {
    let mutable u: uintptr = 0
    when value.kind() is {
        reflect::CHAN | reflect::FUNC | reflect::MAP | reflect::POINTER | reflect::SLICE | reflect::UNSAFE_POINTER => {
            u = value.unsafe_pointer() as uintptr
        }
        _ => {
            p.bad_verb(arg, value, verb)
            return
        }
    }
    when verb is {
        'v' => {
            if p.fmt.fmt_flags.sharp_v {
                p.buf.write_byte('(')
                p.buf.write_string(value.type().string())
                p.buf.write_string(")(")
                if u == 0 {
                    p.buf.write_string(NIL_STRING)
                } else {
                    p.fmt0x64(u as uint64, true)
                }
                p.buf.write_byte(')')
            } else {
                if u == 0 {
                    p.fmt.pad_string(NIL_ANGLE_STRING)
                } else {
                    p.fmt0x64(u as uint64, not p.fmt.fmt_flags.sharp)
                }
            }
        }
        'p' => {
            p.fmt0x64(u as uint64, not p.fmt.fmt_flags.sharp)
        }
        'b' | 'o' | 'd' | 'x' | 'X' => {
            p.fmt_integer(arg, value, u as uint64, UNSIGNED, verb)
        }
        _ => {
            p.bad_verb(arg, value, verb)
        }
    }
}

function (mutable p: &Pp).catch_panic(arg: any, verb: character, method: string) {
    {
        let err = recover()
        if err != nil {
            {
                let v = reflect::value_of(arg)
                if v.kind() == reflect::POINTER and v.is_nil() {
                    p.buf.write_string(NIL_ANGLE_STRING)
                    return
                }
            }
            if p.panicking {
                panic(err)
            }
            let old_flags = p.fmt.fmt_flags
            p.fmt.clearflags()
            p.buf.write_string(PERCENT_BANG_STRING)
            p.buf.write_rune(verb)
            p.buf.write_string(PANIC_STRING)
            p.buf.write_string(method)
            p.buf.write_string(" method: ")
            p.panicking = true
            p.print_arg(err, 'v')
            p.panicking = false
            p.buf.write_byte(')')
            p.fmt.fmt_flags = old_flags
        }
    }
}

function (mutable p: &Pp).call_format(arg: any, formatter: Formatter, verb: character) {
    defer p.catch_panic(arg, verb, "Format")
    formatter.format(p, verb)
}

function (mutable p: &Pp).call_go_string(arg: any, stringer: GoStringer, verb: character) {
    defer p.catch_panic(arg, verb, "GoString")
    p.fmt.fmt_s(stringer.go_string())
}

function (mutable p: &Pp).call_error(arg: any, err: Error, value: reflect::Value, verb: character) {
    defer p.catch_panic(arg, verb, "Error")
    p.fmt_string(arg, value, err.error(), verb)
}

function (mutable p: &Pp).call_string(arg: any, stringer: Stringer, value: reflect::Value, verb: character) {
    defer p.catch_panic(arg, verb, "String")
    p.fmt_string(arg, value, stringer.string(), verb)
}

function (mutable p: &Pp).handle_methods(arg: any, value: reflect::Value, mutable verb: character) -> boolean {
    if p.erroring {
        return false
    }
    if verb == 'w' {
        let (_, ok) = try_as<Error>(arg)
        if not ok or not p.wrap_errs {
            p.bad_verb(arg, value, verb)
            return true
        }
        verb = 'v'
    }
    {
        let (formatter, ok) = try_as<Formatter>(arg)
        if ok {
            p.call_format(arg, formatter, verb)
            return true
        }
    }
    if p.fmt.fmt_flags.sharp_v {
        {
            let (stringer, ok) = try_as<GoStringer>(arg)
            if ok {
                p.call_go_string(arg, stringer, verb)
                return true
            }
        }
    } else {
        when verb is {
            'v' | 's' | 'x' | 'X' | 'q' => {
                when arg is {
                    Error as v => {
                        p.call_error(arg, v, value, verb)
                        return true
                    }
                    Stringer as v => {
                        p.call_string(arg, v, value, verb)
                        return true
                    }
                }
            }
        }
    }
    return false
}

function (mutable p: &Pp).print_arg(mutable arg: any, verb: character) {
    if arg == nil {
        when verb is {
            'T' | 'v' => {
                p.fmt.pad_string(NIL_ANGLE_STRING)
            }
            _ => {
                p.bad_verb(arg, reflect::Value {}, verb)
            }
        }
        return
    }
    when verb is {
        'T' => {
            p.fmt.fmt_s(reflect::type_of(arg).string())
            return
        }
        'p' => {
            p.fmt_pointer(arg, reflect::value_of(arg), 'p')
            return
        }
    }
    {
        let f = arg
        when f is {
            boolean as f => {
                p.fmt_bool(arg, reflect::Value {}, f, verb)
            }
            float32 as f => {
                p.fmt_float(arg, reflect::Value {}, f as float, 32, verb)
            }
            float as f => {
                p.fmt_float(arg, reflect::Value {}, f, 64, verb)
            }
            complex32 as f => {
                p.fmt_complex(arg, reflect::Value {}, f as complex64, 64, verb)
            }
            complex64 as f => {
                p.fmt_complex(arg, reflect::Value {}, f, 128, verb)
            }
            integer as f => {
                p.fmt_integer(arg, reflect::Value {}, f as uint64, SIGNED, verb)
            }
            int8 as f => {
                p.fmt_integer(arg, reflect::Value {}, f as uint64, SIGNED, verb)
            }
            int16 as f => {
                p.fmt_integer(arg, reflect::Value {}, f as uint64, SIGNED, verb)
            }
            int32 as f => {
                p.fmt_integer(arg, reflect::Value {}, f as uint64, SIGNED, verb)
            }
            int64 as f => {
                p.fmt_integer(arg, reflect::Value {}, f as uint64, SIGNED, verb)
            }
            uint as f => {
                p.fmt_integer(arg, reflect::Value {}, f as uint64, UNSIGNED, verb)
            }
            uint8 as f => {
                p.fmt_integer(arg, reflect::Value {}, f as uint64, UNSIGNED, verb)
            }
            uint16 as f => {
                p.fmt_integer(arg, reflect::Value {}, f as uint64, UNSIGNED, verb)
            }
            uint32 as f => {
                p.fmt_integer(arg, reflect::Value {}, f as uint64, UNSIGNED, verb)
            }
            uint64 as f => {
                p.fmt_integer(arg, reflect::Value {}, f, UNSIGNED, verb)
            }
            uintptr as f => {
                p.fmt_integer(arg, reflect::Value {}, f as uint64, UNSIGNED, verb)
            }
            string as f => {
                p.fmt_string(arg, reflect::Value {}, f, verb)
            }
            [byte] as f => {
                p.fmt_bytes(f, verb, "[]byte")
            }
            reflect::Value as f => {
                if f.is_valid() and f.can_interface() {
                    arg = f.interface()
                    if p.handle_methods(arg, reflect::Value {}, verb) {
                        return
                    }
                }
                p.print_value(f, verb, 0)
            }
            _ => {
                if not p.handle_methods(arg, reflect::Value {}, verb) {
                    p.print_value(reflect::value_of(f), verb, 0)
                }
            }
        }
    }
}

// Pp.print_value is similar to printArg but starts with a reflect value, not an interface{} value.
// It does not handle 'p' and 'T' verbs because these should have been already handled by printArg.
function (mutable p: &Pp).print_value(value: reflect::Value, verb: character, depth: integer) {
    if depth > 0 and value.is_valid() and value.can_interface() {
        let arg = value.interface()
        if p.handle_methods(arg, value, verb) {
            return
        }
    }
    {
        let f = value
        when value.kind() is {
            reflect::INVALID => {
                if depth == 0 {
                    p.buf.write_string(INV_REFLECT_STRING)
                } else {
                    when verb is {
                        'v' => {
                            p.buf.write_string(NIL_ANGLE_STRING)
                        }
                        _ => {
                            p.bad_verb(nil, value, verb)
                        }
                    }
                }
            }
            reflect::BOOL => {
                p.fmt_bool(nil, value, f.bool(), verb)
            }
            reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
                p.fmt_integer(nil, value, f.int() as uint64, SIGNED, verb)
            }
            reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
                p.fmt_integer(nil, value, f.uint(), UNSIGNED, verb)
            }
            reflect::FLOAT32 => {
                p.fmt_float(nil, value, f.float(), 32, verb)
            }
            reflect::FLOAT64 => {
                p.fmt_float(nil, value, f.float(), 64, verb)
            }
            reflect::COMPLEX64 => {
                p.fmt_complex(nil, value, f.complex(), 64, verb)
            }
            reflect::COMPLEX128 => {
                p.fmt_complex(nil, value, f.complex(), 128, verb)
            }
            reflect::STRING => {
                p.fmt_string(nil, value, f.string(), verb)
            }
            reflect::MAP => {
                if p.fmt.fmt_flags.sharp_v {
                    p.buf.write_string(f.type().string())
                    if f.is_nil() {
                        p.buf.write_string(NIL_PAREN_STRING)
                        return
                    }
                    p.buf.write_byte('{')
                } else {
                    p.buf.write_string(MAP_STRING)
                }
                let sorted = fmtsort::sort(f)
                for (i, m) in sorted {
                    if i > 0 {
                        if p.fmt.fmt_flags.sharp_v {
                            p.buf.write_string(COMMA_SPACE_STRING)
                        } else {
                            p.buf.write_byte(' ')
                        }
                    }
                    p.print_value(m.key, verb, depth + 1)
                    p.buf.write_byte(':')
                    p.print_value(m.value, verb, depth + 1)
                }
                if p.fmt.fmt_flags.sharp_v {
                    p.buf.write_byte('}')
                } else {
                    p.buf.write_byte(']')
                }
            }
            reflect::STRUCT => {
                if p.fmt.fmt_flags.sharp_v {
                    p.buf.write_string(f.type().string())
                }
                p.buf.write_byte('{')
                {
                    let mutable i = 0
                    while i < f.num_field() {
                        if i > 0 {
                            if p.fmt.fmt_flags.sharp_v {
                                p.buf.write_string(COMMA_SPACE_STRING)
                            } else {
                                p.buf.write_byte(' ')
                            }
                        }
                        if p.fmt.fmt_flags.plus_v or p.fmt.fmt_flags.sharp_v {
                            {
                                let name = f.type().field(i).name
                                if name != "" {
                                    p.buf.write_string(name)
                                    p.buf.write_byte(':')
                                }
                            }
                        }
                        p.print_value(get_field(f, i), verb, depth + 1)
                        i += 1
                    }
                }
                p.buf.write_byte('}')
            }
            reflect::INTERFACE => {
                let value = f.elem()
                if not value.is_valid() {
                    if p.fmt.fmt_flags.sharp_v {
                        p.buf.write_string(f.type().string())
                        p.buf.write_string(NIL_PAREN_STRING)
                    } else {
                        p.buf.write_string(NIL_ANGLE_STRING)
                    }
                } else {
                    p.print_value(value, verb, depth + 1)
                }
            }
            reflect::ARRAY | reflect::SLICE => {
                when verb is {
                    's' | 'q' | 'x' | 'X' => {
                        let t = f.type()
                        if t.elem().kind() == reflect::UINT8 {
                            let mutable bytes: [byte] = nil
                            if f.kind() == reflect::SLICE or f.can_addr() {
                                bytes = f.bytes()
                            } else {
                                bytes = ([byte])::with_length(f.len())
                                for i in 0..<bytes.length() {
                                    bytes[i] = f.index(i).uint() as byte
                                }
                            }
                            p.fmt_bytes(bytes, verb, t.string())
                            return
                        }
                    }
                }
                if p.fmt.fmt_flags.sharp_v {
                    p.buf.write_string(f.type().string())
                    if f.kind() == reflect::SLICE and f.is_nil() {
                        p.buf.write_string(NIL_PAREN_STRING)
                        return
                    }
                    p.buf.write_byte('{')
                    {
                        let mutable i = 0
                        while i < f.len() {
                            if i > 0 {
                                p.buf.write_string(COMMA_SPACE_STRING)
                            }
                            p.print_value(f.index(i), verb, depth + 1)
                            i += 1
                        }
                    }
                    p.buf.write_byte('}')
                } else {
                    p.buf.write_byte('[')
                    {
                        let mutable i = 0
                        while i < f.len() {
                            if i > 0 {
                                p.buf.write_byte(' ')
                            }
                            p.print_value(f.index(i), verb, depth + 1)
                            i += 1
                        }
                    }
                    p.buf.write_byte(']')
                }
            }
            reflect::POINTER => {
                if depth == 0 and f.unsafe_pointer() != nil {
                    {
                        let a = f.elem()
                        when a.kind() is {
                            reflect::ARRAY | reflect::SLICE | reflect::STRUCT | reflect::MAP => {
                                p.buf.write_byte('&')
                                p.print_value(a, verb, depth + 1)
                                return
                            }
                        }
                    }
                }
                {
                    p.fmt_pointer(nil, f, verb)
                }
            }
            reflect::CHAN | reflect::FUNC | reflect::UNSAFE_POINTER => {
                p.fmt_pointer(nil, f, verb)
            }
            _ => {
                p.unknown_type(f)
            }
        }
    }
}

// int_from_arg gets the argNumth element of a. On return, isInt reports whether the argument has integer type.
function int_from_arg(a: [any], arg_num: integer) -> (integer, boolean, integer) {
    let mutable num: integer = 0
    let mutable is_int: boolean = false
    let mutable new_arg_num: integer = 0
    new_arg_num = arg_num
    if arg_num < a.length() {
        (num, is_int) = try_as<integer>(a[arg_num])
        if not is_int {
            {
                let v = reflect::value_of(a[arg_num])
                when v.kind() is {
                    reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
                        let n = v.int()
                        if n as integer as int64 == n {
                            num = n as integer
                            is_int = true
                        }
                    }
                    reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
                        let n = v.uint()
                        if n as int64 >= 0 and n as integer as uint64 == n {
                            num = n as integer
                            is_int = true
                        }
                    }
                    _ => {
                    }
                }
            }
        }
        new_arg_num = arg_num + 1
        if too_large(num) {
            num = 0
            is_int = false
        }
    }
    return (num, is_int, new_arg_num)
}

// parse_arg_number returns the value of the bracketed number, minus 1
// (explicit argument numbers are one-indexed but we want zero-indexed).
// The opening bracket is known to be present at format[0].
// The returned values are the index, the number of bytes to consume
// up to the closing paren, if present, and whether the number parsed
// ok. The bytes to consume will be 1 if no closing paren is present.
function parse_arg_number(format: string) -> (integer, integer, boolean) {
    if format.length() < 3 {
        return (0, 1, false)
    }
    {
        let mutable i = 1
        while i < format.length() {
            if format[i] == ']' {
                let (width, ok, newi) = parsenum_inner(format, 1, i)
                if not ok or newi != i {
                    return (0, i + 1, false)
                }
                return (width - 1, i + 1, true)
            }
            i += 1
        }
    }
    return (0, 1, false)
}

// Pp.arg_number returns the next argument to evaluate, which is either the value of the passed-in
// argNum or the value of the bracketed integer that begins format[i:]. It also returns
// the new value of i, that is, the index of the next byte of the format to process.
function (mutable p: &Pp).arg_number(arg_num: integer, format: string, i: integer, num_args: integer) -> (integer, integer, boolean) {
    if format.length() <= i or format[i] != '[' {
        return (arg_num, i, false)
    }
    p.reordered = true
    let (index, wid, ok) = parse_arg_number(format[i..])
    if ok and 0 <= index and index < num_args {
        return (index, i + wid, true)
    }
    p.good_arg_num = false
    return (arg_num, i + wid, ok)
}

function (mutable p: &Pp).bad_arg_num(verb: character) {
    p.buf.write_string(PERCENT_BANG_STRING)
    p.buf.write_rune(verb)
    p.buf.write_string(BAD_INDEX_STRING)
}

function (mutable p: &Pp).missing_arg(verb: character) {
    p.buf.write_string(PERCENT_BANG_STRING)
    p.buf.write_rune(verb)
    p.buf.write_string(MISSING_STRING)
}

function (mutable p: &Pp).do_printf(format: string, a: [any]) {
    let end = format.length()
    let mutable arg_num = 0
    let mutable after_index = false
    p.reordered = false
    label 'format_loop:
    let mutable i = 0
    while i < end {
        p.good_arg_num = true
        let lasti = i
        while i < end and format[i] != '%' {
            i += 1
        }
        if i > lasti {
            p.buf.write_string(format[lasti..<i])
        }
        if i >= end {
            break
        }
        i += 1
        p.fmt.clearflags()
        label 'simple_format:
        while i < end {
            let c = format[i]
            when c is {
                '#' => {
                    p.fmt.fmt_flags.sharp = true
                }
                '0' => {
                    p.fmt.fmt_flags.zero = true
                }
                '+' => {
                    p.fmt.fmt_flags.plus = true
                }
                '-' => {
                    p.fmt.fmt_flags.minus = true
                }
                ' ' => {
                    p.fmt.fmt_flags.space = true
                }
                _ => {
                    if 'a' <= c and c <= 'z' and arg_num < a.length() {
                        when c is {
                            'w' => {
                                p.wrapped_errs = p.wrapped_errs.appending(arg_num)
                                {
                                    p.fmt.fmt_flags.sharp_v = p.fmt.fmt_flags.sharp
                                    p.fmt.fmt_flags.sharp = false
                                    p.fmt.fmt_flags.plus_v = p.fmt.fmt_flags.plus
                                    p.fmt.fmt_flags.plus = false
                                }
                            }
                            'v' => {
                                p.fmt.fmt_flags.sharp_v = p.fmt.fmt_flags.sharp
                                p.fmt.fmt_flags.sharp = false
                                p.fmt.fmt_flags.plus_v = p.fmt.fmt_flags.plus
                                p.fmt.fmt_flags.plus = false
                            }
                        }
                        p.print_arg(a[arg_num], c as character)
                        arg_num += 1
                        i += 1
                        continue 'format_loop
                    }
                    break 'simple_format
                }
            }
            i += 1
        }
        (arg_num, i, after_index) = p.arg_number(arg_num, format, i, a.length())
        if i < end and format[i] == '*' {
            i += 1
            (p.fmt.wid, p.fmt.fmt_flags.wid_present, arg_num) = int_from_arg(a, arg_num)
            if not p.fmt.fmt_flags.wid_present {
                p.buf.write_string(BAD_WIDTH_STRING)
            }
            if p.fmt.wid < 0 {
                p.fmt.wid = -p.fmt.wid
                p.fmt.fmt_flags.minus = true
                p.fmt.fmt_flags.zero = false
            }
            after_index = false
        } else {
            (p.fmt.wid, p.fmt.fmt_flags.wid_present, i) = parsenum_inner(format, i, end)
            if after_index and p.fmt.fmt_flags.wid_present {
                p.good_arg_num = false
            }
        }
        if i + 1 < end and format[i] == '.' {
            i += 1
            if after_index {
                p.good_arg_num = false
            }
            (arg_num, i, after_index) = p.arg_number(arg_num, format, i, a.length())
            if i < end and format[i] == '*' {
                i += 1
                (p.fmt.prec, p.fmt.fmt_flags.prec_present, arg_num) = int_from_arg(a, arg_num)
                if p.fmt.prec < 0 {
                    p.fmt.prec = 0
                    p.fmt.fmt_flags.prec_present = false
                }
                if not p.fmt.fmt_flags.prec_present {
                    p.buf.write_string(BAD_PREC_STRING)
                }
                after_index = false
            } else {
                (p.fmt.prec, p.fmt.fmt_flags.prec_present, i) = parsenum_inner(format, i, end)
                if not p.fmt.fmt_flags.prec_present {
                    p.fmt.prec = 0
                    p.fmt.fmt_flags.prec_present = true
                }
            }
        }
        if not after_index {
            (arg_num, i, after_index) = p.arg_number(arg_num, format, i, a.length())
        }
        if i >= end {
            p.buf.write_string(NO_VERB_STRING)
            break
        }
        let (verb, size) = utf8::decode_rune_in_string(format[i..])
        i += size
        when {
            verb == '%' => {
                p.buf.write_byte('%')
            }
            not p.good_arg_num => {
                p.bad_arg_num(verb)
            }
            arg_num >= a.length() => {
                p.missing_arg(verb)
            }
            verb == 'w' => {
                p.wrapped_errs = p.wrapped_errs.appending(arg_num)
                {
                    p.fmt.fmt_flags.sharp_v = p.fmt.fmt_flags.sharp
                    p.fmt.fmt_flags.sharp = false
                    p.fmt.fmt_flags.plus_v = p.fmt.fmt_flags.plus
                    p.fmt.fmt_flags.plus = false
                }
                {
                    p.print_arg(a[arg_num], verb)
                    arg_num += 1
                }
            }
            verb == 'v' => {
                p.fmt.fmt_flags.sharp_v = p.fmt.fmt_flags.sharp
                p.fmt.fmt_flags.sharp = false
                p.fmt.fmt_flags.plus_v = p.fmt.fmt_flags.plus
                p.fmt.fmt_flags.plus = false
                {
                    p.print_arg(a[arg_num], verb)
                    arg_num += 1
                }
            }
            _ => {
                p.print_arg(a[arg_num], verb)
                arg_num += 1
            }
        }
    }
    if not p.reordered and arg_num < a.length() {
        p.fmt.clearflags()
        p.buf.write_string(EXTRA_STRING)
        for (i, arg) in a[arg_num..] {
            if i > 0 {
                p.buf.write_string(COMMA_SPACE_STRING)
            }
            if arg == nil {
                p.buf.write_string(NIL_ANGLE_STRING)
            } else {
                p.buf.write_string(reflect::type_of(arg).string())
                p.buf.write_byte('=')
                p.print_arg(arg, 'v')
            }
        }
        p.buf.write_byte(')')
    }
}

function (mutable p: &Pp).do_print(a: [any]) {
    let mutable prev_string = false
    for (arg_num, arg) in a {
        let is_string = arg != nil and reflect::type_of(arg).kind() == reflect::STRING
        if arg_num > 0 and not is_string and not prev_string {
            p.buf.write_byte(' ')
        }
        p.print_arg(arg, 'v')
        prev_string = is_string
    }
}

// Pp.do_println is like doPrint but always adds a space between arguments
// and a newline after the last argument.
function (mutable p: &Pp).do_println(a: [any]) {
    for (arg_num, arg) in a {
        if arg_num > 0 {
            p.buf.write_byte(' ')
        }
        p.print_arg(arg, 'v')
    }
    p.buf.write_byte('\n')
}
