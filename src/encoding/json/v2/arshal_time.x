// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2/arshal_time.go
module json

import bytes
import cmp
import errors
import fmt
import math
import math.bits
import reflect
import strconv
import strings
import time
import encoding.json.internal
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonopts
import encoding.json.internal.jsonwire
import encoding.json.jsontext

let time_duration_type = reflect::type_for<time::Duration>()

let time_time_type = reflect::type_for<time::Time>()

function make_time_arshaler(mutable fncs: &Arshaler, t: reflect::Type) -> &Arshaler {
    when t is {
        time_duration_type => {
            fncs.non_default = true
            let marshal_nano = fncs.marshal
            fncs.marshal = function(enc: &jsontext::Encoder, va: AddressableValue, mo: &jsonopts::Struct) -> Error {
                let mutable xe = export_item.encoder(enc)
                let mutable m = DurationArshaler {}
                if mo.flags.has(jsonflags::FORMAT_TAG) {
                    if not m.init_format(mo.arshal_values.format) {
                        return new_invalid_format_error(enc, t)
                    }
                } else if mo.flags.get(jsonflags::FORMAT_DURATION_AS_NANO) {
                    return marshal_nano(enc, va, mo)
                } else {
                    let mutable workaround: string = ""
                    if mo.flags.get(jsonflags::FORMAT_TAG_SUPPORTED) {
                        workaround = "; specify an explicit format"
                    }
                    return new_marshal_error_before(enc, t, errors::new("no default representation" + workaround))
                }
                if mo.flags.get(jsonflags::STRING_TAG) and not m.is_numeric() and not mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                    return new_marshal_error_before(enc, t, err_invalid_string_tag)
                }
                (m.td, _) = reflect::type_assert<time::Duration>(va.value)
                let k = string_or_number_kind(not m.is_numeric() or xe.state.tokens.last.need_object_name() or mo.flags.get(jsonflags::STRINGIFY_NUMBERS | jsonflags::STRING_TAG))
                {
                    let mutable err = xe.append_raw(k, true, m.append_marshal)
                    if err != nil {
                        if not is_syntactic_error(err) and not export_item.is_io_error(err) {
                            err = new_marshal_error_before(enc, t, err)
                        }
                        return err
                    }
                }
                return nil
            }
            let unmarshal_nano = fncs.unmarshal
            fncs.unmarshal = function(dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct) -> Error {
                let mutable xd = export_item.decoder(dec)
                let mutable u = DurationArshaler {}
                if uo.flags.has(jsonflags::FORMAT_TAG) {
                    if not u.init_format(uo.arshal_values.format) {
                        return new_invalid_format_error(dec, t)
                    }
                } else if uo.flags.get(jsonflags::FORMAT_DURATION_AS_NANO) {
                    return unmarshal_nano(dec, va, uo)
                } else {
                    let mutable workaround: string = ""
                    if uo.flags.get(jsonflags::FORMAT_TAG_SUPPORTED) {
                        workaround = "; specify an explicit format"
                    }
                    return new_unmarshal_error_before_with_skipping(dec, t, errors::new("no default representation" + workaround))
                }
                if uo.flags.get(jsonflags::STRING_TAG) and not u.is_numeric() and not uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                    return new_unmarshal_error_before_with_skipping(dec, t, err_invalid_string_tag)
                }
                let stringify = not u.is_numeric() or xd.state.tokens.last.need_object_name() or uo.flags.get(jsonflags::STRINGIFY_NUMBERS | jsonflags::STRING_TAG)
                let mutable flags: jsonwire::ValueFlags = 0
                let (mutable td, _) = reflect::type_assert<&time::Duration>(va.value.addr())
                let (mutable val, err) = xd.read_value(&flags)
                if err != nil {
                    return err
                }
                {
                    let k = val.kind()
                    when k is {
                        'n' => {
                            if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                                *td = 0 as time::Duration
                            }
                            return nil
                        }
                        '"' => {
                            if not stringify {
                                break
                            }
                            val = jsonwire::unquote_may_copy(val, flags.is_verbatim())
                            {
                                let err = u.unmarshal(val)
                                if err != nil {
                                    return new_unmarshal_error_after(dec, t, err)
                                }
                            }
                            *td = u.td
                            return nil
                        }
                        '0' => {
                            if stringify {
                                break
                            }
                            {
                                let err = u.unmarshal(val)
                                if err != nil {
                                    return new_unmarshal_error_after(dec, t, err)
                                }
                            }
                            *td = u.td
                            return nil
                        }
                    }
                }
                return new_unmarshal_error_after(dec, t, nil)
            }
        }
        time_time_type => {
            fncs.non_default = true
            fncs.marshal = function(enc: &jsontext::Encoder, va: AddressableValue, mo: &jsonopts::Struct) -> Error {
                let mutable xe = export_item.encoder(enc)
                let mutable m = TimeArshaler {}
                if mo.flags.has(jsonflags::FORMAT_TAG) {
                    if not m.init_format(mo.arshal_values.format) {
                        return new_invalid_format_error(enc, t)
                    }
                }
                if mo.flags.get(jsonflags::STRING_TAG) and not m.is_numeric() and not mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                    return new_marshal_error_before(enc, t, err_invalid_string_tag)
                }
                (m.tt, _) = reflect::type_assert<time::Time>(va.value)
                let k = string_or_number_kind(not m.is_numeric() or xe.state.tokens.last.need_object_name() or mo.flags.get(jsonflags::STRINGIFY_NUMBERS | jsonflags::STRING_TAG))
                {
                    let mutable err = xe.append_raw(k, not m.has_custom_format(), m.append_marshal)
                    if err != nil {
                        if mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                            return internal::new_marshaler_error(va.value.addr().interface(), err, "MarshalJSON")
                        }
                        if not is_syntactic_error(err) and not export_item.is_io_error(err) {
                            err = new_marshal_error_before(enc, t, err)
                        }
                        return err
                    }
                }
                return nil
            }
            fncs.unmarshal = function(dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct) -> Error {
                let mutable err: Error = nil
                let mutable xd = export_item.decoder(dec)
                let mutable u = TimeArshaler {}
                if uo.flags.has(jsonflags::FORMAT_TAG) {
                    if not u.init_format(uo.arshal_values.format) {
                        return new_invalid_format_error(dec, t)
                    }
                } else if uo.flags.get(jsonflags::PARSE_TIME_WITH_LOOSE_RFC3339) {
                    u.loose_rfc3339 = true
                }
                if uo.flags.get(jsonflags::STRING_TAG) and not u.is_numeric() and not uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                    return new_unmarshal_error_before_with_skipping(dec, t, err_invalid_string_tag)
                }
                let stringify = not u.is_numeric() or xd.state.tokens.last.need_object_name() or uo.flags.get(jsonflags::STRINGIFY_NUMBERS | jsonflags::STRING_TAG)
                let mutable flags: jsonwire::ValueFlags = 0
                let (mutable tt, _) = reflect::type_assert<&time::Time>(va.value.addr())
                let mutable val: jsontext::Value = nil
                (val, err) = xd.read_value(&flags)
                if err != nil {
                    return err
                }
                {
                    let k = val.kind()
                    when k is {
                        'n' => {
                            if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                                *tt = time::Time {}
                            }
                            return nil
                        }
                        '"' => {
                            if not stringify {
                                break
                            }
                            val = jsonwire::unquote_may_copy(val, flags.is_verbatim())
                            {
                                let err = u.unmarshal(val)
                                if err != nil {
                                    if uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                                        return err
                                    }
                                    return new_unmarshal_error_after(dec, t, err)
                                }
                            }
                            *tt = u.tt
                            return nil
                        }
                        '0' => {
                            if stringify {
                                break
                            }
                            {
                                let err = u.unmarshal(val)
                                if err != nil {
                                    if uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                                        return err
                                    }
                                    return new_unmarshal_error_after(dec, t, err)
                                }
                            }
                            *tt = u.tt
                            return nil
                        }
                    }
                }
                return new_unmarshal_error_after(dec, t, nil)
            }
        }
    }
    return fncs
}

