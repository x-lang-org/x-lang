// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/profile/merge.go
module profile

import fmt
import sort
import strconv
import strings

// merge merges all the profiles in profs into a single Profile.
// Returns a new profile independent of the input profiles. The merged
// profile is compacted to eliminate unused samples, locations,
// functions and mappings. Profiles must have identical profile sample
// and period types or the merge will fail. profile.Period of the
// resulting profile will be the maximum of all profiles, and
// profile.TimeNanos will be the earliest nonzero one.
export function merge(srcs: [&Profile]) -> (&Profile, Error) {
    if srcs.length() == 0 {
        return (nil, fmt::errorf("no profiles to merge"))
    }
    let (p, err) = combine_headers(srcs)
    if err != nil {
        return (nil, err)
    }
    let mutable pm = &ProfileMerger {
        p: p,
        samples: ({SampleKey: &Sample})::with_capacity(srcs[0].sample.length()),
        locations: ({LocationKey: &Location})::with_capacity(srcs[0].location.length()),
        functions: ({FunctionKey: &Function})::with_capacity(srcs[0].function.length()),
        mappings: ({MappingKey: &Mapping})::with_capacity(srcs[0].mapping.length()),
    }
    for src in srcs {
        pm.locations_by_id = ({uint64: &Location})::with_capacity(src.location.length())
        pm.functions_by_id = ({uint64: &Function})::with_capacity(src.function.length())
        pm.mappings_by_id = ({uint64: MapInfo})::with_capacity(src.mapping.length())
        if pm.mappings.length() == 0 and src.mapping.length() > 0 {
            pm.map_mapping(src.mapping[0])
        }
        for s in src.sample {
            if not is_zero_sample(s) {
                pm.map_sample(s)
            }
        }
    }
    for s in p.sample {
        if is_zero_sample(s) {
            return merge([p])
        }
    }
    return (p, nil)
}

// Profile.normalize normalizes the source profile by multiplying each value in profile by the
// ratio of the sum of the base profile's values of that sample type to the sum of the
// source profile's value of that sample type.
export function (mutable p: &Profile).normalize(pb: &Profile) -> Error {
    {
        let err = p.compatible_inner(pb)
        if err != nil {
            return err
        }
    }
    let mutable base_vals = ([int64])::with_length(p.sample_type.length())
    for s in pb.sample {
        for (i, v) in s.value {
            base_vals[i] += v
        }
    }
    let mutable src_vals = ([int64])::with_length(p.sample_type.length())
    for s in p.sample {
        for (i, v) in s.value {
            src_vals[i] += v
        }
    }
    let mutable norm_scale = ([float])::with_length(base_vals.length())
    for i in 0..<base_vals.length() {
        if src_vals[i] == 0 {
            norm_scale[i] = 0.0
        } else {
            norm_scale[i] = (base_vals[i] as float) / (src_vals[i] as float)
        }
    }
    p.scale_n(norm_scale)
    return nil
}

function is_zero_sample(s: &Sample) -> boolean {
    for v in s.value {
        if v != 0 {
            return false
        }
    }
    return true
}

struct ProfileMerger {
    p: &Profile,
    locations_by_id: {uint64: &Location},
    functions_by_id: {uint64: &Function},
    mappings_by_id: {uint64: MapInfo},
    samples: {SampleKey: &Sample},
    locations: {LocationKey: &Location},
    functions: {FunctionKey: &Function},
    mappings: {MappingKey: &Mapping},
}

struct MapInfo {
    m: &Mapping,
    offset: int64,
}

function (mutable pm: &ProfileMerger).map_sample(src: &Sample) -> &Sample {
    let mutable s = &Sample {
        location: ([&Location])::with_length(src.location.length()),
        value: ([int64])::with_length(src.value.length()),
        label: ({string: [string]})::with_capacity(src.label.length()),
        num_label: ({string: [int64]})::with_capacity(src.num_label.length()),
        num_unit: ({string: [string]})::with_capacity(src.num_label.length()),
    }
    for (i, l) in src.location {
        s.location[i] = pm.map_location(l)
    }
    for (k, v) in src.label {
        let vv = ([string])::with_length(v.length())
        vv.copy_from(v)
        s.label[k] = vv
    }
    for (k, v) in src.num_label {
        let u = src.num_unit[k]
        let vv = ([int64])::with_length(v.length())
        let uu = ([string])::with_length(u.length())
        vv.copy_from(v)
        uu.copy_from(u)
        s.num_label[k] = vv
        s.num_unit[k] = uu
    }
    let k = s.key()
    {
        let (mutable ss, ok) = pm.samples[k]
        if ok {
            for (i, v) in src.value {
                ss.value[i] += v
            }
            return ss
        }
    }
    s.value.copy_from(src.value)
    pm.samples[k] = s
    pm.p.sample = pm.p.sample.appending(s)
    return s
}

