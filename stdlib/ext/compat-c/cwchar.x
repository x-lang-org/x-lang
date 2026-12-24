// X standard library: C wide-character and multibyte functions (module cwchar)
//
// X strings are Unicode scalar sequences; a "wide character" is an X
// `character` and a "wide string" is a `string`.  This module provides the
// C23 <wchar.h>, <wctype.h> and <uchar.h> capability set over that model:
// multibyte conversion (UTF-8 / UTF-16), wide string operations, wide
// character classification and case mapping, wide printf/scanf formatting,
// and wctype/wctrans classification tables.
//
// C strings contain a terminating NUL; X strings do not, so the length of a
// wide string is its scalar count and NUL truncation uses characters up to
// the first '\0' scalar where a C buffer would have stopped.

module cwchar

import bytes
import cstdio
import errors
import io
import limits
import strings
import unicode
import utf8

alias WctypeT = WctypeDescriptor
alias WctransT = WctransDescriptor
alias Mbstate = MbState

record MbState {
    pending: integer,
    has_pending: boolean,
}

record WctypeDescriptor {
    name: string,
}

record WctransDescriptor {
    name: string,
}

constant CWCHAR_WEOF = -1
constant CWCHAR_WCHAR_UTF8 = 1
constant CWCHAR_WCHAR_UTF16 = 2
constant CWCHAR_WCHAR_UTF32 = 4
constant CWCHAR_MB_UTF8 = 1
constant CWCHAR_MB_UTF16 = 2
constant CWCHAR_MB_UTF32 = 4

// ---- multibyte/wide conversions -------------------------------------------

function cwchar_mbstate_zero() -> MbState {
    return MbState(pending: 0, has_pending: false)
}

function cwchar_mbsinit(state: MbState) -> boolean {
    return not state.has_pending
}

// btowc: converts a single multibyte character (UTF-8 first byte) to a wide
// character; WEOF is returned for an invalid sequence.  ASCII bytes map to
// themselves.
function cwchar_btowc(data: Bytes) -> integer {
    if bytes.length(data) == 0 then {
        return CWCHAR_WEOF
    }
    when utf8.decode_scalar(data, 0) is {
        Result.ok(value: scalar) => {
            return scalar.character as integer
        }
        Result.error(problem: e) => { return CWCHAR_WEOF }
    }
}

// wctob: converts a wide character to a single-byte character when it lies
// in the ASCII range, otherwise WEOF.
function cwchar_wctob(ch: character) -> integer {
    let code = ch as integer
    if code < 128 then {
        return code
    }
    return CWCHAR_WEOF
}

// mbrtowc: decodes one scalar from data starting at offset; returns the
// decoded character and the next offset.  An empty input returns the NUL
// character.
function cwchar_mbrtowc(data: Bytes, offset: integer) -> Result<(character, integer), Error> {
    if bytes.length(data) == 0 then {
        return Result.ok(value: ('\0', 0))
    }
    when utf8.decode_scalar(data, offset) is {
        Result.ok(value: scalar) => {
            return Result.ok(value: (scalar.character, scalar.next_offset))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function cwchar_wcrtomb(ch: character) -> Bytes {
    return utf8.encode_scalar_to_bytes(ch)
}

// mbrtoc16_state: stateful C mbrtoc16 semantics over UTF-8 X strings.
// For a supplementary scalar the first call returns the high surrogate and
// consumes one scalar; the next call with the same state returns the pending
// low surrogate with consumed = -3 (the C (size_t)-3 convention) and clears
// the state.  A zero state with empty text returns (0, 0).  Invalid input
// reports invalid_data and leaves the pending state unchanged.
function cwchar_mbrtoc16_state(mutable state: MbState, text: string) -> Result<(integer, integer), Error> {
    if state.has_pending then {
        let low = state.pending
        state.pending = 0
        state.has_pending = false
        return Result.ok(value: (low, -3))
    }
    if text.length() == 0 then {
        return Result.ok(value: (0, 0))
    }
    let cp = text[0] as integer
    if cp < 0 or cp > 1114111 or (cp >= 55296 and cp <= 57343) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_data,
            message: "cwchar.mbrtoc16: invalid Unicode scalar"))
    }
    if cp <= 65535 then {
        return Result.ok(value: (cp, 1))
    }
    let adjusted = cp - 65536
    let high = 55296 + (adjusted / 1024)
    let low = 56320 + (adjusted % 1024)
    state.pending = low
    state.has_pending = true
    return Result.ok(value: (high, 1))
}

