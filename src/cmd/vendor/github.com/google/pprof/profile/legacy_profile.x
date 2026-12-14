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
// This file implements parsers to convert legacy profiles into the
// profile.proto format.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/profile/legacy_profile.go
module profile

import bufio
import bytes
import fmt
import io
import math
import regexp
import strconv
import strings

let mutable count_start_re = regexp::must_compile("\\A(\\S+) profile: total \\d+\\z")

let mutable count_re = regexp::must_compile("\\A(\\d+) @(( 0x[0-9a-f]+)+)\\z")

let mutable heap_header_re = regexp::must_compile("heap profile: *(\\d+): *(\\d+) *\\[ *(\\d+): *(\\d+) *\\] *@ *(heap[_a-z0-9]*)/?(\\d*)")

let mutable heap_sample_re = regexp::must_compile("(-?\\d+): *(-?\\d+) *\\[ *(\\d+): *(\\d+) *] @([ x0-9a-f]*)")

let mutable contention_sample_re = regexp::must_compile("(\\d+) *(\\d+) @([ x0-9a-f]*)")

let mutable hex_number_re = regexp::must_compile("0x[0-9a-f]+")

let mutable growth_header_re = regexp::must_compile("heap profile: *(\\d+): *(\\d+) *\\[ *(\\d+): *(\\d+) *\\] @ growthz?")

let mutable fragmentation_header_re = regexp::must_compile("heap profile: *(\\d+): *(\\d+) *\\[ *(\\d+): *(\\d+) *\\] @ fragmentationz?")

let mutable threadz_start_re = regexp::must_compile("--- threadz \\d+ ---")

let mutable thread_start_re = regexp::must_compile("--- Thread ([[:xdigit:]]+) \\(name: (.*)/(\\d+)\\) stack: ---")

// Regular expressions to parse process mappings. Support the format used by Linux /proc/.../maps and other tools.
// Recommended format:
// Start   End     object file name     offset(optional)   linker build id
// 0x40000-0x80000 /path/to/binary      (@FF00)            abc123456
let space_digits = "\\s+[[:digit:]]+"

let hex_pair = "\\s+[[:xdigit:]]+:[[:xdigit:]]+"

let o_space = "\\s*"

// Capturing expressions.
let c_hex = "(?:0x)?([[:xdigit:]]+)"

let c_hex_range = "\\s*" + c_hex + "[\\s-]?" + o_space + c_hex + ":?"

let c_space_string = "(?:\\s+(\\S+))?"

let c_space_hex = "(?:\\s+([[:xdigit:]]+))?"

let c_space_at_offset = "(?:\\s+\\(@([[:xdigit:]]+)\\))?"

let c_perm = "(?:\\s+([-rwxp]+))?"

let mutable proc_maps_re = regexp::must_compile("^" + c_hex_range + c_perm + c_space_hex + hex_pair + space_digits + c_space_string)

let mutable brief_maps_re = regexp::must_compile("^" + c_hex_range + c_perm + c_space_string + c_space_at_offset + c_space_hex)

// Regular expression to parse log data, of the form:
// ... file:line] msg...
let mutable log_info_re = regexp::must_compile("^[^\\[\\]]+:[0-9]+]\\s")

function is_space_or_comment(line: string) -> boolean {
    let trimmed = strings::trim_space(line)
    return trimmed.length() == 0 or trimmed[0] == '#'
}

// parse_go_count parses a Go count profile (e.g., threadcreate or
// task) and returns a new Profile.
function parse_go_count(b: [byte]) -> (&Profile, Error) {
    let mutable s = bufio::new_scanner(bytes::new_buffer(b))
    while s.scan() and is_space_or_comment(s.text()) {
    }
    {
        let err = s.err()
        if err != nil {
            return (nil, err)
        }
    }
    let m = count_start_re.find_string_submatch(s.text())
    if m == nil {
        return (nil, err_unrecognized)
    }
    let profile_type = m[1]
    let mutable p = &Profile { period_type: &ValueType { type: profile_type, unit: "count" }, period: 1, sample_type: [&ValueType { type: profile_type, unit: "count" }] }
    let mutable locations = ({uint64: &Location})::new()
    while s.scan() {
        let line = s.text()
        if is_space_or_comment(line) {
            continue
        }
        if strings::has_prefix(line, "---") {
            break
        }
        let m = count_re.find_string_submatch(line)
        if m == nil {
            return (nil, err_malformed)
        }
        let (n, err) = strconv::parse_int(m[1], 0, 64)
        if err != nil {
            return (nil, err_malformed)
        }
        let fields = strings::fields(m[2])
        let mutable locs = ([&Location])::with_capacity(fields.length())
        for stk in fields {
            let (mutable addr, err) = strconv::parse_uint(stk, 0, 64)
            if err != nil {
                return (nil, err_malformed)
            }
            addr -= 1
            let mutable loc = locations[addr]
            if loc == nil {
                loc = &Location { address: addr }
                locations[addr] = loc
                p.location = p.location.appending(loc)
            }
            locs = locs.appending(loc)
        }
        p.sample = p.sample.appending(&Sample { location: locs, value: [n] })
    }
    {
        let err = s.err()
        if err != nil {
            return (nil, err)
        }
    }
    {
        let err = parse_additional_sections(s, p)
        if err != nil {
            return (nil, err)
        }
    }
    return (p, nil)
}

