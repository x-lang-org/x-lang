// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/profile/encode.go
module profile

import errors
import fmt
import sort

function (p: &Profile).decoder() -> [Decoder] {
    return profile_decoder
}

// Profile.pre_encode populates the unexported fields to be used by encode
// (with suffix X) from the corresponding exported fields. The
// exported fields are cleared up to facilitate testing.
function (mutable p: &Profile).pre_encode() {
    let strings = ({string: integer})::new()
    add_string(strings, "")
    for st in p.sample_type {
        st.type_x = add_string(strings, st.type)
        st.unit_x = add_string(strings, st.unit)
    }
    for s in p.sample {
        s.label_x = nil
        let mutable keys: [string] = nil
        for k in s.label.keys() {
            keys = keys.appending(k)
        }
        sort::strings(keys)
        for k in keys {
            let vs = s.label[k]
            for v in vs {
                s.label_x = s.label_x.appending(Label { key_x: add_string(strings, k), str_x: add_string(strings, v) })
            }
        }
        let mutable num_keys: [string] = nil
        for k in s.num_label.keys() {
            num_keys = num_keys.appending(k)
        }
        sort::strings(num_keys)
        for k in num_keys {
            let vs = s.num_label[k]
            for v in vs {
                s.label_x = s.label_x.appending(Label { key_x: add_string(strings, k), num_x: v })
            }
        }
        s.location_idx = nil
        for l in s.location {
            s.location_idx = s.location_idx.appending(l.id)
        }
    }
    for m in p.mapping {
        m.file_x = add_string(strings, m.file)
        m.build_idx = add_string(strings, m.build_id)
    }
    for l in p.location {
        for (i, ln) in l.line {
            if ln.function != nil {
                l.line[i].function_idx = ln.function.id
            } else {
                l.line[i].function_idx = 0
            }
        }
        if l.mapping != nil {
            l.mapping_idx = l.mapping.id
        } else {
            l.mapping_idx = 0
        }
    }
    for f in p.function {
        f.name_x = add_string(strings, f.name)
        f.system_name_x = add_string(strings, f.system_name)
        f.filename_x = add_string(strings, f.filename)
    }
    p.drop_frames_x = add_string(strings, p.drop_frames)
    p.keep_frames_x = add_string(strings, p.keep_frames)
    {
        let mutable pt = p.period_type
        if pt != nil {
            pt.type_x = add_string(strings, pt.type)
            pt.unit_x = add_string(strings, pt.unit)
        }
    }
    p.string_table = ([string])::with_length(strings.length())
    for (s, i) in strings {
        p.string_table[i] = s
    }
}

function (p: &Profile).encode(b: &Buffer) {
    for x in p.sample_type {
        encode_message(b, 1, x)
    }
    for x in p.sample {
        encode_message(b, 2, x)
    }
    for x in p.mapping {
        encode_message(b, 3, x)
    }
    for x in p.location {
        encode_message(b, 4, x)
    }
    for x in p.function {
        encode_message(b, 5, x)
    }
    encode_strings(b, 6, p.string_table)
    encode_int64_opt(b, 7, p.drop_frames_x)
    encode_int64_opt(b, 8, p.keep_frames_x)
    encode_int64_opt(b, 9, p.time_nanos)
    encode_int64_opt(b, 10, p.duration_nanos)
    {
        let pt = p.period_type
        if pt != nil and (pt.type_x != 0 or pt.unit_x != 0) {
            encode_message(b, 11, p.period_type)
        }
    }
    encode_int64_opt(b, 12, p.period)
}

let profile_decoder: [Decoder] = [nil, function(b: &Buffer, m: Message) -> Error {
    let x = &ValueType {}
    let mutable pp = assert_as<&Profile>(m)
    pp.sample_type = pp.sample_type.appending(x)
    return decode_message(b, x)
}, function(b: &Buffer, m: Message) -> Error {
    let x = &Sample {}
    let mutable pp = assert_as<&Profile>(m)
    pp.sample = pp.sample.appending(x)
    return decode_message(b, x)
}, function(b: &Buffer, m: Message) -> Error {
    let x = &Mapping {}
    let mutable pp = assert_as<&Profile>(m)
    pp.mapping = pp.mapping.appending(x)
    return decode_message(b, x)
}, function(b: &Buffer, m: Message) -> Error {
    let x = &Location {}
    let mutable pp = assert_as<&Profile>(m)
    pp.location = pp.location.appending(x)
    return decode_message(b, x)
}, function(b: &Buffer, m: Message) -> Error {
    let x = &Function {}
    let mutable pp = assert_as<&Profile>(m)
    pp.function = pp.function.appending(x)
    return decode_message(b, x)
}, function(b: &Buffer, m: Message) -> Error {
    let err = decode_strings(b, &(assert_as<&Profile>(m)).string_table)
    if err != nil {
        return err
    }
    if (assert_as<&Profile>(m)).string_table[0] != "" {
        return errors::new("string_table[0] must be ''")
    }
    return nil
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Profile>(m)).drop_frames_x)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Profile>(m)).keep_frames_x)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Profile>(m)).time_nanos)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Profile>(m)).duration_nanos)
}, function(b: &Buffer, m: Message) -> Error {
    let x = &ValueType {}
    let mutable pp = assert_as<&Profile>(m)
    pp.period_type = x
    return decode_message(b, x)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Profile>(m)).period)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64s(b, &(assert_as<&Profile>(m)).comment_x)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Profile>(m)).default_sample_type_x)
}]

