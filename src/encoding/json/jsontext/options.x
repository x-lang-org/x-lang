// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/jsontext/options.go
module jsontext

import strings
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonopts
import encoding.json.internal.jsonwire

// Options configures `new_encoder`, `Encoder.reset`, `new_decoder`,
// and `Decoder.reset` with specific features.
// Each function takes in a variadic list of options, where properties
// set in later options override the value of previously set properties.
// There is a single Options type, which is used with both encoding and decoding.
// Some options affect both operations, while others only affect one operation:
// - `allow_duplicate_names` affects encoding and decoding
// - `allow_invalid_utf8` affects encoding and decoding
// - `escape_for_html` affects encoding only
// - `escape_for_js` affects encoding only
// - `preserve_raw_strings` affects encoding only
// - `canonicalize_raw_ints` affects encoding only
// - `canonicalize_raw_floats` affects encoding only
// - `reorder_raw_objects` affects encoding only
// - `space_after_colon` affects encoding only
// - `space_after_comma` affects encoding only
// - `multiline` affects encoding only
// - `with_indent` affects encoding only
// - `with_indent_prefix` affects encoding only
// Options that do not affect a particular operation are ignored.
// The Options type is identical to [encoding/json.Options] and
// [encoding/json/v2.Options]. Options from the other packages may
// be passed to functionality in this package, but are ignored.
// Options from this package may be used with the other packages.
export alias Options = jsonopts::Options

// allow_duplicate_names specifies that JSON objects may contain
// duplicate member names. Disabling the duplicate name check may provide
// performance benefits, but breaks compliance with RFC 7493, section 2.3.
// The input or output will still be compliant with RFC 8259,
// which leaves the handling of duplicate names as unspecified behavior.
// This affects either encoding or decoding.
export function allow_duplicate_names(v: boolean) -> Options {
    if v {
        return jsonflags::ALLOW_DUPLICATE_NAMES | 1
    } else {
        return jsonflags::ALLOW_DUPLICATE_NAMES | 0
    }
}

// allow_invalid_utf8 specifies that JSON strings may contain invalid UTF-8,
// which will be mangled as the Unicode replacement character, U+FFFD.
// This causes the encoder or decoder to break compliance with
// RFC 7493, section 2.1, and RFC 8259, section 8.1.
// This affects either encoding or decoding.
export function allow_invalid_utf8(v: boolean) -> Options {
    if v {
        return jsonflags::ALLOW_INVALID_UTF8 | 1
    } else {
        return jsonflags::ALLOW_INVALID_UTF8 | 0
    }
}

// escape_for_html specifies that '<', '>', and '&' characters within JSON strings
// should be escaped as a hexadecimal Unicode codepoint (e.g., \u003c) so that
// the output is safe to embed within HTML.
// This only affects encoding and is ignored when decoding.
export function escape_for_html(v: boolean) -> Options {
    if v {
        return jsonflags::ESCAPE_FOR_HTML | 1
    } else {
        return jsonflags::ESCAPE_FOR_HTML | 0
    }
}

// escape_for_js specifies that U+2028 and U+2029 characters within JSON strings
// should be escaped as a hexadecimal Unicode codepoint (e.g., \u2028) so that
// the output is valid to embed within JavaScript. See RFC 8259, section 12.
// This only affects encoding and is ignored when decoding.
export function escape_for_js(v: boolean) -> Options {
    if v {
        return jsonflags::ESCAPE_FOR_JS | 1
    } else {
        return jsonflags::ESCAPE_FOR_JS | 0
    }
}

// preserve_raw_strings specifies that when encoding a raw JSON string in a
// `Token` or `Value`, pre-escaped sequences
// in a JSON string are preserved to the output.
// However, raw strings still respect `escape_for_html` and `escape_for_js`
// such that the relevant characters are escaped.
// If `allow_invalid_utf8` is enabled, bytes of invalid UTF-8
// are preserved to the output.
// This only affects encoding and is ignored when decoding.
export function preserve_raw_strings(v: boolean) -> Options {
    if v {
        return jsonflags::PRESERVE_RAW_STRINGS | 1
    } else {
        return jsonflags::PRESERVE_RAW_STRINGS | 0
    }
}

// canonicalize_raw_ints specifies that when encoding a raw JSON
// integer number (i.e., a number without a fraction and exponent) in a
// `Token` or `Value`, the number is canonicalized
// according to RFC 8785, section 3.2.2.3. As a special case,
// the number -0 is canonicalized as 0.
// JSON numbers are treated as IEEE 754 double precision numbers.
// Any numbers with precision beyond what is representable by that form
// will lose their precision when canonicalized. For example,
// integer values beyond ±2⁵³ will lose their precision.
// For example, 1234567890123456789 is formatted as 1234567890123456800.
// This only affects encoding and is ignored when decoding.
export function canonicalize_raw_ints(v: boolean) -> Options {
    if v {
        return jsonflags::CANONICALIZE_RAW_INTS | 1
    } else {
        return jsonflags::CANONICALIZE_RAW_INTS | 0
    }
}

