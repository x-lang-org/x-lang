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
// This file implements parsers to convert java legacy profiles into
// the profile.proto format.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/profile/legacy_java_profile.go
module profile

import bytes
import fmt
import io
import path.filepath
import regexp
import strconv
import strings

let mutable attribute_rx = regexp::must_compile("([\\w ]+)=([\\w ]+)")

let mutable java_sample_rx = regexp::must_compile(" *(\\d+) +(\\d+) +@ +([ x0-9a-f]*)")

let mutable java_location_rx = regexp::must_compile("^\\s*0x([[:xdigit:]]+)\\s+(.*)\\s*$")

let mutable java_location_file_line_rx = regexp::must_compile("^(.*)\\s+\\((.+):(-?[[:digit:]]+)\\)$")

let mutable java_location_path_rx = regexp::must_compile("^(.*)\\s+\\((.*)\\)$")

// java_cpu_profile returns a new Profile from profilez data.
// b is the profile bytes after the header, period is the profiling
// period, and parse is a function to parse 8-byte chunks from the
// profile in its native endianness.
function java_cpu_profile(mutable b: [byte], period: int64, parse: ([byte]) -> (uint64, [byte])) -> (&Profile, Error) {
    let mutable p = &Profile { period: period * 1000, period_type: &ValueType { type: "cpu", unit: "nanoseconds" }, sample_type: [&ValueType { type: "samples", unit: "count" }, &ValueType { type: "cpu", unit: "nanoseconds" }] }
    let mutable err: Error = nil
    let mutable locs: {uint64: &Location} = nil
    {
        (b, locs, err) = parse_cpu_samples(b, parse, false, p)
        if err != nil {
            return (nil, err)
        }
    }
    {
        err = parse_java_locations(b, locs, p)
        if err != nil {
            return (nil, err)
        }
    }
    {
        err = p.aggregate(true, true, true, true, false, false)
        if err != nil {
            return (nil, err)
        }
    }
    return (p, nil)
}