struct DurationArshaler {
    td: time::Duration,
    base: uint64,
}

function (mutable a: &DurationArshaler).init_format(format: string) -> boolean {
    when format is {
        "units" => {
            a.base = 0
        }
        "sec" => {
            a.base = 1e9
        }
        "milli" => {
            a.base = 1e6
        }
        "micro" => {
            a.base = 1e3
        }
        "nano" => {
            a.base = 1e0
        }
        "iso8601" => {
            a.base = 8601
        }
        _ => {
            return false
        }
    }
    return true
}

function (a: &DurationArshaler).is_numeric() -> boolean {
    return a.base != 0 and a.base != 8601
}

function (a: &DurationArshaler).append_marshal(b: [byte]) -> ([byte], Error) {
    when a.base is {
        0 => {
            return (b.extend(a.td.string()), nil)
        }
        8601 => {
            return (append_duration_iso8601(b, a.td), nil)
        }
        _ => {
            return (append_duration_base10(b, a.td, a.base), nil)
        }
    }
}

function (mutable a: &DurationArshaler).unmarshal(b: [byte]) -> Error {
    let mutable err: Error = nil
    when a.base is {
        0 => {
            (a.td, err) = time::parse_duration(b as string)
        }
        8601 => {
            (a.td, err) = parse_duration_iso8601(b)
        }
        _ => {
            (a.td, err) = parse_duration_base10(b, a.base)
        }
    }
    return err
}

