// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/fmt/scan.go
module fmt

import errors
import io
import math
import os
import reflect
import strconv
import sync
import unicode.utf8

// ScanState represents the scanner state passed to custom scanners.
// Scanners may do character-at-a-time scanning or ask the ScanState
// to discover the next space-delimited token.
export interface ScanState {
    function read_rune() -> (character, integer, Error)
    function unread_rune() -> Error
    function skip_space()
    function token(skip_space: boolean, f: (character) -> boolean) -> ([byte], Error)
    function width() -> (integer, boolean)
    function read(buf: [byte]) -> (integer, Error)
}

// Scanner is implemented by any value that has a Scan method, which scans
// the input for the representation of a value and stores the result in the
// receiver, which must be a pointer to be useful. The Scan method is called
// for any argument to `scan`, `scanf`, or `scanln` that implements it.
export interface Scanner {
    function scan(state: ScanState, verb: character) -> Error
}

// scan scans text read from standard input, storing successive
// space-separated values into successive arguments. Newlines count
// as space. It returns the number of items successfully scanned.
// If that is less than the number of arguments, err will report why.
export function scan(a: [any]...) -> (integer, Error) {
    return fscan(os::stdin, a...)
}

// scanln is similar to `scan`, but stops scanning at a newline and
// after the final item there must be a newline or EOF.
export function scanln(a: [any]...) -> (integer, Error) {
    return fscanln(os::stdin, a...)
}

// scanf scans text read from standard input, storing successive
// space-separated values into successive arguments as determined by
// the format. It returns the number of items successfully scanned.
// If that is less than the number of arguments, err will report why.
// Newlines in the input must match newlines in the format.
// The one exception: the verb %c always scans the next character in the
// input, even if it is a space (or tab etc.) or newline.
export function scanf(format: string, a: [any]...) -> (integer, Error) {
    return fscanf(os::stdin, format, a...)
}

type StringReader = string

export function (mutable r: &StringReader).read(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    n = b.copy_from(*r)
    *r = (*r)[n..]
    if n == 0 {
        err = io::eof
    }
    return (n, err)
}

// sscan scans the argument string, storing successive space-separated
// values into successive arguments. Newlines count as space. It
// returns the number of items successfully scanned. If that is less
// than the number of arguments, err will report why.
export function sscan(mutable str: string, a: [any]...) -> (integer, Error) {
    return fscan((&str) as &StringReader, a...)
}

// sscanln is similar to `sscan`, but stops scanning at a newline and
// after the final item there must be a newline or EOF.
export function sscanln(mutable str: string, a: [any]...) -> (integer, Error) {
    return fscanln((&str) as &StringReader, a...)
}

// sscanf scans the argument string, storing successive space-separated
// values into successive arguments as determined by the format. It
// returns the number of items successfully parsed.
// Newlines in the input must match newlines in the format.
export function sscanf(mutable str: string, format: string, a: [any]...) -> (integer, Error) {
    return fscanf((&str) as &StringReader, format, a...)
}

// fscan scans text read from r, storing successive space-separated
// values into successive arguments. Newlines count as space. It
// returns the number of items successfully scanned. If that is less
// than the number of arguments, err will report why.
export function fscan(r: io::Reader, a: [any]...) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let (mutable s, old) = new_scan_state(r, true, false)
    (n, err) = s.do_scan(a)
    s.free(old)
    return (n, err)
}

// fscanln is similar to `fscan`, but stops scanning at a newline and
// after the final item there must be a newline or EOF.
export function fscanln(r: io::Reader, a: [any]...) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let (mutable s, old) = new_scan_state(r, false, true)
    (n, err) = s.do_scan(a)
    s.free(old)
    return (n, err)
}

// fscanf scans text read from r, storing successive space-separated
// values into successive arguments as determined by the format. It
// returns the number of items successfully parsed.
// Newlines in the input must match newlines in the format.
export function fscanf(r: io::Reader, format: string, a: [any]...) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let (mutable s, old) = new_scan_state(r, false, false)
    (n, err) = s.do_scanf(format, a)
    s.free(old)
    return (n, err)
}

// ScanError represents an error generated by the scanning software.
// It's used as a unique signature to identify such errors when recovering.
struct ScanError {
    err: Error,
}

const EOF = -1

// Ss is the internal implementation of ScanState.
struct Ss {
    rs: io::RuneScanner,
    buf: Buffer,
    count: integer,
    at_eof: boolean,
    ssave: Ssave,
}

// Ssave holds the parts of ss that need to be
// saved and restored on recursive scans.
struct Ssave {
    valid_save: boolean,
    nl_is_end: boolean,
    nl_is_space: boolean,
    arg_limit: integer,
    limit: integer,
    max_wid: integer,
}

