// X standard library: string/str pattern and iterator helpers (module str2x)
//
// Models core/std::str::pattern searchers, split iterator remainder values,
// String Drain/IntoChars/FromUtf8Error and the remaining String capacity
// helpers.  Pattern matching delegates to strings.find_from/starts_with/
// ends_with/trim_prefix/trim_suffix.

module str2x

import bytes
import errors
import strings
import utf8

choice SearchStep {
    done,
    match_at,
    reject_at,
}

record SearchStepResult {
    step_kind: SearchStep,
    start_index: integer,
    end_index: integer,
}

record StringDrain {
    text: string,
    start: integer,
    end: integer,
}

record StringIntoChars {
    text: string,
}

record FromUtf8Error {
    data: Bytes,
    valid_up_to: integer,
}

record Utf8Error {
    valid_up_to: integer,
    error_len: integer,
}

record FromUtf16Error {
    message: string,
}

record StringParseError {
    message: string,
}

record StrSearcher {
    haystack_text: string,
    pattern_text: string,
    position: [integer],
    matched: [boolean],
    back_position: [integer],
    back_matched: [boolean],
}

interface RSplit {
}

interface RSplitN {
}

interface RSplitTerminator {
}

interface Split {
}

interface SplitAsciiWhitespace {
}

interface SplitInclusive {
}

interface SplitN {
}

interface SplitTerminator {
}

interface SplitWhitespace {
}

interface CharArrayRefSearcher {
}

interface CharArraySearcher {
}

interface CharPredicateSearcher {
}

interface CharSearcher {
}

interface CharSliceSearcher {
}

interface Utf8PatternType {
    function as_utf8_pattern(self) -> Self,
}

// ---- string associated helpers ----

function str2x_string_reserve(text: string, additional: integer) {
    // X strings are immutable GC values without observable capacity; reject
    // negative reservations like Rust's reserve capacity calculation does.
    if additional < 0 then { errors.panic("str2x.string_reserve: negative additional capacity") }
}

function str2x_string_reserve_exact(text: string, additional: integer) {
    if additional < 0 then { errors.panic("str2x.string_reserve_exact: negative additional capacity") }
}

function str2x_string_shrink_to(text: string, min_capacity: integer) {
    if min_capacity < 0 then { errors.panic("str2x.string_shrink_to: negative min capacity") }
}

function str2x_string_shrink_to_fit(text: string) {
    let ignored = strings.length(text)
}

function str2x_string_try_reserve(text: string, additional: integer) -> Result<unit, Error> {
    if additional < 0 or additional > 9223372036854775807 - text.length() then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "str2x: string capacity overflow"))
    }
    return Result.ok(value: ())
}

function str2x_string_try_reserve_exact(text: string, additional: integer) -> Result<unit, Error> {
    return str2x_string_try_reserve(text, additional)
}

function str2x_string_from_utf16be(units: [integer]) -> Result<string, Error> {
    let mutable reversed: [integer] = []
    let mutable i = units.length() - 1
    while i >= 0 {
        let unit = units[i]
        let high = (unit >> 8) & 255
        let low = unit & 255
        reversed.push((low << 8) | high)
        i -= 1
    }
    let mutable ordered: [integer] = []
    i = reversed.length() - 1
    while i >= 0 {
        ordered.push(reversed[i])
        i -= 1
    }
    return utf8.from_utf16(ordered)
}

function str2x_string_from_utf16be_lossy(units: [integer]) -> string {
    when str2x_string_from_utf16be(units) is {
        Result.ok(value: s) => { return s }
        Result.error(problem: e) => { return "" }
    }
}

function str2x_string_from_utf16le_lossy(units: [integer]) -> string {
    when utf8.from_utf16(units) is {
        Result.ok(value: s) => { return s }
        Result.error(problem: e) => { return "" }
    }
}

function str2x_string_drain_new(text: string, start: integer, end: integer) -> StringDrain {
    return StringDrain(text: text, start: start, end: end)
}

function str2x_string_drain_as_str(drain: StringDrain) -> string {
    let (_, rest) = strings.split_at(drain.text, drain.start)
    let (middle, _) = strings.split_at(rest, drain.end - drain.start)
    return middle
}

function str2x_string_into_chars(text: string) -> StringIntoChars {
    return StringIntoChars(text: text)
}

function str2x_string_into_chars_as_str(chars: StringIntoChars) -> string {
    return chars.text
}

function str2x_string_into_chars_into_string(chars: StringIntoChars) -> string {
    return chars.text
}

function str2x_from_utf8_error_new(data: Bytes, valid_up_to: integer) -> FromUtf8Error {
    return FromUtf8Error(data: data, valid_up_to: valid_up_to)
}

function str2x_from_utf8_error_as_bytes(error: FromUtf8Error) -> Bytes { return error.data }
function str2x_from_utf8_error_into_bytes(error: FromUtf8Error) -> Bytes { return error.data }

function str2x_from_utf8_error_utf8_error(error: FromUtf8Error) -> Utf8Error {
    return Utf8Error(valid_up_to: error.valid_up_to, error_len: 0)
}

function str2x_from_utf8_error_into_utf8_lossy(error: FromUtf8Error) -> string {
    return utf8.to_valid_string(error.data)
}

