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
// Package profile provides a representation of profile.proto and
// methods to encode/decode profiles in this format.

// X 0.0.1 — src/cmd/vendor/github.com/google/pprof/profile/profile.x
module profile

import bytes
import compress.gzip
import fmt
import io
import math
import path.filepath
import regexp
import slices
import sort
import strings
import sync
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
    export doc_url: string,
    export drop_frames: string,
    export keep_frames: string,
    export time_nanos: int64,
    export duration_nanos: int64,
    export period_type: &ValueType,
    export period: int64,
    encode_mu: sync::Mutex,
    comment_x: [int64],
    doc_urlx: int64,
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
struct Label {
    key_x: int64,
    str_x: int64,
    num_x: int64,
    unit_x: int64,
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
    export kernel_relocation_symbol: string,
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
    export column: int64,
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

// parse parses a profile and checks for its validity. The input
// may be a gzip-compressed encoded protobuf or one of many legacy
// profile formats which may be unsupported in the future.
export function parse(r: io::Reader) -> (&Profile, Error) {
    let (data, err) = io::read_all(r)
    if err != nil {
        return (nil, err)
    }
    return parse_data(data)
}

// parse_data parses a profile from a buffer and checks for its
// validity.
export function parse_data(mutable data: [byte]) -> (&Profile, Error) {
    let mutable p: &Profile = nil
    let mutable err: Error = nil
    if data.length() >= 2 and data[0] == 0x1f and data[1] == 0x8b {
        let (gz, mutable err) = gzip::new_reader(bytes::new_buffer(data))
        if err == nil {
            (data, err) = io::read_all(gz)
        }
        if err != nil {
            return (nil, fmt::errorf("decompressing profile: %v", err))
        }
    }
    {
        (p, err) = parse_uncompressed(data)
        if err != nil and err != err_no_data and err != err_concat_profile {
            (p, err) = parse_legacy(data)
        }
    }
    if err != nil {
        return (nil, fmt::errorf("parsing profile: %v", err))
    }
    {
        let err = p.check_valid()
        if err != nil {
            return (nil, fmt::errorf("malformed profile: %v", err))
        }
    }
    return (p, nil)
}

let err_unrecognized = fmt::errorf("unrecognized profile format")

let err_malformed = fmt::errorf("malformed profile format")

let err_no_data = fmt::errorf("empty input file")

let err_concat_profile = fmt::errorf("concatenated profiles detected")

function parse_legacy(data: [byte]) -> (&Profile, Error) {
    let parsers: [([byte]) -> (&Profile, Error)] = [parse_cpu, parse_heap, parse_go_count, parse_thread, parse_contention, parse_java_profile]
    for parser in parsers {
        let (mutable p, err) = parser(data)
        if err == nil {
            p.add_legacy_frame_info()
            return (p, nil)
        }
        if err != err_unrecognized {
            return (nil, err)
        }
    }
    return (nil, err_unrecognized)
}

// parse_uncompressed parses an uncompressed protobuf into a profile.
export function parse_uncompressed(data: [byte]) -> (&Profile, Error) {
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

let mutable lib_rx = regexp::must_compile("([.]so$|[.]so[._][0-9]+)")

// Profile.massage_mappings applies heuristic-based changes to the profile
// mappings to account for quirks of some environments.
function (mutable p: &Profile).massage_mappings() {
    if p.mapping.length() > 1 {
        let mutable mappings: [&Mapping] = [p.mapping[0]]
        for m in p.mapping[1..] {
            let mutable lm = mappings[mappings.length() - 1]
            if adjacent(lm, m) {
                lm.limit = m.limit
                if m.file != "" {
                    lm.file = m.file
                }
                if m.build_id != "" {
                    lm.build_id = m.build_id
                }
                p.update_location_mapping(m, lm)
                continue
            }
            mappings = mappings.appending(m)
        }
        p.mapping = mappings
    }
    for (i, m) in p.mapping {
        let file = strings::trim_space(strings::replace_all(m.file, "(deleted)", ""))
        if file.length() == 0 {
            continue
        }
        if lib_rx.find_string_submatch(file).length() > 0 {
            continue
        }
        if file[0] == '[' {
            continue
        }
        (p.mapping[0], p.mapping[i]) = (p.mapping[i], p.mapping[0])
        break
    }
    for (i, m) in p.mapping {
        m.id = (i + 1) as uint64
    }
}

// adjacent returns whether two mapping entries represent the same
// mapping that has been split into two. Check that their addresses are adjacent,
// and if the offsets match, if they are available.
function adjacent(m1: &Mapping, m2: &Mapping) -> boolean {
    if m1.file != "" and m2.file != "" {
        if m1.file != m2.file {
            return false
        }
    }
    if m1.build_id != "" and m2.build_id != "" {
        if m1.build_id != m2.build_id {
            return false
        }
    }
    if m1.limit != m2.start {
        return false
    }
    if m1.offset != 0 and m2.offset != 0 {
        let offset = m1.offset + (m1.limit - m1.start)
        if offset != m2.offset {
            return false
        }
    }
    return true
}

function (p: &Profile).update_location_mapping(from: &Mapping, to: &Mapping) {
    for l in p.location {
        if l.mapping == from {
            l.mapping = to
        }
    }
}

function serialize(mutable p: &Profile) -> [byte] {
    p.encode_mu.lock()
    p.pre_encode()
    let b = marshal(p)
    p.encode_mu.unlock()
    return b
}

// Profile.write writes the profile as a gzip-compressed marshaled protobuf.
export function (p: &Profile).write(w: io::Writer) -> Error {
    let mutable zw = gzip::new_writer(w)
    defer zw.close()
    let (_, err) = zw.write(serialize(p))
    return err
}

// Profile.write_uncompressed writes the profile as a marshaled protobuf.
export function (p: &Profile).write_uncompressed(w: io::Writer) -> Error {
    let (_, err) = w.write(serialize(p))
    return err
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
        if s == nil {
            return fmt::errorf("profile has nil sample")
        }
        if s.value.length() != sample_len {
            return fmt::errorf("mismatch: sample has %d values vs. %d types", s.value.length(), p.sample_type.length())
        }
        for l in s.location {
            if l == nil {
                return fmt::errorf("sample has nil location")
            }
        }
    }
    let mutable mappings = ({uint64: &Mapping})::with_capacity(p.mapping.length())
    for m in p.mapping {
        if m == nil {
            return fmt::errorf("profile has nil mapping")
        }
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
        if f == nil {
            return fmt::errorf("profile has nil function")
        }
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
        if l == nil {
            return fmt::errorf("profile has nil location")
        }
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
            let f = ln.function
            if f == nil {
                return fmt::errorf("location id: %d has a line with nil function", l.id)
            }
            if f.id == 0 or functions[f.id] != f {
                return fmt::errorf("inconsistent function %p: %d", f, f.id)
            }
        }
    }
    return nil
}