// Profile.post_decode takes the unexported fields populated by decode (with
// suffix X) and populates the corresponding exported fields.
// The unexported fields are cleared up to facilitate testing.
function (mutable p: &Profile).post_decode() -> Error {
    let mutable err: Error = nil
    let mutable mappings = ({uint64: &Mapping})::new()
    for m in p.mapping {
        (m.file, err) = get_string(p.string_table, &m.file_x, err)
        (m.build_id, err) = get_string(p.string_table, &m.build_idx, err)
        mappings[m.id] = m
    }
    let mutable functions = ({uint64: &Function})::new()
    for f in p.function {
        (f.name, err) = get_string(p.string_table, &f.name_x, err)
        (f.system_name, err) = get_string(p.string_table, &f.system_name_x, err)
        (f.filename, err) = get_string(p.string_table, &f.filename_x, err)
        functions[f.id] = f
    }
    let mutable locations = ({uint64: &Location})::new()
    for l in p.location {
        l.mapping = mappings[l.mapping_idx]
        l.mapping_idx = 0
        for (i, ln) in l.line {
            {
                let id = ln.function_idx
                if id != 0 {
                    l.line[i].function = functions[id]
                    if l.line[i].function == nil {
                        return fmt::errorf("function ID %d not found", id)
                    }
                    l.line[i].function_idx = 0
                }
            }
        }
        locations[l.id] = l
    }
    for st in p.sample_type {
        (st.type, err) = get_string(p.string_table, &st.type_x, err)
        (st.unit, err) = get_string(p.string_table, &st.unit_x, err)
    }
    for s in p.sample {
        let mutable labels = ({string: [string]})::new()
        let mutable num_labels = ({string: [int64]})::new()
        for l in s.label_x {
            let mutable key: string = ""
            let mutable value: string = ""
            (key, err) = get_string(p.string_table, &l.key_x, err)
            if l.str_x != 0 {
                (value, err) = get_string(p.string_table, &l.str_x, err)
                labels[key] = labels[key].appending(value)
            } else {
                num_labels[key] = num_labels[key].appending(l.num_x)
            }
        }
        if labels.length() > 0 {
            s.label = labels
        }
        if num_labels.length() > 0 {
            s.num_label = num_labels
        }
        s.location = nil
        for lid in s.location_idx {
            s.location = s.location.appending(locations[lid])
        }
        s.location_idx = nil
    }
    (p.drop_frames, err) = get_string(p.string_table, &p.drop_frames_x, err)
    (p.keep_frames, err) = get_string(p.string_table, &p.keep_frames_x, err)
    {
        let pt = p.period_type
        if pt == nil {
            p.period_type = &ValueType {}
        }
    }
    {
        let mutable pt = p.period_type
        if pt != nil {
            (pt.type, err) = get_string(p.string_table, &pt.type_x, err)
            (pt.unit, err) = get_string(p.string_table, &pt.unit_x, err)
        }
    }
    for i in p.comment_x {
        let mutable c: string = ""
        (c, err) = get_string(p.string_table, &i, err)
        p.comments = p.comments.appending(c)
    }
    p.comment_x = nil
    (p.default_sample_type, err) = get_string(p.string_table, &p.default_sample_type_x, err)
    p.string_table = nil
    return err
}

function (p: &ValueType).decoder() -> [Decoder] {
    return value_type_decoder
}

function (p: &ValueType).encode(b: &Buffer) {
    encode_int64_opt(b, 1, p.type_x)
    encode_int64_opt(b, 2, p.unit_x)
}

let value_type_decoder: [Decoder] = [nil, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&ValueType>(m)).type_x)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&ValueType>(m)).unit_x)
}]

function (p: &Sample).decoder() -> [Decoder] {
    return sample_decoder
}

function (p: &Sample).encode(b: &Buffer) {
    encode_uint64s(b, 1, p.location_idx)
    for x in p.value {
        encode_int64(b, 2, x)
    }
    for x in p.label_x {
        encode_message(b, 3, x)
    }
}

