// X standard library: Unicode scalar string operations (module strings)
//
// Strings are immutable UTF-8 sequences of Unicode scalar values.  Lengths,
// indices and slices in this module count Unicode scalars, matching the
// language runtime.  Byte-oriented work belongs in the bytes/utf8 modules.

module strings

import errors
import unicode
import floattext

function strings_length<T>(value: T) -> integer {
    return length(value)
}

function strings_is_empty(text: string) -> boolean {
    return text.length() == 0
}

function strings_fixed<T>(value: T, digits: integer) -> string {
    if digits < 0 or digits > 1000 then {
        errors.panic("strings.fixed: digit count must be between 0 and 1000")
    }
    return floattext.fixed(value, digits)
}

function strings_is_space(ch: character) -> boolean {
    let code = ch as integer
    if code == 32 or (code >= 9 and code <= 13) then {
        return true
    }
    if code == 133 or code == 160 or code == 5760 then {
        return true
    }
    if code >= 8192 and code <= 8202 then {
        return true
    }
    if code == 8232 or code == 8233 or code == 8239 or code == 8287 or code == 12288 then {
        return true
    }
    return false
}

function strings_matches_at(text: string, needle: string, start: integer, text_length: integer, needle_length: integer) -> boolean {
    if start + needle_length > text_length then {
        return false
    }
    let mutable i = 0
    while i < needle_length {
        if text[start + i] != needle[i] then {
            return false
        }
        i += 1
    }
    return true
}

function strings_find_from(text: string, needle: string, start_index: integer) -> Option<integer> {
    let text_length = text.length()
    let needle_length = needle.length()
    if start_index < 0 or start_index > text_length then {
        errors.panic("strings.find_from: start index is out of range")
    }
    if needle_length == 0 then {
        return Option.some(value: start_index)
    }
    let mutable pos = start_index
    let limit = text_length - needle_length
    while pos <= limit {
        if strings_matches_at(text, needle, pos, text_length, needle_length) then {
            return Option.some(value: pos)
        }
        pos += 1
    }
    return Option.none
}

function strings_find(text: string, needle: string) -> Option<integer> {
    return strings_find_from(text, needle, 0)
}

function strings_contains(text: string, needle: string) -> boolean {
    let found = strings_find(text, needle)
    when found is {
        Option.some(value: v) => { return true }
        Option.none => { return false }
    }
}

function strings_starts_with(text: string, prefix: string) -> boolean {
    if prefix.length() > text.length() then {
        return false
    }
    return strings_matches_at(text, prefix, 0, text.length(), prefix.length())
}

function strings_ends_with(text: string, suffix: string) -> boolean {
    let text_length = text.length()
    let suffix_length = suffix.length()
    if suffix_length > text_length then {
        return false
    }
    return strings_matches_at(text, suffix, text_length - suffix_length, text_length, suffix_length)
}

function strings_split(text: string, separator: string) -> [string] {
    if separator.length() == 0 then {
        errors.panic("strings.split: separator must not be empty")
    }
    let text_length = text.length()
    let separator_length = separator.length()
    let mutable items: [string] = []
    let mutable pos = 0
    while pos <= text_length {
        let found = strings_find_from(text, separator, pos)
        when found is {
            Option.some(value: index) => {
                items.push(text[from pos until index])
                pos = index + separator_length
            }
            Option.none => {
                items.push(text[from pos until text_length])
                pos = text_length + 1
            }
        }
    }
    return items
}

function strings_lines(text: string) -> [string] {
    let text_length = text.length()
    if text_length == 0 then {
        return []
    }
    let parts = strings_split(text, "\n")
    let mutable out: [string] = []
    let count = parts.length()
    let mutable i = 0
    while i < count {
        if i == count - 1 and parts[i].length() == 0 and strings_ends_with(text, "\n") then {
            i += 1
            continue
        }
        let mutable line = parts[i]
        if strings_ends_with(line, "\r") then {
            line = line[from 0 until line.length() - 1]
        }
        out.push(line)
        i += 1
    }
    return out
}

function strings_join<T>(items: [T], separator: string) -> string {
    let mutable out = new_string_builder()
    let count = items.length()
    let mutable i = 0
    while i < count {
        if i > 0 then {
            out.append(separator)
        }
        out.append(items[i])
        i += 1
    }
    return out.to_string()
}

function strings_pad_left(text: string, width: integer, pad: string = " ") -> string {
    if width < 0 then {
        errors.panic("strings.pad_left: width must not be negative")
    }
    let pad_length = pad.length()
    if pad_length == 0 then {
        errors.panic("strings.pad_left: pad must not be empty")
    }
    let text_length = text.length()
    if width <= text_length then {
        return text
    }
    let missing = width - text_length
    let full = missing / pad_length
    let rest = missing % pad_length
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < full {
        out.append(pad)
        i += 1
    }
    if rest > 0 then {
        out.append(pad[from 0 until rest])
    }
    out.append(text)
    return out.to_string()
}