// mbrtoc16: stateless compatibility wrapper over cwchar_mbrtoc16_state.  A
// scalar above U+FFFF returns only its high surrogate unit and consumes one
// scalar; callers that need the low surrogate should use cwchar_mbrtoc16_state
// so the pending unit survives the continuation call.  Invalid input reports
// invalid_data.
function cwchar_mbrtoc16(text: string) -> Result<(integer, integer), Error> {
    let mutable state = MbState(pending: 0, has_pending: false)
    return cwchar_mbrtoc16_state(state, text)
}

// c16rtomb: encodes one UTF-16 code unit as its UTF-8 byte sequence.  High
// surrogates are reported as needing a low surrogate (invalid_data); lone
// low surrogates are invalid as well.  A complete surrogate pair is handled
// by c16rtomb_pair.
function cwchar_c16rtomb(unit: integer) -> Result<string, Error> {
    if unit < 0 or unit > 65535 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cwchar.c16rtomb: invalid UTF-16 code unit"))
    }
    if unit >= 56320 and unit <= 57343 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "cwchar.c16rtomb: unexpected low surrogate"))
    }
    if unit >= 55296 and unit <= 56319 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "cwchar.c16rtomb: high surrogate requires a low surrogate"))
    }
    return Result.ok(value: string(unit as character))
}

function cwchar_c16rtomb_pair(high: integer, low: integer) -> Result<string, Error> {
    if high < 55296 or high > 56319 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cwchar.c16rtomb_pair: invalid high surrogate"))
    }
    if low < 56320 or low > 57343 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "cwchar.c16rtomb_pair: invalid low surrogate"))
    }
    let cp = 65536 + (high - 55296) * 1024 + (low - 56320)
    return Result.ok(value: string(cp as character))
}

// mbrtoc8: C23 converts a UTF-8 code unit sequence into the UTF-8 encoding.
// Because the X wide encoding is UTF-8, the result of converting the first
// scalar is encoded as its first byte plus the number of bytes consumed from
// the input.  (X strings are already UTF-8, so this function reflects the
// byte sequence identity: char8_t units of the same scalar.)
function cwchar_mbrtoc8(data: Bytes) -> Result<(integer, integer), Error> {
    if bytes.length(data) == 0 then {
        return Result.ok(value: (0, 0))
    }
    when utf8.decode_scalar(data, 0) is {
        Result.ok(value: scalar) => {
            let encoded = utf8.encode_scalar_to_bytes(scalar.character)
            when bytes.get(encoded, 0) is {
                Option.some(value: b) => { return Result.ok(value: (b, scalar.next_offset)) }
                Option.none => { }
            }
            return Result.ok(value: (0, scalar.next_offset))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

// c8rtomb: encodes a single UTF-8 code unit value (0..255) to a UTF-8 byte
// sequence.  Valid single code units are ASCII (0..127); for a lead byte of a
// multi-byte scalar the companion bytes must be supplied, so a lone lead byte
// is rejected.  The full-scalar path is cwchar_c8rtomb_scalar.
function cwchar_c8rtomb(code: integer) -> Result<Bytes, Error> {
    if code < 0 or code > 127 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cwchar.c8rtomb: code unit is not a valid ASCII/UTF-8 scalar start"))
    }
    return Result.ok(value: utf8.encode_scalar_to_bytes(code as character))
}

function cwchar_c8rtomb_scalar(cp: integer) -> Result<Bytes, Error> {
    if cp < 0 or cp > 1114111 or (cp >= 55296 and cp <= 57343) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cwchar.c8rtomb_scalar: invalid Unicode scalar"))
    }
    return Result.ok(value: utf8.encode_scalar_to_bytes(cp as character))
}

// ---- wide string operations -----------------------------------------------

// Length of the wide string before the first NUL scalar.
function cwchar_wcslen(text: string) -> integer {
    let n = text.length()
    let mutable i = 0
    while i < n {
        if text[i] == '\0' then {
            return i
        }
        i += 1
    }
    return n
}

function cwchar_wcsnlen(text: string, max_count: integer) -> integer {
    if max_count <= 0 then {
        return 0
    }
    let bounded = cwchar_wcslen(text)
    if bounded < max_count then {
        return bounded
    }
    return max_count
}

function cwchar_wcsnlen_s(text: string, max_count: integer) -> integer {
    return cwchar_wcsnlen(text, max_count)
}

function cwchar_wcscpy(destination: Bytes, source: string) -> Result<integer, Error> {
    return cwchar_copy_into(destination, source, utf8.utf16_length(source) + 1)
}

function cwchar_wcscpy_s(destination: Bytes, dst_size: integer, source: string) -> Result<integer, Error> {
    if dst_size <= 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cwchar.wcscpy_s: destination size is zero"))
    }
    return cwchar_copy_into(destination, source, dst_size)
}

