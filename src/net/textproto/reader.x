// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/textproto/reader.go
module textproto

import bufio
import bytes
import errors
import fmt
import io
import math
import strconv
import strings
import sync
import unsafe as _

//go:linkname err_message_too_large net/textproto.errMessageTooLarge
// TODO: This should be a distinguishable error (ErrMessageTooLarge)
// to allow mime/multipart and net/http to detect it.
let err_message_too_large = errors::new("message too large")

// A Reader implements convenience methods for reading requests
// or responses from a text protocol network connection.
export struct Reader {
    export r: &bufio::Reader,
    dot: &DotReader,
    buf: [byte],
}

//go:linkname new_reader net/textproto.NewReader
// new_reader returns a new `Reader` reading from r.
// To avoid denial of service attacks, the provided `bufio::Reader`
// should be reading from an `io::limit_reader` or similar Reader to bound
// the size of responses.
export function new_reader(r: &bufio::Reader) -> &Reader {
    return &Reader { r: r }
}

// Reader.read_line reads a single line from r,
// eliding the final \n or \r\n from the returned string.
export function (mutable r: &Reader).read_line() -> (string, Error) {
    let (line, err) = r.read_line_slice(-1)
    return (line as string, err)
}

// Reader.read_line_bytes is like `Reader.read_line` but returns a [byte] instead of a string.
export function (mutable r: &Reader).read_line_bytes() -> ([byte], Error) {
    let (mutable line, err) = r.read_line_slice(-1)
    if line != nil {
        line = bytes::clone(line)
    }
    return (line, err)
}

// Reader.read_line_slice reads a single line from r,
// up to lim bytes long (or unlimited if lim is less than 0),
// eliding the final \r or \r\n from the returned string.
function (mutable r: &Reader).read_line_slice(lim: int64) -> ([byte], Error) {
    r.close_dot()
    let mutable line: [byte] = nil
    loop {
        let (l, more, err) = r.r.read_line()
        if err != nil {
            return (nil, err)
        }
        if lim >= 0 and (line.length() as int64) + (l.length() as int64) > lim {
            return (nil, err_message_too_large)
        }
        if line == nil and not more {
            return (l, nil)
        }
        line = line.extend(l)
        if not more {
            break
        }
    }
    return (line, nil)
}

// Reader.read_continued_line reads a possibly continued line from r,
// eliding the final trailing ASCII white space.
// Lines after the first are considered continuations if they
// begin with a space or tab character. In the returned data,
// continuation lines are separated from the previous line
// only by a single space: the newline and leading white space
// are removed.
// For example, consider this input:
// Line 1
// continued...
// Line 2
// The first call to ReadContinuedLine will return "Line 1 continued..."
// and the second will return "Line 2".
// Empty lines are never continued.
export function (mutable r: &Reader).read_continued_line() -> (string, Error) {
    let (line, err) = r.read_continued_line_slice(-1, no_validation)
    return (line as string, err)
}

// trim returns s with leading and trailing spaces and tabs removed.
// It does not assume Unicode or UTF-8.
function trim(mutable s: [byte]) -> [byte] {
    let mutable i = 0
    while i < s.length() and (s[i] == ' ' or s[i] == '\t') {
        i += 1
    }
    s = s[i..]
    let mutable n = s.length() - 1
    while n >= 0 and (s[n] == ' ' or s[n] == '\t') {
        n -= 1
    }
    return s[..<n + 1]
}

// Reader.read_continued_line_bytes is like `Reader.read_continued_line` but
// returns a [byte] instead of a string.
export function (mutable r: &Reader).read_continued_line_bytes() -> ([byte], Error) {
    let (mutable line, err) = r.read_continued_line_slice(-1, no_validation)
    if line != nil {
        line = bytes::clone(line)
    }
    return (line, err)
}