struct TimeArshaler {
    tt: time::Time,
    base: uint64,
    format: string,
    loose_rfc3339: boolean,
}

function (mutable a: &TimeArshaler).init_format(format: string) -> boolean {
    if format.length() == 0 {
        return false
    }
    a.base = math::MAX_UINT
    {
        let c = format[0]
        if not ('a' <= c and c <= 'z') and not ('A' <= c and c <= 'Z') {
            a.format = format
            return true
        }
    }
    when format is {
        "ANSIC" => {
            a.format = time::ANSIC
        }
        "UnixDate" => {
            a.format = time::UNIX_DATE
        }
        "RubyDate" => {
            a.format = time::RUBY_DATE
        }
        "RFC822" => {
            a.format = time::RFC822
        }
        "RFC822Z" => {
            a.format = time::RFC822_Z
        }
        "RFC850" => {
            a.format = time::RFC850
        }
        "RFC1123" => {
            a.format = time::RFC1123
        }
        "RFC1123Z" => {
            a.format = time::RFC1123_Z
        }
        "RFC3339" => {
            a.base = 0
            a.format = time::RFC3339
        }
        "RFC3339Nano" => {
            a.base = 0
            a.format = time::RFC3339_NANO
        }
        "Kitchen" => {
            a.format = time::KITCHEN
        }
        "Stamp" => {
            a.format = time::STAMP
        }
        "StampMilli" => {
            a.format = time::STAMP_MILLI
        }
        "StampMicro" => {
            a.format = time::STAMP_MICRO
        }
        "StampNano" => {
            a.format = time::STAMP_NANO
        }
        "DateTime" => {
            a.format = time::DATE_TIME
        }
        "DateOnly" => {
            a.format = time::DATE_ONLY
        }
        "TimeOnly" => {
            a.format = time::TIME_ONLY
        }
        "unix" => {
            a.base = 1e0
        }
        "unixmilli" => {
            a.base = 1e3
        }
        "unixmicro" => {
            a.base = 1e6
        }
        "unixnano" => {
            a.base = 1e9
        }
        _ => {
            if strings::trim_func(format, is_letter_or_digit) == "" {
                return false
            }
            a.format = format
        }
    }
    return true
}

function (a: &TimeArshaler).is_numeric() -> boolean {
    return a.base as integer > 0
}