function strings_pad_right(text: string, width: integer, pad: string = " ") -> string {
    if width < 0 then {
        errors.panic("strings.pad_right: width must not be negative")
    }
    let pad_length = pad.length()
    if pad_length == 0 then {
        errors.panic("strings.pad_right: pad must not be empty")
    }
    let text_length = text.length()
    if width <= text_length then {
        return text
    }
    let missing = width - text_length
    let full = missing / pad_length
    let rest = missing % pad_length
    let mutable out = new_string_builder()
    out.append(text)
    let mutable i = 0
    while i < full {
        out.append(pad)
        i += 1
    }
    if rest > 0 then {
        out.append(pad[from 0 until rest])
    }
    return out.to_string()
}

function strings_center(text: string, width: integer, pad: string = " ") -> string {
    if width < 0 then {
        errors.panic("strings.center: width must not be negative")
    }
    if pad.length() == 0 then {
        errors.panic("strings.center: pad must not be empty")
    }
    let gap = width - text.length()
    if gap <= 0 then {
        return text
    }
    let left = gap / 2
    let right = gap - left
    let left_padded = strings_pad_left(text, text.length() + left, pad)
    return strings_pad_right(left_padded, text.length() + left + right, pad)
}

function strings_trim_start(text: string) -> string {
    let text_length = text.length()
    let mutable i = 0
    while i < text_length and strings_is_space(text[i]) {
        i += 1
    }
    if i == 0 then {
        return text
    }
    if i >= text_length then {
        return ""
    }
    return text[from i until text_length]
}

function strings_trim_end(text: string) -> string {
    let text_length = text.length()
    let mutable end = text_length
    while end > 0 and strings_is_space(text[end - 1]) {
        end -= 1
    }
    if end == text_length then {
        return text
    }
    if end <= 0 then {
        return ""
    }
    return text[from 0 until end]
}

function strings_trim(text: string) -> string {
    return strings_trim_end(strings_trim_start(text))
}

function strings_replace(text: string, old: string, replacement: string) -> string {
    if old.length() == 0 then {
        errors.panic("strings.replace: old text must not be empty")
    }
    let text_length = text.length()
    let old_length = old.length()
    let mutable out = new_string_builder()
    let mutable pos = 0
    let mutable last = 0
    while pos <= text_length {
        let found = strings_find_from(text, old, pos)
        when found is {
            Option.some(value: index) => {
                if index > last then {
                    out.append(text[from last until index])
                }
                out.append(replacement)
                last = index + old_length
                pos = last
            }
            Option.none => {
                pos = text_length + 1
            }
        }
    }
    if last < text_length then {
        out.append(text[from last until text_length])
    }
    return out.to_string()
}

function strings_repeat(text: string, count: integer) -> string {
    if count < 0 then {
        errors.panic("strings.repeat: count must not be negative")
    }
    if count == 0 or text.length() == 0 then {
        return ""
    }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < count {
        out.append(text)
        i += 1
    }
    return out.to_string()
}

function strings_reverse(text: string) -> string {
    let text_length = text.length()
    let mutable out = new_string_builder()
    let mutable i = text_length - 1
    while i >= 0 {
        out.append_char(text[i])
        i -= 1
    }
    return out.to_string()
}

function strings_to_upper(text: string) -> string {
    return unicode.to_upper_text(text)
}

function strings_to_lower(text: string) -> string {
    return unicode.to_lower_text(text)
}

// Compares two strings lexicographically by Unicode scalar value.
// Returns -1 if a sorts before b, 0 if they are equal, and 1 otherwise.
function strings_compare(a: string, b: string) -> integer {
    let a_length = a.length()
    let b_length = b.length()
    let mutable limit = a_length
    if b_length < limit then {
        limit = b_length
    }
    let mutable i = 0
    while i < limit {
        let a_code = a[i] as integer
        let b_code = b[i] as integer
        if a_code < b_code then { return -1 }
        if a_code > b_code then { return 1 }
        i += 1
    }
    if a_length < b_length then { return -1 }
    if a_length > b_length then { return 1 }
    return 0
}

// Counts the number of non-overlapping occurrences of needle in text.
// As in Go's strings.Count, an empty needle returns text.length() + 1.
function strings_count(text: string, needle: string) -> integer {
    let text_length = text.length()
    let needle_length = needle.length()
    if needle_length == 0 then {
        return text_length + 1
    }
    let mutable count = 0
    let mutable position = 0
    while position <= text_length {
        let found = strings_find_from(text, needle, position)
        when found is {
            Option.some(value: index) => {
                count += 1
                position = index + needle_length
            }
            Option.none => {
                break
            }
        }
    }
    return count
}