// Reader.read_continued_line_slice reads continued lines from the reader buffer,
// returning a byte slice with all lines. The validateFirstLine function
// is run on the first read line, and if it returns an error then this
// error is returned from readContinuedLineSlice.
// It reads up to lim bytes of data (or unlimited if lim is less than 0).
function (mutable r: &Reader).read_continued_line_slice(mutable lim: int64, validate_first_line: ([byte]) -> Error) -> ([byte], Error) {
    if validate_first_line == nil {
        return (nil, fmt::errorf("missing validateFirstLine func"))
    }
    let (line, err) = r.read_line_slice(lim)
    if err != nil {
        return (nil, err)
    }
    if line.length() == 0 {
        return (line, nil)
    }
    {
        let err = validate_first_line(line)
        if err != nil {
            return (nil, err)
        }
    }
    if r.r.buffered() > 1 {
        let (peek, _) = r.r.peek(2)
        if (peek.length() > 0 and (is_ascii_letter(peek[0]) or peek[0] == '\n')) or (peek.length() == 2 and peek[0] == '\r' and peek[1] == '\n') {
            return (trim(line), nil)
        }
    }
    r.buf = r.buf[..<0].extend(trim(line))
    if lim < 0 {
        lim = math::MAX_INT64
    }
    lim -= r.buf.length() as int64
    while r.skip_space() > 0 {
        r.buf = r.buf.appending(' ')
        if r.buf.length() as int64 >= lim {
            return (nil, err_message_too_large)
        }
        let (line, err) = r.read_line_slice(lim - (r.buf.length() as int64))
        if err != nil {
            return (nil, err)
        }
        r.buf = r.buf.extend(trim(line))
    }
    return (r.buf, nil)
}

// Reader.skip_space skips R over all spaces and returns the number of bytes skipped.
function (mutable r: &Reader).skip_space() -> integer {
    let mutable n = 0
    loop {
        let (c, err) = r.r.read_byte()
        if err != nil {
            break
        }
        if c != ' ' and c != '\t' {
            r.r.unread_byte()
            break
        }
        n += 1
    }
    return n
}

function (mutable r: &Reader).read_code_line_inner(expect_code: integer) -> (integer, boolean, string, Error) {
    let code: integer = 0
    let continued: boolean = false
    let message: string = ""
    let mutable err: Error = nil
    let mutable line: string = ""
    (line, err) = r.read_line()
    if err != nil {
        return (code, continued, message, err)
    }
    return parse_code_line(line, expect_code)
}

//go:linkname parse_code_line net/textproto.parseCodeLine
function parse_code_line(line: string, expect_code: integer) -> (integer, boolean, string, Error) {
    let mutable code: integer = 0
    let mutable continued: boolean = false
    let mutable message: string = ""
    let mutable err: Error = nil
    if line.length() < 4 or (line[3] != ' ' and line[3] != '-') {
        err = fmt::sprintf("short response: %q", line) as ProtocolError
        return (code, continued, message, err)
    }
    continued = line[3] == '-'
    (code, err) = strconv::atoi(line[0..<3])
    if err != nil or code < 100 {
        err = fmt::sprintf("invalid response code: %q", line) as ProtocolError
        return (code, continued, message, err)
    }
    message = line[4..]
    if (1 <= expect_code and expect_code < 10 and code / 100 != expect_code) or (10 <= expect_code and expect_code < 100 and code / 10 != expect_code) or (100 <= expect_code and expect_code < 1000 and code != expect_code) {
        err = &ErrorValue { code: code, msg: message }
    }
    return (code, continued, message, err)
}

// Reader.read_code_line reads a response code line of the form
// code message
// where code is a three-digit status code and the message
// extends to the rest of the line. An example of such a line is:
// 220 plan9.bell-labs.com ESMTP
// If the prefix of the status does not match the digits in expectCode,
// ReadCodeLine returns with err set to &Error{code, message}.
// For example, if expectCode is 31, an error will be returned if
// the status is not in the range [310,319].
// If the response is multi-line, ReadCodeLine returns an error.
// An expectCode <= 0 disables the check of the status code.
export function (mutable r: &Reader).read_code_line(expect_code: integer) -> (integer, string, Error) {
    let mutable code: integer = 0
    let mutable message: string = ""
    let mutable err: Error = nil
    let mutable continued: boolean = false
    (code, continued, message, err) = r.read_code_line_inner(expect_code)
    if err == nil and continued {
        err = fmt::sprintf("unexpected multi-line response: %q", message) as ProtocolError
    }
    return (code, message, err)
}