// Profile.aggregate merges the locations in the profile into equivalence
// classes preserving the request attributes. It also updates the
// samples to point to the merged locations.
export function (mutable p: &Profile).aggregate(inline_frame: boolean, func_val: boolean, filename: boolean, linenumber: boolean, columnnumber: boolean, address: boolean) -> Error {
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
    if not inline_frame or not address or not linenumber or not columnnumber {
        for l in p.location {
            if not inline_frame and l.line.length() > 1 {
                l.line = l.line[l.line.length() - 1..]
            }
            if not linenumber {
                for i in 0..<l.line.length() {
                    l.line[i].line = 0
                    l.line[i].column = 0
                }
            }
            if not columnnumber {
                for i in 0..<l.line.length() {
                    l.line[i].column = 0
                }
            }
            if not address {
                l.address = 0
            }
        }
    }
    return p.check_valid()
}

// Profile.num_label_units returns a map of numeric label keys to the units
// associated with those keys and a map of those keys to any units
// that were encountered but not used.
// Unit for a given key is the first encountered unit for that key. If multiple
// units are encountered for values paired with a particular key, then the first
// unit encountered is used and all other units are returned in sorted order
// in map of ignored units.
// If no units are encountered for a particular key, the unit is then inferred
// based on the key.
export function (p: &Profile).num_label_units() -> ({string: string}, {string: [string]}) {
    let mutable num_label_units = ({string: string})::new()
    let mutable ignored_units = ({string: {string: boolean}})::new()
    let mutable encountered_keys = ({string: boolean})::new()
    for s in p.sample {
        for k in s.num_label.keys() {
            encountered_keys[k] = true
            for unit_val in s.num_unit[k] {
                if unit_val == "" {
                    continue
                }
                {
                    let (want_unit, ok) = num_label_units[k]
                    if not ok {
                        num_label_units[k] = unit_val
                    } else if want_unit != unit_val {
                        {
                            let (mutable v, ok) = ignored_units[k]
                            if ok {
                                v[unit_val] = true
                            } else {
                                ignored_units[k] = { unit_val: true }
                            }
                        }
                    }
                }
            }
        }
    }
    for key in encountered_keys.keys() {
        let unit_val = num_label_units[key]
        if unit_val == "" {
            when key is {
                "alignment" | "request" => {
                    num_label_units[key] = "bytes"
                }
                _ => {
                    num_label_units[key] = key
                }
            }
        }
    }
    let mutable units_ignored = ({string: [string]})::with_capacity(ignored_units.length())
    for (key, values) in ignored_units {
        let mutable units = ([string])::with_length(values.length())
        let mutable i = 0
        for unit_val in values.keys() {
            units[i] = unit_val
            i += 1
        }
        sort::strings(units)
        units_ignored[key] = units
    }
    return (num_label_units, units_ignored)
}

