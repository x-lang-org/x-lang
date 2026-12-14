// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/github.com/ianlancetaylor/demangle/rust.go
module demangle

import fmt
import math
import math.bits
import strings
import unicode.utf8

// rust_to_string demangles a Rust symbol.
function rust_to_string(mutable name: string, options: [Option]) -> (string, Error) {
    let mutable ret: string = ""
    _ = ret
    let mutable err: Error = nil
    _ = err
    if not strings::has_prefix(name, "_R") {
        return ("", err_not_mangled_name)
    }
    defer function() {
        {
            let r = recover()
            if r != nil {
                {
                    let (de, ok) = try_as<DemangleErr>(r)
                    if ok {
                        ret = ""
                        err = de
                        return
                    }
                }
                panic(r)
            }
        }
    }()
    let mutable suffix = ""
    let dot = strings::index(name, ".")
    if dot >= 0 {
        suffix = name[dot..]
        name = name[..<dot]
    }
    name = name[2..]
    let mutable rst = &RustState { orig: name, str: name }
    for o in options {
        if o == NO_TEMPLATE_PARAMS {
            rst.no_generic_args = true
        } else if is_max_length(o) {
            rst.max = max_length_inner(o)
        }
    }
    rst.symbol_name()
    if rst.str.length() > 0 {
        rst.fail("unparsed characters at end of mangled name")
    }
    if suffix != "" {
        let mutable llvm_style = false
        for o in options {
            if o == LLVM_STYLE {
                llvm_style = true
                break
            }
        }
        if llvm_style {
            rst.skip = false
            rst.write_string(" (")
            rst.write_string(suffix)
            rst.write_byte(')')
        }
    }
    let mutable s = rst.buf.string()
    if rst.max > 0 and s.length() > rst.max {
        s = s[..<rst.max]
    }
    return (s, nil)
}

// A rustState holds the current state of demangling a Rust string.
struct RustState {
    orig: string,
    str: string,
    off: integer,
    buf: strings::Builder,
    skip: boolean,
    lifetimes: int64,
    last: byte,
    no_generic_args: boolean,
    max: integer,
}

// RustState.fail panics with demangleErr, to be caught in rustToString.
function (rst: &RustState).fail(err: string) {
    panic(DemangleErr { err: err, off: rst.off })
}

// RustState.advance advances the current string offset.
function (mutable rst: &RustState).advance(add: integer) {
    if rst.str.length() < add {
        panic("internal error")
    }
    rst.str = rst.str[add..]
    rst.off += add
}

// RustState.check_char requires that the next character in the string be c,
// and advances past it.
function (mutable rst: &RustState).check_char(c: byte) {
    if rst.str.length() == 0 or rst.str[0] != c {
        rst.fail("expected " + (c as string))
    }
    rst.advance(1)
}

// RustState.write_byte writes a byte to the buffer.
function (mutable rst: &RustState).write_byte(c: byte) {
    if rst.skip {
        return
    }
    if rst.max > 0 and rst.buf.len() > rst.max {
        rst.skip = true
        return
    }
    rst.last = c
    rst.buf.write_byte(c)
}

// RustState.write_string writes a string to the buffer.
function (mutable rst: &RustState).write_string(s: string) {
    if rst.skip {
        return
    }
    if rst.max > 0 and rst.buf.len() > rst.max {
        rst.skip = true
        return
    }
    if s.length() > 0 {
        rst.last = s[s.length() - 1]
        rst.buf.write_string(s)
    }
}

// RustState.symbol_name parses:
// <symbol-name> = "_R" [<decimal-number>] <path> [<instantiating-crate>]
// <instantiating-crate> = <path>
// We've already skipped the "_R".
function (mutable rst: &RustState).symbol_name() {
    if rst.str.length() < 1 {
        rst.fail("expected symbol-name")
    }
    if is_digit(rst.str[0]) {
        rst.fail("unsupported Rust encoding version")
    }
    rst.path(true)
    if rst.str.length() > 0 {
        rst.skip = true
        rst.path(false)
    }
}