// canonicalize_raw_floats specifies that when encoding a raw JSON
// floating-point number (i.e., a number with a fraction or exponent) in a
// `Token` or `Value`, the number is canonicalized
// according to RFC 8785, section 3.2.2.3. As a special case,
// the number -0 is canonicalized as 0.
// JSON numbers are treated as IEEE 754 double precision numbers.
// It is safe to canonicalize a serialized single precision number and
// parse it back as a single precision number and expect the same value.
// If a number exceeds ±1.7976931348623157e+308, which is the maximum
// finite number, then it is saturated at that value and formatted as such.
// This only affects encoding and is ignored when decoding.
export function canonicalize_raw_floats(v: boolean) -> Options {
    if v {
        return jsonflags::CANONICALIZE_RAW_FLOATS | 1
    } else {
        return jsonflags::CANONICALIZE_RAW_FLOATS | 0
    }
}

// reorder_raw_objects specifies that when encoding a raw JSON object in a
// `Value`, the object members are reordered according to
// RFC 8785, section 3.2.3.
// This only affects encoding and is ignored when decoding.
export function reorder_raw_objects(v: boolean) -> Options {
    if v {
        return jsonflags::REORDER_RAW_OBJECTS | 1
    } else {
        return jsonflags::REORDER_RAW_OBJECTS | 0
    }
}

// space_after_colon specifies that the JSON output should emit a space character
// after each colon separator following a JSON object name.
// If false, then no space character appears after the colon separator.
// This only affects encoding and is ignored when decoding.
export function space_after_colon(v: boolean) -> Options {
    if v {
        return jsonflags::SPACE_AFTER_COLON | 1
    } else {
        return jsonflags::SPACE_AFTER_COLON | 0
    }
}

// space_after_comma specifies that the JSON output should emit a space character
// after each comma separator following a JSON object value or array element.
// If false, then no space character appears after the comma separator.
// This only affects encoding and is ignored when decoding.
export function space_after_comma(v: boolean) -> Options {
    if v {
        return jsonflags::SPACE_AFTER_COMMA | 1
    } else {
        return jsonflags::SPACE_AFTER_COMMA | 0
    }
}

// multiline specifies that the JSON output should expand to multiple lines,
// where every JSON object member or JSON array element appears on
// a new, indented line according to the nesting depth.
// If `space_after_colon` is not specified, then the default is true.
// If `space_after_comma` is not specified, then the default is false.
// If `with_indent` is not specified, then the default is "\t".
// If set to false, then the output is a single line,
// where the only whitespace emitted is determined by the current
// values of `space_after_colon` and `space_after_comma`.
// This only affects encoding and is ignored when decoding.
export function multiline(v: boolean) -> Options {
    if v {
        return jsonflags::MULTILINE | 1
    } else {
        return jsonflags::MULTILINE | 0
    }
}

// with_indent specifies that the encoder should emit multiline output
// where each element in a JSON object or array begins on a new, indented line
// beginning with the indent prefix (see `with_indent_prefix`)
// followed by one or more copies of indent according to the nesting depth.
// The indent must be composed of only space and tab characters.
// If the intent is to emit indented output without a preference for
// the particular indent string, then use `multiline` instead.
// This only affects encoding and is ignored when decoding.
// Use of this option implies `multiline` being set to true.
export function with_indent(indent: string) -> Options {
    when indent is {
        "\t" => {
            return "\t" as jsonopts::Indent
        }
        "    " => {
            return "    " as jsonopts::Indent
        }
        "   " => {
            return "   " as jsonopts::Indent
        }
        "  " => {
            return "  " as jsonopts::Indent
        }
        " " => {
            return " " as jsonopts::Indent
        }
        "" => {
            return "" as jsonopts::Indent
        }
    }
    {
        let s = strings::trim(indent, " \t")
        if s.length() > 0 {
            panic("json: invalid character " + jsonwire::quote_rune(s as [byte]) + " in indent")
        }
    }
    return indent as jsonopts::Indent
}

// with_indent_prefix specifies that the encoder should emit multiline output
// where each element in a JSON object or array begins on a new, indented line
// beginning with the indent prefix followed by one or more copies of indent
// (see `with_indent`) according to the nesting depth.
// The prefix must be composed of only space and tab characters.
// This only affects encoding and is ignored when decoding.
// Use of this option implies `multiline` being set to true.
export function with_indent_prefix(prefix: string) -> Options {
    {
        let s = strings::trim(prefix, " \t")
        if s.length() > 0 {
            panic("json: invalid character " + jsonwire::quote_rune(s as [byte]) + " in indent prefix")
        }
    }
    return prefix as jsonopts::IndentPrefix
}
