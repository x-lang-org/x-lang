// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/pgo/deserialize.go
module pgo

import bufio
import fmt
import io
import strconv
import strings

// is_serialized returns true if r is a serialized Profile.
// IsSerialized only peeks at r, so seeking back after calling is not
// necessary.
export function is_serialized(mutable r: &bufio::Reader) -> (boolean, Error) {
    let (hdr, err) = r.peek(SERIALIZATION_HEADER.length())
    if err == io::eof {
        return (false, nil)
    } else if err != nil {
        return (false, fmt::errorf("error reading profile header: %w", err))
    }
    return (hdr as string == SERIALIZATION_HEADER, nil)
}

// from_serialized parses a profile from serialization output of Profile.WriteTo.
export function from_serialized(r: io::Reader) -> (&Profile, Error) {
    let mutable d = empty_profile()
    let mutable scanner = bufio::new_scanner(r)
    scanner.split(bufio::scan_lines)
    if not scanner.scan() {
        {
            let err = scanner.err()
            if err != nil {
                return (nil, fmt::errorf("error reading preprocessed profile: %w", err))
            }
        }
        return (nil, fmt::errorf("preprocessed profile missing header"))
    }
    {
        let got_hdr = scanner.text() + "\n"
        if got_hdr != SERIALIZATION_HEADER {
            return (nil, fmt::errorf("preprocessed profile malformed header; got %q want %q", got_hdr, SERIALIZATION_HEADER))
        }
    }
    while scanner.scan() {
        let mutable read_str = scanner.text()
        let caller_name = read_str
        if not scanner.scan() {
            {
                let err = scanner.err()
                if err != nil {
                    return (nil, fmt::errorf("error reading preprocessed profile: %w", err))
                }
            }
            return (nil, fmt::errorf("preprocessed profile entry missing callee"))
        }
        let callee_name = scanner.text()
        if not scanner.scan() {
            {
                let err = scanner.err()
                if err != nil {
                    return (nil, fmt::errorf("error reading preprocessed profile: %w", err))
                }
            }
            return (nil, fmt::errorf("preprocessed profile entry missing weight"))
        }
        read_str = scanner.text()
        let split = strings::split(read_str, " ")
        if split.length() != 2 {
            return (nil, fmt::errorf("preprocessed profile entry got %v want 2 fields", split))
        }
        let (co, mutable err) = strconv::atoi(split[0])
        if err != nil {
            return (nil, fmt::errorf("preprocessed profile error processing call line: %w", err))
        }
        let edge = NamedCallEdge { caller_name: caller_name, callee_name: callee_name, call_site_offset: co }
        let mutable weight: int64 = 0
        (weight, err) = strconv::parse_int(split[1], 10, 64)
        if err != nil {
            return (nil, fmt::errorf("preprocessed profile error processing call weight: %w", err))
        }
        {
            let (_, ok) = d.named_edge_map.weight[edge]
            if ok {
                return (nil, fmt::errorf("preprocessed profile contains duplicate edge %+v", edge))
            }
        }
        d.named_edge_map.by_weight = d.named_edge_map.by_weight.appending(edge)
        d.named_edge_map.weight[edge] += weight
        d.total_weight += weight
    }
    return (d, nil)
}
