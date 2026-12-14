// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/mediatype.go
module mime

import errors
import fmt
import internal.mediatype as parsemediatype
import maps
import slices
import strings

// format_media_type serializes mediatype t and the parameters
// param as a media type conforming to RFC 2045 and RFC 2616.
// The type and parameter names are written in lower-case.
// When any of the arguments result in a standard violation then
// FormatMediaType returns the empty string.
export function format_media_type(t: string, param: {string: string}) -> string {
    let mutable b = strings::Builder {}
    {
        let (major, sub, ok) = strings::cut(t, "/")
        if not ok {
            if not is_token(t) {
                return ""
            }
            b.write_string(strings::to_lower(t))
        } else {
            if not is_token(major) or not is_token(sub) {
                return ""
            }
            b.write_string(strings::to_lower(major))
            b.write_byte('/')
            b.write_string(strings::to_lower(sub))
        }
    }
    for attribute in slices::sorted(maps::keys(param)) {
        let value = param[attribute]
        b.write_byte(';')
        b.write_byte(' ')
        if not is_token(attribute) {
            return ""
        }
        b.write_string(strings::to_lower(attribute))
        let need_enc = needs_encoding(value)
        if need_enc {
            b.write_byte('*')
        }
        b.write_byte('=')
        if need_enc {
            b.write_string("utf-8''")
            let mutable offset = 0
            {
                let mutable index = 0
                while index < value.length() {
                    let ch = value[index]
                    if ch <= ' ' or ch >= 0x7F or ch == '*' or ch == '\'' or ch == '%' or is_t_special(ch) {
                        b.write_string(value[offset..<index])
                        offset = index + 1
                        b.write_byte('%')
                        b.write_byte(UPPERHEX[ch >> 4])
                        b.write_byte(UPPERHEX[ch & 0x0F])
                    }
                    index += 1
                }
            }
            b.write_string(value[offset..])
            continue
        }
        if is_token(value) {
            b.write_string(value)
            continue
        }
        b.write_byte('"')
        let mutable offset = 0
        {
            let mutable index = 0
            while index < value.length() {
                let character_val = value[index]
                if character_val == '"' or character_val == '\\' {
                    b.write_string(value[offset..<index])
                    offset = index
                    b.write_byte('\\')
                }
                index += 1
            }
        }
        b.write_string(value[offset..])
        b.write_byte('"')
    }
    return b.string()
}

// err_invalid_media_parameter is returned by `parse_media_type` if
// the media type value was found but there was an error parsing
// the optional parameters
export let err_invalid_media_parameter = parsemediatype::err_invalid_media_parameter

// parse_media_type parses a media type value and any optional
// parameters, per RFC 1521.  Media types are the values in
// Content-Type and Content-Disposition headers (RFC 2183).
// On success, ParseMediaType returns the media type converted
// to lowercase and trimmed of white space and a non-nil map.
// If there is an error parsing the optional parameter,
// the media type will be returned along with the error
// `err_invalid_media_parameter`.
// The returned map, params, maps from the lowercase
// attribute to the attribute value with its case preserved.
export function parse_media_type(mutable v: string) -> (string, {string: string}, Error) {
    let mutable mediatype: string = ""
    let mutable params: {string: string} = nil
    let mutable err: Error = nil
    (mediatype, v, err) = parsemediatype::parse(v)
    if err != nil {
        return ("", nil, err)
    }
    params = ({string: string})::new()
    let mutable continuation: {string: {string: string}} = nil
    while v != "" {
        let mutable key: string = ""
        let mutable value: string = ""
        let mutable rest: string = ""
        (key, value, rest, err) = parsemediatype::next_param(v)
        if err != nil {
            return (mediatype, nil, err)
        }
        if key == "" {
            break
        }
        let mutable pmap = params
        {
            let (base_name, _, mutable ok) = strings::cut(key, "*")
            if ok {
                if continuation == nil {
                    continuation = ({string: {string: string}})::new()
                }
                {
                    (pmap, ok) = continuation[base_name]
                    if not ok {
                        continuation[base_name] = ({string: string})::new()
                        pmap = continuation[base_name]
                    }
                }
            }
        }
        {
            let (v, exists) = pmap[key]
            if exists and v != value {
                return ("", nil, err_duplicate_param_name)
            }
        }
        pmap[key] = value
        v = rest
    }
    let mutable buf = strings::Builder {}
    for (key, piece_map) in continuation {
        let single_part_key = key + "*"
        {
            let (v, ok) = piece_map[single_part_key]
            if ok {
                {
                    let (decv, ok) = parsemediatype::decode_ext_value(v)
                    if ok {
                        params[key] = decv
                    }
                }
                continue
            }
        }
        buf.reset()
        let mutable valid = false
        {
            let mutable n = 0
            loop {
                let simple_part = fmt::sprintf("%s*%d", key, n)
                {
                    let (v, ok) = piece_map[simple_part]
                    if ok {
                        valid = true
                        buf.write_string(v)
                        n += 1
                        continue
                    }
                }
                let encoded_part = simple_part + "*"
                let (v, ok) = piece_map[encoded_part]
                if not ok {
                    break
                }
                valid = true
                if n == 0 {
                    {
                        let (decv, ok) = parsemediatype::decode_ext_value(v)
                        if ok {
                            buf.write_string(decv)
                        }
                    }
                } else {
                    let (decv, _) = parsemediatype::percent_hex_unescape(v)
                    buf.write_string(decv)
                }
                n += 1
            }
        }
        if valid {
            params[key] = buf.string()
        }
    }
    return (mediatype, params, err)
}

let err_duplicate_param_name = errors::new("mime: duplicate parameter name")