// Reader.read_response reads a multi-line response of the form:
// code-message line 1
// code-message line 2
// ...
// code message line n
// where code is a three-digit status code. The first line starts with the
// code and a hyphen. The response is terminated by a line that starts
// with the same code followed by a space. Each line in message is
// separated by a newline (\n).
// See page 36 of RFC 959 (https://www.ietf.org/rfc/rfc959.txt) for
// details of another form of response accepted:
// code-message line 1
// message line 2
// ...
// code message line n
// If the prefix of the status does not match the digits in expectCode,
// ReadResponse returns with err set to &Error{code, message}.
// For example, if expectCode is 31, an error will be returned if
// the status is not in the range [310,319].
// An expectCode <= 0 disables the check of the status code.
export function (mutable r: &Reader).read_response(expect_code: integer) -> (integer, string, Error) {
    let mutable code: integer = 0
    let mutable message: string = ""
    let mutable err: Error = nil
    let mutable continued: boolean = false
    let mutable first: string = ""
    (code, continued, first, err) = r.read_code_line_inner(expect_code)
    let multi = continued
    let mutable message_builder = strings::Builder {}
    message_builder.write_string(first)
    while continued {
        let (line, mutable err) = r.read_line()
        if err != nil {
            return (0, "", err)
        }
        let mutable code2: integer = 0
        let mutable more_message: string = ""
        (code2, continued, more_message, err) = parse_code_line(line, 0)
        if err != nil or code2 != code {
            message_builder.write_byte('\n')
            message_builder.write_string(strings::trim_right(line, "\r\n"))
            continued = true
            continue
        }
        message_builder.write_byte('\n')
        message_builder.write_string(more_message)
    }
    message = message_builder.string()
    if err != nil and multi and message != "" {
        err = &ErrorValue { code: code, msg: message }
    }
    return (code, message, err)
}

// Reader.dot_reader returns a new `Reader` that satisfies Reads using the
// decoded text of a dot-encoded block read from r.
// The returned Reader is only valid until the next call
// to a method on r.
// Dot encoding is a common framing used for data blocks
// in text protocols such as SMTP.  The data consists of a sequence
// of lines, each of which ends in "\r\n".  The sequence itself
// ends at a line containing just a dot: ".\r\n".  Lines beginning
// with a dot are escaped with an additional dot to avoid
// looking like the end of the sequence.
// The decoded form returned by the Reader's Read method
// rewrites the "\r\n" line endings into the simpler "\n",
// removes leading dot escapes if present, and stops with error `io::eof`
// after consuming (and discarding) the end-of-sequence line.
export function (mutable r: &Reader).dot_reader() -> io::Reader {
    r.close_dot()
    r.dot = &DotReader { r: r }
    return r.dot
}

struct DotReader {
    r: &Reader,
    state: integer,
}

// DotReader.read satisfies reads by decoding dot-encoded data read from d.r.
export function (mutable d: &DotReader).read(mutable b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    const STATE_BEGIN_LINE = 0
    const STATE_DOT = 1
    const STATE_DOT_CR = 2
    const STATE_CR = 3
    const STATE_DATA = 4
    const STATE_EOF = 5
    let mutable br = d.r.r
    while n < b.length() and d.state != STATE_EOF {
        let mutable c: byte = 0
        (c, err) = br.read_byte()
        if err != nil {
            if err == io::eof {
                err = io::err_unexpected_eof
            }
            break
        }
        when d.state is {
            STATE_BEGIN_LINE => {
                if c == '.' {
                    d.state = STATE_DOT
                    continue
                }
                if c == '\r' {
                    d.state = STATE_CR
                    continue
                }
                d.state = STATE_DATA
            }
            STATE_DOT => {
                if c == '\r' {
                    d.state = STATE_DOT_CR
                    continue
                }
                if c == '\n' {
                    d.state = STATE_EOF
                    continue
                }
                d.state = STATE_DATA
            }
            STATE_DOT_CR => {
                if c == '\n' {
                    d.state = STATE_EOF
                    continue
                }
                br.unread_byte()
                c = '\r'
                d.state = STATE_DATA
            }
            STATE_CR => {
                if c == '\n' {
                    d.state = STATE_BEGIN_LINE
                    break
                }
                br.unread_byte()
                c = '\r'
                d.state = STATE_DATA
            }
            STATE_DATA => {
                if c == '\r' {
                    d.state = STATE_CR
                    continue
                }
                if c == '\n' {
                    d.state = STATE_BEGIN_LINE
                }
            }
        }
        b[n] = c
        n += 1
    }
    if err == nil and d.state == STATE_EOF {
        err = io::eof
    }
    if err != nil and d.r.dot == d {
        d.r.dot = nil
    }
    return (n, err)
}