// Sample.key generates sampleKey to be used as a key for maps.
function (sample: &Sample).key() -> SampleKey {
    let mutable ids = ([string])::with_length(sample.location.length())
    for (i, l) in sample.location {
        ids[i] = strconv::format_uint(l.id, 16)
    }
    let mutable labels = ([string])::with_capacity(sample.label.length())
    for (k, v) in sample.label {
        labels = labels.appending(fmt::sprintf("%q%q", k, v))
    }
    sort::strings(labels)
    let mutable numlabels = ([string])::with_capacity(sample.num_label.length())
    for (k, v) in sample.num_label {
        numlabels = numlabels.appending(fmt::sprintf("%q%x%x", k, v, sample.num_unit[k]))
    }
    sort::strings(numlabels)
    return SampleKey { locations: strings::join(ids, "|"), labels: strings::join(labels, ""), numlabels: strings::join(numlabels, "") }
}

struct SampleKey {
    locations: string,
    labels: string,
    numlabels: string,
}

function (mutable pm: &ProfileMerger).map_location(src: &Location) -> &Location {
    if src == nil {
        return nil
    }
    {
        let (l, ok) = pm.locations_by_id[src.id]
        if ok {
            pm.locations_by_id[src.id] = l
            return l
        }
    }
    let mi = pm.map_mapping(src.mapping)
    let mutable l = &Location {
        id: (pm.p.location.length() + 1) as uint64,
        mapping: mi.m,
        address: ((src.address as int64) + mi.offset) as uint64,
        line: ([Line])::with_length(src.line.length()),
        is_folded: src.is_folded,
    }
    for (i, ln) in src.line {
        l.line[i] = pm.map_line(ln)
    }
    let k = l.key()
    {
        let (ll, ok) = pm.locations[k]
        if ok {
            pm.locations_by_id[src.id] = ll
            return ll
        }
    }
    pm.locations_by_id[src.id] = l
    pm.locations[k] = l
    pm.p.location = pm.p.location.appending(l)
    return l
}

// Location.key generates locationKey to be used as a key for maps.
function (l: &Location).key() -> LocationKey {
    let mutable key = LocationKey { addr: l.address, is_folded: l.is_folded }
    if l.mapping != nil {
        key.addr -= l.mapping.start
        key.mapping_id = l.mapping.id
    }
    let mutable lines = ([string])::with_length(l.line.length() * 2)
    for (i, line) in l.line {
        if line.function != nil {
            lines[i * 2] = strconv::format_uint(line.function.id, 16)
        }
        lines[i * 2 + 1] = strconv::format_int(line.line, 16)
    }
    key.lines = strings::join(lines, "|")
    return key
}

struct LocationKey {
    addr: uint64,
    mapping_id: uint64,
    lines: string,
    is_folded: boolean,
}

function (mutable pm: &ProfileMerger).map_mapping(mutable src: &Mapping) -> MapInfo {
    if src == nil {
        return MapInfo {}
    }
    {
        let (mi, ok) = pm.mappings_by_id[src.id]
        if ok {
            return mi
        }
    }
    let mk = src.key()
    {
        let (m, ok) = pm.mappings[mk]
        if ok {
            let mi = MapInfo { m: m, offset: (m.start as int64) - (src.start as int64) }
            pm.mappings_by_id[src.id] = mi
            return mi
        }
    }
    let m = &Mapping {
        id: (pm.p.mapping.length() + 1) as uint64,
        start: src.start,
        limit: src.limit,
        offset: src.offset,
        file: src.file,
        build_id: src.build_id,
        has_functions: src.has_functions,
        has_filenames: src.has_filenames,
        has_line_numbers: src.has_line_numbers,
        has_inline_frames: src.has_inline_frames,
    }
    pm.p.mapping = pm.p.mapping.appending(m)
    pm.mappings[mk] = m
    let mi = MapInfo { m: m, offset: 0 }
    pm.mappings_by_id[src.id] = mi
    return mi
}

