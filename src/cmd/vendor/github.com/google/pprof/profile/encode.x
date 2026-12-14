// Copyright 2014 Google Inc. All Rights Reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/profile/encode.go
module profile

import errors
import sort
import strings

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
            let key_x = add_string(strings, k)
            let vs = s.num_label[k]
            let units = s.num_unit[k]
            for (i, v) in vs {
                let mutable unit_x: int64 = 0
                if units.length() != 0 {
                    unit_x = add_string(strings, units[i])
                }
                s.label_x = s.label_x.appending(Label { key_x: key_x, num_x: v, unit_x: unit_x })
            }
        }
        s.location_idx = ([uint64])::with_length(s.location.length())
        for (i, loc) in s.location {
            s.location_idx[i] = loc.id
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
    p.comment_x = nil
    for c in p.comments {
        p.comment_x = p.comment_x.appending(add_string(strings, c))
    }
    p.default_sample_type_x = add_string(strings, p.default_sample_type)
    p.doc_urlx = add_string(strings, p.doc_url)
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
    encode_int64s(b, 13, p.comment_x)
    encode_int64(b, 14, p.default_sample_type_x)
    encode_int64_opt(b, 15, p.doc_urlx)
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
}, function(mutable b: &Buffer, m: Message) -> Error {
    let mutable x = &Location {}
    x.line = b.tmp_lines[..<0]
    let mutable pp = assert_as<&Profile>(m)
    pp.location = pp.location.appending(x)
    let err = decode_message(b, x)
    b.tmp_lines = x.line[..<0]
    x.line = (nil as [Line]).extend(x.line)
    return err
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
    if (assert_as<&Profile>(m)).time_nanos != 0 {
        return err_concat_profile
    }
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
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Profile>(m)).doc_urlx)
}]