// Reports whether the scalar ch occurs in the string chars.
function strings_char_in_set(chars: string, ch: character) -> boolean {
    let chars_length = chars.length()
    let mutable i = 0
    while i < chars_length {
        if chars[i] == ch then {
            return true
        }
        i += 1
    }
    return false
}

// Reports whether text contains the scalar ch.
function strings_contains_char(text: string, ch: character) -> boolean {
    let text_length = text.length()
    let mutable i = 0
    while i < text_length {
        if text[i] == ch then {
            return true
        }
        i += 1
    }
    return false
}

// Reports whether text contains any scalar that also occurs in chars.
function strings_contains_any(text: string, chars: string) -> boolean {
    if chars.length() == 0 then {
        return false
    }
    let text_length = text.length()
    let mutable i = 0
    while i < text_length {
        if strings_char_in_set(chars, text[i]) then {
            return true
        }
        i += 1
    }
    return false
}

// Returns the first scalar index of ch in text, or none if absent.
function strings_index_char(text: string, ch: character) -> Option<integer> {
    let text_length = text.length()
    let mutable i = 0
    while i < text_length {
        if text[i] == ch then {
            return Option.some(value: i)
        }
        i += 1
    }
    return Option.none
}

// Returns the last scalar index of ch in text, or none if absent.
function strings_last_index_char(text: string, ch: character) -> Option<integer> {
    let mutable i = text.length() - 1
    while i >= 0 {
        if text[i] == ch then {
            return Option.some(value: i)
        }
        i -= 1
    }
    return Option.none
}

// Returns the scalar index of the first scalar of text that occurs in chars,
// or none when text is empty or chars contains no matching scalar.
function strings_index_any(text: string, chars: string) -> Option<integer> {
    if chars.length() == 0 then {
        return Option.none
    }
    let text_length = text.length()
    let mutable i = 0
    while i < text_length {
        if strings_char_in_set(chars, text[i]) then {
            return Option.some(value: i)
        }
        i += 1
    }
    return Option.none
}

// Returns the scalar index of the last scalar of text that occurs in chars,
// or none when text is empty or chars contains no matching scalar.
function strings_last_index_any(text: string, chars: string) -> Option<integer> {
    if chars.length() == 0 then {
        return Option.none
    }
    let mutable i = text.length() - 1
    while i >= 0 {
        if strings_char_in_set(chars, text[i]) then {
            return Option.some(value: i)
        }
        i -= 1
    }
    return Option.none
}

// Returns the scalar index of the last occurrence of needle in text.
// An empty needle matches at text.length().  Matches may overlap.
function strings_last_index(text: string, needle: string) -> Option<integer> {
    let text_length = text.length()
    let needle_length = needle.length()
    if needle_length == 0 then {
        return Option.some(value: text_length)
    }
    if needle_length > text_length then {
        return Option.none
    }
    let mutable position = text_length - needle_length
    while position >= 0 {
        if strings_matches_at(text, needle, position, text_length, needle_length) then {
            return Option.some(value: position)
        }
        position -= 1
    }
    return Option.none
}

// Splits text around the first occurrence of separator, returning the text
// before and after the separator (the separator itself is removed).  An
// empty separator cuts before the first scalar; returns none if separator is
// not found.
function strings_cut(text: string, separator: string) -> Option<(string, string)> {
    let text_length = text.length()
    let found = strings_find(text, separator)
    when found is {
        Option.some(value: index) => {
            let before = text[from 0 until index]
            let after = text[from index + separator.length() until text_length]
            return Option.some(value: (before, after))
        }
        Option.none => {
            return Option.none
        }
    }
}

// Splits text around the last occurrence of separator, returning the text
// before and after the separator (the separator itself is removed).  An
// empty separator cuts after the last scalar; returns none if separator is
// not found.
function strings_cut_last(text: string, separator: string) -> Option<(string, string)> {
    let text_length = text.length()
    let found = strings_last_index(text, separator)
    when found is {
        Option.some(value: index) => {
            let before = text[from 0 until index]
            let after = text[from index + separator.length() until text_length]
            return Option.some(value: (before, after))
        }
        Option.none => {
            return Option.none
        }
    }
}

// Removes prefix from the start of text if present.  Returns none when text
// does not start with prefix.  An empty prefix always matches and returns
// text unchanged.
function strings_cut_prefix(text: string, prefix: string) -> Option<string> {
    if not strings_starts_with(text, prefix) then {
        return Option.none
    }
    return Option.some(value: text[from prefix.length() until text.length()])
}

// Removes suffix from the end of text if present.  Returns none when text
// does not end with suffix.  An empty suffix always matches and returns text
// unchanged.
function strings_cut_suffix(text: string, suffix: string) -> Option<string> {
    if not strings_ends_with(text, suffix) then {
        return Option.none
    }
    return Option.some(value: text[from 0 until text.length() - suffix.length()])
}