// RustState.path parses:
// <path> = "C" <identifier>                    // crate root
// | "M" <impl-path> <type>              // <T> (inherent impl)
// | "X" <impl-path> <type> <path>       // <T as Trait> (trait impl)
// | "Y" <type> <path>                   // <T as Trait> (trait definition)
// | "N" <namespace> <path> <identifier> // ...::ident (nested path)
// | "I" <path> {<generic-arg>} "E"      // ...<T, U> (generic args)
// | <backref>
// <namespace> = "C"      // closure
// | "S"      // shim
// | <A-Z>    // other special namespaces
// | <a-z>    // internal namespaces
// needsSeparator is true if we need to write out :: for a generic;
// it is passed as false if we are in the middle of a type.
function (mutable rst: &RustState).path(needs_separator: boolean) {
    if rst.str.length() < 1 {
        rst.fail("expected path")
    }
    {
        let c = rst.str[0]
        when c is {
            'C' => {
                rst.advance(1)
                let (_, ident) = rst.identifier()
                rst.write_string(ident)
            }
            'M' | 'X' => {
                rst.advance(1)
                rst.impl_path()
                rst.write_byte('<')
                rst.demangle_type()
                if c == 'X' {
                    rst.write_string(" as ")
                    rst.path(false)
                }
                rst.write_byte('>')
            }
            'Y' => {
                rst.advance(1)
                rst.write_byte('<')
                rst.demangle_type()
                rst.write_string(" as ")
                rst.path(false)
                rst.write_byte('>')
            }
            'N' => {
                rst.advance(1)
                if rst.str.length() < 1 {
                    rst.fail("expected namespace")
                }
                let ns = rst.str[0]
                when {
                    ns >= 'a' and ns <= 'z' => {
                    }
                    ns >= 'A' and ns <= 'Z' => {
                    }
                    _ => {
                        rst.fail("invalid namespace character")
                    }
                }
                rst.advance(1)
                rst.path(needs_separator)
                let (dis, ident) = rst.identifier()
                if ns >= 'A' and ns <= 'Z' {
                    rst.write_string("::{")
                    when ns is {
                        'C' => {
                            rst.write_string("closure")
                        }
                        'S' => {
                            rst.write_string("shim")
                        }
                        _ => {
                            rst.write_byte(ns)
                        }
                    }
                    if ident.length() > 0 {
                        rst.write_byte(':')
                        rst.write_string(ident)
                    }
                    if not rst.skip {
                        fmt::fprintf(&rst.buf, "#%d}", dis)
                        rst.last = '}'
                    }
                } else {
                    rst.write_string("::")
                    rst.write_string(ident)
                }
            }
            'I' => {
                rst.advance(1)
                rst.path(needs_separator)
                if needs_separator {
                    rst.write_string("::")
                }
                rst.write_byte('<')
                rst.generic_args()
                rst.write_byte('>')
                rst.check_char('E')
            }
            'B' => {
                rst.backref(function() {
                    rst.path(needs_separator)
                })
            }
            _ => {
                rst.fail("unrecognized letter in path")
            }
        }
    }
}

// RustState.impl_path parses:
// <impl-path> = [<disambiguator>] <path>
function (mutable rst: &RustState).impl_path() {
    let hold = rst.skip
    rst.skip = true
    defer function() {
        rst.skip = hold
    }()
    rst.disambiguator()
    rst.path(false)
}

// RustState.identifier parses:
// <identifier> = [<disambiguator>] <undisambiguated-identifier>
// It returns the disambiguator and the identifier.
function (mutable rst: &RustState).identifier() -> (int64, string) {
    let dis = rst.disambiguator()
    let (ident, _) = rst.undisambiguated_identifier()
    return (dis, ident)
}