// Profile.string dumps a text representation of a profile. Intended mainly
// for debugging purposes.
export function (p: &Profile).string() -> string {
    let mutable ss = ([string])::with_capacity(p.comments.length() + p.sample.length() + p.mapping.length() + p.location.length())
    for c in p.comments {
        ss = ss.appending("Comment: " + c)
    }
    {
        let url = p.doc_url
        if url != "" {
            ss = ss.appending(fmt::sprintf("Doc: %s", url))
        }
    }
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
        ss = ss.appending(fmt::sprintf("Duration: %.4v", p.duration_nanos as time::Duration))
    }
    ss = ss.appending("Samples:")
    let mutable sh1: string = ""
    for s in p.sample_type {
        let mutable dflt = ""
        if s.type == p.default_sample_type {
            dflt = "[dflt]"
        }
        sh1 = sh1 + fmt::sprintf("%s/%s%s ", s.type, s.unit, dflt)
    }
    ss = ss.appending(strings::trim_space(sh1))
    for s in p.sample {
        ss = ss.appending(s.string())
    }
    ss = ss.appending("Locations")
    for l in p.location {
        ss = ss.appending(l.string())
    }
    ss = ss.appending("Mappings")
    for m in p.mapping {
        ss = ss.appending(m.string())
    }
    return strings::join(ss, "\n") + "\n"
}

// Mapping.string dumps a text representation of a mapping. Intended mainly
// for debugging purposes.
function (m: &Mapping).string() -> string {
    let mutable bits = ""
    if m.has_functions {
        bits = bits + "[FN]"
    }
    if m.has_filenames {
        bits = bits + "[FL]"
    }
    if m.has_line_numbers {
        bits = bits + "[LN]"
    }
    if m.has_inline_frames {
        bits = bits + "[IN]"
    }
    return fmt::sprintf("%d: %#x/%#x/%#x %s %s %s", m.id, m.start, m.limit, m.offset, m.file, m.build_id, bits)
}

// Location.string dumps a text representation of a location. Intended mainly
// for debugging purposes.
function (l: &Location).string() -> string {
    let mutable ss = ([string])::with_length(0)
    let mutable loc_str = fmt::sprintf("%6d: %#x ", l.id, l.address)
    {
        let m = l.mapping
        if m != nil {
            loc_str = loc_str + fmt::sprintf("M=%d ", m.id)
        }
    }
    if l.is_folded {
        loc_str = loc_str + "[F] "
    }
    if l.line.length() == 0 {
        ss = ss.appending(loc_str)
    }
    for li in 0..<l.line.length() {
        let mutable ln_str = "??"
        {
            let fn = l.line[li].function
            if fn != nil {
                ln_str = fmt::sprintf("%s %s:%d:%d s=%d", fn.name, fn.filename, l.line[li].line, l.line[li].column, fn.start_line)
                if fn.name != fn.system_name {
                    ln_str = ln_str + "(" + fn.system_name + ")"
                }
            }
        }
        ss = ss.appending(loc_str + ln_str)
        loc_str = "             "
    }
    return strings::join(ss, "\n")
}

// Sample.string dumps a text representation of a sample. Intended mainly
// for debugging purposes.
function (s: &Sample).string() -> string {
    let mutable ss = ([string])::with_length(0)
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
        ss = ss.appending(LABEL_HEADER + labels_to_string(s.label))
    }
    if s.num_label.length() > 0 {
        ss = ss.appending(LABEL_HEADER + num_labels_to_string(s.num_label, s.num_unit))
    }
    return strings::join(ss, "\n")
}

// labels_to_string returns a string representation of a
// map representing labels.
function labels_to_string(labels: {string: [string]}) -> string {
    let mutable ls = ([string])::with_length(0)
    for (k, v) in labels {
        ls = ls.appending(fmt::sprintf("%s:%v", k, v))
    }
    sort::strings(ls)
    return strings::join(ls, " ")
}