// The Read method is only in ScanState so that ScanState
// satisfies io.Reader. It will never be called when used as
// intended, so there is no need to make it actually work.
export function (s: &Ss).read(buf: [byte]) -> (integer, Error) {
    return (0, errors::new("ScanState's Read should not be called. Use ReadRune"))
}

export function (mutable s: &Ss).read_rune() -> (character, integer, Error) {
    let mutable r: character = '\0'
    let mutable size: integer = 0
    let mutable err: Error = nil
    if s.at_eof or s.count >= s.ssave.arg_limit {
        err = io::eof
        return (r, size, err)
    }
    (r, size, err) = s.rs.read_rune()
    if err == nil {
        s.count += 1
        if s.ssave.nl_is_end and r == '\n' {
            s.at_eof = true
        }
    } else if err == io::eof {
        s.at_eof = true
    }
    return (r, size, err)
}

export function (s: &Ss).width() -> (integer, boolean) {
    if s.ssave.max_wid == HUGE_WID {
        return (0, false)
    }
    return (s.ssave.max_wid, true)
}

// The public method returns an error; this private one panics.
// If getRune reaches EOF, the return value is EOF (-1).
function (mutable s: &Ss).get_rune() -> character {
    let mutable r: character = '\0'
    let mutable err: Error = nil
    (r, _, err) = s.read_rune()
    if err != nil {
        if err == io::eof {
            return EOF
        }
        s.error(err)
    }
    return r
}

// Ss.must_read_rune turns io.EOF into a panic(io.ErrUnexpectedEOF).
// It is called in cases such as string scanning where an EOF is a
// syntax error.
function (mutable s: &Ss).must_read_rune() -> character {
    let mutable r: character = '\0'
    r = s.get_rune()
    if r == EOF {
        s.error(io::err_unexpected_eof)
    }
    return r
}

export function (mutable s: &Ss).unread_rune() -> Error {
    s.rs.unread_rune()
    s.at_eof = false
    s.count -= 1
    return nil
}

function (s: &Ss).error(err: Error) {
    panic(ScanError { err: err })
}

function (s: &Ss).error_string(err: string) {
    panic(ScanError { err: errors::new(err) })
}

export function (mutable s: &Ss).token(skip_space: boolean, mutable f: (character) -> boolean) -> ([byte], Error) {
    let mutable tok: [byte] = nil
    let mutable err: Error = nil
    defer function() {
        {
            let e = recover()
            if e != nil {
                {
                    let (se, ok) = try_as<ScanError>(e)
                    if ok {
                        err = se.err
                    } else {
                        panic(e)
                    }
                }
            }
        }
    }()
    if f == nil {
        f = not_space
    }
    s.buf = s.buf[..<0]
    tok = s.token_inner(skip_space, f)
    return (tok, err)
}

// space is a copy of the unicode.White_Space ranges,
// to avoid depending on package unicode.
let space: [[uint16; 2]] = [
    ([uint16; 2]) { 0x0009, 0x000d }, ([uint16; 2]) { 0x0020, 0x0020 },
    ([uint16; 2]) { 0x0085, 0x0085 }, ([uint16; 2]) { 0x00a0, 0x00a0 },
    ([uint16; 2]) { 0x1680, 0x1680 }, ([uint16; 2]) { 0x2000, 0x200a },
    ([uint16; 2]) { 0x2028, 0x2029 }, ([uint16; 2]) { 0x202f, 0x202f },
    ([uint16; 2]) { 0x205f, 0x205f }, ([uint16; 2]) { 0x3000, 0x3000 }
]

function is_space(r: character) -> boolean {
    if r >= 1 << 16 {
        return false
    }
    let rx = r as uint16
    for rng in space {
        if rx < rng[0] {
            return false
        }
        if rx <= rng[1] {
            return true
        }
    }
    return false
}

// not_space is the default scanning function used in Token.
function not_space(r: character) -> boolean {
    return not is_space(r)
}

// ReadRune is a structure to enable reading UTF-8 encoded code points
// from an io.Reader. It is used if the Reader given to the scanner does
// not already implement io.RuneScanner.
struct ReadRune {
    reader: io::Reader,
    buf: [byte; utf8::UTF_MAX],
    pending: integer,
    pend_buf: [byte; utf8::UTF_MAX],
    peek_rune: character,
}