function cwchar_copy_into(destination: Bytes, source: string, capacity_units: integer) -> Result<integer, Error> {
    let units = utf8.to_utf16(source)
    let needed = units.length() + 1
    if capacity_units <= 0 or needed > capacity_units  then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cwchar: source does not fit destination"))
    }
    if bytes.length(destination) < capacity_units * 2 then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cwchar: destination buffer is smaller than capacity"))
    }
    let mutable i = 0
    while i < units.length() {
        let unit = units[i]
        let high = (unit >> 8) & 255
        let low = unit & 255
        bytes.set(destination, 2 * i, low)
        bytes.set(destination, 2 * i + 1, high)
        i += 1
    }
    bytes.set(destination, 2 * units.length(), 0)
    bytes.set(destination, 2 * units.length() + 1, 0)
    return Result.ok(value: units.length())
}

function cwchar_wcsncpy(destination: Bytes, source: string, count: integer) -> Result<integer, Error> {
    if count <= 0 then {
        return Result.ok(value: 0)
    }
    if bytes.length(destination) < count * 2 then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cwchar.wcsncpy: destination buffer is too small"))
    }
    let units = utf8.to_utf16(source)
    let mutable i = 0
    while i < count {
        let mutable unit = 0
        if i < units.length() then {
            unit = units[i]
        }
        bytes.set(destination, 2 * i, unit & 255)
        bytes.set(destination, 2 * i + 1, (unit >> 8) & 255)
        i += 1
    }
    return Result.ok(value: count)
}

// wcsncpy_s: Annex K rejects (out_of_range) truncation: count must be at
// least the source length in UTF-16 code units (or 0 to copy nothing);
// dst_size is in wchar_t units, and the destination always ends with a NUL
// unit on success.
function cwchar_wcsncpy_s(destination: Bytes, dst_size: integer, source: string, count: integer) -> Result<integer, Error> {
    if count < 0 or dst_size <= 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cwchar.wcsncpy_s: destination size or count is invalid"))
    }
    if count == 0 then {
        return Result.ok(value: 0)
    }
    if count < utf8.utf16_length(source) then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cwchar.wcsncpy_s: source length exceeds count"))
    }
    return cwchar_copy_into(destination, source, dst_size)
}

function cwchar_wcsncmp(a: string, b: string, count: integer) -> integer {
    if count <= 0 then {
        return 0
    }
    let mutable left = a
    let mutable right = b
    if left.length() > count then {
        left = left[from 0 until count]
    }
    if right.length() > count then {
        right = right[from 0 until count]
    }
    return strings.compare(left, right)
}