function (a: &TimeArshaler).has_custom_format() -> boolean {
    return a.base == math::MAX_UINT
}

function (a: &TimeArshaler).append_marshal(mutable b: [byte]) -> ([byte], Error) {
    when a.base is {
        0 => {
            let format = cmp::or_else(a.format, time::RFC3339_NANO)
            let n0 = b.length()
            b = a.tt.append_format(b, format)
            {
                let b = b[n0..]
                when {
                    b["9999".length()] != '-' => {
                        return (b, errors::new("year outside of range [0,9999]"))
                    }
                    b[b.length() - 1] != 'Z' => {
                        let c = b[b.length() - "Z07:00".length()]
                        if ('0' <= c and c <= '9') or parse_dec2(b[b.length() - "07:00".length()..]) >= 24 {
                            return (b, errors::new("timezone hour outside of range [0,23]"))
                        }
                    }
                }
            }
            return (b, nil)
        }
        math::MAX_UINT => {
            return (a.tt.append_format(b, a.format), nil)
        }
        _ => {
            return (append_time_unix(b, a.tt, a.base), nil)
        }
    }
}

function (mutable a: &TimeArshaler).unmarshal(b: [byte]) -> Error {
    let mutable err: Error = nil
    when a.base is {
        0 => {
            {
                let err = a.tt.unmarshal_text(b)
                if err != nil {
                    return err
                }
            }
            let new_parse_error = function(layout: string, value: string, layout_elem: string, value_elem: string, message: string) -> Error {
                return &time::ParseError { layout: layout, value: value, layout_elem: layout_elem, value_elem: value_elem, message: message }
            }
            when {
                a.loose_rfc3339 => {
                    return nil
                }
                b["2006-01-02T".length() + 1] == ':' => {
                    return new_parse_error(time::RFC3339, b as string, "15", b["2006-01-02T".length()..][..<1] as string, "")
                }
                b["2006-01-02T15:04:05".length()] == ',' => {
                    return new_parse_error(time::RFC3339, b as string, ".", ",", "")
                }
                b[b.length() - 1] != 'Z' => {
                    when {
                        parse_dec2(b[b.length() - "07:00".length()..]) >= 24 => {
                            return new_parse_error(time::RFC3339, b as string, "Z07:00", b[b.length() - "Z07:00".length()..] as string, ": timezone hour out of range")
                        }
                        parse_dec2(b[b.length() - "00".length()..]) >= 60 => {
                            return new_parse_error(time::RFC3339, b as string, "Z07:00", b[b.length() - "Z07:00".length()..] as string, ": timezone minute out of range")
                        }
                    }
                }
            }
            return nil
        }
        math::MAX_UINT => {
            (a.tt, err) = time::parse(a.format, b as string)
            return err
        }
        _ => {
            (a.tt, err) = parse_time_unix(b, a.base)
            return err
        }
    }
}

// append_duration_base10 appends d formatted as a decimal fractional number,
// where pow10 is a power-of-10 used to scale down the number.
function append_duration_base10(mutable b: [byte], d: time::Duration, pow10: uint64) -> [byte] {
    let mutable n: uint64 = 0
    (b, n) = may_append_duration_sign(b, d)
    let (whole, frac) = bits::div64(0, n, pow10 as uint64)
    b = strconv::append_uint(b, whole, 10)
    return append_frac_base10(b, frac, pow10)
}

// parse_duration_base10 parses d from a decimal fractional number,
// where pow10 is a power-of-10 used to scale up the number.
function parse_duration_base10(b: [byte], pow10: uint64) -> (time::Duration, Error) {
    let (suffix, neg) = consume_sign(b, false)
    let (whole_bytes, frac_bytes) = bytes_cut_byte(suffix, '.', true)
    let (whole, ok_whole) = jsonwire::parse_uint(whole_bytes)
    let (frac, ok_frac) = parse_frac_base10(frac_bytes, pow10)
    let (hi, lo) = bits::mul64(whole, pow10 as uint64)
    let (sum, co) = bits::add64(lo, frac as uint64, 0)
    {
        let d = may_apply_duration_sign(sum, neg)
        when {
            (not ok_whole and whole != math::MAX_UINT64) or not ok_frac => {
                return (0, fmt::errorf("invalid duration %q: %w", b, strconv::err_syntax))
            }
            not ok_whole or hi > 0 or co > 0 or neg != (d < 0) => {
                return (0, fmt::errorf("invalid duration %q: %w", b, strconv::err_range))
            }
            _ => {
                return (d, nil)
            }
        }
    }
}