// Profile.remap_location_i_ds ensures there is a location for each address
// referenced by a sample, and remaps the samples to point to the new
// location ids.
function (mutable p: &Profile).remap_location_i_ds() {
    let mutable seen = ({&Location: boolean})::with_capacity(p.location.length())
    let mutable locs: [&Location] = nil
    for s in p.sample {
        for l in s.location {
            if seen[l] {
                continue
            }
            l.id = (locs.length() + 1) as uint64
            locs = locs.appending(l)
            seen[l] = true
        }
    }
    p.location = locs
}

function (mutable p: &Profile).remap_function_i_ds() {
    let mutable seen = ({&Function: boolean})::with_capacity(p.function.length())
    let mutable fns: [&Function] = nil
    for l in p.location {
        for ln in l.line {
            let mutable fn = ln.function
            if fn == nil or seen[fn] {
                continue
            }
            fn.id = (fns.length() + 1) as uint64
            fns = fns.appending(fn)
            seen[fn] = true
        }
    }
    p.function = fns
}

// Profile.remap_mapping_i_ds matches location addresses with existing mappings
// and updates them appropriately. This is O(N*M), if this ever shows
// up as a bottleneck, evaluate sorting the mappings and doing a
// binary search, which would make it O(N*log(M)).
function (mutable p: &Profile).remap_mapping_i_ds() {
    if p.mapping.length() > 0 {
        {
            let m = p.mapping[0]
            if strings::has_prefix(m.file, "/anon_hugepage") {
                if p.mapping.length() > 1 and m.limit == p.mapping[1].start {
                    p.mapping = p.mapping[1..]
                }
            }
        }
    }
    if p.mapping.length() > 0 {
        const EXPECTED_START = 0x400000
        {
            let mutable m = p.mapping[0]
            if m.start - m.offset == EXPECTED_START {
                m.start = EXPECTED_START
                m.offset = 0
            }
        }
    }
    let mutable fake: &Mapping = nil
    label 'next_location:
    for l in p.location {
        let a = l.address
        if l.mapping != nil or a == 0 {
            continue
        }
        for m in p.mapping {
            if m.start <= a and a < m.limit {
                l.mapping = m
                continue 'next_location
            }
        }
        for m in p.mapping {
            if m.offset != 0 and m.start - m.offset <= a and a < m.start {
                m.start -= m.offset
                m.offset = 0
                l.mapping = m
                continue 'next_location
            }
        }
        if fake == nil {
            fake = &Mapping { id: 1, limit: ~(0 as uint64) }
            p.mapping = p.mapping.appending(fake)
        }
        l.mapping = fake
    }
    for (i, m) in p.mapping {
        m.id = (i + 1) as uint64
    }
}

let cpu_ints: [([byte]) -> (uint64, [byte])] = [get32l, get32b, get64l, get64b]

function get32l(b: [byte]) -> (uint64, [byte]) {
    if b.length() < 4 {
        return (0, nil)
    }
    return ((b[0] as uint64) | ((b[1] as uint64) << 8) | ((b[2] as uint64) << 16) | ((b[3] as uint64) << 24), b[4..])
}

function get32b(b: [byte]) -> (uint64, [byte]) {
    if b.length() < 4 {
        return (0, nil)
    }
    return ((b[3] as uint64) | ((b[2] as uint64) << 8) | ((b[1] as uint64) << 16) | ((b[0] as uint64) << 24), b[4..])
}

function get64l(b: [byte]) -> (uint64, [byte]) {
    if b.length() < 8 {
        return (0, nil)
    }
    return ((b[0] as uint64) | ((b[1] as uint64) << 8) | ((b[2] as uint64) << 16) | ((b[3] as uint64) << 24) | ((b[4] as uint64) << 32) | ((b[5] as uint64) << 40) | ((b[6] as uint64) << 48) | ((b[7] as uint64) << 56), b[8..])
}

function get64b(b: [byte]) -> (uint64, [byte]) {
    if b.length() < 8 {
        return (0, nil)
    }
    return ((b[7] as uint64) | ((b[6] as uint64) << 8) | ((b[5] as uint64) << 16) | ((b[4] as uint64) << 24) | ((b[3] as uint64) << 32) | ((b[2] as uint64) << 40) | ((b[1] as uint64) << 48) | ((b[0] as uint64) << 56), b[8..])
}