// RustState.disambiguator parses an optional:
// <disambiguator> = "s" <base-62-number>
function (mutable rst: &RustState).disambiguator() -> int64 {
    if rst.str.length() == 0 or rst.str[0] != 's' {
        return 0
    }
    rst.advance(1)
    return rst.base62_number() + 1
}

// RustState.undisambiguated_identifier parses:
// <undisambiguated-identifier> = ["u"] <decimal-number> ["_"] <bytes>
function (mutable rst: &RustState).undisambiguated_identifier() -> (string, boolean) {
    let mutable id: string = ""
    let mutable is_punycode: boolean = false
    is_punycode = false
    if rst.str.length() > 0 and rst.str[0] == 'u' {
        rst.advance(1)
        is_punycode = true
    }
    let val = rst.decimal_number()
    if rst.str.length() > 0 and rst.str[0] == '_' {
        rst.advance(1)
    }
    if rst.str.length() < val {
        rst.fail("not enough characters for identifier")
    }
    id = rst.str[..<val]
    rst.advance(val)
    {
        let mutable i = 0
        while i < id.length() {
            let c = id[i]
            when {
                c >= '0' and c <= '9' => {
                }
                c >= 'A' and c <= 'Z' => {
                }
                c >= 'a' and c <= 'z' => {
                }
                c == '_' => {
                }
                _ => {
                    rst.fail("invalid character in identifier")
                }
            }
            i += 1
        }
    }
    if is_punycode {
        id = rst.expand_punycode(id)
    }
    return (id, is_punycode)
}

// RustState.expand_punycode decodes the Rust version of punycode.
// This algorithm is taken from RFC 3492 section 6.2.
function (mutable rst: &RustState).expand_punycode(s: string) -> string {
    const BASE = 36
    const TMIN = 1
    const TMAX = 26
    const SKEW = 38
    const DAMP = 700
    const INITIAL_BIAS = 72
    const INITIAL_N = 128
    let mutable output: [character] = nil
    let mutable encoding: string = ""
    let idx = strings::last_index(s, "_")
    if idx >= 0 {
        output = s[..<idx] as [character]
        encoding = s[idx + 1..]
    } else {
        encoding = s
    }
    let mutable i = 0
    let mutable n = INITIAL_N
    let mutable bias = INITIAL_BIAS
    let mutable pos = 0
    while pos < encoding.length() {
        let old_i = i
        let mutable w = 1
        {
            let mutable k = BASE
            loop {
                if pos == encoding.length() {
                    rst.fail("unterminated punycode")
                }
                let mutable digit: byte = 0
                let d = encoding[pos]
                pos += 1
                when {
                    '0' <= d and d <= '9' => {
                        digit = d - '0' + 26
                    }
                    'A' <= d and d <= 'Z' => {
                        digit = d - 'A'
                    }
                    'a' <= d and d <= 'z' => {
                        digit = d - 'a'
                    }
                    _ => {
                        rst.fail("invalid punycode digit")
                    }
                }
                i += (digit as integer) * w
                if i < 0 {
                    rst.fail("punycode number overflow")
                }
                let mutable t: integer = 0
                if k <= bias {
                    t = TMIN
                } else if k > bias + TMAX {
                    t = TMAX
                } else {
                    t = k - bias
                }
                if digit as integer < t {
                    break
                }
                if w >= math::MAX_INT32 / BASE {
                    rst.fail("punycode number overflow")
                }
                w *= BASE - t
                k += BASE
            }
        }
        let mutable delta = i - old_i
        let num_points = output.length() + 1
        let first_time = old_i == 0
        if first_time {
            delta /= DAMP
        } else {
            delta /= 2
        }
        delta += delta / num_points
        let mutable k = 0
        while delta > (BASE - TMIN) * TMAX / 2 {
            delta /= BASE - TMIN
            k += BASE
        }
        bias = k + (BASE - TMIN + 1) * delta / (delta + SKEW)
        n += i / (output.length() + 1)
        if n > utf8::MAX_RUNE {
            rst.fail("punycode rune overflow")
        } else if not utf8::valid_rune(n as character) {
            rst.fail("punycode invalid code point")
        }
        i %= output.length() + 1
        output = output.appending(0)
        output[i + 1..].copy_from(output[i..])
        output[i] = n as character
        i += 1
    }
    return output as string
}