// append_duration_iso8601 appends an ISO 8601 duration with a restricted grammar,
// where leading and trailing zeroes and zero-value designators are omitted.
// It only uses hour, minute, and second designators since ISO 8601 defines
// those as being "accurate", while year, month, week, and day are "nominal".
function append_duration_iso8601(mutable b: [byte], d: time::Duration) -> [byte] {
    if d == 0 {
        return b.extend("PT0S")
    }
    let mutable n: uint64 = 0
    (b, n) = may_append_duration_sign(b, d)
    b = b.extend("PT")
    let mutable nsec: uint64 = 0
    (n, nsec) = bits::div64(0, n, 1e9)
    let mutable sec: uint64 = 0
    (n, sec) = bits::div64(0, n, 60)
    let (hour, min) = bits::div64(0, n, 60)
    if hour > 0 {
        b = strconv::append_uint(b, hour, 10).appending('H')
    }
    if min > 0 {
        b = strconv::append_uint(b, min, 10).appending('M')
    }
    if sec > 0 or nsec > 0 {
        b = append_frac_base10(strconv::append_uint(b, sec, 10), nsec, 1e9).appending('S')
    }
    return b
}

// DAYS_PER_YEAR is the exact average number of days in a year according to
// the Gregorian calendar, which has an extra day each year that is
// a multiple of 4, unless it is evenly divisible by 100 but not by 400.
// This does not take into account leap seconds, which are not deterministic.
const DAYS_PER_YEAR = 365.2425

let err_inaccurate_date_units = errors::new("inaccurate year, month, week, or day units")