// ReadRune.read_byte returns the next byte from the input, which may be
// left over from a previous read if the UTF-8 was ill-formed.
function (mutable r: &ReadRune).read_byte() -> (byte, Error) {
    let mutable b: byte = 0
    let mutable err: Error = nil
    if r.pending > 0 {
        b = r.pend_buf[0]
        r.pend_buf[0..].copy_from(r.pend_buf[1..])
        r.pending -= 1
        return (b, err)
    }
    let mutable n: integer = 0
    (n, err) = io::read_full(r.reader, r.pend_buf[..<1])
    if n != 1 {
        return (0, err)
    }
    return (r.pend_buf[0], err)
}

// ReadRune.read_rune returns the next UTF-8 encoded code point from the
// io.Reader inside r.
export function (mutable r: &ReadRune).read_rune() -> (character, integer, Error) {
    let mutable rr: character = '\0'
    let mutable size: integer = 0
    let mutable err: Error = nil
    if r.peek_rune >= 0 {
        rr = r.peek_rune
        r.peek_rune = ~r.peek_rune
        size = utf8::rune_len(rr)
        return (rr, size, err)
    }
    (r.buf[0], err) = r.read_byte()
    if err != nil {
        return (rr, size, err)
    }
    if r.buf[0] < utf8::RUNE_SELF {
        rr = r.buf[0] as character
        size = 1
        r.peek_rune = ~rr
        return (rr, size, err)
    }
    let mutable n: integer = 0
    {
        n = 1
        while not utf8::full_rune(r.buf[..<n]) {
            (r.buf[n], err) = r.read_byte()
            if err != nil {
                if err == io::eof {
                    err = nil
                    break
                }
                return (rr, size, err)
            }
            n += 1
        }
    }
    (rr, size) = utf8::decode_rune(r.buf[..<n])
    if size < n {
        r.pend_buf[r.pending..].copy_from(r.buf[size..<n])
        r.pending += n - size
    }
    r.peek_rune = ~rr
    return (rr, size, err)
}

export function (mutable r: &ReadRune).unread_rune() -> Error {
    if r.peek_rune >= 0 {
        return errors::new("fmt: scanning called UnreadRune with no rune available")
    }
    r.peek_rune = ~r.peek_rune
    return nil
}

let mutable ss_free = sync::Pool { new: function() -> any {
    return &Ss {}
} }

// new_scan_state allocates a new ss struct or grab a cached one.
function new_scan_state(r: io::Reader, nl_is_space: boolean, nl_is_end: boolean) -> (&Ss, Ssave) {
    let mutable s: &Ss = nil
    let old = Ssave {}
    s = assert_as<&Ss>(ss_free.get())
    {
        let (rs, ok) = try_as<io::RuneScanner>(r)
        if ok {
            s.rs = rs
        } else {
            s.rs = &ReadRune { reader: r, peek_rune: -1 }
        }
    }
    s.ssave.nl_is_space = nl_is_space
    s.ssave.nl_is_end = nl_is_end
    s.at_eof = false
    s.ssave.limit = HUGE_WID
    s.ssave.arg_limit = HUGE_WID
    s.ssave.max_wid = HUGE_WID
    s.ssave.valid_save = true
    s.count = 0
    return (s, old)
}

// Ss.free saves used ss structs in ssFree; avoid an allocation per invocation.
function (mutable s: &Ss).free(old: Ssave) {
    if old.valid_save {
        s.ssave = old
        return
    }
    if s.buf.capacity() > 1024 {
        return
    }
    s.buf = s.buf[..<0]
    s.rs = nil
    ss_free.put(s)
}

// Ss.skip_space provides Scan methods the ability to skip space and newline
// characters in keeping with the current scanning mode set by format strings
// and `scan`/`scanln`.
export function (mutable s: &Ss).skip_space() {
    loop {
        let r = s.get_rune()
        if r == EOF {
            return
        }
        if r == '\r' and s.peek("\n") {
            continue
        }
        if r == '\n' {
            if s.ssave.nl_is_space {
                continue
            }
            s.error_string("unexpected newline")
            return
        }
        if not is_space(r) {
            s.unread_rune()
            break
        }
    }
}

// Ss.token_inner returns the next space-delimited string from the input. It
// skips white space. For Scanln, it stops at newlines. For Scan,
// newlines are treated as spaces.
function (mutable s: &Ss).token_inner(skip_space: boolean, f: (character) -> boolean) -> [byte] {
    if skip_space {
        s.skip_space()
    }
    loop {
        let r = s.get_rune()
        if r == EOF {
            break
        }
        if not f(r) {
            s.unread_rune()
            break
        }
        s.buf.write_rune(r)
    }
    return s.buf
}

let err_complex = errors::new("syntax error scanning complex number")

let err_bool = errors::new("syntax error scanning boolean")