// RustState.generic_args prints a list of generic arguments, without angle brackets.
function (mutable rst: &RustState).generic_args() {
    if rst.no_generic_args {
        let hold = rst.skip
        rst.skip = true
        defer function() {
            rst.skip = hold
        }()
    }
    let mutable first = true
    while rst.str.length() > 0 and rst.str[0] != 'E' {
        if first {
            first = false
        } else {
            rst.write_string(", ")
        }
        rst.generic_arg()
    }
}

// RustState.generic_arg parses:
// <generic-arg> = <lifetime>
// | <type>
// | "K" <const> // forward-compat for const generics
// <lifetime> = "L" <base-62-number>
function (mutable rst: &RustState).generic_arg() {
    if rst.str.length() < 1 {
        rst.fail("expected generic-arg")
    }
    if rst.str[0] == 'L' {
        rst.advance(1)
        rst.write_lifetime(rst.base62_number())
    } else if rst.str[0] == 'K' {
        rst.advance(1)
        rst.demangle_const()
    } else {
        rst.demangle_type()
    }
}

// RustState.binder parses an optional:
// <binder> = "G" <base-62-number>
function (mutable rst: &RustState).binder() {
    if rst.str.length() < 1 or rst.str[0] != 'G' {
        return
    }
    rst.advance(1)
    let binder_lifetimes = rst.base62_number() + 1
    if binder_lifetimes >= (rst.str.length() as int64) - rst.lifetimes {
        rst.fail("binder lifetimes overflow")
    }
    rst.write_string("for<")
    {
        let mutable i = 0 as int64
        while i < binder_lifetimes {
            if i > 0 {
                rst.write_string(", ")
            }
            rst.lifetimes += 1
            rst.write_lifetime(1)
            i += 1
        }
    }
    rst.write_string("> ")
}

// RustState.demangle_type parses:
// <type> = <basic-type>
// | <path>                      // named type
// | "A" <type> <const>          // [T; N]
// | "S" <type>                  // [T]
// | "T" {<type>} "E"            // (T1, T2, T3, ...)
// | "R" [<lifetime>] <type>     // &T
// | "Q" [<lifetime>] <type>     // &mut T
// | "P" <type>                  // *const T
// | "O" <type>                  // *mut T
// | "F" <fn-sig>                // fn(...) -> ...
// | "D" <dyn-bounds> <lifetime> // dyn Trait<Assoc = X> + Send + 'a
// | <backref>
function (mutable rst: &RustState).demangle_type() {
    if rst.str.length() < 1 {
        rst.fail("expected type")
    }
    let c = rst.str[0]
    if c >= 'a' and c <= 'z' {
        rst.basic_type()
        return
    }
    when c is {
        'C' | 'M' | 'X' | 'Y' | 'N' | 'I' => {
            rst.path(false)
        }
        'A' | 'S' => {
            rst.advance(1)
            rst.write_byte('[')
            rst.demangle_type()
            if c == 'A' {
                rst.write_string("; ")
                rst.demangle_const()
            }
            rst.write_byte(']')
        }
        'T' => {
            rst.advance(1)
            rst.write_byte('(')
            let mutable c = 0
            while rst.str.length() > 0 and rst.str[0] != 'E' {
                if c > 0 {
                    rst.write_string(", ")
                }
                c += 1
                rst.demangle_type()
            }
            if c == 1 {
                rst.write_byte(',')
            }
            rst.write_byte(')')
            rst.check_char('E')
        }
        'R' | 'Q' => {
            rst.advance(1)
            rst.write_byte('&')
            if rst.str.length() > 0 and rst.str[0] == 'L' {
                rst.advance(1)
                {
                    let lifetime = rst.base62_number()
                    if lifetime > 0 {
                        rst.write_lifetime(lifetime)
                        rst.write_byte(' ')
                    }
                }
            }
            if c == 'Q' {
                rst.write_string("mut ")
            }
            rst.demangle_type()
        }
        'P' => {
            rst.advance(1)
            rst.write_string("*const ")
            rst.demangle_type()
        }
        'O' => {
            rst.advance(1)
            rst.write_string("*mut ")
            rst.demangle_type()
        }
        'F' => {
            rst.advance(1)
            let hold = rst.lifetimes
            rst.fn_sig()
            rst.lifetimes = hold
        }
        'D' => {
            rst.advance(1)
            let hold = rst.lifetimes
            rst.dyn_bounds()
            rst.lifetimes = hold
            if rst.str.length() == 0 or rst.str[0] != 'L' {
                rst.fail("expected L")
            }
            rst.advance(1)
            {
                let lifetime = rst.base62_number()
                if lifetime > 0 {
                    if rst.last != ' ' {
                        rst.write_byte(' ')
                    }
                    rst.write_string("+ ")
                    rst.write_lifetime(lifetime)
                }
            }
        }
        'B' => {
            rst.backref(rst.demangle_type)
        }
        _ => {
            rst.fail("unrecognized character in type")
        }
    }
}