// Removes prefix from text when present, otherwise returns text unchanged.
function strings_trim_prefix(text: string, prefix: string) -> string {
    if strings_starts_with(text, prefix) then {
        return text[from prefix.length() until text.length()]
    }
    return text
}

// Removes suffix from text when present, otherwise returns text unchanged.
function strings_trim_suffix(text: string, suffix: string) -> string {
    if strings_ends_with(text, suffix) then {
        return text[from 0 until text.length() - suffix.length()]
    }
    return text
}

// Splits text into at most count pieces around separator.
// count < 0 returns all pieces (like split); count == 0 returns [];
// count > 0 returns at most count pieces and the final piece holds the
// unsplit remainder.  As in split, separator must not be empty.
function strings_split_n(text: string, separator: string, count: integer) -> [string] {
    let separator_length = separator.length()
    if separator_length == 0 then {
        errors.panic("strings.split_n: separator must not be empty")
    }
    if count == 0 then {
        return []
    }
    if count < 0 then {
        return strings_split(text, separator)
    }
    if count == 1 then {
        return [text]
    }
    let text_length = text.length()
    let mutable items: [string] = []
    let mutable position = 0
    let mutable remaining = count
    while remaining > 1 {
        let found = strings_find_from(text, separator, position)
        when found is {
            Option.some(value: index) => {
                items.push(text[from position until index])
                position = index + separator_length
                remaining -= 1
            }
            Option.none => {
                remaining = 1
            }
        }
    }
    items.push(text[from position until text_length])
    return items
}

// Like Go's strings.SplitAfterN: splits text after each occurrence of
// separator, keeping the separator at the end of each piece.  count has the
// same meaning as in strings.split_n, and separator must not be empty.
function strings_split_after_n(text: string, separator: string, count: integer) -> [string] {
    let separator_length = separator.length()
    if separator_length == 0 then {
        errors.panic("strings.split_after_n: separator must not be empty")
    }
    if count == 0 then {
        return []
    }
    let text_length = text.length()
    let mutable items: [string] = []
    let mutable position = 0
    let mutable remaining = count
    while position <= text_length {
        if remaining == 1 then {
            break
        }
        let found = strings_find_from(text, separator, position)
        when found is {
            Option.some(value: index) => {
                let end = index + separator_length
                items.push(text[from position until end])
                position = end
                if remaining > 0 then {
                    remaining -= 1
                }
            }
            Option.none => {
                break
            }
        }
    }
    items.push(text[from position until text_length])
    return items
}

// Splits text after each occurrence of separator, keeping the separator at
// the end of every piece except the last.
function strings_split_after(text: string, separator: string) -> [string] {
    return strings_split_after_n(text, separator, -1)
}

// Splits text around runs of Unicode whitespace (as defined by
// strings.is_space), discarding leading and trailing whitespace and empty
// fields.  Returns [] for empty or whitespace-only text.
function strings_fields(text: string) -> [string] {
    let text_length = text.length()
    let mutable fields: [string] = []
    let mutable i = 0
    while i < text_length {
        while i < text_length and strings_is_space(text[i]) {
            i += 1
        }
        if i >= text_length then {
            break
        }
        let start = i
        while i < text_length and not strings_is_space(text[i]) {
            i += 1
        }
        fields.push(text[from start until i])
    }
    return fields
}

// Whitespace-separated fields with a limit.  count < 0 returns all fields;
// count == 0 returns [].  When count > 0 and more fields exist, the final
// field is the remainder of text with surrounding whitespace removed and
// internal whitespace preserved.
function strings_fields_n(text: string, count: integer) -> [string] {
    if count == 0 then {
        return []
    }
    if count < 0 then {
        return strings_fields(text)
    }
    let text_length = text.length()
    let mutable fields: [string] = []
    let mutable i = 0
    while fields.length() < count {
        while i < text_length and strings_is_space(text[i]) {
            i += 1
        }
        if i >= text_length then {
            return fields
        }
        if fields.length() + 1 == count then {
            let start = i
            let mutable end = text_length
            while end > start and strings_is_space(text[end - 1]) {
                end -= 1
            }
            fields.push(text[from start until end])
            return fields
        }
        let start = i
        while i < text_length and not strings_is_space(text[i]) {
            i += 1
        }
        fields.push(text[from start until i])
    }
    return fields
}

// Replaces at most count occurrences of old in text with replacement.
// count < 0 replaces all occurrences; count == 0 returns text unchanged.
// As in strings.replace, old must not be empty.
function strings_replace_n(text: string, old: string, replacement: string, count: integer) -> string {
    let old_length = old.length()
    if old_length == 0 then {
        errors.panic("strings.replace_n: old text must not be empty")
    }
    let text_length = text.length()
    let mutable out = new_string_builder()
    let mutable position = 0
    let mutable last = 0
    let mutable remaining = count
    while position <= text_length {
        if remaining == 0 then {
            break
        }
        let found = strings_find_from(text, old, position)
        when found is {
            Option.some(value: index) => {
                if index > last then {
                    out.append(text[from last until index])
                }
                out.append(replacement)
                last = index + old_length
                position = last
                if remaining > 0 then {
                    remaining -= 1
                }
            }
            Option.none => {
                break
            }
        }
    }
    if last < text_length then {
        out.append(text[from last until text_length])
    }
    return out.to_string()
}