function index_rune(s: string, r: character) -> integer {
    for (i, c) in s {
        if c == r {
            return i
        }
    }
    return -1
}

// Ss.consume reads the next character in the input and reports whether it is in the ok string.
// If accept is true, it puts the character into the input token.
function (mutable s: &Ss).consume(ok: string, accept: boolean) -> boolean {
    let r = s.get_rune()
    if r == EOF {
        return false
    }
    if index_rune(ok, r) >= 0 {
        if accept {
            s.buf.write_rune(r)
        }
        return true
    }
    if r != EOF and accept {
        s.unread_rune()
    }
    return false
}

// Ss.peek reports whether the next character is in the ok string, without consuming it.
function (mutable s: &Ss).peek(ok: string) -> boolean {
    let r = s.get_rune()
    if r != EOF {
        s.unread_rune()
    }
    return index_rune(ok, r) >= 0
}

function (mutable s: &Ss).not_eof() {
    {
        let r = s.get_rune()
        if r == EOF {
            panic(io::eof)
        }
    }
    s.unread_rune()
}

// Ss.accept checks the next character in the input. If it's a byte (sic) in the string, it puts it in the
// buffer and returns true. Otherwise it return false.
function (mutable s: &Ss).accept(ok: string) -> boolean {
    return s.consume(ok, true)
}

// Ss.ok_verb verifies that the verb is present in the list, setting s.err appropriately if not.
function (mutable s: &Ss).ok_verb(verb: character, ok_verbs: string, typ: string) -> boolean {
    for v in ok_verbs {
        if v == verb {
            return true
        }
    }
    s.error_string("bad verb '%" + (verb as string) + "' for " + typ)
    return false
}

// Ss.scan_bool returns the value of the boolean represented by the next token.
function (mutable s: &Ss).scan_bool(verb: character) -> boolean {
    s.skip_space()
    s.not_eof()
    if not s.ok_verb(verb, "tv", "boolean") {
        return false
    }
    when s.get_rune() is {
        '0' => {
            return false
        }
        '1' => {
            return true
        }
        't' | 'T' => {
            if s.accept("rR") and (not s.accept("uU") or not s.accept("eE")) {
                s.error(err_bool)
            }
            return true
        }
        'f' | 'F' => {
            if s.accept("aA") and (not s.accept("lL") or not s.accept("sS") or not s.accept("eE")) {
                s.error(err_bool)
            }
            return false
        }
    }
    return false
}

const BINARY_DIGITS = "01"

const OCTAL_DIGITS = "01234567"

const DECIMAL_DIGITS = "0123456789"

const HEXADECIMAL_DIGITS = "0123456789aAbBcCdDeEfF"

const SIGN = "+-"

const PERIOD = "."

const EXPONENT = "eEpP"

// Ss.get_base returns the numeric base represented by the verb and its digit string.
function (mutable s: &Ss).get_base(verb: character) -> (integer, string) {
    let mutable base: integer = 0
    let mutable digits: string = ""
    s.ok_verb(verb, "bdoUxXv", "integer")
    base = 10
    digits = DECIMAL_DIGITS
    when verb is {
        'b' => {
            base = 2
            digits = BINARY_DIGITS
        }
        'o' => {
            base = 8
            digits = OCTAL_DIGITS
        }
        'x' | 'X' | 'U' => {
            base = 16
            digits = HEXADECIMAL_DIGITS
        }
    }
    return (base, digits)
}

// Ss.scan_number returns the numerical string with specified digits starting here.
function (mutable s: &Ss).scan_number(digits: string, have_digits: boolean) -> string {
    if not have_digits {
        s.not_eof()
        if not s.accept(digits) {
            s.error_string("expected integer")
        }
    }
    while s.accept(digits) {
    }
    return s.buf as string
}

// Ss.scan_rune returns the next character value in the input.
function (mutable s: &Ss).scan_rune(bit_size: integer) -> int64 {
    s.not_eof()
    let r = s.get_rune()
    let n = bit_size as uint
    let x = ((r as int64) << (64 - n)) >> (64 - n)
    if x != r as int64 {
        s.error_string("overflow on character value " + (r as string))
    }
    return r as int64
}

// Ss.scan_base_prefix reports whether the integer begins with a base prefix
// and returns the base, digit string, and whether a zero was found.
// It is called only if the verb is %v.
function (mutable s: &Ss).scan_base_prefix() -> (integer, string, boolean) {
    if not s.peek("0") {
        return (0, DECIMAL_DIGITS + "_", false)
    }
    s.accept("0")
    when {
        s.peek("bB") => {
            s.consume("bB", true)
            return (0, BINARY_DIGITS + "_", true)
        }
        s.peek("oO") => {
            s.consume("oO", true)
            return (0, OCTAL_DIGITS + "_", true)
        }
        s.peek("xX") => {
            s.consume("xX", true)
            return (0, HEXADECIMAL_DIGITS + "_", true)
        }
        _ => {
            return (0, OCTAL_DIGITS + "_", true)
        }
    }
}