function str2x_from_utf16_error_message(error: FromUtf16Error) -> string {
    return error.message
}

function str2x_parse_error_message(error: StringParseError) -> string {
    return error.message
}

function str2x_remainder<T>(value: T) -> T {
    return value
}

function str2x_string_from_raw_parts(data: Bytes, length: integer) -> string {
    return bytes.to_string(bytes.slice(data, 0, length))
}

function str2x_string_from_raw_parts_mut(data: Bytes, length: integer) -> string {
    return str2x_string_from_raw_parts(data, length)
}

// ---- pattern API ----

function str2x_char_pattern(ch: character) -> character { return ch }
function str2x_string_pattern(text: string) -> string { return text }

function str2x_pattern_as_utf8_pattern(pattern: string) -> string { return pattern }

function str2x_pattern_is_contained_in(pattern: string, text: string) -> boolean {
    return strings.contains(text, pattern)
}

function str2x_pattern_is_prefix_of(pattern: string, text: string) -> boolean {
    return strings.starts_with(text, pattern)
}

function str2x_pattern_is_suffix_of(pattern: string, text: string) -> boolean {
    return strings.ends_with(text, pattern)
}

function str2x_pattern_strip_prefix_of(pattern: string, text: string) -> string {
    if not strings.starts_with(text, pattern) then { return text }
    return strings.trim_prefix(text, pattern)
}

function str2x_pattern_strip_suffix_of(pattern: string, text: string) -> string {
    if not strings.ends_with(text, pattern) then { return text }
    return strings.trim_suffix(text, pattern)
}

function str2x_pattern_into_searcher(pattern: string, text: string) -> StrSearcher {
    let mutable position: [integer] = [0]
    let mutable matched: [boolean] = [false]
    // Reverse cursor: exclusive upper bound (in scalars) for the next match
    // start; starts at the haystack length so the first next_back finds the
    // last match.
    let mutable back_position: [integer] = [text.length()]
    let mutable back_matched: [boolean] = [false]
    return StrSearcher(haystack_text: text, pattern_text: pattern, position: position, matched: matched, back_position: back_position, back_matched: back_matched)
}

function str2x_searcher_haystack(searcher: StrSearcher) -> string {
    return searcher.haystack_text
}

function str2x_searcher_next(searcher: StrSearcher) -> Option<integer> {
    let mutable position = searcher.position
    let mutable matched = searcher.matched
    if matched[0] then { return Option.none }
    let start = position[0]
    when strings.find_from(searcher.haystack_text, searcher.pattern_text, start) is {
        Option.some(value: found) => {
            position[0] = found + 1
            if searcher.pattern_text.length() == 0 then { matched[0] = true }
            return Option.some(value: found)
        }
        Option.none => {
            matched[0] = true
            return Option.none
        }
    }
}

function str2x_searcher_next_match(searcher: StrSearcher) -> Option<integer> {
    return str2x_searcher_next(searcher)
}

function str2x_searcher_next_reject(searcher: StrSearcher) -> Option<integer> {
    return str2x_searcher_next(searcher)
}

// Reverse search (Rust DoubleEndedSearcher::next_back): yields match start
// positions from the end of the haystack backwards, non-overlapping.
function str2x_reverse_searcher_next_back(searcher: StrSearcher) -> Option<integer> {
    let mutable back_position = searcher.back_position
    let mutable back_matched = searcher.back_matched
    if back_matched[0] then { return Option.none }
    let haystack = searcher.haystack_text
    let pattern = searcher.pattern_text
    let haystack_length = haystack.length()
    let pattern_length = pattern.length()
    let limit = back_position[0]
    if pattern_length == 0 then {
        if limit < 0 then {
            back_matched[0] = true
            return Option.none
        }
        back_position[0] = limit - 1
        return Option.some(value: limit)
    }
    let mutable start = limit - pattern_length
    if start > haystack_length - pattern_length then {
        start = haystack_length - pattern_length
    }
    while start >= 0 {
        if strings.matches_at(haystack, pattern, start, haystack_length, pattern_length) then {
            back_position[0] = start
            return Option.some(value: start)
        }
        start -= 1
    }
    back_matched[0] = true
    return Option.none
}

function str2x_reverse_searcher_next_match_back(searcher: StrSearcher) -> Option<integer> {
    return str2x_reverse_searcher_next_back(searcher)
}

function str2x_reverse_searcher_next_reject_back(searcher: StrSearcher) -> Option<integer> {
    return str2x_reverse_searcher_next_back(searcher)
}

function str2x_search_step_done() -> SearchStep { return SearchStep.done }
function str2x_search_step_match() -> SearchStep { return SearchStep.match_at }
function str2x_search_step_reject() -> SearchStep { return SearchStep.reject_at }

// ---- ByteString / ByteStr helpers ----

function str2x_bytestring_spare_capacity_mut(data: Bytes) -> Bytes {
    return bytes.new(0)
}

function str2x_bytestring_split_at_spare_mut(data: Bytes) -> (Bytes, Bytes) {
    return (data, bytes.new(0))
}

function str2x_bytestring_peek_mut(data: Bytes) -> Bytes {
    return data
}

function str2x_string_capacity(text: string) -> integer {
    return strings.length(text)
}