// Returns the first length scalars of text, or all of text when it is no
// longer than length.  A negative length is a programming error.
function strings_truncate(text: string, length: integer) -> string {
    if length < 0 then {
        errors.panic("strings.truncate: length must not be negative")
    }
    let text_length = text.length()
    if length >= text_length then {
        return text
    }
    if length == 0 then {
        return ""
    }
    return text[from 0 until length]
}

// Reports whether a and b are equal under Unicode simple case folding.
// This is Unicode-aware but does not expand multi-scalar folds, so
// "Straße" and "STRASSE" are not equal while "ß" and "ẞ" are.
function strings_equal_fold(a: string, b: string) -> boolean {
    return unicode.equal_fold(a, b)
}

// Maps every Unicode scalar of text to its simple titlecase form via
// unicode.to_title.  This is a per-scalar mapping without word segmentation
// (Go strings.ToTitle semantics).
function strings_to_title(text: string) -> string {
    return unicode.to_title_text(text)
}

// Reports whether ch separates words for strings.title, matching Go's
// strings.Title isSeparator: ASCII alphanumerics and '_' are not separators;
// for non-ASCII, letters and decimal digits are not separators and only
// whitespace counts as a separator.
function strings_title_is_separator(ch: character) -> boolean {
    let code = ch as integer
    if code <= 127 then {
        if code >= 48 and code <= 57 then { return false }
        if code >= 65 and code <= 90 then { return false }
        if code >= 97 and code <= 122 then { return false }
        if code == 95 then { return false }
        return true
    }
    if unicode.is_letter(ch) or unicode.is_decimal_digit(ch) then { return false }
    return unicode.is_whitespace(ch)
}

// Title returns a copy of text with all Unicode letters that begin words
// mapped to their title case, matching Go's strings.Title.
function strings_title(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable previous = ' '
    let mutable index = 0
    while index < text.length() {
        let ch = text[index]
        if strings_title_is_separator(previous) then {
            out.append_char(unicode.to_title(ch))
        } else {
            out.append_char(ch)
        }
        previous = ch
        index += 1
    }
    return out.to_string()
}

// Returns the scalar index of the first scalar of text satisfying predicate,
// or none if no scalar does.
function strings_index_func(text: string, predicate: function(character) -> boolean) -> Option<integer> {
    let text_length = text.length()
    let mutable i = 0
    while i < text_length {
        if predicate(text[i]) then {
            return Option.some(value: i)
        }
        i += 1
    }
    return Option.none
}

// Returns the scalar index of the last scalar of text satisfying predicate,
// or none if no scalar does.
function strings_last_index_func(text: string, predicate: function(character) -> boolean) -> Option<integer> {
    let mutable i = text.length() - 1
    while i >= 0 {
        if predicate(text[i]) then {
            return Option.some(value: i)
        }
        i -= 1
    }
    return Option.none
}

// Reports whether any scalar of text satisfies predicate.
function strings_contains_func(text: string, predicate: function(character) -> boolean) -> boolean {
    let text_length = text.length()
    let mutable i = 0
    while i < text_length {
        if predicate(text[i]) then {
            return true
        }
        i += 1
    }
    return false
}

// Removes leading scalars satisfying predicate from text.
function strings_trim_start_func(text: string, predicate: function(character) -> boolean) -> string {
    let text_length = text.length()
    let mutable i = 0
    while i < text_length and predicate(text[i]) {
        i += 1
    }
    if i == 0 then {
        return text
    }
    if i >= text_length then {
        return ""
    }
    return text[from i until text_length]
}

// Removes trailing scalars satisfying predicate from text.
function strings_trim_end_func(text: string, predicate: function(character) -> boolean) -> string {
    let text_length = text.length()
    let mutable end = text_length
    while end > 0 and predicate(text[end - 1]) {
        end -= 1
    }
    if end == text_length then {
        return text
    }
    if end <= 0 then {
        return ""
    }
    return text[from 0 until end]
}

// Removes leading and trailing scalars satisfying predicate from text.
function strings_trim_func(text: string, predicate: function(character) -> boolean) -> string {
    return strings_trim_end_func(strings_trim_start_func(text, predicate), predicate)
}