// Ss.scan_int returns the value of the integer represented by the next
// token, checking for overflow. Any error is stored in s.err.
function (mutable s: &Ss).scan_int(verb: character, bit_size: integer) -> int64 {
    if verb == 'c' {
        return s.scan_rune(bit_size)
    }
    s.skip_space()
    s.not_eof()
    let (mutable base, mutable digits) = s.get_base(verb)
    let mutable have_digits = false
    if verb == 'U' {
        if not s.consume("U", false) or not s.consume("+", false) {
            s.error_string("bad unicode format ")
        }
    } else {
        s.accept(SIGN)
        if verb == 'v' {
            (base, digits, have_digits) = s.scan_base_prefix()
        }
    }
    let tok = s.scan_number(digits, have_digits)
    let (i, err) = strconv::parse_int(tok, base, 64)
    if err != nil {
        s.error(err)
    }
    let n = bit_size as uint
    let x = (i << (64 - n)) >> (64 - n)
    if x != i {
        s.error_string("integer overflow on token " + tok)
    }
    return i
}

// Ss.scan_uint returns the value of the unsigned integer represented
// by the next token, checking for overflow. Any error is stored in s.err.
function (mutable s: &Ss).scan_uint(verb: character, bit_size: integer) -> uint64 {
    if verb == 'c' {
        return s.scan_rune(bit_size) as uint64
    }
    s.skip_space()
    s.not_eof()
    let (mutable base, mutable digits) = s.get_base(verb)
    let mutable have_digits = false
    if verb == 'U' {
        if not s.consume("U", false) or not s.consume("+", false) {
            s.error_string("bad unicode format ")
        }
    } else if verb == 'v' {
        (base, digits, have_digits) = s.scan_base_prefix()
    }
    let tok = s.scan_number(digits, have_digits)
    let (i, err) = strconv::parse_uint(tok, base, 64)
    if err != nil {
        s.error(err)
    }
    let n = bit_size as uint
    let x = (i << (64 - n)) >> (64 - n)
    if x != i {
        s.error_string("unsigned integer overflow on token " + tok)
    }
    return i
}

// Ss.float_token returns the floating-point number starting here, no longer than swid
// if the width is specified. It's not rigorous about syntax because it doesn't check that
// we have at least some digits, but Atof will do that.
function (mutable s: &Ss).float_token() -> string {
    s.buf = s.buf[..<0]
    if s.accept("nN") and s.accept("aA") and s.accept("nN") {
        return s.buf as string
    }
    s.accept(SIGN)
    if s.accept("iI") and s.accept("nN") and s.accept("fF") {
        return s.buf as string
    }
    let mutable digits = DECIMAL_DIGITS + "_"
    let mutable exp = EXPONENT
    if s.accept("0") and s.accept("xX") {
        digits = HEXADECIMAL_DIGITS + "_"
        exp = "pP"
    }
    while s.accept(digits) {
    }
    if s.accept(PERIOD) {
        while s.accept(digits) {
        }
    }
    if s.accept(exp) {
        s.accept(SIGN)
        while s.accept(DECIMAL_DIGITS + "_") {
        }
    }
    return s.buf as string
}

// Ss.complex_tokens returns the real and imaginary parts of the complex number starting here.
// The number might be parenthesized and has the format (N+Ni) where N is a floating-point
// number and there are no spaces within.
function (mutable s: &Ss).complex_tokens() -> (string, string) {
    let mutable real: string = ""
    let mutable imag: string = ""
    let parens = s.accept("(")
    real = s.float_token()
    s.buf = s.buf[..<0]
    if not s.accept("+-") {
        s.error(err_complex)
    }
    let imag_sign = s.buf as string
    imag = s.float_token()
    if not s.accept("i") {
        s.error(err_complex)
    }
    if parens and not s.accept(")") {
        s.error(err_complex)
    }
    return (real, imag_sign + imag)
}

function has_x(s: string) -> boolean {
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] == 'x' or s[i] == 'X' {
                return true
            }
            i += 1
        }
    }
    return false
}