// Profile.post_decode takes the unexported fields populated by decode (with
// suffix X) and populates the corresponding exported fields.
// The unexported fields are cleared up to facilitate testing.
function (mutable p: &Profile).post_decode() -> Error {
    let mutable err: Error = nil
    let mutable mappings = ({uint64: &Mapping})::with_capacity(p.mapping.length())
    let mutable mapping_ids = ([&Mapping])::with_length(p.mapping.length() + 1)
    for m in p.mapping {
        (m.file, err) = get_string(p.string_table, &m.file_x, err)
        (m.build_id, err) = get_string(p.string_table, &m.build_idx, err)
        if m.id < mapping_ids.length() as uint64 {
            mapping_ids[m.id] = m
        } else {
            mappings[m.id] = m
        }
        // If this a main linux kernel mapping with a relocation symbol suffix
        // ("[kernel.kallsyms]_text"), extract said suffix.
        // It is fairly hacky to handle at this level, but the alternatives appear even worse.
        const PREFIX = "[kernel.kallsyms]"
        if strings::has_prefix(m.file, PREFIX) {
            m.kernel_relocation_symbol = m.file[PREFIX.length()..]
        }
    }
    let mutable functions = ({uint64: &Function})::with_capacity(p.function.length())
    let mutable function_ids = ([&Function])::with_length(p.function.length() + 1)
    for f in p.function {
        (f.name, err) = get_string(p.string_table, &f.name_x, err)
        (f.system_name, err) = get_string(p.string_table, &f.system_name_x, err)
        (f.filename, err) = get_string(p.string_table, &f.filename_x, err)
        if f.id < function_ids.length() as uint64 {
            function_ids[f.id] = f
        } else {
            functions[f.id] = f
        }
    }
    let mutable locations = ({uint64: &Location})::with_capacity(p.location.length())
    let mutable location_ids = ([&Location])::with_length(p.location.length() + 1)
    for l in p.location {
        {
            let id = l.mapping_idx
            if id < mapping_ids.length() as uint64 {
                l.mapping = mapping_ids[id]
            } else {
                l.mapping = mappings[id]
            }
        }
        l.mapping_idx = 0
        for (i, ln) in l.line {
            {
                let id = ln.function_idx
                if id != 0 {
                    l.line[i].function_idx = 0
                    if id < function_ids.length() as uint64 {
                        l.line[i].function = function_ids[id]
                    } else {
                        l.line[i].function = functions[id]
                    }
                }
            }
        }
        if l.id < location_ids.length() as uint64 {
            location_ids[l.id] = l
        } else {
            locations[l.id] = l
        }
    }
    for st in p.sample_type {
        (st.type, err) = get_string(p.string_table, &st.type_x, err)
        (st.unit, err) = get_string(p.string_table, &st.unit_x, err)
    }
    let mutable num_locations = 0
    for s in p.sample {
        num_locations += s.location_idx.length()
    }
    let mutable loc_buffer = ([&Location])::with_length(num_locations)
    for s in p.sample {
        if s.label_x.length() > 0 {
            let mutable labels = ({string: [string]})::with_capacity(s.label_x.length())
            let mutable num_labels = ({string: [int64]})::with_capacity(s.label_x.length())
            let mutable num_units = ({string: [string]})::with_capacity(s.label_x.length())
            for l in s.label_x {
                let mutable key: string = ""
                let mutable value: string = ""
                (key, err) = get_string(p.string_table, &l.key_x, err)
                if l.str_x != 0 {
                    (value, err) = get_string(p.string_table, &l.str_x, err)
                    labels[key] = labels[key].appending(value)
                } else if l.num_x != 0 or l.unit_x != 0 {
                    let num_values = num_labels[key]
                    let mutable units = num_units[key]
                    if l.unit_x != 0 {
                        let mutable unit_val: string = ""
                        (unit_val, err) = get_string(p.string_table, &l.unit_x, err)
                        units = pad_string_array(units, num_values.length())
                        num_units[key] = units.appending(unit_val)
                    }
                    num_labels[key] = num_labels[key].appending(l.num_x)
                }
            }
            if labels.length() > 0 {
                s.label = labels
            }
            if num_labels.length() > 0 {
                s.num_label = num_labels
                for (key, units) in num_units {
                    if units.length() > 0 {
                        num_units[key] = pad_string_array(units, num_labels[key].length())
                    }
                }
                s.num_unit = num_units
            }
        }
        s.location = loc_buffer[..<s.location_idx.length()]
        loc_buffer = loc_buffer[s.location_idx.length()..]
        for (i, lid) in s.location_idx {
            if lid < location_ids.length() as uint64 {
                s.location[i] = location_ids[lid]
            } else {
                s.location[i] = locations[lid]
            }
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
    (p.doc_url, err) = get_string(p.string_table, &p.doc_urlx, err)
    p.string_table = nil
    return err
}

// pad_string_array pads arr with enough empty strings to make arr
// length l when arr's length is less than l.
function pad_string_array(arr: [string], l: integer) -> [string] {
    if l <= arr.length() {
        return arr
    }
    return arr.extend(([string])::with_length(l - arr.length()))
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
    encode_int64s(b, 2, p.value)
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
    encode_int64_opt(b, 4, p.unit_x)
}

let label_decoder: [Decoder] = [nil, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Label>(m)).key_x)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Label>(m)).str_x)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Label>(m)).num_x)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Label>(m)).unit_x)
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
    encode_bool_opt(b, 5, p.is_folded)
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
}, function(b: &Buffer, m: Message) -> Error {
    return decode_bool(b, &(assert_as<&Location>(m)).is_folded)
}]

function (p: &Line).decoder() -> [Decoder] {
    return line_decoder
}

function (p: &Line).encode(b: &Buffer) {
    encode_uint64_opt(b, 1, p.function_idx)
    encode_int64_opt(b, 2, p.line)
    encode_int64_opt(b, 3, p.column)
}

let line_decoder: [Decoder] = [nil, function(b: &Buffer, m: Message) -> Error {
    return decode_uint64(b, &(assert_as<&Line>(m)).function_idx)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Line>(m)).line)
}, function(b: &Buffer, m: Message) -> Error {
    return decode_int64(b, &(assert_as<&Line>(m)).column)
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