// Splits text around runs of scalars satisfying is_separator, discarding
// leading and trailing separators and empty fields.
function strings_fields_func(text: string, is_separator: function(character) -> boolean) -> [string] {
    let text_length = text.length()
    let mutable fields: [string] = []
    let mutable i = 0
    while i < text_length {
        while i < text_length and is_separator(text[i]) {
            i += 1
        }
        if i >= text_length then {
            break
        }
        let start = i
        while i < text_length and not is_separator(text[i]) {
            i += 1
        }
        fields.push(text[from start until i])
    }
    return fields
}

// Applies transform to every Unicode scalar of text and returns the
// transformed string.
function strings_map(text: string, transform: function(character) -> character) -> string {
    let text_length = text.length()
    if text_length == 0 then {
        return ""
    }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text_length {
        out.append_char(transform(text[i]))
        i += 1
    }
    return out.to_string()
}

// Reports whether every Unicode scalar of text is in the ASCII range.
function strings_is_ascii(text: string) -> boolean {
    let text_length = text.length()
    let mutable i = 0
    while i < text_length {
        if not unicode.is_ascii(text[i]) then {
            return false
        }
        i += 1
    }
    return true
}

// Maps ASCII letters to lowercase and leaves all other scalars unchanged.
function strings_to_ascii_lower(text: string) -> string {
    let text_length = text.length()
    if text_length == 0 then {
        return ""
    }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text_length {
        out.append_char(unicode.ascii_to_lower(text[i]))
        i += 1
    }
    return out.to_string()
}

// Maps ASCII letters to uppercase and leaves all other scalars unchanged.
function strings_to_ascii_upper(text: string) -> string {
    let text_length = text.length()
    if text_length == 0 then {
        return ""
    }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text_length {
        out.append_char(unicode.ascii_to_upper(text[i]))
        i += 1
    }
    return out.to_string()
}

// Reports whether a and b are equal under ASCII-only case folding.
function strings_equal_ignore_ascii_case(a: string, b: string) -> boolean {
    let text_length = a.length()
    if text_length != b.length() then {
        return false
    }
    let mutable i = 0
    while i < text_length {
        if unicode.ascii_to_lower(a[i]) != unicode.ascii_to_lower(b[i]) then {
            return false
        }
        i += 1
    }
    return true
}

// Compares a and b lexicographically under ASCII-only case folding,
// returning -1, 0 or 1.
function strings_compare_ignore_ascii_case(a: string, b: string) -> integer {
    let a_length = a.length()
    let b_length = b.length()
    let mutable shared = a_length
    if b_length < shared then {
        shared = b_length
    }
    let mutable i = 0
    while i < shared {
        let left = unicode.ascii_to_lower(a[i]) as integer
        let right = unicode.ascii_to_lower(b[i]) as integer
        if left < right then {
            return -1
        }
        if left > right then {
            return 1
        }
        i += 1
    }
    if a_length < b_length then {
        return -1
    }
    if a_length > b_length then {
        return 1
    }
    return 0
}

// Reports whether text starts with prefix under ASCII-only case folding.
function strings_starts_with_ignore_ascii_case(text: string, prefix: string) -> boolean {
    let prefix_length = prefix.length()
    if prefix_length > text.length() then {
        return false
    }
    let mutable i = 0
    while i < prefix_length {
        if unicode.ascii_to_lower(text[i]) != unicode.ascii_to_lower(prefix[i]) then {
            return false
        }
        i += 1
    }
    return true
}

// Reports whether text ends with suffix under ASCII-only case folding.
function strings_ends_with_ignore_ascii_case(text: string, suffix: string) -> boolean {
    let suffix_length = suffix.length()
    let text_length = text.length()
    if suffix_length > text_length then {
        return false
    }
    let offset = text_length - suffix_length
    let mutable i = 0
    while i < suffix_length {
        if unicode.ascii_to_lower(text[offset + i]) != unicode.ascii_to_lower(suffix[i]) then {
            return false
        }
        i += 1
    }
    return true
}

// Returns the scalar index of the first occurrence of needle in text under
// ASCII-only case folding, or none if absent.  An empty needle matches at 0.
function strings_find_ignore_ascii_case(text: string, needle: string) -> Option<integer> {
    let text_length = text.length()
    let needle_length = needle.length()
    if needle_length == 0 then {
        return Option.some(value: 0)
    }
    if needle_length > text_length then {
        return Option.none
    }
    let mutable start = 0
    while start <= text_length - needle_length {
        let mutable matched = true
        let mutable i = 0
        while i < needle_length {
            if unicode.ascii_to_lower(text[start + i]) != unicode.ascii_to_lower(needle[i]) then {
                matched = false
                break
            }
            i += 1
        }
        if matched then {
            return Option.some(value: start)
        }
        start += 1
    }
    return Option.none
}

// Removes leading ASCII white-space characters from text.
function strings_trim_ascii_start(text: string) -> string {
    let text_length = text.length()
    let mutable start = 0
    while start < text_length and unicode.is_ascii_whitespace(text[start]) {
        start += 1
    }
    if start == 0 then {
        return text
    }
    return text[from start until text_length]
}