// Reader.close_dot drains the current DotReader if any,
// making sure that it reads until the ending dot line.
function (mutable r: &Reader).close_dot() {
    if r.dot == nil {
        return
    }
    let buf = ([byte])::with_length(128)
    while r.dot != nil {
        r.dot.read(buf)
    }
}

// Reader.read_dot_bytes reads a dot-encoding and returns the decoded data.
// See the documentation for the `Reader.dot_reader` method for details about dot-encoding.
export function (mutable r: &Reader).read_dot_bytes() -> ([byte], Error) {
    return io::read_all(r.dot_reader())
}

// Reader.read_dot_lines reads a dot-encoding and returns a slice
// containing the decoded lines, with the final \r\n or \n elided from each.
// See the documentation for the `Reader.dot_reader` method for details about dot-encoding.
export function (mutable r: &Reader).read_dot_lines() -> ([string], Error) {
    let mutable v: [string] = nil
    let mutable err: Error = nil
    loop {
        let mutable line: string = ""
        (line, err) = r.read_line()
        if err != nil {
            if err == io::eof {
                err = io::err_unexpected_eof
            }
            break
        }
        if line.length() > 0 and line[0] == '.' {
            if line.length() == 1 {
                break
            }
            line = line[1..]
        }
        v = v.appending(line)
    }
    return (v, err)
}

let colon = ":" as [byte]

// Reader.read_mime_header reads a MIME-style header from r.
// The header is a sequence of possibly continued Key: Value lines
// ending in a blank line.
// The returned map m maps [CanonicalMIMEHeaderKey](key) to a
// sequence of values in the same order encountered in the input.
// For example, consider this input:
// My-Key: Value 1
// Long-Key: Even
// Longer Value
// My-Key: Value 2
// Given that input, ReadMIMEHeader returns the map:
// map[string][]string{
// "My-Key": {"Value 1", "Value 2"},
// "Long-Key": {"Even Longer Value"},
// }
export function (r: &Reader).read_mime_header() -> (MIMEHeader, Error) {
    return read_mime_header(r, math::MAX_INT64, math::MAX_INT64)
}

// read_mime_header is a version of ReadMIMEHeader which takes a limit on the header size.
// It is called by the mime/multipart and net/http package.
function read_mime_header(mutable r: &Reader, mutable max_memory: int64, mutable max_headers: int64) -> (MIMEHeader, Error) {
    if max_memory < 0 {
        return (nil, err_message_too_large)
    }
    let mutable strs: [string] = nil
    let mutable hint = r.upcoming_header_keys()
    if hint > 0 {
        if hint > 1000 {
            hint = 1000
        }
        strs = ([string])::with_length(hint)
    }
    let mutable m = MIMEHeader::with_capacity(hint)
    {
        let (buf, err) = r.r.peek(1)
        if err == nil and (buf[0] == ' ' or buf[0] == '\t') {
            const ERROR_LIMIT = 80
            let (line, err) = r.read_line_slice(ERROR_LIMIT)
            if err != nil {
                return (m, err)
            }
            return (m, fmt::sprintf("malformed MIME header initial line: %q", line) as ProtocolError)
        }
    }
    loop {
        let (kv, err) = r.read_continued_line_slice(max_memory, must_have_field_name_colon)
        if kv.length() == 0 {
            return (m, err)
        }
        let (k, v, mutable ok) = bytes::cut(kv, colon)
        if not ok {
            return (m, fmt::sprintf("malformed MIME header line: %q", kv) as ProtocolError)
        }
        let mutable key: string = ""
        (key, ok) = canonical_mime_header_key_inner(k)
        if not ok {
            return (m, fmt::sprintf("malformed MIME header line: %q", kv) as ProtocolError)
        }
        for c in v {
            if not valid_header_value_byte(c) {
                return (m, fmt::sprintf("malformed MIME header line: %q", kv) as ProtocolError)
            }
        }
        max_headers -= 1
        if max_headers < 0 {
            return (nil, err_message_too_large)
        }
        let value = bytes::trim_left(v, " \t") as string
        let mutable vv = m[key]
        if vv == nil {
            // Account for per-entry overhead.
            // 200 bytes is based on benchmarks circa Go 1.20.
            const MAP_ENTRY_OVERHEAD = 200
            max_memory -= key.length() as int64
            max_memory -= MAP_ENTRY_OVERHEAD
        }
        max_memory -= value.length() as int64
        if max_memory < 0 {
            return (m, err_message_too_large)
        }
        if vv == nil and strs.length() > 0 {
            (vv, strs) = (strs[..<1].clip(), strs[1..])
            vv[0] = value
            m[key] = vv
        } else {
            m[key] = vv.appending(value)
        }
        if err != nil {
            return (m, err)
        }
    }
}

