// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package profile provides a representation of
// github.com/google/pprof/proto/profile.proto and
// methods to encode/decode/merge profiles in this format.

// Translated from go1.27.5 src/internal/profile/profile.go
module profile

import bytes
import compress.gzip
import fmt
import io
import strings
import time

// Profile is an in-memory representation of profile.proto.
export struct Profile {
    export sample_type: [&ValueType],
    export default_sample_type: string,
    export sample: [&Sample],
    export mapping: [&Mapping],
    export location: [&Location],
    export function: [&Function],
    export comments: [string],
    export drop_frames: string,
    export keep_frames: string,
    export time_nanos: int64,
    export duration_nanos: int64,
    export period_type: &ValueType,
    export period: int64,
    comment_x: [int64],
    drop_frames_x: int64,
    keep_frames_x: int64,
    string_table: [string],
    default_sample_type_x: int64,
}

// ValueType corresponds to Profile.ValueType
export struct ValueType {
    export type: string,
    export unit: string,
    type_x: int64,
    unit_x: int64,
}

// Sample corresponds to Profile.Sample
export struct Sample {
    export location: [&Location],
    export value: [int64],
    export label: {string: [string]},
    export num_label: {string: [int64]},
    export num_unit: {string: [string]},
    location_idx: [uint64],
    label_x: [Label],
}

// Label corresponds to Profile.Label
export struct Label {
    key_x: int64,
    str_x: int64,
    num_x: int64,
}

// Mapping corresponds to Profile.Mapping
export struct Mapping {
    export id: uint64,
    export start: uint64,
    export limit: uint64,
    export offset: uint64,
    export file: string,
    export build_id: string,
    export has_functions: boolean,
    export has_filenames: boolean,
    export has_line_numbers: boolean,
    export has_inline_frames: boolean,
    file_x: int64,
    build_idx: int64,
}

// Location corresponds to Profile.Location
export struct Location {
    export id: uint64,
    export mapping: &Mapping,
    export address: uint64,
    export line: [Line],
    export is_folded: boolean,
    mapping_idx: uint64,
}

// Line corresponds to Profile.Line
export struct Line {
    export function: &Function,
    export line: int64,
    function_idx: uint64,
}

// Function corresponds to Profile.Function
export struct Function {
    export id: uint64,
    export name: string,
    export system_name: string,
    export filename: string,
    export start_line: int64,
    name_x: int64,
    system_name_x: int64,
    filename_x: int64,
}

// parse parses a profile and checks for its validity. The input must be an
// encoded pprof protobuf, which may optionally be gzip-compressed.
export function parse(r: io::Reader) -> (&Profile, Error) {
    let (mutable orig, mutable err) = io::read_all(r)
    if err != nil {
        return (nil, err)
    }
    if orig.length() >= 2 and orig[0] == 0x1f and orig[1] == 0x8b {
        let (gz, mutable err) = gzip::new_reader(bytes::new_buffer(orig))
        if err != nil {
            return (nil, fmt::errorf("decompressing profile: %v", err))
        }
        let mutable data: [byte] = nil
        (data, err) = io::read_all(gz)
        if err != nil {
            return (nil, fmt::errorf("decompressing profile: %v", err))
        }
        orig = data
    }
    let mutable p: &Profile = nil
    (p, err) = parse_uncompressed(orig)
    if err != nil {
        return (nil, fmt::errorf("parsing profile: %w", err))
    }
    {
        let err = p.check_valid()
        if err != nil {
            return (nil, fmt::errorf("malformed profile: %v", err))
        }
    }
    return (p, nil)
}

let err_malformed = fmt::errorf("malformed profile format")

export let err_no_data = fmt::errorf("empty input file")

function parse_uncompressed(data: [byte]) -> (&Profile, Error) {
    if data.length() == 0 {
        return (nil, err_no_data)
    }
    let mutable p = &Profile {}
    {
        let err = unmarshal(data, p)
        if err != nil {
            return (nil, err)
        }
    }
    {
        let err = p.post_decode()
        if err != nil {
            return (nil, err)
        }
    }
    return (p, nil)
}