// Ss.convert_float converts the string to a float64value.
function (mutable s: &Ss).convert_float(str: string, n: integer) -> float {
    {
        let p = index_rune(str, 'p')
        if p >= 0 and not has_x(str) {
            let (f, mutable err) = strconv::parse_float(str[..<p], n)
            if err != nil {
                {
                    let (mutable e, ok) = try_as<&strconv::NumError>(err)
                    if ok {
                        e.num = str
                    }
                }
                s.error(err)
            }
            let mutable m: integer = 0
            (m, err) = strconv::atoi(str[p + 1..])
            if err != nil {
                {
                    let (mutable e, ok) = try_as<&strconv::NumError>(err)
                    if ok {
                        e.num = str
                    }
                }
                s.error(err)
            }
            return math::ldexp(f, m)
        }
    }
    let (f, err) = strconv::parse_float(str, n)
    if err != nil {
        s.error(err)
    }
    return f
}

// Ss.scan_complex converts the next token to a complex128 value.
// The atof argument is a type-specific reader for the underlying type.
// If we're reading complex64, atof will parse float32s and convert them
// to float64's to avoid reproducing this code for each complex type.
function (mutable s: &Ss).scan_complex(verb: character, n: integer) -> complex64 {
    if not s.ok_verb(verb, FLOAT_VERBS, "complex") {
        return 0
    }
    s.skip_space()
    s.not_eof()
    let (sreal, simag) = s.complex_tokens()
    let real = s.convert_float(sreal, n / 2)
    let imag = s.convert_float(simag, n / 2)
    return complex(real, imag)
}

// Ss.convert_string returns the string represented by the next input characters.
// The format of the input is determined by the verb.
function (mutable s: &Ss).convert_string(verb: character) -> string {
    let mutable str: string = ""
    if not s.ok_verb(verb, "svqxX", "string") {
        return ""
    }
    s.skip_space()
    s.not_eof()
    when verb is {
        'q' => {
            str = s.quoted_string()
        }
        'x' | 'X' => {
            str = s.hex_string()
        }
        _ => {
            str = s.token_inner(true, not_space) as string
        }
    }
    return str
}

// Ss.quoted_string returns the double- or back-quoted string represented by the next input characters.
function (mutable s: &Ss).quoted_string() -> string {
    s.not_eof()
    let quote = s.get_rune()
    when quote is {
        '`' => {
            loop {
                let r = s.must_read_rune()
                if r == quote {
                    break
                }
                s.buf.write_rune(r)
            }
            return s.buf as string
        }
        '"' => {
            s.buf.write_byte('"')
            loop {
                let r = s.must_read_rune()
                s.buf.write_rune(r)
                if r == '\\' {
                    s.buf.write_rune(s.must_read_rune())
                } else if r == '"' {
                    break
                }
            }
            let (result, err) = strconv::unquote(s.buf as string)
            if err != nil {
                s.error(err)
            }
            return result
        }
        _ => {
            s.error_string("expected quoted string")
        }
    }
    return ""
}

// hex_digit returns the value of the hexadecimal digit.
function hex_digit(d: character) -> (integer, boolean) {
    let digit = d as integer
    when digit is {
        '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' => {
            return (digit - '0', true)
        }
        'a' | 'b' | 'c' | 'd' | 'e' | 'f' => {
            return (10 + digit - 'a', true)
        }
        'A' | 'B' | 'C' | 'D' | 'E' | 'F' => {
            return (10 + digit - 'A', true)
        }
    }
    return (-1, false)
}

// Ss.hex_byte returns the next hex-encoded (two-character) byte from the input.
// It returns ok==false if the next bytes in the input do not encode a hex byte.
// If the first byte is hex and the second is not, processing stops.
function (mutable s: &Ss).hex_byte() -> (byte, boolean) {
    let b: byte = 0
    let mutable ok: boolean = false
    let rune1 = s.get_rune()
    if rune1 == EOF {
        return (b, ok)
    }
    let mutable value1: integer = 0
    (value1, ok) = hex_digit(rune1)
    if not ok {
        s.unread_rune()
        return (b, ok)
    }
    let mutable value2: integer = 0
    (value2, ok) = hex_digit(s.must_read_rune())
    if not ok {
        s.error_string("illegal hex digit")
        return (b, ok)
    }
    return (((value1 << 4) | value2) as byte, true)
}

// Ss.hex_string returns the space-delimited hexpair-encoded string.
function (mutable s: &Ss).hex_string() -> string {
    s.not_eof()
    loop {
        let (b, ok) = s.hex_byte()
        if not ok {
            break
        }
        s.buf.write_byte(b)
    }
    if s.buf.length() == 0 {
        s.error_string("no hex data for %x string")
        return ""
    }
    return s.buf as string
}

const FLOAT_VERBS = "beEfFgGv"

const HUGE_WID = 1 << 30