// parse_cpu parses a profilez legacy profile and returns a newly
// populated Profile.
// The general format for profilez samples is a sequence of words in
// binary format. The first words are a header with the following data:
// 1st word -- 0
// 2nd word -- 3
// 3rd word -- 0 if a c++ application, 1 if a java application.
// 4th word -- Sampling period (in microseconds).
// 5th word -- Padding.
function parse_cpu(mutable b: [byte]) -> (&Profile, Error) {
    let mutable parse: ([byte]) -> (uint64, [byte]) = nil
    let mutable n1: uint64 = 0
    let mutable n2: uint64 = 0
    let mutable n3: uint64 = 0
    let mutable n4: uint64 = 0
    let mutable n5: uint64 = 0
    for _range_v in cpu_ints {
        parse = _range_v
        let mutable tmp: [byte] = nil
        (n1, tmp) = parse(b)
        (n2, tmp) = parse(tmp)
        (n3, tmp) = parse(tmp)
        (n4, tmp) = parse(tmp)
        (n5, tmp) = parse(tmp)
        if tmp != nil and n1 == 0 and n2 == 3 and n3 == 0 and n4 > 0 and n5 == 0 {
            b = tmp
            return cpu_profile(b, n4 as int64, parse)
        }
        if tmp != nil and n1 == 0 and n2 == 3 and n3 == 1 and n4 > 0 and n5 == 0 {
            b = tmp
            return java_cpu_profile(b, n4 as int64, parse)
        }
    }
    return (nil, err_unrecognized)
}

// cpu_profile returns a new Profile from C++ profilez data.
// b is the profile bytes after the header, period is the profiling
// period, and parse is a function to parse 8-byte chunks from the
// profile in its native endianness.
function cpu_profile(mutable b: [byte], period: int64, parse: ([byte]) -> (uint64, [byte])) -> (&Profile, Error) {
    let mutable p = &Profile { period: period * 1000, period_type: &ValueType { type: "cpu", unit: "nanoseconds" }, sample_type: [&ValueType { type: "samples", unit: "count" }, &ValueType { type: "cpu", unit: "nanoseconds" }] }
    let mutable err: Error = nil
    {
        (b, _, err) = parse_cpu_samples(b, parse, true, p)
        if err != nil {
            return (nil, err)
        }
    }
    let maxiter = 2
    let similar_samples = 32
    let margin = p.sample.length() / similar_samples
    {
        let mutable iter = 0
        while iter < maxiter {
            let mutable addr1 = ({uint64: integer})::new()
            for s in p.sample {
                if s.location.length() > 1 {
                    let a = s.location[1].address
                    addr1[a] = addr1[a] + 1
                }
            }
            for (id1, count) in addr1 {
                if count >= p.sample.length() - margin {
                    for s in p.sample {
                        if s.location.length() > 1 and s.location[1].address == id1 {
                            s.location = s.location[..<1].extend(s.location[2..])
                        }
                    }
                    break
                }
            }
            iter += 1
        }
    }
    {
        let err = p.parse_memory_map(bytes::new_buffer(b))
        if err != nil {
            return (nil, err)
        }
    }
    cleanup_duplicate_locations(p)
    return (p, nil)
}

function cleanup_duplicate_locations(p: &Profile) {
    for s in p.sample {
        if s.location.length() > 1 and s.location[0].address == s.location[1].address + 1 {
            s.location = s.location[..<1].extend(s.location[2..])
        }
    }
}

// parse_cpu_samples parses a collection of profilez samples from a
// profile.
// profilez samples are a repeated sequence of stack frames of the
// form:
// 1st word -- The number of times this stack was encountered.
// 2nd word -- The size of the stack (StackSize).
// 3rd word -- The first address on the stack.
// ...
// StackSize + 2 -- The last address on the stack
// The last stack trace is of the form:
// 1st word -- 0
// 2nd word -- 1
// 3rd word -- 0
// Addresses from stack traces may point to the next instruction after
// each call. Optionally adjust by -1 to land somewhere on the actual
// call (except for the leaf, which is not a call).
function parse_cpu_samples(mutable b: [byte], parse: ([byte]) -> (uint64, [byte]), adjust: boolean, mutable p: &Profile) -> ([byte], {uint64: &Location}, Error) {
    let mutable locs = ({uint64: &Location})::new()
    while b.length() > 0 {
        let mutable count: uint64 = 0
        let mutable nstk: uint64 = 0
        (count, b) = parse(b)
        (nstk, b) = parse(b)
        if b == nil or nstk > (b.length() / 4) as uint64 {
            return (nil, nil, err_unrecognized)
        }
        let mutable sloc: [&Location] = nil
        let mutable addrs = ([uint64])::with_length(nstk)
        {
            let mutable i = 0
            while i < nstk as integer {
                (addrs[i], b) = parse(b)
                i += 1
            }
        }
        if count == 0 and nstk == 1 and addrs[0] == 0 {
            break
        }
        for (i, addr) in addrs {
            if adjust and i > 0 {
                addr -= 1
            }
            let mutable loc = locs[addr]
            if loc == nil {
                loc = &Location { address: addr }
                locs[addr] = loc
                p.location = p.location.appending(loc)
            }
            sloc = sloc.appending(loc)
        }
        p.sample = p.sample.appending(&Sample { value: [count as int64, (count as int64) * p.period], location: sloc })
    }
    return (b, locs, nil)
}