// parse_duration_iso8601 parses a duration according to ISO 8601-1:2019,
// section 5.5.2.2 and 5.5.2.3 with the following restrictions or extensions:
// - A leading minus sign is permitted for negative duration according
// to ISO 8601-2:2019, section 4.4.1.9. We do not permit negative values
// for each "time scale component", which is permitted by section 4.4.1.1,
// but rarely supported by parsers.
// - A leading plus sign is permitted (and ignored).
// This is not required by ISO 8601, but not forbidden either.
// There is some precedent for this as it is supported by the principle of
// duration arithmetic as specified in ISO 8601-2-2019, section 14.1.
// Of note, the JavaScript grammar for ISO 8601 permits a leading plus sign.
// - A fractional value is only permitted for accurate units
// (i.e., hour, minute, and seconds) in the last time component,
// which is permissible by ISO 8601-1:2019, section 5.5.2.3.
// - Both periods ('.') and commas (',') are supported as the separator
// between the integer part and fraction part of a number,
// as specified in ISO 8601-1:2019, section 3.2.6.
// While ISO 8601 recommends comma as the default separator,
// most formatters use a period.
// - Leading zeros are ignored. This is not required by ISO 8601,
// but also not forbidden by the standard. Many parsers support this.
// - Lowercase designators are supported. This is not required by ISO 8601,
// but also not forbidden by the standard. Many parsers support this.
// If the nominal units of year, month, week, or day are present,
// this produces a best-effort value and also reports `err_inaccurate_date_units`.
// The accepted grammar is identical to JavaScript's Duration:
// https://tc39.es/proposal-temporal/#prod-Duration
// We follow JavaScript's grammar as JSON itself is derived from JavaScript.
// The Temporal.Duration.toJSON method is guaranteed to produce an output
// that can be parsed by this function so long as arithmetic in JavaScript
// does not use a largestUnit value higher than "hours" (which is the default).
// Even if it does, this will do a best-effort parsing with inaccurate units,
// but report `err_inaccurate_date_units`.
function parse_duration_iso8601(b: [byte]) -> (time::Duration, Error) {
    let mutable invalid: boolean = false
    let mutable overflow: boolean = false
    let mutable inaccurate: boolean = false
    let mutable saw_frac: boolean = false
    let mutable sum_nanos: uint64 = 0
    let mutable n: uint64 = 0
    let mutable co: uint64 = 0
    let cut_bytes = function(b: [byte], c0: byte, c1: byte) -> ([byte], [byte], boolean) {
        for (i, c) in b {
            if c == c0 or c == c1 {
                return (b[..<i], b[i + 1..], true)
            }
        }
        return (b, nil, false)
    }
    let may_parse_unit = function(b: [byte], des_hi: byte, des_lo: byte, unit_val: time::Duration) -> [byte] {
        let (number, suffix, mutable ok) = cut_bytes(b, des_hi, des_lo)
        if not ok or saw_frac {
            return b
        }
        let mutable whole: [byte] = nil
        let mutable frac: [byte] = nil
        (whole, frac, ok) = cut_bytes(number, '.', ',')
        if ok {
            saw_frac = true
            invalid = invalid or frac.length() == "".length() or unit_val > time::HOUR
            if unit_val == time::SECOND {
                (n, ok) = parse_padded_base10(frac, time::SECOND as uint64)
                invalid = invalid or not ok
            } else {
                let (f, err) = strconv::parse_float("0." + (frac as string), 64)
                invalid = invalid or err != nil or bytes::trim(frac[".".length()..], "0123456789").length() > 0
                n = math::round(f * (unit_val as float)) as uint64
            }
            (sum_nanos, co) = bits::add64(sum_nanos, n, 0)
            overflow = overflow or co > 0
        }
        while whole.length() > 1 and whole[0] == '0' {
            whole = whole["0".length()..]
        }
        let mutable n: uint64 = 0
        (n, ok) = jsonwire::parse_uint(whole)
        let (hi, lo) = bits::mul64(n, unit_val as uint64)
        (sum_nanos, co) = bits::add64(sum_nanos, lo, 0)
        invalid = invalid or (not ok and n != math::MAX_UINT64)
        overflow = overflow or (not ok and n == math::MAX_UINT64) or hi > 0 or co > 0
        inaccurate = inaccurate or unit_val > time::HOUR
        return suffix
    }
    let (mutable suffix, neg) = consume_sign(b, true)
    let mutable prefix: [byte] = nil
    let mutable ok_p: boolean = false
    (prefix, suffix, ok_p) = cut_bytes(suffix, 'P', 'p')
    let (mutable dur_date, mutable dur_time, ok_t) = cut_bytes(suffix, 'T', 't')
    invalid = invalid or prefix.length() > 0 or not ok_p or (ok_t and dur_time.length() == 0) or dur_date.length() + dur_time.length() == 0
    if dur_date.length() > 0 {
        dur_date = may_parse_unit(dur_date, 'Y', 'y', (DAYS_PER_YEAR * 24 * 60 * 60 * 1e9) as time::Duration)
        dur_date = may_parse_unit(dur_date, 'M', 'm', (DAYS_PER_YEAR / 12 * 24 * 60 * 60 * 1e9) as time::Duration)
        dur_date = may_parse_unit(dur_date, 'W', 'w', (7 * 24 * 60 * 60 * 1e9) as time::Duration)
        dur_date = may_parse_unit(dur_date, 'D', 'd', (24 * 60 * 60 * 1e9) as time::Duration)
        invalid = invalid or dur_date.length() > 0
    }
    if dur_time.length() > 0 {
        dur_time = may_parse_unit(dur_time, 'H', 'h', (60 * 60 * 1e9) as time::Duration)
        dur_time = may_parse_unit(dur_time, 'M', 'm', (60 * 1e9) as time::Duration)
        dur_time = may_parse_unit(dur_time, 'S', 's', 1e9 as time::Duration)
        invalid = invalid or dur_time.length() > 0
    }
    let d = may_apply_duration_sign(sum_nanos, neg)
    overflow = overflow or (neg != (d < 0) and d != 0)
    when {
        invalid => {
            return (0, fmt::errorf("invalid ISO 8601 duration %q: %w", b, strconv::err_syntax))
        }
        overflow => {
            return (0, fmt::errorf("invalid ISO 8601 duration %q: %w", b, strconv::err_range))
        }
        inaccurate => {
            return (d, fmt::errorf("invalid ISO 8601 duration %q: %w", b, err_inaccurate_date_units))
        }
        _ => {
            return (d, nil)
        }
    }
}