// Removes trailing ASCII white-space characters from text.
function strings_trim_ascii_end(text: string) -> string {
    let mutable end = text.length()
    while end > 0 and unicode.is_ascii_whitespace(text[end - 1]) {
        end -= 1
    }
    if end == text.length() then {
        return text
    }
    return text[from 0 until end]
}

// Removes leading and trailing ASCII white-space characters from text.
function strings_trim_ascii(text: string) -> string {
    let trimmed_start = strings_trim_ascii_start(text)
    return strings_trim_ascii_end(trimmed_start)
}

function strings_last_find_before(text: string, needle: string, end: integer) -> Option<integer> {
    let needle_length = needle.length()
    let mutable best = -1
    let mutable position = 0
    while position + needle_length <= end {
        let found = strings_find_from(text, needle, position)
        when found is {
            Option.some(value: index) => {
                if index + needle_length > end then {
                    break
                }
                best = index
                position = index + 1
            }
            Option.none => {
                break
            }
        }
    }
    if best < 0 then {
        return Option.none
    }
    return Option.some(value: best)
}

// Splits text around separator and returns the pieces in reverse order
// (from the right end), like Rust's str::rsplit.
function strings_rsplit(text: string, separator: string) -> [string] {
    let parts = strings_split(text, separator)
    let mutable out: [string] = []
    let mutable i = parts.length() - 1
    while i >= 0 {
        out.push(parts[i])
        i -= 1
    }
    return out
}

// Splits text from the right into at most count pieces.  The final element
// holds the unsplit remainder on the left, matching Rust's str::rsplitn.
function strings_rsplit_n(text: string, separator: string, count: integer) -> [string] {
    if separator.length() == 0 then {
        errors.panic("strings.rsplit_n: separator must not be empty")
    }
    if count == 0 then {
        return []
    }
    if count < 0 then {
        return strings_rsplit(text, separator)
    }
    if count == 1 then {
        return [text]
    }
    let separator_length = separator.length()
    let mutable out: [string] = []
    let mutable end = text.length()
    let mutable remaining = count
    while remaining > 1 {
        let found = strings_last_find_before(text, separator, end)
        when found is {
            Option.some(value: index) => {
                out.push(text[from index + separator_length until end])
                end = index
                remaining -= 1
            }
            Option.none => {
                break
            }
        }
    }
    out.push(text[from 0 until end])
    return out
}

// Like strings.split but omits a trailing empty piece after a trailing
// separator (Rust str::split_terminator).
function strings_split_terminator(text: string, separator: string) -> [string] {
    let parts = strings_split(text, separator)
    let count = parts.length()
    if count > 1 and parts[count - 1].length() == 0 and strings_ends_with(text, separator) then {
        let mutable out: [string] = []
        let mutable i = 0
        while i < count - 1 {
            out.push(parts[i])
            i += 1
        }
        return out
    }
    return parts
}

// Splits text from the right and omits a trailing empty piece after a
// trailing separator (Rust str::rsplit_terminator).
function strings_rsplit_terminator(text: string, separator: string) -> [string] {
    let parts = strings_split_terminator(text, separator)
    let mutable out: [string] = []
    let mutable i = parts.length() - 1
    while i >= 0 {
        out.push(parts[i])
        i -= 1
    }
    return out
}

// Like strings.split_after but omits a trailing empty piece after a trailing
// separator (Rust str::split_inclusive).
function strings_split_inclusive(text: string, separator: string) -> [string] {
    let parts = strings_split_after(text, separator)
    let count = parts.length()
    if count > 1 and parts[count - 1].length() == 0 and strings_ends_with(text, separator) then {
        let mutable out: [string] = []
        let mutable i = 0
        while i < count - 1 {
            out.push(parts[i])
            i += 1
        }
        return out
    }
    return parts
}

// Removes leading scalars contained in cutset from text.
function strings_trim_start_set(text: string, cutset: string) -> string {
    let text_length = text.length()
    let mutable i = 0
    while i < text_length and strings_char_in_set(cutset, text[i]) {
        i += 1
    }
    if i == 0 then {
        return text
    }
    if i >= text_length then {
        return ""
    }
    return text[from i until text_length]
}

// Removes trailing scalars contained in cutset from text.
function strings_trim_end_set(text: string, cutset: string) -> string {
    let text_length = text.length()
    let mutable end = text_length
    while end > 0 and strings_char_in_set(cutset, text[end - 1]) {
        end -= 1
    }
    if end == text_length then {
        return text
    }
    if end <= 0 then {
        return ""
    }
    return text[from 0 until end]
}

// Removes leading and trailing scalars contained in cutset from text
// (Go strings.Trim / Zig std.mem.trim semantics).
function strings_trim_set(text: string, cutset: string) -> string {
    return strings_trim_end_set(strings_trim_start_set(text, cutset), cutset)
}