const INT_BITS = 32 << (~(0 as uint) >> 63)

const UINTPTR_BITS = 32 << (~(0 as uintptr) >> 63)

// Ss.scan_percent scans a literal percent character.
function (mutable s: &Ss).scan_percent() {
    s.skip_space()
    s.not_eof()
    if not s.accept("%") {
        s.error_string("missing literal %")
    }
}

// Ss.scan_one scans a single value, deriving the scanner from the type of the argument.
function (mutable s: &Ss).scan_one(verb: character, arg: any) {
    s.buf = s.buf[..<0]
    let mutable err: Error = nil
    {
        let (v, ok) = try_as<Scanner>(arg)
        if ok {
            err = v.scan(s, verb)
            if err != nil {
                if err == io::eof {
                    err = io::err_unexpected_eof
                }
                s.error(err)
            }
            return
        }
    }
    {
        let v = arg
        when v is {
            &boolean as v => {
                *v = s.scan_bool(verb)
            }
            &complex32 as v => {
                *v = s.scan_complex(verb, 64) as complex32
            }
            &complex64 as v => {
                *v = s.scan_complex(verb, 128)
            }
            &integer as v => {
                *v = s.scan_int(verb, INT_BITS) as integer
            }
            &int8 as v => {
                *v = s.scan_int(verb, 8) as int8
            }
            &int16 as v => {
                *v = s.scan_int(verb, 16) as int16
            }
            &int32 as v => {
                *v = s.scan_int(verb, 32) as int32
            }
            &int64 as v => {
                *v = s.scan_int(verb, 64)
            }
            &uint as v => {
                *v = s.scan_uint(verb, INT_BITS) as uint
            }
            &uint8 as v => {
                *v = s.scan_uint(verb, 8) as uint8
            }
            &uint16 as v => {
                *v = s.scan_uint(verb, 16) as uint16
            }
            &uint32 as v => {
                *v = s.scan_uint(verb, 32) as uint32
            }
            &uint64 as v => {
                *v = s.scan_uint(verb, 64)
            }
            &uintptr as v => {
                *v = s.scan_uint(verb, UINTPTR_BITS) as uintptr
            }
            &float32 as v => {
                if s.ok_verb(verb, FLOAT_VERBS, "float32") {
                    s.skip_space()
                    s.not_eof()
                    *v = s.convert_float(s.float_token(), 32) as float32
                }
            }
            &float as v => {
                if s.ok_verb(verb, FLOAT_VERBS, "float64") {
                    s.skip_space()
                    s.not_eof()
                    *v = s.convert_float(s.float_token(), 64)
                }
            }
            &string as v => {
                *v = s.convert_string(verb)
            }
            &[byte] as v => {
                *v = s.convert_string(verb) as [byte]
            }
            _ => {
                let val = reflect::value_of(v)
                let ptr = val
                if ptr.kind() != reflect::POINTER {
                    s.error_string("type not a pointer: " + val.type().string())
                    return
                }
                {
                    let v = ptr.elem()
                    when v.kind() is {
                        reflect::BOOL => {
                            v.set_bool(s.scan_bool(verb))
                        }
                        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
                            v.set_int(s.scan_int(verb, v.type().bits()))
                        }
                        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
                            v.set_uint(s.scan_uint(verb, v.type().bits()))
                        }
                        reflect::STRING => {
                            v.set_string(s.convert_string(verb))
                        }
                        reflect::SLICE => {
                            let typ = v.type()
                            if typ.elem().kind() != reflect::UINT8 {
                                s.error_string("can't scan type: " + val.type().string())
                            }
                            let str = s.convert_string(verb)
                            v.set(reflect::make_slice(typ, str.length(), str.length()))
                            {
                                let mutable i = 0
                                while i < str.length() {
                                    v.index(i).set_uint(str[i] as uint64)
                                    i += 1
                                }
                            }
                        }
                        reflect::FLOAT32 | reflect::FLOAT64 => {
                            s.skip_space()
                            s.not_eof()
                            v.set_float(s.convert_float(s.float_token(), v.type().bits()))
                        }
                        reflect::COMPLEX64 | reflect::COMPLEX128 => {
                            v.set_complex(s.scan_complex(verb, v.type().bits()))
                        }
                        _ => {
                            s.error_string("can't scan type: " + val.type().string())
                        }
                    }
                }
            }
        }
    }
}

// error_handler turns local panics into error returns.
function error_handler(mutable errp: &Error) {
    {
        let e = recover()
        if e != nil {
            {
                let (se, ok) = try_as<ScanError>(e)
                if ok {
                    *errp = se.err
                } else {
                    {
                        let (eof, ok) = try_as<Error>(e)
                        if ok and eof == io::eof {
                            *errp = eof
                        } else {
                            panic(e)
                        }
                    }
                }
            }
        }
    }
}