//go:linkname no_validation net/textproto.noValidation
// no_validation is a no-op validation func for readContinuedLineSlice
// that permits any lines.
function no_validation(_: [byte]) -> Error {
    return nil
}

//go:linkname must_have_field_name_colon net/textproto.mustHaveFieldNameColon
// must_have_field_name_colon ensures that, per RFC 7230, the
// field-name is on a single line, so the first line must
// contain a colon.
function must_have_field_name_colon(line: [byte]) -> Error {
    if bytes::index_byte(line, ':') < 0 {
        return fmt::sprintf("malformed MIME header: missing colon: %q", line) as ProtocolError
    }
    return nil
}

let nl = "\n" as [byte]

// Reader.upcoming_header_keys returns an approximation of the number of keys
// that will be in this header. If it gets confused, it returns 0.
function (mutable r: &Reader).upcoming_header_keys() -> integer {
    let mutable n: integer = 0
    r.r.peek(1)
    let s = r.r.buffered()
    if s == 0 {
        return n
    }
    let (mutable peek, _) = r.r.peek(s)
    while peek.length() > 0 and n < 1000 {
        let mutable line: [byte] = nil
        (line, peek, _) = bytes::cut(peek, nl)
        if line.length() == 0 or (line.length() == 1 and line[0] == '\r') {
            break
        }
        if line[0] == ' ' or line[0] == '\t' {
            continue
        }
        n += 1
    }
    return n
}

//go:linkname canonical_mime_header_key net/textproto.CanonicalMIMEHeaderKey
// canonical_mime_header_key returns the canonical format of the
// MIME header key s. The canonicalization converts the first
// letter and any letter following a hyphen to upper case;
// the rest are converted to lowercase. For example, the
// canonical key for "accept-encoding" is "Accept-Encoding".
// MIME header keys are assumed to be ASCII only.
// If s contains a space or invalid header field bytes as
// defined by RFC 9112, it is returned without modifications.
export function canonical_mime_header_key(mutable s: string) -> string {
    let mutable upper = true
    {
        let mutable i = 0
        while i < s.length() {
            let c = s[i]
            if not valid_header_field_byte(c) {
                return s
            }
            if upper and 'a' <= c and c <= 'z' {
                (s, _) = canonical_mime_header_key_inner(s as [byte])
                return s
            }
            if not upper and 'A' <= c and c <= 'Z' {
                (s, _) = canonical_mime_header_key_inner(s as [byte])
                return s
            }
            upper = c == '-'
            i += 1
        }
    }
    return s
}

const TO_LOWER = 'a' - 'A'

//go:linkname valid_header_field_byte net/textproto.validHeaderFieldByte
// valid_header_field_byte reports whether c is a valid byte in a header
// field name. RFC 7230 says:
// header-field   = field-name ":" OWS field-value OWS
// field-name     = token
// tchar = "!" / "#" / "$" / "%" / "&" / "'" / "*" / "+" / "-" / "." /
// "^" / "_" / "`" / "|" / "~" / DIGIT / ALPHA
// token = 1*tchar
function valid_header_field_byte(c: byte) -> boolean {
    // MASK is a 128-bit bitmap with 1s for allowed bytes,
    // so that the byte c can be tested with a shift and an and.
    // If c >= 128, then 1<<c and 1<<(c-64) will both be zero,
    // and this function will return false.
    const MASK = 0 | (((1 << 10) - 1) << '0') | (((1 << 26) - 1) << 'a') | (((1 << 26) - 1) << 'A') | (1 << '!') | (1 << '#') | (1 << '$') | (1 << '%') | (1 << '&') | (1 << '\'') | (1 << '*') | (1 << '+') | (1 << '-') | (1 << '.') | (1 << '^') | (1 << '_') | (1 << '`') | (1 << '|') | (1 << '~')
    return (((1 as uint64) << c) & (MASK & ((1 << 64) - 1))) | (((1 as uint64) << (c - 64)) & (MASK >> 64)) != 0
}