// parse_java_profile returns a new profile from heapz or contentionz
// data. b is the profile bytes after the header.
function parse_java_profile(mutable b: [byte]) -> (&Profile, Error) {
    let h = bytes::split_after_n(b, "\n" as [byte], 2)
    if h.length() < 2 {
        return (nil, err_unrecognized)
    }
    let mutable p = &Profile { period_type: &ValueType {} }
    let header = bytes::trim_space(h[0]) as string
    let mutable err: Error = nil
    let mutable p_type: string = ""
    when header is {
        "--- heapz 1 ---" => {
            p_type = "heap"
        }
        "--- contentionz 1 ---" => {
            p_type = "contention"
        }
        _ => {
            return (nil, err_unrecognized)
        }
    }
    {
        (b, err) = parse_java_header(p_type, h[1], p)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable locs: {uint64: &Location} = nil
    {
        (b, locs, err) = parse_java_samples(p_type, b, p)
        if err != nil {
            return (nil, err)
        }
    }
    {
        err = parse_java_locations(b, locs, p)
        if err != nil {
            return (nil, err)
        }
    }
    {
        err = p.aggregate(true, true, true, true, false, false)
        if err != nil {
            return (nil, err)
        }
    }
    return (p, nil)
}

// parse_java_header parses the attribute section on a java profile and
// populates a profile. Returns the remainder of the buffer after all
// attributes.
function parse_java_header(p_type: string, mutable b: [byte], mutable p: &Profile) -> ([byte], Error) {
    let mutable next_new_line = bytes::index_byte(b, '\n' as byte)
    while next_new_line != -1 {
        let line = bytes::trim_space(b[0..<next_new_line]) as string
        if line != "" {
            let h = attribute_rx.find_string_submatch(line)
            if h == nil {
                return (b, nil)
            }
            let attribute = strings::trim_space(h[1])
            let value = strings::trim_space(h[2])
            let mutable err: Error = nil
            when p_type + "/" + attribute is {
                "heap/format" | "cpu/format" | "contention/format" => {
                    if value != "java" {
                        return (nil, err_unrecognized)
                    }
                }
                "heap/resolution" => {
                    p.sample_type = [&ValueType { type: "inuse_objects", unit: "count" }, &ValueType { type: "inuse_space", unit: value }]
                }
                "contention/resolution" => {
                    p.sample_type = [&ValueType { type: "contentions", unit: "count" }, &ValueType { type: "delay", unit: value }]
                }
                "contention/sampling period" => {
                    p.period_type = &ValueType { type: "contentions", unit: "count" }
                    {
                        (p.period, err) = strconv::parse_int(value, 0, 64)
                        if err != nil {
                            return (nil, fmt::errorf("failed to parse attribute %s: %v", line, err))
                        }
                    }
                }
                "contention/ms since reset" => {
                    let (millis, err) = strconv::parse_int(value, 0, 64)
                    if err != nil {
                        return (nil, fmt::errorf("failed to parse attribute %s: %v", line, err))
                    }
                    p.duration_nanos = millis * 1000 * 1000
                }
                _ => {
                    return (nil, err_unrecognized)
                }
            }
        }
        b = b[next_new_line + 1..]
        next_new_line = bytes::index_byte(b, '\n' as byte)
    }
    return (b, nil)
}

// parse_java_samples parses the samples from a java profile and
// populates the Samples in a profile. Returns the remainder of the
// buffer after the samples.
function parse_java_samples(p_type: string, mutable b: [byte], mutable p: &Profile) -> ([byte], {uint64: &Location}, Error) {
    let mutable next_new_line = bytes::index_byte(b, '\n' as byte)
    let mutable locs = ({uint64: &Location})::new()
    while next_new_line != -1 {
        let line = bytes::trim_space(b[0..<next_new_line]) as string
        if line != "" {
            let sample = java_sample_rx.find_string_submatch(line)
            if sample == nil {
                return (b, locs, nil)
            }
            let mutable err: Error = nil
            let value1 = sample[2]
            let value2 = sample[1]
            let value3 = sample[3]
            let mutable addrs: [uint64] = nil
            (addrs, err) = parse_hex_addresses(value3)
            if err != nil {
                return (nil, nil, fmt::errorf("malformed sample: %s: %v", line, err))
            }
            let mutable sloc: [&Location] = nil
            for addr in addrs {
                let mutable loc = locs[addr]
                if locs[addr] == nil {
                    loc = &Location { address: addr }
                    p.location = p.location.appending(loc)
                    locs[addr] = loc
                }
                sloc = sloc.appending(loc)
            }
            let mutable s = &Sample { value: ([int64])::with_length(2), location: sloc }
            {
                (s.value[0], err) = strconv::parse_int(value1, 0, 64)
                if err != nil {
                    return (nil, nil, fmt::errorf("parsing sample %s: %v", line, err))
                }
            }
            {
                (s.value[1], err) = strconv::parse_int(value2, 0, 64)
                if err != nil {
                    return (nil, nil, fmt::errorf("parsing sample %s: %v", line, err))
                }
            }
            when p_type is {
                "heap" => {
                    const JAVA_HEAPZ_SAMPLING_RATE = 524288
                    if s.value[0] == 0 {
                        return (nil, nil, fmt::errorf("parsing sample %s: second value must be non-zero", line))
                    }
                    s.num_label = { "bytes": [s.value[1] / s.value[0]] }
                    (s.value[0], s.value[1]) = scale_heap_sample(s.value[0], s.value[1], JAVA_HEAPZ_SAMPLING_RATE)
                }
                "contention" => {
                    {
                        let period = p.period
                        if period != 0 {
                            s.value[0] = s.value[0] * p.period
                            s.value[1] = s.value[1] * p.period
                        }
                    }
                }
            }
            p.sample = p.sample.appending(s)
        }
        b = b[next_new_line + 1..]
        next_new_line = bytes::index_byte(b, '\n' as byte)
    }
    return (b, locs, nil)
}

// parse_java_locations parses the location information in a java
// profile and populates the Locations in a profile. It uses the
// location addresses from the profile as both the ID of each
// location.
function parse_java_locations(b: [byte], locs: {uint64: &Location}, mutable p: &Profile) -> Error {
    let mutable r = bytes::new_buffer(b)
    let mutable fns = ({string: &Function})::new()
    loop {
        let (mutable line, mutable err) = r.read_string('\n')
        if err != nil {
            if err != io::eof {
                return err
            }
            if line == "" {
                break
            }
        }
        {
            line = strings::trim_space(line)
            if line == "" {
                continue
            }
        }
        let jloc = java_location_rx.find_string_submatch(line)
        if jloc.length() != 3 {
            continue
        }
        let mutable addr: uint64 = 0
        (addr, err) = strconv::parse_uint(jloc[1], 16, 64)
        if err != nil {
            return fmt::errorf("parsing sample %s: %v", line, err)
        }
        let mutable loc = locs[addr]
        if loc == nil {
            continue
        }
        let mutable line_func: string = ""
        let mutable line_file: string = ""
        let mutable line_no: int64 = 0
        {
            let file_line = java_location_file_line_rx.find_string_submatch(jloc[2])
            if file_line.length() == 4 {
                (line_func, line_file) = (file_line[1], file_line[2])
                {
                    let (n, err) = strconv::parse_int(file_line[3], 10, 64)
                    if err == nil and n > 0 {
                        line_no = n
                    }
                }
            } else {
                {
                    let file_path = java_location_path_rx.find_string_submatch(jloc[2])
                    if file_path.length() == 3 {
                        (line_func, line_file) = (file_path[1], filepath::base(file_path[2]))
                    } else if strings::contains(jloc[2], "generated stub/JIT") {
                        line_func = "STUB"
                    } else {
                        line_func = jloc[2]
                    }
                }
            }
        }
        let mutable fn = fns[line_func]
        if fn == nil {
            fn = &Function { name: line_func, system_name: line_func, filename: line_file }
            fns[line_func] = fn
            p.function = p.function.appending(fn)
        }
        loc.line = [Line { function: fn, line: line_no }]
        loc.address = 0
    }
    p.remap_location_i_ds()
    p.remap_function_i_ds()
    p.remap_mapping_i_ds()
    return nil
}