// Profile.write writes the profile as a gzip-compressed marshaled protobuf.
export function (mutable p: &Profile).write(w: io::Writer) -> Error {
    p.pre_encode()
    let b = marshal(p)
    let mutable zw = gzip::new_writer(w)
    {
        let (_, err) = zw.write(b)
        if err != nil {
            zw.close()
            return err
        }
    }
    return zw.close()
}

// Profile.check_valid tests whether the profile is valid. Checks include, but are
// not limited to:
// - len(Profile.Sample[n].value) == Profile.value_unit.length()
// - Sample.id has a corresponding Profile.Location
export function (p: &Profile).check_valid() -> Error {
    let sample_len = p.sample_type.length()
    if sample_len == 0 and p.sample.length() != 0 {
        return fmt::errorf("missing sample type information")
    }
    for s in p.sample {
        if s.value.length() != sample_len {
            return fmt::errorf("mismatch: sample has: %d values vs. %d types", s.value.length(), p.sample_type.length())
        }
    }
    let mutable mappings = ({uint64: &Mapping})::with_capacity(p.mapping.length())
    for m in p.mapping {
        if m.id == 0 {
            return fmt::errorf("found mapping with reserved ID=0")
        }
        if mappings[m.id] != nil {
            return fmt::errorf("multiple mappings with same id: %d", m.id)
        }
        mappings[m.id] = m
    }
    let mutable functions = ({uint64: &Function})::with_capacity(p.function.length())
    for f in p.function {
        if f.id == 0 {
            return fmt::errorf("found function with reserved ID=0")
        }
        if functions[f.id] != nil {
            return fmt::errorf("multiple functions with same id: %d", f.id)
        }
        functions[f.id] = f
    }
    let mutable locations = ({uint64: &Location})::with_capacity(p.location.length())
    for l in p.location {
        if l.id == 0 {
            return fmt::errorf("found location with reserved id=0")
        }
        if locations[l.id] != nil {
            return fmt::errorf("multiple locations with same id: %d", l.id)
        }
        locations[l.id] = l
        {
            let m = l.mapping
            if m != nil {
                if m.id == 0 or mappings[m.id] != m {
                    return fmt::errorf("inconsistent mapping %p: %d", m, m.id)
                }
            }
        }
        for ln in l.line {
            {
                let f = ln.function
                if f != nil {
                    if f.id == 0 or functions[f.id] != f {
                        return fmt::errorf("inconsistent function %p: %d", f, f.id)
                    }
                }
            }
        }
    }
    return nil
}

// Profile.aggregate merges the locations in the profile into equivalence
// classes preserving the request attributes. It also updates the
// samples to point to the merged locations.
export function (mutable p: &Profile).aggregate(inline_frame: boolean, func_val: boolean, filename: boolean, linenumber: boolean, address: boolean) -> Error {
    for m in p.mapping {
        m.has_inline_frames = m.has_inline_frames and inline_frame
        m.has_functions = m.has_functions and func_val
        m.has_filenames = m.has_filenames and filename
        m.has_line_numbers = m.has_line_numbers and linenumber
    }
    if not func_val or not filename {
        for f in p.function {
            if not func_val {
                f.name = ""
                f.system_name = ""
            }
            if not filename {
                f.filename = ""
            }
        }
    }
    if not inline_frame or not address or not linenumber {
        for l in p.location {
            if not inline_frame and l.line.length() > 1 {
                l.line = l.line[l.line.length() - 1..]
            }
            if not linenumber {
                for i in 0..<l.line.length() {
                    l.line[i].line = 0
                }
            }
            if not address {
                l.address = 0
            }
        }
    }
    return p.check_valid()
}