let rust_basic_types = {
    'a': "i8",
    'b': "bool",
    'c': "char",
    'd': "f64",
    'e': "str",
    'f': "f32",
    'h': "u8",
    'i': "isize",
    'j': "usize",
    'l': "i32",
    'm': "u32",
    'n': "i128",
    'o': "u128",
    'p': "_",
    's': "i16",
    't': "u16",
    'u': "()",
    'v': "...",
    'x': "i64",
    'y': "u64",
    'z': "!",
}

// RustState.basic_type parses:
// <basic-type>
function (mutable rst: &RustState).basic_type() {
    if rst.str.length() < 1 {
        rst.fail("expected basic type")
    }
    let (str, ok) = rust_basic_types[rst.str[0]]
    if not ok {
        rst.fail("unrecognized basic type character")
    }
    rst.advance(1)
    rst.write_string(str)
}

// RustState.fn_sig parses:
// <fn-sig> = [<binder>] ["U"] ["K" <abi>] {<type>} "E" <type>
// <abi> = "C"
// | <undisambiguated-identifier>
function (mutable rst: &RustState).fn_sig() {
    rst.binder()
    if rst.str.length() > 0 and rst.str[0] == 'U' {
        rst.advance(1)
        rst.write_string("unsafe ")
    }
    if rst.str.length() > 0 and rst.str[0] == 'K' {
        rst.advance(1)
        if rst.str.length() > 0 and rst.str[0] == 'C' {
            rst.advance(1)
            rst.write_string("extern \"C\" ")
        } else {
            rst.write_string("extern \"")
            let (mutable id, is_punycode) = rst.undisambiguated_identifier()
            if is_punycode {
                rst.fail("punycode used in ABI string")
            }
            id = strings::replace_all(id, "_", "-")
            rst.write_string(id)
            rst.write_string("\" ")
        }
    }
    rst.write_string("fn(")
    let mutable first = true
    while rst.str.length() > 0 and rst.str[0] != 'E' {
        if first {
            first = false
        } else {
            rst.write_string(", ")
        }
        rst.demangle_type()
    }
    rst.check_char('E')
    rst.write_byte(')')
    if rst.str.length() > 0 and rst.str[0] == 'u' {
        rst.advance(1)
    } else {
        rst.write_string(" -> ")
        rst.demangle_type()
    }
}