// parse_heap parses a heapz legacy or a growthz profile and
// returns a newly populated Profile.
function parse_heap(b: [byte]) -> (&Profile, Error) {
    let mutable p: &Profile = nil
    let mutable err: Error = nil
    let mutable s = bufio::new_scanner(bytes::new_buffer(b))
    if not s.scan() {
        {
            let err = s.err()
            if err != nil {
                return (nil, err)
            }
        }
        return (nil, err_unrecognized)
    }
    p = &Profile {}
    let mutable sampling = ""
    let mutable has_alloc = false
    let line = s.text()
    p.period_type = &ValueType { type: "space", unit: "bytes" }
    {
        let mutable header = heap_header_re.find_string_submatch(line)
        if header != nil {
            (sampling, p.period, has_alloc, err) = parse_heap_header(line)
            if err != nil {
                return (nil, err)
            }
        } else {
            {
                header = growth_header_re.find_string_submatch(line)
                if header != nil {
                    p.period = 1
                } else {
                    {
                        header = fragmentation_header_re.find_string_submatch(line)
                        if header != nil {
                            p.period = 1
                        } else {
                            return (nil, err_unrecognized)
                        }
                    }
                }
            }
        }
    }
    if has_alloc {
        p.sample_type = [&ValueType { type: "alloc_objects", unit: "count" }, &ValueType { type: "alloc_space", unit: "bytes" }, &ValueType { type: "inuse_objects", unit: "count" }, &ValueType { type: "inuse_space", unit: "bytes" }]
    } else {
        p.sample_type = [&ValueType { type: "objects", unit: "count" }, &ValueType { type: "space", unit: "bytes" }]
    }
    let mutable locs = ({uint64: &Location})::new()
    while s.scan() {
        let line = strings::trim_space(s.text())
        if is_space_or_comment(line) {
            continue
        }
        if is_memory_map_sentinel(line) {
            break
        }
        let (value, blocksize, addrs, err) = parse_heap_sample(line, p.period, sampling, has_alloc)
        if err != nil {
            return (nil, err)
        }
        let mutable sloc: [&Location] = nil
        for addr in addrs {
            addr -= 1
            let mutable loc = locs[addr]
            if locs[addr] == nil {
                loc = &Location { address: addr }
                p.location = p.location.appending(loc)
                locs[addr] = loc
            }
            sloc = sloc.appending(loc)
        }
        p.sample = p.sample.appending(&Sample { value: value, location: sloc, num_label: { "bytes": [blocksize] } })
    }
    {
        let err = s.err()
        if err != nil {
            return (nil, err)
        }
    }
    {
        let err = parse_additional_sections(s, p)
        if err != nil {
            return (nil, err)
        }
    }
    return (p, nil)
}

function parse_heap_header(line: string) -> (string, int64, boolean, Error) {
    let mutable period: int64 = 0
    let mutable has_alloc: boolean = false
    let mutable err: Error = nil
    let header = heap_header_re.find_string_submatch(line)
    if header == nil {
        return ("", 0, false, err_unrecognized)
    }
    if header[6].length() > 0 {
        {
            (period, err) = strconv::parse_int(header[6], 10, 64)
            if err != nil {
                return ("", 0, false, err_unrecognized)
            }
        }
    }
    if (header[3] != header[1] and header[3] != "0") or (header[4] != header[2] and header[4] != "0") {
        has_alloc = true
    }
    when header[5] is {
        "heapz_v2" | "heap_v2" => {
            return ("v2", period, has_alloc, nil)
        }
        "heapprofile" => {
            return ("", 1, has_alloc, nil)
        }
        "heap" => {
            return ("v2", period / 2, has_alloc, nil)
        }
        _ => {
            return ("", 0, false, err_unrecognized)
        }
    }
}