// Print dumps a text representation of a profile. Intended mainly
// for debugging purposes.
export function (p: &Profile).string() -> string {
    let mutable ss = ([string])::with_capacity(p.sample.length() + p.mapping.length() + p.location.length())
    {
        let pt = p.period_type
        if pt != nil {
            ss = ss.appending(fmt::sprintf("PeriodType: %s %s", pt.type, pt.unit))
        }
    }
    ss = ss.appending(fmt::sprintf("Period: %d", p.period))
    if p.time_nanos != 0 {
        ss = ss.appending(fmt::sprintf("Time: %v", time::unix(0, p.time_nanos)))
    }
    if p.duration_nanos != 0 {
        ss = ss.appending(fmt::sprintf("Duration: %v", p.duration_nanos as time::Duration))
    }
    ss = ss.appending("Samples:")
    let mutable sh1: string = ""
    for s in p.sample_type {
        sh1 = sh1 + fmt::sprintf("%s/%s ", s.type, s.unit)
    }
    ss = ss.appending(strings::trim_space(sh1))
    for s in p.sample {
        let mutable sv: string = ""
        for v in s.value {
            sv = fmt::sprintf("%s %10d", sv, v)
        }
        sv = sv + ": "
        for l in s.location {
            sv = sv + fmt::sprintf("%d ", l.id)
        }
        ss = ss.appending(sv)
        const LABEL_HEADER = "                "
        if s.label.length() > 0 {
            let mutable ls = LABEL_HEADER
            for (k, v) in s.label {
                ls = ls + fmt::sprintf("%s:%v ", k, v)
            }
            ss = ss.appending(ls)
        }
        if s.num_label.length() > 0 {
            let mutable ls = LABEL_HEADER
            for (k, v) in s.num_label {
                ls = ls + fmt::sprintf("%s:%v ", k, v)
            }
            ss = ss.appending(ls)
        }
    }
    ss = ss.appending("Locations")
    for l in p.location {
        let mutable loc_str = fmt::sprintf("%6d: %#x ", l.id, l.address)
        {
            let m = l.mapping
            if m != nil {
                loc_str = loc_str + fmt::sprintf("M=%d ", m.id)
            }
        }
        if l.line.length() == 0 {
            ss = ss.appending(loc_str)
        }
        for li in 0..<l.line.length() {
            let mutable ln_str = "??"
            {
                let fn = l.line[li].function
                if fn != nil {
                    ln_str = fmt::sprintf("%s %s:%d s=%d", fn.name, fn.filename, l.line[li].line, fn.start_line)
                    if fn.name != fn.system_name {
                        ln_str = ln_str + "(" + fn.system_name + ")"
                    }
                }
            }
            ss = ss.appending(loc_str + ln_str)
            loc_str = "             "
        }
    }
    ss = ss.appending("Mappings")
    for m in p.mapping {
        let mutable bits = ""
        if m.has_functions {
            bits += "[FN]"
        }
        if m.has_filenames {
            bits += "[FL]"
        }
        if m.has_line_numbers {
            bits += "[LN]"
        }
        if m.has_inline_frames {
            bits += "[IN]"
        }
        ss = ss.appending(fmt::sprintf("%d: %#x/%#x/%#x %s %s %s", m.id, m.start, m.limit, m.offset, m.file, m.build_id, bits))
    }
    return strings::join(ss, "\n") + "\n"
}

// Profile.merge adds profile p adjusted by ratio r into profile p. Profiles
// must be compatible (same Type and SampleType).
// TODO(rsilvera): consider normalizing the profiles based on the
// total samples collected.
export function (mutable p: &Profile).merge(mutable pb: &Profile, r: float) -> Error {
    {
        let err = p.compatible(pb)
        if err != nil {
            return err
        }
    }
    pb = pb.copy()
    if pb.period > p.period {
        p.period = pb.period
    }
    p.duration_nanos += pb.duration_nanos
    p.mapping = p.mapping.extend(pb.mapping)
    for (i, m) in p.mapping {
        m.id = (i + 1) as uint64
    }
    p.location = p.location.extend(pb.location)
    for (i, l) in p.location {
        l.id = (i + 1) as uint64
    }
    p.function = p.function.extend(pb.function)
    for (i, f) in p.function {
        f.id = (i + 1) as uint64
    }
    if r != 1.0 {
        for s in pb.sample {
            for (i, v) in s.value {
                s.value[i] = ((v as float) * r) as int64
            }
        }
    }
    p.sample = p.sample.extend(pb.sample)
    return p.check_valid()
}