// RustState.dyn_bounds parses:
// <dyn-bounds> = [<binder>] {<dyn-trait>} "E"
function (mutable rst: &RustState).dyn_bounds() {
    rst.write_string("dyn ")
    rst.binder()
    let mutable first = true
    while rst.str.length() > 0 and rst.str[0] != 'E' {
        if first {
            first = false
        } else {
            rst.write_string(" + ")
        }
        rst.dyn_trait()
    }
    rst.check_char('E')
}

// RustState.dyn_trait parses:
// <dyn-trait> = <path> {<dyn-trait-assoc-binding>}
// <dyn-trait-assoc-binding> = "p" <undisambiguated-identifier> <type>
function (mutable rst: &RustState).dyn_trait() {
    let mutable started = rst.path_start_generics()
    while rst.str.length() > 0 and rst.str[0] == 'p' {
        rst.advance(1)
        if started {
            rst.write_string(", ")
        } else {
            rst.write_byte('<')
            started = true
        }
        let (id, _) = rst.undisambiguated_identifier()
        rst.write_string(id)
        rst.write_string(" = ")
        rst.demangle_type()
    }
    if started {
        rst.write_byte('>')
    }
}

// RustState.path_start_generics is like path but if it sees an I to start generic
// arguments it won't close them. It reports whether it started generics.
function (mutable rst: &RustState).path_start_generics() -> boolean {
    if rst.str.length() < 1 {
        rst.fail("expected path")
    }
    when rst.str[0] is {
        'I' => {
            rst.advance(1)
            rst.path(false)
            rst.write_byte('<')
            rst.generic_args()
            rst.check_char('E')
            return true
        }
        'B' => {
            let mutable started: boolean = false
            rst.backref(function() {
                started = rst.path_start_generics()
            })
            return started
        }
        _ => {
            rst.path(false)
            return false
        }
    }
}

// RustState.write_lifetime writes out a lifetime binding.
function (mutable rst: &RustState).write_lifetime(lifetime: int64) {
    rst.write_byte('\'')
    if lifetime == 0 {
        rst.write_byte('_')
        return
    }
    let depth = rst.lifetimes - lifetime
    if depth < 0 {
        rst.fail("invalid lifetime")
    } else if depth < 26 {
        rst.write_byte('a' + (depth as byte))
    } else {
        rst.write_byte('z')
        if not rst.skip {
            fmt::fprintf(&rst.buf, "%d", depth - 26 + 1)
            rst.last = '0'
        }
    }
}