// may_append_duration_sign appends a negative sign if n is negative.
function may_append_duration_sign(mutable b: [byte], mutable d: time::Duration) -> ([byte], uint64) {
    if d < 0 {
        b = b.appending('-')
        d *= -1
    }
    return (b, d as uint64)
}

// may_apply_duration_sign inverts n if neg is specified.
function may_apply_duration_sign(n: uint64, neg: boolean) -> time::Duration {
    if neg {
        return -1 * (n as time::Duration)
    } else {
        return +1 * (n as time::Duration)
    }
}

// append_time_unix appends t formatted as a decimal fractional number,
// where pow10 is a power-of-10 used to scale up the number.
function append_time_unix(mutable b: [byte], t: time::Time, pow10: uint64) -> [byte] {
    let mutable sec = t.unix()
    let mutable nsec = t.nanosecond() as int64
    if sec < 0 {
        b = b.appending('-')
        (sec, nsec) = negate_sec_nano(sec, nsec)
    }
    when {
        pow10 == 1e0 => {
            b = strconv::append_uint(b, sec as uint64, 10)
            return append_frac_base10(b, nsec as uint64, 1e9)
        }
        sec as uint64 < 1e9 => {
            b = strconv::append_uint(b, (sec as uint64) * (pow10 as uint64) + (((nsec as uint64) / (1e9 / pow10)) as uint64), 10)
            return append_frac_base10(b, (nsec as uint64) * pow10 % 1e9, 1e9)
        }
        _ => {
            b = strconv::append_uint(b, sec as uint64, 10)
            b = append_padded_base10(b, (nsec as uint64) / (1e9 / pow10), pow10)
            return append_frac_base10(b, (nsec as uint64) * pow10 % 1e9, 1e9)
        }
    }
}

// parse_time_unix parses t formatted as a decimal fractional number,
// where pow10 is a power-of-10 used to scale down the number.
function parse_time_unix(b: [byte], pow10: uint64) -> (time::Time, Error) {
    let (suffix, neg) = consume_sign(b, false)
    let (whole_bytes, frac_bytes) = bytes_cut_byte(suffix, '.', true)
    let (mutable whole, mutable ok_whole) = jsonwire::parse_uint(whole_bytes)
    let (frac, ok_frac) = parse_frac_base10(frac_bytes, 1e9 / pow10)
    let mutable sec: int64 = 0
    let mutable nsec: int64 = 0
    when {
        pow10 == 1e0 => {
            sec = whole as int64
            nsec = frac as int64
        }
        ok_whole => {
            sec = (whole / pow10) as int64
            nsec = (whole % pow10 * 1e9 / pow10 + frac) as int64
        }
        not ok_whole and whole == math::MAX_UINT64 => {
            let width = math::log10(pow10 as float) as integer
            (whole, ok_whole) = jsonwire::parse_uint(whole_bytes[..<whole_bytes.length() - width])
            let (mid, _) = parse_padded_base10(whole_bytes[whole_bytes.length() - width..], pow10)
            sec = whole as int64
            nsec = (mid * 1e9 / pow10 + frac) as int64
        }
    }
    if neg {
        (sec, nsec) = negate_sec_nano(sec, nsec)
    }
    {
        let t = time::unix(sec, nsec).utc()
        when {
            (not ok_whole and whole != math::MAX_UINT64) or not ok_frac => {
                return (time::Time {}, fmt::errorf("invalid time %q: %w", b, strconv::err_syntax))
            }
            not ok_whole or neg != (t.unix() < 0) => {
                return (time::Time {}, fmt::errorf("invalid time %q: %w", b, strconv::err_range))
            }
            _ => {
                return (t, nil)
            }
        }
    }
}