//go:linkname valid_header_value_byte net/textproto.validHeaderValueByte
// valid_header_value_byte reports whether c is a valid byte in a header
// field value. RFC 7230 says:
// field-content  = field-vchar [ 1*( SP / HTAB ) field-vchar ]
// field-vchar    = VCHAR / obs-text
// obs-text       = %x80-FF
// RFC 5234 says:
// HTAB           =  %x09
// SP             =  %x20
// VCHAR          =  %x21-7E
function valid_header_value_byte(c: byte) -> boolean {
    // MASK is a 128-bit bitmap with 1s for allowed bytes,
    // so that the byte c can be tested with a shift and an and.
    // If c >= 128, then 1<<c and 1<<(c-64) will both be zero.
    // Since this is the obs-text range, we invert the mask to
    // create a bitmap with 1s for disallowed bytes.
    const MASK = 0 | (((1 << (0x7f - 0x21)) - 1) << 0x21) | (1 << 0x20) | (1 << 0x09)
    return (((1 as uint64) << c) & ~((MASK & ((1 << 64) - 1)) as uint64)) | (((1 as uint64) << (c - 64)) & ~((MASK >> 64) as uint64)) == 0
}

//go:linkname canonical_mime_header_key_inner net/textproto.canonicalMIMEHeaderKey
// canonical_mime_header_key_inner is like CanonicalMIMEHeaderKey but is
// allowed to mutate the provided byte slice before returning the
// string.
// For invalid inputs (if a contains spaces or non-token bytes), a
// is unchanged and a string copy is returned.
// ok is true if the header key contains only valid characters and spaces.
// ReadMIMEHeader accepts header keys containing spaces, but does not
// canonicalize them.
function canonical_mime_header_key_inner(mutable a: [byte]) -> (string, boolean) {
    if a.length() == 0 {
        return ("", false)
    }
    let mutable no_canon = false
    for c in a {
        if valid_header_field_byte(c) {
            continue
        }
        if c == ' ' {
            no_canon = true
            continue
        }
        return (a as string, false)
    }
    if no_canon {
        return (a as string, true)
    }
    let mutable upper = true
    for (i, c) in a {
        if upper and 'a' <= c and c <= 'z' {
            c -= TO_LOWER
        } else if not upper and 'A' <= c and c <= 'Z' {
            c += TO_LOWER
        }
        a[i] = c
        upper = c == '-'
    }
    common_header_once.do(init_common_header)
    {
        let v = common_header[a as string]
        if v != "" {
            return (v, true)
        }
    }
    return (a as string, true)
}

//go:linkname common_header net/textproto.commonHeader
// common_header interns common header strings.
let mutable common_header: {string: string}

//go:linkname common_header_once net/textproto.commonHeaderOnce
let mutable common_header_once: sync::Once

//go:linkname init_common_header net/textproto.initCommonHeader
function init_common_header() {
    common_header = ({string: string})::new()
    for v in [
        "Accept", "Accept-Charset", "Accept-Encoding", "Accept-Language", "Accept-Ranges",
        "Cache-Control", "Cc", "Connection", "Content-Id", "Content-Language", "Content-Length",
        "Content-Transfer-Encoding", "Content-Type", "Cookie", "Date", "Dkim-Signature", "Etag",
        "Expires", "From", "Host", "If-Modified-Since", "If-None-Match", "In-Reply-To",
        "Last-Modified", "Location", "Message-Id", "Mime-Version", "Pragma", "Received", "Referer",
        "Return-Path", "Server", "Set-Cookie", "Subject", "To", "User-Agent", "Via",
        "X-Forwarded-For", "X-Imforwards", "X-Powered-By"
    ] {
        common_header[v] = v
    }
}

//go:linkname read_mime_header net/textproto.readMIMEHeader