let sample_decoder: [Decoder] = [nil, function(b: &Buffer, m: Message) -> Error {
    return decode_uint64s(b, &(assert_as<&Sample>(m)).location_idx)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64s(b, &(assert_as<&Sample>(m)).value)
}, function(b: &Buffer, m: Message) -> Error {
    let mutable s = assert_as<&Sample>(m)
    let n = s.label_x.length()
    s.label_x = s.label_x.appending(Label {})
    return decode_message(b, &s.label_x[n])
}]

function (p: Label).decoder() -> [Decoder] {
    return label_decoder
}

function (p: Label).encode(b: &Buffer) {
    encode_int64_opt(b, 1, p.key_x)
    encode_int64_opt(b, 2, p.str_x)
    encode_int64_opt(b, 3, p.num_x)
}

let label_decoder: [Decoder] = [nil, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Label>(m)).key_x)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Label>(m)).str_x)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Label>(m)).num_x)
}]

function (p: &Mapping).decoder() -> [Decoder] {
    return mapping_decoder
}

function (p: &Mapping).encode(b: &Buffer) {
    encode_uint64_opt(b, 1, p.id)
    encode_uint64_opt(b, 2, p.start)
    encode_uint64_opt(b, 3, p.limit)
    encode_uint64_opt(b, 4, p.offset)
    encode_int64_opt(b, 5, p.file_x)
    encode_int64_opt(b, 6, p.build_idx)
    encode_bool_opt(b, 7, p.has_functions)
    encode_bool_opt(b, 8, p.has_filenames)
    encode_bool_opt(b, 9, p.has_line_numbers)
    encode_bool_opt(b, 10, p.has_inline_frames)
}

let mapping_decoder: [Decoder] = [nil, function(b: &Buffer, m: Message) -> Error {
    return decode_uint64(b, &(assert_as<&Mapping>(m)).id)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_uint64(b, &(assert_as<&Mapping>(m)).start)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_uint64(b, &(assert_as<&Mapping>(m)).limit)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_uint64(b, &(assert_as<&Mapping>(m)).offset)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Mapping>(m)).file_x)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Mapping>(m)).build_idx)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_bool(b, &(assert_as<&Mapping>(m)).has_functions)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_bool(b, &(assert_as<&Mapping>(m)).has_filenames)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_bool(b, &(assert_as<&Mapping>(m)).has_line_numbers)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_bool(b, &(assert_as<&Mapping>(m)).has_inline_frames)
}]

function (p: &Location).decoder() -> [Decoder] {
    return location_decoder
}

function (mutable p: &Location).encode(b: &Buffer) {
    encode_uint64_opt(b, 1, p.id)
    encode_uint64_opt(b, 2, p.mapping_idx)
    encode_uint64_opt(b, 3, p.address)
    for i in 0..<p.line.length() {
        encode_message(b, 4, &p.line[i])
    }
}

let location_decoder: [Decoder] = [nil, function(b: &Buffer, m: Message) -> Error {
    return decode_uint64(b, &(assert_as<&Location>(m)).id)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_uint64(b, &(assert_as<&Location>(m)).mapping_idx)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_uint64(b, &(assert_as<&Location>(m)).address)
}, function(b: &Buffer, m: Message) -> Error {
    let mutable pp = assert_as<&Location>(m)
    let n = pp.line.length()
    pp.line = pp.line.appending(Line {})
    return decode_message(b, &pp.line[n])
}]

function (p: &Line).decoder() -> [Decoder] {
    return line_decoder
}

function (p: &Line).encode(b: &Buffer) {
    encode_uint64_opt(b, 1, p.function_idx)
    encode_int64_opt(b, 2, p.line)
}

let line_decoder: [Decoder] = [nil, function(b: &Buffer, m: Message) -> Error {
    return decode_uint64(b, &(assert_as<&Line>(m)).function_idx)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Line>(m)).line)
}]

function (p: &Function).decoder() -> [Decoder] {
    return function_decoder
}

function (p: &Function).encode(b: &Buffer) {
    encode_uint64_opt(b, 1, p.id)
    encode_int64_opt(b, 2, p.name_x)
    encode_int64_opt(b, 3, p.system_name_x)
    encode_int64_opt(b, 4, p.filename_x)
    encode_int64_opt(b, 5, p.start_line)
}

let function_decoder: [Decoder] = [nil, function(b: &Buffer, m: Message) -> Error {
    return decode_uint64(b, &(assert_as<&Function>(m)).id)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Function>(m)).name_x)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Function>(m)).system_name_x)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Function>(m)).filename_x)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Function>(m)).start_line)
}]

function add_string(mutable strings: {string: integer}, s: string) -> int64 {
    let (mutable i, ok) = strings[s]
    if not ok {
        i = strings.length()
        strings[s] = i
    }
    return i as int64
}

function get_string(strings: [string], mutable strng: &int64, err: Error) -> (string, Error) {
    if err != nil {
        return ("", err)
    }
    let s = (*strng) as integer
    if s < 0 or s >= strings.length() {
        return ("", err_malformed)
    }
    *strng = 0
    return (strings[s], nil)
}