// RustState.demangle_const parses:
// <const> = <type> <const-data>
// | "p" // placeholder, shown as _
// | <backref>
// <const-data> = ["n"] {<hex-digit>} "_"
function (mutable rst: &RustState).demangle_const() {
    if rst.str.length() < 1 {
        rst.fail("expected constant")
    }
    if rst.str[0] == 'B' {
        rst.backref(rst.demangle_const)
        return
    }
    if rst.str[0] == 'p' {
        rst.advance(1)
        rst.write_byte('_')
        return
    }
    let typ = rst.str[0]
    const INVALID = 0
    const SIGNED_INT = 1
    const UNSIGNED_INT = 2
    const BOOLEAN = 3
    const CHARACTER = 4
    let mutable kind: integer = 0
    when typ is {
        'a' | 's' | 'l' | 'x' | 'n' | 'i' => {
            kind = SIGNED_INT
        }
        'h' | 't' | 'm' | 'y' | 'o' | 'j' => {
            kind = UNSIGNED_INT
        }
        'b' => {
            kind = BOOLEAN
        }
        'c' => {
            kind = CHARACTER
        }
        _ => {
            rst.fail("unrecognized constant type")
        }
    }
    rst.advance(1)
    if kind == SIGNED_INT and rst.str.length() > 0 and rst.str[0] == 'n' {
        rst.advance(1)
        rst.write_byte('-')
    }
    let start = rst.str
    let mutable digits = 0
    let mutable val = 0 as uint64
    label 'digit_loop:
    while rst.str.length() > 0 {
        let c = rst.str[0]
        let mutable digit: uint64 = 0
        when {
            c >= '0' and c <= '9' => {
                digit = (c - '0') as uint64
            }
            c >= 'a' and c <= 'f' => {
                digit = (c - 'a' + 10) as uint64
            }
            c == '_' => {
                rst.advance(1)
                break 'digit_loop
            }
            _ => {
                rst.fail("expected hex digit or _")
            }
        }
        rst.advance(1)
        if val == 0 and digit == 0 and (rst.str.length() == 0 or rst.str[0] != '_') {
            rst.fail("invalid leading 0 in constant")
        }
        val *= 16
        val += digit
        digits += 1
    }
    if digits == 0 {
        rst.fail("expected constant")
    }
    when kind is {
        SIGNED_INT | UNSIGNED_INT => {
            if digits > 16 {
                rst.write_string("0x")
                rst.write_string(start[..<digits])
            } else {
                if not rst.skip {
                    fmt::fprintf(&rst.buf, "%d", val)
                    rst.last = '0'
                }
            }
        }
        BOOLEAN => {
            if digits > 1 {
                rst.fail("boolean value too large")
            } else if val == 0 {
                rst.write_string("false")
            } else if val == 1 {
                rst.write_string("true")
            } else {
                rst.fail("invalid boolean value")
            }
        }
        CHARACTER => {
            if digits > 6 {
                rst.fail("character value too large")
            }
            rst.write_byte('\'')
            if val == '\t' {
                rst.write_string("\\t")
            } else if val == '\r' {
                rst.write_string("\\r")
            } else if val == '\n' {
                rst.write_string("\\n")
            } else if val == '\\' {
                rst.write_string("\\\\")
            } else if val == '\'' {
                rst.write_string("\\'")
            } else if val >= ' ' and val <= '~' {
                rst.write_byte(val as byte)
            } else {
                if not rst.skip {
                    fmt::fprintf(&rst.buf, "\\u{%x}", val)
                    rst.last = '}'
                }
            }
            rst.write_byte('\'')
        }
        _ => {
            panic("internal error")
        }
    }
}

// RustState.base62_number parses:
// <base-62-number> = {<0-9a-zA-Z>} "_"
function (mutable rst: &RustState).base62_number() -> int64 {
    if rst.str.length() > 0 and rst.str[0] == '_' {
        rst.advance(1)
        return 0
    }
    let mutable val = 0 as int64
    while rst.str.length() > 0 {
        let c = rst.str[0]
        rst.advance(1)
        if c == '_' {
            return val + 1
        }
        val *= 62
        if c >= '0' and c <= '9' {
            val += (c - '0') as int64
        } else if c >= 'a' and c <= 'z' {
            val += (c - 'a' + 10) as int64
        } else if c >= 'A' and c <= 'Z' {
            val += (c - 'A' + 36) as int64
        } else {
            rst.fail("invalid digit in base 62 number")
        }
    }
    rst.fail("expected _ after base 62 number")
    return 0
}

// RustState.backref parses:
// <backref> = "B" <base-62-number>
function (mutable rst: &RustState).backref(demangle: () -> unit) {
    let backoff = rst.off
    rst.check_char('B')
    let idx64 = rst.base62_number()
    if rst.skip {
        return
    }
    if rst.max > 0 and rst.buf.len() > rst.max {
        return
    }
    let idx = idx64 as integer
    if idx as int64 != idx64 {
        rst.fail("backref index overflow")
    }
    if idx < 0 or idx >= backoff {
        rst.fail("invalid backref index")
    }
    let hold_str = rst.str
    let hold_off = rst.off
    rst.str = rst.orig[idx..<backoff]
    rst.off = idx
    defer function() {
        rst.str = hold_str
        rst.off = hold_off
    }()
    demangle()
}