// Mapping.key generates encoded strings of Mapping to be used as a key for
// maps.
function (m: &Mapping).key() -> MappingKey {
    // Normalize addresses to handle address space randomization.
    // Round up to next 4K boundary to avoid minor discrepancies.
    const MAPSIZE_ROUNDING = 0x1000
    let mutable size = m.limit - m.start
    size = size + MAPSIZE_ROUNDING - 1
    size = size - size % MAPSIZE_ROUNDING
    let mutable key = MappingKey { size: size, offset: m.offset }
    when {
        m.build_id != "" => {
            key.build_id_or_file = m.build_id
        }
        m.file != "" => {
            key.build_id_or_file = m.file
        }
        _ => {
        }
    }
    return key
}

struct MappingKey {
    size: uint64,
    offset: uint64,
    build_id_or_file: string,
}

function (mutable pm: &ProfileMerger).map_line(src: Line) -> Line {
    let ln = Line { function: pm.map_function(src.function), line: src.line }
    return ln
}

function (mutable pm: &ProfileMerger).map_function(mutable src: &Function) -> &Function {
    if src == nil {
        return nil
    }
    {
        let (f, ok) = pm.functions_by_id[src.id]
        if ok {
            return f
        }
    }
    let k = src.key()
    {
        let (f, ok) = pm.functions[k]
        if ok {
            pm.functions_by_id[src.id] = f
            return f
        }
    }
    let f = &Function {
        id: (pm.p.function.length() + 1) as uint64,
        name: src.name,
        system_name: src.system_name,
        filename: src.filename,
        start_line: src.start_line,
    }
    pm.functions[k] = f
    pm.functions_by_id[src.id] = f
    pm.p.function = pm.p.function.appending(f)
    return f
}

// Function.key generates a struct to be used as a key for maps.
function (f: &Function).key() -> FunctionKey {
    return FunctionKey { start_line: f.start_line, name: f.name, system_name: f.system_name, file_name: f.filename }
}

struct FunctionKey {
    start_line: int64,
    name: string,
    system_name: string,
    file_name: string,
}

// combine_headers checks that all profiles can be merged and returns
// their combined profile.
function combine_headers(mutable srcs: [&Profile]) -> (&Profile, Error) {
    for s in srcs[1..] {
        {
            let err = srcs[0].compatible_inner(s)
            if err != nil {
                return (nil, err)
            }
        }
    }
    let mutable time_nanos: int64 = 0
    let mutable duration_nanos: int64 = 0
    let mutable period: int64 = 0
    let mutable comments: [string] = nil
    let mutable seen_comments = ({string: boolean})::new()
    let mutable default_sample_type: string = ""
    for s in srcs {
        if time_nanos == 0 or s.time_nanos < time_nanos {
            time_nanos = s.time_nanos
        }
        duration_nanos += s.duration_nanos
        if period == 0 or period < s.period {
            period = s.period
        }
        for c in s.comments {
            {
                let seen = seen_comments[c]
                if not seen {
                    comments = comments.appending(c)
                    seen_comments[c] = true
                }
            }
        }
        if default_sample_type == "" {
            default_sample_type = s.default_sample_type
        }
    }
    let p = &Profile {
        sample_type: ([&ValueType])::with_length(srcs[0].sample_type.length()),
        drop_frames: srcs[0].drop_frames,
        keep_frames: srcs[0].keep_frames,
        time_nanos: time_nanos,
        duration_nanos: duration_nanos,
        period_type: srcs[0].period_type,
        period: period,
        comments: comments,
        default_sample_type: default_sample_type,
    }
    p.sample_type.copy_from(srcs[0].sample_type)
    return (p, nil)
}

// Profile.compatible_inner determines if two profiles can be compared/merged.
// returns nil if the profiles are compatible; otherwise an error with
// details on the incompatibility.
function (p: &Profile).compatible_inner(pb: &Profile) -> Error {
    if not equal_value_type(p.period_type, pb.period_type) {
        return fmt::errorf("incompatible period types %v and %v", p.period_type, pb.period_type)
    }
    if p.sample_type.length() != pb.sample_type.length() {
        return fmt::errorf("incompatible sample types %v and %v", p.sample_type, pb.sample_type)
    }
    for i in 0..<p.sample_type.length() {
        if not equal_value_type(p.sample_type[i], pb.sample_type[i]) {
            return fmt::errorf("incompatible sample types %v and %v", p.sample_type, pb.sample_type)
        }
    }
    return nil
}

// equal_value_type returns true if the two value types are semantically
// equal. It ignores the internal fields used during encode/decode.
function equal_value_type(st1: &ValueType, st2: &ValueType) -> boolean {
    return st1.type == st2.type and st1.unit == st2.unit
}