// parse_heap_sample parses a single row from a heap profile into a new Sample.
function parse_heap_sample(line: string, rate: int64, sampling: string, include_alloc: boolean) -> ([int64], int64, [uint64], Error) {
    let mutable value: [int64] = nil
    let mutable blocksize: int64 = 0
    let mutable addrs: [uint64] = nil
    let mutable err: Error = nil
    let sample_data = heap_sample_re.find_string_submatch(line)
    if sample_data.length() != 6 {
        return (nil, 0, nil, fmt::errorf("unexpected number of sample values: got %d, want 6", sample_data.length()))
    }
    let add_values = function(count_string: string, size_string: string, label: string) -> Error {
        let (mutable count, mutable err) = strconv::parse_int(count_string, 10, 64)
        if err != nil {
            return fmt::errorf("malformed sample: %s: %v", line, err)
        }
        let mutable size: int64 = 0
        (size, err) = strconv::parse_int(size_string, 10, 64)
        if err != nil {
            return fmt::errorf("malformed sample: %s: %v", line, err)
        }
        if count == 0 and size != 0 {
            return fmt::errorf("%s count was 0 but %s bytes was %d", label, label, size)
        }
        if count != 0 {
            blocksize = size / count
            if sampling == "v2" {
                (count, size) = scale_heap_sample(count, size, rate)
            }
        }
        value = value.appending_all([count, size])
        return nil
    }
    if include_alloc {
        {
            let err = add_values(sample_data[3], sample_data[4], "allocation")
            if err != nil {
                return (nil, 0, nil, err)
            }
        }
    }
    {
        let err = add_values(sample_data[1], sample_data[2], "inuse")
        if err != nil {
            return (nil, 0, nil, err)
        }
    }
    (addrs, err) = parse_hex_addresses(sample_data[5])
    if err != nil {
        return (nil, 0, nil, fmt::errorf("malformed sample: %s: %v", line, err))
    }
    return (value, blocksize, addrs, nil)
}

// parse_hex_addresses extracts hex numbers from a string, attempts to convert
// each to an unsigned 64-bit number and returns the resulting numbers as a
// slice, or an error if the string contains hex numbers which are too large to
// handle (which means a malformed profile).
function parse_hex_addresses(s: string) -> ([uint64], Error) {
    let hex_strings = hex_number_re.find_all_string(s, -1)
    let mutable addrs: [uint64] = nil
    for s in hex_strings {
        {
            let (addr, err) = strconv::parse_uint(s, 0, 64)
            if err == nil {
                addrs = addrs.appending(addr)
            } else {
                return (nil, fmt::errorf("failed to parse as hex 64-bit number: %s", s))
            }
        }
    }
    return (addrs, nil)
}

// scale_heap_sample adjusts the data from a heapz Sample to
// account for its probability of appearing in the collected
// data. heapz profiles are a sampling of the memory allocations
// requests in a program. We estimate the unsampled value by dividing
// each collected sample by its probability of appearing in the
// profile. heapz v2 profiles rely on a poisson process to determine
// which samples to collect, based on the desired average collection
// rate R. The probability of a sample of size S to appear in that
// profile is 1-exp(-S/R).
function scale_heap_sample(count: int64, size: int64, rate: int64) -> (int64, int64) {
    if count == 0 or size == 0 {
        return (0, 0)
    }
    if rate <= 1 {
        return (count, size)
    }
    let avg_size = (size as float) / (count as float)
    let scale = 1 / (1 - math::exp(-avg_size / (rate as float)))
    return (((count as float) * scale) as int64, ((size as float) * scale) as int64)
}

// parse_contention parses a mutex or contention profile. There are 2 cases:
// "--- contentionz " for legacy C++ profiles (and backwards compatibility)
// "--- mutex:" or "--- contention:" for profiles generated by the Go runtime.
function parse_contention(b: [byte]) -> (&Profile, Error) {
    let mutable s = bufio::new_scanner(bytes::new_buffer(b))
    if not s.scan() {
        {
            let err = s.err()
            if err != nil {
                return (nil, err)
            }
        }
        return (nil, err_unrecognized)
    }
    {
        let l = s.text()
        when {
            strings::has_prefix(l, "--- contentionz ") => {
            }
            strings::has_prefix(l, "--- mutex:") => {
            }
            strings::has_prefix(l, "--- contention:") => {
            }
            _ => {
                return (nil, err_unrecognized)
            }
        }
    }
    let mutable p = &Profile { period_type: &ValueType { type: "contentions", unit: "count" }, period: 1, sample_type: [&ValueType { type: "contentions", unit: "count" }, &ValueType { type: "delay", unit: "nanoseconds" }] }
    let mutable cpu_hz: int64 = 0
    // Parse text of the form "attribute = value" before the samples.
    const DELIMITER = "="
    while s.scan() {
        let mutable line = s.text()
        {
            line = strings::trim_space(line)
            if is_space_or_comment(line) {
                continue
            }
        }
        if strings::has_prefix(line, "---") {
            break
        }
        let attr = strings::split_n(line, DELIMITER, 2)
        if attr.length() != 2 {
            break
        }
        let key = strings::trim_space(attr[0])
        let val = strings::trim_space(attr[1])
        let mutable err: Error = nil
        when key is {
            "cycles/second" => {
                {
                    (cpu_hz, err) = strconv::parse_int(val, 0, 64)
                    if err != nil {
                        return (nil, err_unrecognized)
                    }
                }
            }
            "sampling period" => {
                {
                    (p.period, err) = strconv::parse_int(val, 0, 64)
                    if err != nil {
                        return (nil, err_unrecognized)
                    }
                }
            }
            "ms since reset" => {
                let (ms, err) = strconv::parse_int(val, 0, 64)
                if err != nil {
                    return (nil, err_unrecognized)
                }
                p.duration_nanos = ms * 1000 * 1000
            }
            "format" => {
                return (nil, err_unrecognized)
            }
            "resolution" => {
                return (nil, err_unrecognized)
            }
            "discarded samples" => {
            }
            _ => {
                return (nil, err_unrecognized)
            }
        }
    }
    {
        let err = s.err()
        if err != nil {
            return (nil, err)
        }
    }
    let mutable locs = ({uint64: &Location})::new()
    loop {
        let line = strings::trim_space(s.text())
        if strings::has_prefix(line, "---") {
            break
        }
        if not is_space_or_comment(line) {
            let (value, addrs, err) = parse_contention_sample(line, p.period, cpu_hz)
            if err != nil {
                return (nil, err)
            }
            let mutable sloc: [&Location] = nil
            for addr in addrs {
                addr -= 1
                let mutable loc = locs[addr]
                if locs[addr] == nil {
                    loc = &Location { address: addr }
                    p.location = p.location.appending(loc)
                    locs[addr] = loc
                }
                sloc = sloc.appending(loc)
            }
            p.sample = p.sample.appending(&Sample { value: value, location: sloc })
        }
        if not s.scan() {
            break
        }
    }
    {
        let err = s.err()
        if err != nil {
            return (nil, err)
        }
    }
    {
        let err = parse_additional_sections(s, p)
        if err != nil {
            return (nil, err)
        }
    }
    return (p, nil)
}