// num_labels_to_string returns a string representation of a map
// representing numeric labels.
function num_labels_to_string(num_labels: {string: [int64]}, num_units: {string: [string]}) -> string {
    let mutable ls = ([string])::with_length(0)
    for (k, v) in num_labels {
        let units = num_units[k]
        let mutable label_string: string = ""
        if units.length() == v.length() {
            let mutable values = ([string])::with_length(v.length())
            for (i, vv) in v {
                values[i] = fmt::sprintf("%d %s", vv, units[i])
            }
            label_string = fmt::sprintf("%s:%v", k, values)
        } else {
            label_string = fmt::sprintf("%s:%v", k, v)
        }
        ls = ls.appending(label_string)
    }
    sort::strings(ls)
    return strings::join(ls, " ")
}

// Profile.set_label sets the specified key to the specified value for all samples in the
// profile.
export function (p: &Profile).set_label(key: string, value: [string]) {
    for sample in p.sample {
        if sample.label == nil {
            sample.label = { key: value }
        } else {
            sample.label[key] = value
        }
    }
}

// Profile.remove_label removes all labels associated with the specified key for all
// samples in the profile.
export function (p: &Profile).remove_label(key: string) {
    for sample in p.sample {
        sample.label.remove(key)
    }
}

// Sample.has_label returns true if a sample has a label with indicated key and value.
export function (s: &Sample).has_label(key: string, value: string) -> boolean {
    return slices::contains(s.label[key], value)
}

// Profile.set_num_label sets the specified key to the specified value for all samples in the
// profile. "unit" is a slice that describes the units that each corresponding member
// of "values" is measured in (e.g. bytes or seconds).  If there is no relevant
// unit for a given value, that member of "unit" should be the empty string.
// "unit" must either have the same length as "value", or be nil.
export function (p: &Profile).set_num_label(key: string, value: [int64], unit_val: [string]) {
    for sample in p.sample {
        if sample.num_label == nil {
            sample.num_label = { key: value }
        } else {
            sample.num_label[key] = value
        }
        if sample.num_unit == nil {
            sample.num_unit = { key: unit_val }
        } else {
            sample.num_unit[key] = unit_val
        }
    }
}

// Profile.remove_num_label removes all numerical labels associated with the specified key for all
// samples in the profile.
export function (p: &Profile).remove_num_label(key: string) {
    for sample in p.sample {
        sample.num_label.remove(key)
        sample.num_unit.remove(key)
    }
}

// Sample.diff_base_sample returns true if a sample belongs to the diff base and false
// otherwise.
export function (mutable s: &Sample).diff_base_sample() -> boolean {
    return s.has_label("pprof::base", "true")
}

// Profile.scale multiplies all sample values in a profile by a constant and keeps
// only samples that have at least one non-zero value.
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

// Profile.scale_n multiplies each sample values in a sample by a different amount
// and keeps only samples that have at least one non-zero value.
export function (mutable p: &Profile).scale_n(ratios: [float]) -> Error {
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
    let mutable fill_idx = 0
    for s in p.sample {
        let mutable keep_sample = false
        for (i, v) in s.value {
            if ratios[i] != 1 {
                let val = math::round((v as float) * ratios[i]) as int64
                s.value[i] = val
                keep_sample = keep_sample or val != 0
            }
        }
        if keep_sample {
            p.sample[fill_idx] = s
            fill_idx += 1
        }
    }
    p.sample = p.sample[..<fill_idx]
    return nil
}

// Profile.has_functions determines if all locations in this profile have
// symbolized function information.
export function (p: &Profile).has_functions() -> boolean {
    for l in p.location {
        if l.mapping != nil and not l.mapping.has_functions {
            return false
        }
    }
    return true
}

// Profile.has_file_lines determines if all locations in this profile have
// symbolized file and line number information.
export function (p: &Profile).has_file_lines() -> boolean {
    for l in p.location {
        if l.mapping != nil and (not l.mapping.has_filenames or not l.mapping.has_line_numbers) {
            return false
        }
    }
    return true
}

// Mapping.unsymbolizable returns true if a mapping points to a binary for which
// locations can't be symbolized in principle, at least now. Examples are
// "[vdso]", "[vsyscall]" and some others, see the code.
export function (m: &Mapping).unsymbolizable() -> boolean {
    let name = filepath::base(m.file)
    when {
        strings::has_prefix(name, "[") => {
        }
        strings::has_prefix(name, "linux-vdso") => {
        }
        strings::has_prefix(m.file, "/dev/dri/") => {
        }
        m.file == "//anon" => {
        }
        m.file == "" => {
        }
        strings::has_prefix(m.file, "/memfd:") => {
        }
        _ => {
            return false
        }
    }
    return true
}

// Profile.copy makes a fully independent copy of a profile.
export function (p: &Profile).copy() -> &Profile {
    let mutable pp = &Profile {}
    {
        let err = unmarshal(serialize(p), pp)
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