function cwchar_wmemcmp(a: [integer], b: [integer], count: integer) -> integer {
    let mutable i = 0
    while i < count {
        if i >= a.length() or i >= b.length() then {
            break
        }
        if a[i] < b[i] then {
            return -1
        }
        if a[i] > b[i] then {
            return 1
        }
        i += 1
    }
    return 0
}

function cwchar_wcsncat(text: string, suffix: string, count: integer) -> string {
    if count <= 0 then {
        return text
    }
    let mutable tail = suffix
    if tail.length() > count then {
        tail = tail[from 0 until count]
    }
    return text + tail
}

function cwchar_wcsncat_s(destination: Bytes, dst_size: integer, source: string, count: integer) -> Result<integer, Error> {
    if dst_size <= 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cwchar.wcsncat_s: destination size is zero"))
    }
    if count < 0 or count >= dst_size then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cwchar.wcsncat_s: count is invalid or exceeds destination size"))
    }
    if count < utf8.utf16_length(source) then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cwchar.wcsncat_s: source length exceeds count"))
    }
    let base = cwchar_wide_from_bytes(destination)
    let combined = base + source
    return cwchar_copy_into(destination, combined, dst_size)
}

// Reads the wide string stored as UTF-16LE units in a Bytes buffer up to the
// first NUL unit.
function cwchar_wide_from_bytes(data: Bytes) -> string {
    let mutable units: [integer] = []
    let n = bytes.length(data)
    let mutable offset = 0
    while offset + 1 < n {
        let low = bytes.get(data, offset)
        let high = bytes.get(data, offset + 1)
        let mutable unit = 0
        when low is {
            Option.some(value: lo) => {
                when high is {
                    Option.some(value: hi) => { unit = lo | (hi << 8) }
                    Option.none => { }
                }
            }
            Option.none => { }
        }
        if unit == 0 then {
            break
        }
        units.push(unit)
        offset += 2
    }
    when utf8.from_utf16(units) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "" }
    }
}

// wcsspn / wcscspn: span and complementary span over wide character sets.
function cwchar_wcsspn(text: string, accept: string) -> integer {
    let mutable i = 0
    let n = text.length()
    while i < n and strings.contains_char(accept, text[i]) {
        i += 1
    }
    return i
}

function cwchar_wcscspn(text: string, reject: string) -> integer {
    let found = strings.index_any(text, reject)
    when found is {
        Option.some(value: at) => { return at }
        Option.none => { return text.length() }
    }
}

// ---- wide character classification (wctype.h) -----------------------------

constant CWCHAR_WCTYPE_ALPHA = "alpha"
constant CWCHAR_WCTYPE_ALNUM = "alnum"
constant CWCHAR_WCTYPE_BLANK = "blank"
constant CWCHAR_WCTYPE_CNTRL = "cntrl"
constant CWCHAR_WCTYPE_DIGIT = "digit"
constant CWCHAR_WCTYPE_GRAPH = "graph"
constant CWCHAR_WCTYPE_LOWER = "lower"
constant CWCHAR_WCTYPE_PRINT = "print"
constant CWCHAR_WCTYPE_PUNCT = "punct"
constant CWCHAR_WCTYPE_SPACE = "space"
constant CWCHAR_WCTYPE_UPPER = "upper"
constant CWCHAR_WCTYPE_XDIGIT = "xdigit"