// parse_contention_sample parses a single row from a contention profile
// into a new Sample.
function parse_contention_sample(line: string, period: int64, cpu_hz: int64) -> ([int64], [uint64], Error) {
    let mutable value: [int64] = nil
    let mutable addrs: [uint64] = nil
    let mutable err: Error = nil
    let sample_data = contention_sample_re.find_string_submatch(line)
    if sample_data == nil {
        return (nil, nil, err_unrecognized)
    }
    let mutable v1: int64 = 0
    (v1, err) = strconv::parse_int(sample_data[1], 10, 64)
    if err != nil {
        return (nil, nil, fmt::errorf("malformed sample: %s: %v", line, err))
    }
    let mutable v2: int64 = 0
    (v2, err) = strconv::parse_int(sample_data[2], 10, 64)
    if err != nil {
        return (nil, nil, fmt::errorf("malformed sample: %s: %v", line, err))
    }
    if period > 0 {
        if cpu_hz > 0 {
            let cpu_g_hz = (cpu_hz as float) / 1e9
            v1 = ((v1 as float) * (period as float) / cpu_g_hz) as int64
        }
        v2 = v2 * period
    }
    value = [v2, v1]
    (addrs, err) = parse_hex_addresses(sample_data[3])
    if err != nil {
        return (nil, nil, fmt::errorf("malformed sample: %s: %v", line, err))
    }
    return (value, addrs, nil)
}

// parse_thread parses a Threadz profile and returns a new Profile.
function parse_thread(b: [byte]) -> (&Profile, Error) {
    let mutable s = bufio::new_scanner(bytes::new_buffer(b))
    while s.scan() and is_space_or_comment(s.text()) {
    }
    let mutable line = s.text()
    {
        let m = threadz_start_re.find_string_submatch(line)
        if m != nil {
            while s.scan() {
                {
                    line = s.text()
                    if is_memory_map_sentinel(line) or strings::has_prefix(line, "-") {
                        break
                    }
                }
            }
        } else {
            {
                let t = thread_start_re.find_string_submatch(line)
                if t.length() != 4 {
                    return (nil, err_unrecognized)
                }
            }
        }
    }
    let mutable p = &Profile { sample_type: [&ValueType { type: "thread", unit: "count" }], period_type: &ValueType { type: "thread", unit: "count" }, period: 1 }
    let mutable locs = ({uint64: &Location})::new()
    while not is_memory_map_sentinel(line) {
        if strings::has_prefix(line, "---- no stack trace for") {
            break
        }
        {
            let t = thread_start_re.find_string_submatch(line)
            if t.length() != 4 {
                return (nil, err_unrecognized)
            }
        }
        let mutable addrs: [uint64] = nil
        let mutable err: Error = nil
        (line, addrs, err) = parse_thread_sample(s)
        if err != nil {
            return (nil, err)
        }
        if addrs.length() == 0 {
            if p.sample.length() > 0 {
                let mutable s = p.sample[p.sample.length() - 1]
                s.value[0] += 1
            }
            continue
        }
        let mutable sloc: [&Location] = nil
        for (i, addr) in addrs {
            if i > 0 {
                addr -= 1
            }
            let mutable loc = locs[addr]
            if locs[addr] == nil {
                loc = &Location { address: addr }
                p.location = p.location.appending(loc)
                locs[addr] = loc
            }
            sloc = sloc.appending(loc)
        }
        p.sample = p.sample.appending(&Sample { value: [1], location: sloc })
    }
    {
        let err = parse_additional_sections(s, p)
        if err != nil {
            return (nil, err)
        }
    }
    cleanup_duplicate_locations(p)
    return (p, nil)
}

