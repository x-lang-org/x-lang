// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/asn1/common.go
module asn1

import reflect
import strconv
import strings

export const TAG_BOOLEAN = 1

export const TAG_INTEGER = 2

export const TAG_BIT_STRING = 3

export const TAG_OCTET_STRING = 4

export const TAG_NULL = 5

export const TAG_OID = 6

export const TAG_ENUM = 10

export const TAG_UTF8_STRING = 12

export const TAG_SEQUENCE = 16

export const TAG_SET = 17

export const TAG_NUMERIC_STRING = 18

export const TAG_PRINTABLE_STRING = 19

export const TAG_T61_STRING = 20

export const TAG_IA5_STRING = 22

export const TAG_UTC_TIME = 23

export const TAG_GENERALIZED_TIME = 24

export const TAG_GENERAL_STRING = 27

export const TAG_BMP_STRING = 30

export const CLASS_UNIVERSAL = 0

export const CLASS_APPLICATION = 1

export const CLASS_CONTEXT_SPECIFIC = 2

export const CLASS_PRIVATE = 3

struct TagAndLength {
    class: integer,
    tag: integer,
    length: integer,
    is_compound: boolean,
}

// FieldParameters is the parsed representation of tag string from a structure field.
struct FieldParameters {
    optional: boolean,
    explicit: boolean,
    application: boolean,
    private: boolean,
    default_value: &int64,
    tag: &integer,
    string_type: integer,
    time_type: integer,
    set: boolean,
    omit_empty: boolean,
}

// Given a tag string with the format specified in the package comment,
// parseFieldParameters will parse it into a fieldParameters structure,
// ignoring unknown parts of the string.
function parse_field_parameters(mutable str: string) -> FieldParameters {
    let mutable ret = FieldParameters {}
    let mutable part: string = ""
    while str.length() > 0 {
        (part, str, _) = strings::cut(str, ",")
        when {
            part == "optional" => {
                ret.optional = true
            }
            part == "explicit" => {
                ret.explicit = true
                if ret.tag == nil {
                    ret.tag = &integer::zero()
                }
            }
            part == "generalized" => {
                ret.time_type = TAG_GENERALIZED_TIME
            }
            part == "utc" => {
                ret.time_type = TAG_UTC_TIME
            }
            part == "ia5" => {
                ret.string_type = TAG_IA5_STRING
            }
            part == "printable" => {
                ret.string_type = TAG_PRINTABLE_STRING
            }
            part == "numeric" => {
                ret.string_type = TAG_NUMERIC_STRING
            }
            part == "utf8" => {
                ret.string_type = TAG_UTF8_STRING
            }
            strings::has_prefix(part, "default:") => {
                let (i, err) = strconv::parse_int(part[8..], 10, 64)
                if err == nil {
                    ret.default_value = &int64::zero()
                    *ret.default_value = i
                }
            }
            strings::has_prefix(part, "tag:") => {
                let (i, err) = strconv::atoi(part[4..])
                if err == nil {
                    ret.tag = &integer::zero()
                    *ret.tag = i
                }
            }
            part == "set" => {
                ret.set = true
            }
            part == "application" => {
                ret.application = true
                if ret.tag == nil {
                    ret.tag = &integer::zero()
                }
            }
            part == "private" => {
                ret.private = true
                if ret.tag == nil {
                    ret.tag = &integer::zero()
                }
            }
            part == "omitempty" => {
                ret.omit_empty = true
            }
        }
    }
    return ret
}

// Given a reflected Go type, getUniversalType returns the default tag number
// and expected compound flag.
function get_universal_type(t: reflect::Type) -> (boolean, integer, boolean, boolean) {
    when t is {
        raw_value_type => {
            return (true, -1, false, true)
        }
        object_identifier_type => {
            return (false, TAG_OID, false, true)
        }
        bit_string_type => {
            return (false, TAG_BIT_STRING, false, true)
        }
        time_type => {
            return (false, TAG_UTC_TIME, false, true)
        }
        enumerated_type => {
            return (false, TAG_ENUM, false, true)
        }
        big_int_type => {
            return (false, TAG_INTEGER, false, true)
        }
    }
    when t.kind() is {
        reflect::BOOL => {
            return (false, TAG_BOOLEAN, false, true)
        }
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return (false, TAG_INTEGER, false, true)
        }
        reflect::STRUCT => {
            return (false, TAG_SEQUENCE, true, true)
        }
        reflect::SLICE => {
            if t.elem().kind() == reflect::UINT8 {
                return (false, TAG_OCTET_STRING, false, true)
            }
            if strings::has_suffix(t.name(), "SET") {
                return (false, TAG_SET, true, true)
            }
            return (false, TAG_SEQUENCE, true, true)
        }
        reflect::STRING => {
            return (false, TAG_PRINTABLE_STRING, false, true)
        }
    }
    return (false, 0, false, false)
}