function cwchar_wctype(name: string) -> Result<WctypeDescriptor, Error> {
    let supported = name == CWCHAR_WCTYPE_ALPHA or name == CWCHAR_WCTYPE_ALNUM or name == CWCHAR_WCTYPE_BLANK or name == CWCHAR_WCTYPE_CNTRL or name == CWCHAR_WCTYPE_DIGIT or name == CWCHAR_WCTYPE_GRAPH or name == CWCHAR_WCTYPE_LOWER or name == CWCHAR_WCTYPE_PRINT or name == CWCHAR_WCTYPE_PUNCT or name == CWCHAR_WCTYPE_SPACE or name == CWCHAR_WCTYPE_UPPER or name == CWCHAR_WCTYPE_XDIGIT
    if supported then {
        return Result.ok(value: WctypeDescriptor(name: name))
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cwchar.wctype: unknown class `" + name + "`"))
}

function cwchar_iswctype(ch: character, desc: WctypeDescriptor) -> boolean {
    if desc.name == CWCHAR_WCTYPE_ALPHA then { return unicode.is_letter(ch) }
    if desc.name == CWCHAR_WCTYPE_ALNUM then { return unicode.is_alphanumeric(ch) }
    if desc.name == CWCHAR_WCTYPE_BLANK then { return unicode.is_blank(ch) }
    if desc.name == CWCHAR_WCTYPE_CNTRL then { return unicode.is_control(ch) }
    if desc.name == CWCHAR_WCTYPE_DIGIT then { return unicode.is_decimal_digit(ch) }
    if desc.name == CWCHAR_WCTYPE_GRAPH then { return unicode.is_graphic(ch) }
    if desc.name == CWCHAR_WCTYPE_LOWER then { return unicode.is_lower(ch) }
    if desc.name == CWCHAR_WCTYPE_PRINT then { return unicode.is_printable(ch) }
    if desc.name == CWCHAR_WCTYPE_PUNCT then { return unicode.is_punctuation(ch) }
    if desc.name == CWCHAR_WCTYPE_SPACE then { return unicode.is_whitespace(ch) }
    if desc.name == CWCHAR_WCTYPE_UPPER then { return unicode.is_upper(ch) }
    if desc.name == CWCHAR_WCTYPE_XDIGIT then { return unicode.is_ascii_hex_digit(ch) }
    return false
}

function cwchar_wctrans(name: string) -> Result<WctransDescriptor, Error> {
    if name == "tolower" or name == "toupper" then {
        return Result.ok(value: WctransDescriptor(name: name))
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cwchar.wctrans: unknown mapping `" + name + "`"))
}

function cwchar_towctrans(ch: character, desc: WctransDescriptor) -> character {
    if desc.name == "tolower" then {
        return unicode.to_lower(ch)
    }
    if desc.name == "toupper" then {
        return unicode.to_upper(ch)
    }
    return ch
}

// ---- wide formatted I/O ---------------------------------------------------

// Wide printf formats into a string using the cstdio engine (X wide strings
// are ordinary strings of Unicode scalars).
function cwchar_wprintf(format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    return cstdio.printf(format_text, args)
}

function cwchar_fwprintf(handle: integer, format_text: string, args: [CFormatValue]) -> Result<integer, Error> {
    return cstdio.fprintf(handle, format_text, args)
}

function cwchar_swprintf(format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    return cstdio.sprintf(format_text, args)
}

function cwchar_snwprintf(buffer_size: integer, format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    return cstdio.snprintf(buffer_size, format_text, args)
}

function cwchar_vwprintf(format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    return cstdio.printf(format_text, args)
}

function cwchar_vfwprintf(handle: integer, format_text: string, args: [CFormatValue]) -> Result<integer, Error> {
    return cstdio.fprintf(handle, format_text, args)
}

function cwchar_vswprintf(format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    return cstdio.sprintf(format_text, args)
}

function cwchar_wscanf(text: string, format_text: string) -> Result<CScanValues, Error> {
    return cstdio.sscanf(text, format_text)
}

function cwchar_fwscanf(handle: integer, format_text: string) -> Result<CScanValues, Error> {
    return cstdio.fscan_data(handle, format_text)
}

function cwchar_swscanf(text: string, format_text: string) -> Result<CScanValues, Error> {
    return cstdio.sscanf(text, format_text)
}

function cwchar_vwscanf(text: string, format_text: string) -> Result<CScanValues, Error> {
    return cstdio.sscanf(text, format_text)
}

function cwchar_vfwscanf(handle: integer, format_text: string) -> Result<CScanValues, Error> {
    return cstdio.fscan_data(handle, format_text)
}

function cwchar_vswscanf(text: string, format_text: string) -> Result<CScanValues, Error> {
    return cstdio.sscanf(text, format_text)
}

function cwchar_fgetwc(handle: integer) -> Result<Option<character>, Error> {
    let first = io.read_byte(handle)
    when first is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: maybe_byte) => {
            when maybe_byte is {
                Option.none => { return Result.ok(value: Option.none) }
                Option.some(value: byte) => {
                    if byte < 128 then {
                        return Result.ok(value: Option.some(value: byte as character))
                    }
                    let mutable needed = 1
                    let mutable min_value = 128
                    if byte >= 0xF0 then {
                        needed = 3
                        min_value = 65536
                    } else if byte >= 0xE0 then {
                        needed = 2
                        min_value = 2048
                    }
                    let data = bytes.new(0)
                    bytes.append(data, byte)
                    let mutable more = 0
                    while more < needed {
                        let next = io.read_byte(handle)
                        when next is {
                            Result.error(problem: e) => { return Result.error(problem: e) }
                            Result.ok(value: chunk) => {
                                when chunk is {
                                    Option.none => {
                                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "cwchar.fgetwc: truncated multibyte sequence"))
                                    }
                                    Option.some(value: b) => { bytes.append(data, b) }
                                }
                            }
                        }
                        more += 1
                    }
                    when utf8.decode_scalar(data, 0) is {
                        Result.ok(value: scalar) => {
                            if (scalar.character as integer) < min_value then {
                                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "cwchar.fgetwc: overlong multibyte sequence"))
                            }
                            return Result.ok(value: Option.some(value: scalar.character))
                        }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
            }
        }
    }
}