// parse_thread_sample parses a symbolized or unsymbolized stack trace.
// Returns the first line after the traceback, the sample (or nil if
// it hits a 'same-as-previous' marker) and an error.
function parse_thread_sample(mutable s: &bufio::Scanner) -> (string, [uint64], Error) {
    let mutable addrs: [uint64] = nil
    let mutable line: string = ""
    let mutable same_as_previous = false
    while s.scan() {
        line = strings::trim_space(s.text())
        if line == "" {
            continue
        }
        if strings::has_prefix(line, "---") {
            break
        }
        if strings::contains(line, "same as previous thread") {
            same_as_previous = true
            continue
        }
        let (cur_addrs, err) = parse_hex_addresses(line)
        if err != nil {
            return ("", nil, fmt::errorf("malformed sample: %s: %v", line, err))
        }
        addrs = addrs.extend(cur_addrs)
    }
    {
        let err = s.err()
        if err != nil {
            return ("", nil, err)
        }
    }
    if same_as_previous {
        return (line, nil, nil)
    }
    return (line, addrs, nil)
}

// parse_additional_sections parses any additional sections in the
// profile, ignoring any unrecognized sections.
function parse_additional_sections(mutable s: &bufio::Scanner, mutable p: &Profile) -> Error {
    while not is_memory_map_sentinel(s.text()) and s.scan() {
    }
    {
        let err = s.err()
        if err != nil {
            return err
        }
    }
    return p.parse_memory_map_from_scanner(s)
}

// parse_proc_maps parses a memory map in the format of /proc/self/maps.
// ParseMemoryMap should be called after setting on a profile to
// associate locations to the corresponding mapping based on their
// address.
export function parse_proc_maps(rd: io::Reader) -> ([&Mapping], Error) {
    let s = bufio::new_scanner(rd)
    return parse_proc_maps_from_scanner(s)
}

function parse_proc_maps_from_scanner(mutable s: &bufio::Scanner) -> ([&Mapping], Error) {
    let mutable mapping: [&Mapping] = nil
    let mutable attrs: [string] = nil
    const DELIMITER = "="
    let mutable r = strings::new_replacer()
    while s.scan() {
        let line = r.replace(remove_logging_info(s.text()))
        let (m, err) = parse_mapping_entry(line)
        if err != nil {
            if err == err_unrecognized {
                {
                    let attr = strings::split_n(line, DELIMITER, 2)
                    if attr.length() == 2 {
                        attrs = attrs.appending_all(["$" + strings::trim_space(attr[0]), strings::trim_space(attr[1])])
                        r = strings::new_replacer(attrs...)
                    }
                }
                continue
            }
            return (nil, err)
        }
        if m == nil {
            continue
        }
        mapping = mapping.appending(m)
    }
    {
        let err = s.err()
        if err != nil {
            return (nil, err)
        }
    }
    return (mapping, nil)
}

// remove_logging_info detects and removes log prefix entries generated
// by the glog package. If no logging prefix is detected, the string
// is returned unmodified.
function remove_logging_info(line: string) -> string {
    {
        let match = log_info_re.find_string_index(line)
        if match != nil {
            return line[match[1]..]
        }
    }
    return line
}

// Profile.parse_memory_map parses a memory map in the format of
// /proc/self/maps, and overrides the mappings in the current profile.
// It renumbers the samples and locations in the profile correspondingly.
export function (mutable p: &Profile).parse_memory_map(rd: io::Reader) -> Error {
    return p.parse_memory_map_from_scanner(bufio::new_scanner(rd))
}

// Profile.parse_memory_map_from_scanner parses a memory map in the format of
// /proc/self/maps or a variety of legacy format, and overrides the
// mappings in the current profile.  It renumbers the samples and
// locations in the profile correspondingly.
export function (mutable p: &Profile).parse_memory_map_from_scanner(s: &bufio::Scanner) -> Error {
    let (mapping, err) = parse_proc_maps_from_scanner(s)
    if err != nil {
        return err
    }
    p.mapping = p.mapping.extend(mapping)
    p.massage_mappings()
    p.remap_location_i_ds()
    p.remap_function_i_ds()
    p.remap_mapping_i_ds()
    return nil
}