// Ss.do_scan does the real work for scanning without a format string.
function (mutable s: &Ss).do_scan(a: [any]) -> (integer, Error) {
    let mutable num_processed: integer = 0
    let mutable err: Error = nil
    defer error_handler(&err)
    for arg in a {
        s.scan_one('v', arg)
        num_processed += 1
    }
    if s.ssave.nl_is_end {
        loop {
            let r = s.get_rune()
            if r == '\n' or r == EOF {
                break
            }
            if not is_space(r) {
                s.error_string("expected newline")
                break
            }
        }
    }
    return (num_processed, err)
}

// Ss.advance determines whether the next characters in the input match
// those of the format. It returns the number of bytes (sic) consumed
// in the format. All runs of space characters in either input or
// format behave as a single space. Newlines are special, though:
// newlines in the format must match those in the input and vice versa.
// This routine also handles the %% case. If the return value is zero,
// either format starts with a % (with no following %) or the input
// is empty. If it is negative, the input did not match the string.
function (mutable s: &Ss).advance(format: string) -> integer {
    let mutable i: integer = 0
    while i < format.length() {
        let (mutable fmtc, mutable w) = utf8::decode_rune_in_string(format[i..])
        if is_space(fmtc) {
            let mutable newlines = 0
            let mutable trailing_space = false
            while is_space(fmtc) and i < format.length() {
                if fmtc == '\n' {
                    newlines += 1
                    trailing_space = false
                } else {
                    trailing_space = true
                }
                i += w
                (fmtc, w) = utf8::decode_rune_in_string(format[i..])
            }
            {
                let mutable j = 0
                while j < newlines {
                    let mutable inputc = s.get_rune()
                    while is_space(inputc) and inputc != '\n' {
                        inputc = s.get_rune()
                    }
                    if inputc != '\n' and inputc != EOF {
                        s.error_string("newline in format does not match input")
                    }
                    j += 1
                }
            }
            if trailing_space {
                let mutable inputc = s.get_rune()
                if newlines == 0 {
                    if not is_space(inputc) and inputc != EOF {
                        s.error_string("expected space in input to match format")
                    }
                    if inputc == '\n' {
                        s.error_string("newline in input does not match format")
                    }
                }
                while is_space(inputc) and inputc != '\n' {
                    inputc = s.get_rune()
                }
                if inputc != EOF {
                    s.unread_rune()
                }
            }
            continue
        }
        if fmtc == '%' {
            if i + w == format.length() {
                s.error_string("missing verb: % at end of format string")
            }
            let (nextc, _) = utf8::decode_rune_in_string(format[i + w..])
            if nextc != '%' {
                return i
            }
            i += w
        }
        let inputc = s.must_read_rune()
        if fmtc != inputc {
            s.unread_rune()
            return -1
        }
        i += w
    }
    return i
}

// Ss.do_scanf does the real work when scanning with a format string.
// At the moment, it handles only pointers to basic types.
function (mutable s: &Ss).do_scanf(format: string, a: [any]) -> (integer, Error) {
    let mutable num_processed: integer = 0
    let mutable err: Error = nil
    defer error_handler(&err)
    let end = format.length() - 1
    {
        let mutable i = 0
        while i <= end {
            let mutable w = s.advance(format[i..])
            if w > 0 {
                i += w
                continue
            }
            if format[i] != '%' {
                if w < 0 {
                    s.error_string("input does not match format")
                }
                break
            }
            i += 1
            let mutable wid_present: boolean = false
            (s.ssave.max_wid, wid_present, i) = parsenum(format, i, end)
            if not wid_present {
                s.ssave.max_wid = HUGE_WID
            }
            let mutable c: int32 = '\0'
            (c, w) = utf8::decode_rune_in_string(format[i..])
            i += w
            if c != 'c' {
                s.skip_space()
            }
            if c == '%' {
                s.scan_percent()
                continue
            }
            s.ssave.arg_limit = s.ssave.limit
            {
                let f = s.count + s.ssave.max_wid
                if f < s.ssave.arg_limit {
                    s.ssave.arg_limit = f
                }
            }
            if num_processed >= a.length() {
                s.error_string("too few operands for format '%" + format[i - w..] + "'")
                break
            }
            let arg = a[num_processed]
            s.scan_one(c, arg)
            num_processed += 1
            s.ssave.arg_limit = s.ssave.limit
        }
    }
    if num_processed < a.length() {
        s.error_string("too many operands")
    }
    return (num_processed, err)
}