// negate_sec_nano negates a Unix timestamp, where nsec must be within [0, 1e9).
function negate_sec_nano(mutable sec: int64, mutable nsec: int64) -> (int64, int64) {
    sec = ~sec
    nsec = -nsec + 1e9
    sec += (nsec / 1e9) as int64
    nsec %= 1e9
    return (sec, nsec)
}

// append_frac_base10 appends the fraction of n/max10,
// where max10 is a power-of-10 that is larger than n.
function append_frac_base10(b: [byte], n: uint64, max10: uint64) -> [byte] {
    if n == 0 {
        return b
    }
    return bytes::trim_right(append_padded_base10(b.appending('.'), n, max10), "0")
}

// parse_frac_base10 parses the fraction of n/max10,
// where max10 is a power-of-10 that is larger than n.
function parse_frac_base10(b: [byte], max10: uint64) -> (uint64, boolean) {
    when {
        b.length() == 0 => {
            return (0, true)
        }
        b.length() < ".0".length() or b[0] != '.' => {
            return (0, false)
        }
    }
    return parse_padded_base10(b[".".length()..], max10)
}

// append_padded_base10 appends a zero-padded encoding of n,
// where max10 is a power-of-10 that is larger than n.
function append_padded_base10(mutable b: [byte], n: uint64, max10: uint64) -> [byte] {
    if n < max10 / 10 {
        let i = b.length()
        b = strconv::append_uint(b, n + max10 / 10, 10)
        b[i] -= 1
        return b
    }
    return strconv::append_uint(b, n, 10)
}

// parse_padded_base10 parses b as the zero-padded encoding of n,
// where max10 is a power-of-10 that is larger than n.
// Truncated suffix is treated as implicit zeros.
// Extended suffix is ignored, but verified to contain only digits.
function parse_padded_base10(mutable b: [byte], max10: uint64) -> (uint64, boolean) {
    let mutable n: uint64 = 0
    let mutable pow10 = 1 as uint64
    while pow10 < max10 {
        n *= 10
        if b.length() > 0 {
            if b[0] < '0' or '9' < b[0] {
                return (n, false)
            }
            n += (b[0] - '0') as uint64
            b = b[1..]
        }
        pow10 *= 10
    }
    if b.length() > 0 and bytes::trim_right(b, "0123456789").length() > 0 {
        return (n, false)
    }
    return (n, true)
}

// consume_sign consumes an optional leading negative or positive sign.
function consume_sign(b: [byte], allow_plus: boolean) -> ([byte], boolean) {
    if b.length() > 0 {
        if b[0] == '-' {
            return (b["-".length()..], true)
        } else if b[0] == '+' and allow_plus {
            return (b["+".length()..], false)
        }
    }
    return (b, false)
}

// bytes_cut_byte is similar to bytes.Cut(b, [byte]{c}),
// except c may optionally be included as part of the suffix.
function bytes_cut_byte(b: [byte], c: byte, include: boolean) -> ([byte], [byte]) {
    {
        let i = bytes::index_byte(b, c)
        if i >= 0 {
            if include {
                return (b[..<i], b[i..])
            }
            return (b[..<i], b[i + 1..])
        }
    }
    return (b, nil)
}

// parse_dec2 parses b as an unsigned, base-10, 2-digit number.
// The result is undefined if digits are not base-10.
function parse_dec2(b: [byte]) -> byte {
    if b.length() < 2 {
        return 0
    }
    return 10 * (b[0] - '0') + b[1] - '0'
}