// Profile.compatible determines if two profiles can be compared/merged.
// returns nil if the profiles are compatible; otherwise an error with
// details on the incompatibility.
export function (p: &Profile).compatible(pb: &Profile) -> Error {
    if not compatible_value_types(p.period_type, pb.period_type) {
        return fmt::errorf("incompatible period types %v and %v", p.period_type, pb.period_type)
    }
    if p.sample_type.length() != pb.sample_type.length() {
        return fmt::errorf("incompatible sample types %v and %v", p.sample_type, pb.sample_type)
    }
    for i in 0..<p.sample_type.length() {
        if not compatible_value_types(p.sample_type[i], pb.sample_type[i]) {
            return fmt::errorf("incompatible sample types %v and %v", p.sample_type, pb.sample_type)
        }
    }
    return nil
}

// Profile.has_functions determines if all locations in this profile have
// symbolized function information.
export function (p: &Profile).has_functions() -> boolean {
    for l in p.location {
        if l.mapping == nil or not l.mapping.has_functions {
            return false
        }
    }
    return true
}

// Profile.has_file_lines determines if all locations in this profile have
// symbolized file and line number information.
export function (p: &Profile).has_file_lines() -> boolean {
    for l in p.location {
        if l.mapping == nil or not l.mapping.has_filenames or not l.mapping.has_line_numbers {
            return false
        }
    }
    return true
}

function compatible_value_types(v1: &ValueType, v2: &ValueType) -> boolean {
    if v1 == nil or v2 == nil {
        return true
    }
    return v1.type == v2.type and v1.unit == v2.unit
}

// Profile.copy makes a fully independent copy of a profile.
export function (mutable p: &Profile).copy() -> &Profile {
    p.pre_encode()
    let b = marshal(p)
    let mutable pp = &Profile {}
    {
        let err = unmarshal(b, pp)
        if err != nil {
            panic(err)
        }
    }
    {
        let err = pp.post_decode()
        if err != nil {
            panic(err)
        }
    }
    return pp
}

// Demangler maps symbol names to a human-readable form. This may
// include C++ demangling and additional simplification. Names that
// are not demangled may be missing from the resulting map.
export type Demangler = ([string]) -> ({string: string}, Error)

// Profile.demangle attempts to demangle and optionally simplify any function
// names referenced in the profile. It works on a best-effort basis:
// it will silently preserve the original names in case of any errors.
export function (p: &Profile).demangle(d: Demangler) -> Error {
    let mutable names: [string] = nil
    for fn in p.function {
        names = names.appending(fn.system_name)
    }
    let (demangled, err) = d(names)
    if err != nil {
        return err
    }
    for fn in p.function {
        {
            let (dd, ok) = demangled[fn.system_name]
            if ok {
                fn.name = dd
            }
        }
    }
    return nil
}

// Profile.empty reports whether the profile contains no samples.
export function (p: &Profile).empty() -> boolean {
    return p.sample.length() == 0
}

// Profile.scale multiplies all sample values in a profile by a constant.
export function (mutable p: &Profile).scale(ratio: float) {
    if ratio == 1 {
        return
    }
    let mutable ratios = ([float])::with_length(p.sample_type.length())
    for i in 0..<p.sample_type.length() {
        ratios[i] = ratio
    }
    p.scale_n(ratios)
}

// Profile.scale_n multiplies each sample values in a sample by a different amount.
export function (p: &Profile).scale_n(ratios: [float]) -> Error {
    if p.sample_type.length() != ratios.length() {
        return fmt::errorf("mismatched scale ratios, got %d, want %d", ratios.length(), p.sample_type.length())
    }
    let mutable all_ones = true
    for r in ratios {
        if r != 1 {
            all_ones = false
            break
        }
    }
    if all_ones {
        return nil
    }
    for s in p.sample {
        for (i, v) in s.value {
            if ratios[i] != 1 {
                s.value[i] = ((v as float) * ratios[i]) as int64
            }
        }
    }
    return nil
}