// Aliases named after Go TrimLeft / TrimRight (also common in other libraries).
function strings_trim_left_set(text: string, cutset: string) -> string {
    return strings_trim_start_set(text, cutset)
}

function strings_trim_right_set(text: string, cutset: string) -> string {
    return strings_trim_end_set(text, cutset)
}

// Returns an independent immutable copy of text (Go strings.Clone idea;
// X strings are immutable values so returning the same value is safe).
function strings_clone(text: string) -> string {
    return text
}

// Finds needle in text ignoring ASCII case, beginning at scalar index start.
function strings_find_ignore_ascii_case_from(text: string, needle: string, start: integer) -> Option<integer> {
    let text_length = text.length()
    let needle_length = needle.length()
    let mutable position = start
    if position < 0 then {
        position = 0
    }
    if needle_length == 0 then {
        if position <= text_length then {
            return Option.some(value: position)
        }
        return Option.none
    }
    if needle_length > text_length then {
        return Option.none
    }
    while position <= text_length - needle_length {
        let mutable matched = true
        let mutable i = 0
        while i < needle_length {
            if unicode.ascii_to_lower(text[position + i]) != unicode.ascii_to_lower(needle[i]) then {
                matched = false
                break
            }
            i += 1
        }
        if matched then {
            return Option.some(value: position)
        }
        position += 1
    }
    return Option.none
}

// Replaces only the first occurrence of old, or the last occurrence.
function strings_replace_first(text: string, old: string, replacement: string) -> string {
    return strings_replace_n(text, old, replacement, 1)
}

function strings_replace_last(text: string, old: string, replacement: string) -> string {
    if old.length() == 0 then {
        errors.panic("strings.replace_last: old text must not be empty")
    }
    let found = strings_last_find_before(text, old, text.length())
    when found is {
        Option.some(value: index) => {
            let text_length = text.length()
            let end = index + old.length()
            let mutable out = new_string_builder()
            if index > 0 then {
                out.append(text[from 0 until index])
            }
            out.append(replacement)
            if end < text_length then {
                out.append(text[from end until text_length])
            }
            return out.to_string()
        }
        Option.none => {
            return strings_clone(text)
        }
    }
    return strings_clone(text)
}

// Splits on ASCII whitespace only (U+0009..U+000D, U+0020), discarding empty
// fields (Rust str::split_ascii_whitespace).
function strings_internal_ascii_whitespace(ch: character) -> boolean {
    return unicode.is_ascii_whitespace(ch)
}

function strings_split_ascii_whitespace(text: string) -> [string] {
    return strings_fields_func(text, strings_internal_ascii_whitespace)
}

// Splits text into the prefix before index and the suffix from index.
function strings_split_at(text: string, index: integer) -> (string, string) {
    let count = text.length()
    if index < 0 or index > count then {
        errors.panic("strings.split_at: index out of range")
    }
    return (text[from 0 until index], text[from index until count])
}

function strings_split_at_checked(text: string, index: integer) -> Option<(string, string)> {
    if index < 0 or index > text.length() then {
        return Option.none
    }
    let pair = strings_split_at(text, index)
    return Option.some(value: pair)
}

// ---- pure X StringBuilder capacity bookkeeping ------------------------------
//
// The compiler lowers StringBuilder construction/append/clear/to_string
// directly.  Capacity introspection/reservation used by the Go strings.Builder
// compatibility layer is kept here as a pure X lower-bound model instead of a
// dedicated runtime primitive: the model never reports less than the current
// content length and remembers explicit Grow requests for each content value.

record StringsBuilderCapacityEntry {
    text: string,
    capacity: integer,
}

constant STRINGS_BUILDER_CAPACITY_FLOORS: [StringsBuilderCapacityEntry] = []

function strings_builder_cap(sb: StringBuilder) -> integer {
    let text = sb.to_string()
    let mutable capacity = text.length()
    let mutable index = 0
    while index < STRINGS_BUILDER_CAPACITY_FLOORS.length() {
        let entry = STRINGS_BUILDER_CAPACITY_FLOORS[index]
        if entry.text == text and entry.capacity > capacity then {
            capacity = entry.capacity
        }
        index += 1
    }
    return capacity
}

function strings_builder_grow(sb: StringBuilder, extra: integer) {
    if extra < 0 then {
        errors.panic("strings.builder_grow: negative count")
    }
    let text = sb.to_string()
    let mutable target = text.length() + extra
    if target < text.length() then { target = text.length() }
    let mutable index = 0
    while index < STRINGS_BUILDER_CAPACITY_FLOORS.length() {
        let entry = STRINGS_BUILDER_CAPACITY_FLOORS[index]
        if entry.text == text and entry.capacity >= target then { return }
        index += 1
    }
    STRINGS_BUILDER_CAPACITY_FLOORS.push(StringsBuilderCapacityEntry(text: text, capacity: target))
}