function parse_mapping_entry(l: string) -> (&Mapping, Error) {
    let mutable start: string = ""
    let mutable end: string = ""
    let mutable perm: string = ""
    let mutable file: string = ""
    let mutable offset: string = ""
    let mutable build_id: string = ""
    {
        let me = proc_maps_re.find_string_submatch(l)
        if me.length() == 6 {
            (start, end, perm, offset, file) = (me[1], me[2], me[3], me[4], me[5])
        } else {
            {
                let me = brief_maps_re.find_string_submatch(l)
                if me.length() == 7 {
                    (start, end, perm, file, offset, build_id) = (me[1], me[2], me[3], me[4], me[5], me[6])
                } else {
                    return (nil, err_unrecognized)
                }
            }
        }
    }
    let mutable err: Error = nil
    let mutable mapping = &Mapping { file: file, build_id: build_id }
    if perm != "" and not strings::contains(perm, "x") {
        return (nil, nil)
    }
    {
        (mapping.start, err) = strconv::parse_uint(start, 16, 64)
        if err != nil {
            return (nil, err_unrecognized)
        }
    }
    {
        (mapping.limit, err) = strconv::parse_uint(end, 16, 64)
        if err != nil {
            return (nil, err_unrecognized)
        }
    }
    if offset != "" {
        {
            (mapping.offset, err) = strconv::parse_uint(offset, 16, 64)
            if err != nil {
                return (nil, err_unrecognized)
            }
        }
    }
    return (mapping, nil)
}

let memory_map_sentinels = ["--- Memory map: ---", "MAPPED_LIBRARIES:"]

// is_memory_map_sentinel returns true if the string contains one of the
// known sentinels for memory map information.
function is_memory_map_sentinel(line: string) -> boolean {
    for s in memory_map_sentinels {
        if strings::contains(line, s) {
            return true
        }
    }
    return false
}

function (mutable p: &Profile).add_legacy_frame_info() {
    when {
        is_profile_type(p, heapz_sample_types) => {
            (p.drop_frames, p.keep_frames) = (alloc_rx_str, alloc_skip_rx_str)
        }
        is_profile_type(p, contentionz_sample_types) => {
            (p.drop_frames, p.keep_frames) = (lock_rx_str, "")
        }
        _ => {
            (p.drop_frames, p.keep_frames) = (cpu_profiler_rx_str, "")
        }
    }
}

let heapz_sample_types: [[string]] = [
    ["allocations", "size"], ["objects", "space"], ["inuse_objects", "inuse_space"],
    ["alloc_objects", "alloc_space"],
    ["alloc_objects", "alloc_space", "inuse_objects", "inuse_space"]
]

let contentionz_sample_types: [[string]] = [["contentions", "delay"]]

function is_profile_type(p: &Profile, types: [[string]]) -> boolean {
    let st = p.sample_type
    label 'next_type:
    for t in types {
        if st.length() != t.length() {
            continue
        }
        for i in 0..<st.length() {
            if st[i].type != t[i] {
                continue 'next_type
            }
        }
        return true
    }
    return false
}

let alloc_rx_str = strings::join([
    "calloc", "cfree", "malloc", "free", "memalign", "do_memalign", "(__)?posix_memalign",
    "pvalloc", "valloc", "realloc", "tcmalloc::.*", "tc_calloc", "tc_cfree", "tc_malloc",
    "tc_free", "tc_memalign", "tc_posix_memalign", "tc_pvalloc", "tc_valloc", "tc_realloc",
    "tc_new", "tc_delete", "tc_newarray", "tc_deletearray", "tc_new_nothrow",
    "tc_newarray_nothrow", "malloc_zone_malloc", "malloc_zone_calloc", "malloc_zone_valloc",
    "malloc_zone_realloc", "malloc_zone_memalign", "malloc_zone_free", "runtime\\..*",
    "BaseArena::.*", "(::)?do_malloc_no_errno", "(::)?do_malloc_pages", "(::)?do_malloc",
    "DoSampledAllocation", "MallocedMemBlock::MallocedMemBlock", "_M_allocate",
    "__builtin_(vec_)?delete", "__builtin_(vec_)?new", "__gnu_cxx::new_allocator::allocate",
    "__libc_malloc", "__malloc_alloc_template::allocate", "allocate", "cpp_alloc",
    "operator new(\\[\\])?", "simple_alloc::allocate"
], "|")

let alloc_skip_rx_str = strings::join(["runtime\\.panic", "runtime\\.reflectcall", "runtime\\.call[0-9]*"], "|")

let cpu_profiler_rx_str = strings::join([
    "ProfileData::Add", "ProfileData::prof_handler", "CpuProfiler::prof_handler",
    "__pthread_sighandler", "__restore"
], "|")

let lock_rx_str = strings::join([
    "RecordLockProfileData", "(base::)?RecordLockProfileData.*",
    "(base::)?SubmitMutexProfileData.*", "(base::)?SubmitSpinLockProfileData.*",
    "(base::Mutex::)?AwaitCommon.*", "(base::Mutex::)?Unlock.*",
    "(base::Mutex::)?UnlockSlow.*", "(base::Mutex::)?ReaderUnlock.*",
    "(base::MutexLock::)?~MutexLock.*", "(Mutex::)?AwaitCommon.*", "(Mutex::)?Unlock.*",
    "(Mutex::)?UnlockSlow.*", "(Mutex::)?ReaderUnlock.*", "(MutexLock::)?~MutexLock.*",
    "(SpinLock::)?Unlock.*", "(SpinLock::)?SlowUnlock.*", "(SpinLockHolder::)?~SpinLockHolder.*"
], "|")