function cwchar_getwc(handle: integer) -> Result<Option<character>, Error> {
    return cwchar_fgetwc(handle)
}

function cwchar_getwchar() -> Result<Option<character>, Error> {
    return cwchar_fgetwc(io.stdin())
}

function cwchar_ungetwc(handle: integer, ch: character) -> Result<unit, Error> {
    let encoded = utf8.encode_scalar_to_bytes(ch)
    let mutable i = encoded.length() - 1
    while i >= 0 {
        when bytes.get(encoded, i) is {
            Option.some(value: b) => {
                when io_unget_byte(handle, b) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            Option.none => { }
        }
        i -= 1
    }
    return Result.ok(value: ())
}

function io_unget_byte(handle: integer, byte: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_io_ungetc(handle, byte)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

constant CWCHAR_ORIENTATIONS: [OrientationEntry] = []

record OrientationEntry {
    handle: integer,
    orientation: integer,
}

function cwchar_fwide(handle: integer, mode: integer) -> integer {
    let mutable index = -1
    let mutable i = 0
    while i < CWCHAR_ORIENTATIONS.length() {
        if CWCHAR_ORIENTATIONS[i].handle == handle then {
            index = i
        }
        i += 1
    }
    if index < 0 then {
        if mode == 0 then {
            return 0
        }
        let mutable orientation = -1
        if mode > 0 then {
            orientation = 1
        }
        CWCHAR_ORIENTATIONS.push(OrientationEntry(handle: handle, orientation: orientation))
        return orientation
    }
    // Once a stream has an orientation, fwide never changes it; mode is
    // ignored and the current orientation is returned.
    return CWCHAR_ORIENTATIONS[index].orientation
}


function cwchar_fputwc(handle: integer, ch: character) -> Result<character, Error> {
    return cwchar_fputwc_impl(handle, ch)
}

function cwchar_fputwc_impl(handle: integer, ch: character) -> Result<character, Error> {
    when io.write_text(handle, string(ch)) is {
        Result.ok(value: _) => { return Result.ok(value: ch) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function cwchar_putwc(ch: character, handle: integer) -> Result<character, Error> {
    return cwchar_fputwc_impl(handle, ch)
}

function cwchar_fputws(handle: integer, text: string) -> Result<unit, Error> {
    when io.write_text(handle, text) is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function cwchar_putwchar(ch: character) -> Result<character, Error> {
    return cwchar_fputwc_impl(io.stdout(), ch)
}