function (mutable rst: &RustState).decimal_number() -> integer {
    if rst.str.length() == 0 {
        rst.fail("expected number")
    }
    let mutable val = 0
    while rst.str.length() > 0 and is_digit(rst.str[0]) {
        let add = (rst.str[0] - '0') as integer
        if val >= math::MAX_INT32 / 10 - add {
            rst.fail("decimal number overflow")
        }
        val *= 10
        val += add
        rst.advance(1)
    }
    return val
}

// old_rust_to_string demangles a Rust symbol using the old demangling.
// The second result reports whether this is a valid Rust mangled name.
function old_rust_to_string(mutable name: string, options: [Option]) -> (string, boolean) {
    let mutable max = 0
    for o in options {
        if is_max_length(o) {
            max = max_length_inner(o)
        }
    }
    name = name[3..]
    let hex_digit = function(c: byte) -> (byte, boolean) {
        when {
            c >= '0' and c <= '9' => {
                return (c - '0', true)
            }
            c >= 'a' and c <= 'f' => {
                return (c - 'a' + 10, true)
            }
            _ => {
                return (0, false)
            }
        }
    }
    let mutable seen = 0 as uint16
    {
        let mutable i = name.length() - 17
        while i < name.length() - 1 {
            let (digit, ok) = hex_digit(name[i])
            if not ok {
                return ("", false)
            }
            seen |= 1 << digit
            i += 1
        }
    }
    if bits::ones_count16(seen) < 5 {
        return ("", false)
    }
    name = name[..<name.length() - 20]
    let mutable sb = strings::Builder {}
    while name.length() > 0 {
        if max > 0 and sb.len() > max {
            break
        }
        if not is_digit(name[0]) {
            return ("", false)
        }
        let mutable val = 0
        while name.length() > 0 and is_digit(name[0]) {
            let add = (name[0] - '0') as integer
            if val >= math::MAX_INT32 / 10 - add {
                return ("", false)
            }
            val *= 10
            val += add
            name = name[1..]
        }
        if name.length() > 0 and name[0] == '_' {
            name = name[1..]
            val -= 1
        }
        if name.length() < val {
            return ("", false)
        }
        let mutable id = name[..<val]
        name = name[val..]
        if sb.len() > 0 {
            sb.write_string("::")
        }
        if strings::has_prefix(id, "_$") {
            id = id[1..]
        }
        label 'escape:
        while id.length() > 0 {
            {
                let c = id[0]
                when c is {
                    '$' => {
                        let codes = { "SP": '@', "BP": '*', "RF": '&', "LT": '<', "GT": '>', "LP": '(', "RP": ')' }
                        let mutable valid = true
                        if id.length() > 2 and id[1] == 'C' and id[2] == '$' {
                            sb.write_byte(',')
                            id = id[3..]
                        } else if id.length() > 4 and id[1] == 'u' and id[4] == '$' {
                            let (dig1, ok1) = hex_digit(id[2])
                            let (dig2, ok2) = hex_digit(id[3])
                            let val = (dig1 << 4) | dig2
                            if not ok1 or not ok2 or dig1 > 7 or val < ' ' {
                                valid = false
                            } else {
                                sb.write_byte(val)
                                id = id[5..]
                            }
                        } else if id.length() > 3 and id[3] == '$' {
                            {
                                let (code, ok) = codes[id[1..<3]]
                                if not ok {
                                    valid = false
                                } else {
                                    sb.write_byte(code)
                                    id = id[4..]
                                }
                            }
                        } else {
                            valid = false
                        }
                        if not valid {
                            sb.write_string(id)
                            break 'escape
                        }
                    }
                    '.' => {
                        if strings::has_prefix(id, "..") {
                            sb.write_string("::")
                            id = id[2..]
                        } else {
                            sb.write_byte(c)
                            id = id[1..]
                        }
                    }
                    _ => {
                        sb.write_byte(c)
                        id = id[1..]
                    }
                }
            }
        }
    }
    let mutable s = sb.string()
    if max > 0 and s.length() > max {
        s = s[..<max]
    }
    return (s, true)
}
