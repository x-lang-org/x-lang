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
// Package symbolz symbolizes a profile using the output from the symbolz
// service.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/symbolz/symbolz.go
module symbolz

import bytes
import fmt
import io
import net.url
import path
import regexp
import strconv
import strings
import "github.com/google/pprof/internal/plugin"
import "github.com/google/pprof/profile"

let mutable symbolz_re = regexp::must_compile("(0x[[:xdigit:]]+)\\s+(.*)")

// symbolize symbolizes profile p by parsing data returned by a symbolz
// handler. syms receives the symbolz query (hex addresses separated by '+')
// and returns the symbolz output in a string. If force is false, it will only
// symbolize locations from mappings not already marked as HasFunctions. Does
// not skip unsymbolizable files since the symbolz handler can be flexible
// enough to handle some of those cases such as JIT locations in //anon.
export function symbolize(p: &profile::Profile, force: boolean, sources: plugin::MappingSources, syms: (string, string) -> ([byte], Error), ui: plugin::UI) -> Error {
    for m in p.mapping {
        if not force and m.has_functions {
            continue
        }
        let mutable mapping_sources = sources[m.file]
        if m.build_id != "" {
            mapping_sources = mapping_sources.extend(sources[m.build_id])
        }
        for source in mapping_sources {
            {
                let symz = symbolz(source.source)
                if symz != "" {
                    {
                        let err = symbolize_mapping(symz, (source.start as int64) - (m.start as int64), syms, m, p)
                        if err != nil {
                            return err
                        }
                    }
                    m.has_functions = true
                    break
                }
            }
        }
    }
    return nil
}

// has_gperftools_suffix checks whether path ends with one of the suffixes listed in
// pprof_remote_servers.html from the gperftools distribution
function has_gperftools_suffix(path: string) -> boolean {
    let suffixes = ["/pprof/heap", "/pprof/growth", "/pprof/profile", "/pprof/pmuprofile", "/pprof/contention"]
    for s in suffixes {
        if strings::has_suffix(path, s) {
            return true
        }
    }
    return false
}

// symbolz returns the corresponding symbolz source for a profile URL.
function symbolz(source: string) -> string {
    {
        let (mutable url, err) = url::parse(source)
        if err == nil and url.host != "" {
            if strings::contains(url.path, "/debug/pprof/") or has_gperftools_suffix(url.path) {
                url.path = path::clean(url.path + "/../symbol")
            } else {
                url.path = path::clean(url.path + "/../symbolz")
            }
            url.raw_query = ""
            return url.string()
        }
    }
    return ""
}

// symbolize_mapping symbolizes locations belonging to a Mapping by querying
// a symbolz handler. An offset is applied to all addresses to take care of
// normalization occurred for merged Mappings.
function symbolize_mapping(source: string, offset: int64, syms: (string, string) -> ([byte], Error), m: &profile::Mapping, mutable p: &profile::Profile) -> Error {
    let mutable a: [string] = nil
    for l in p.location {
        if l.mapping == m and l.address != 0 and l.line.length() == 0 {
            let (addr, overflow) = adjust(l.address, offset)
            if overflow {
                return fmt::errorf("cannot adjust address %d by %d, it would overflow (mapping %v)", l.address, offset, l.mapping)
            }
            a = a.appending(fmt::sprintf("%#x", addr))
        }
    }
    if a.length() == 0 {
        return nil
    }
    let mutable lines = ({uint64: profile::Line})::new()
    let mutable functions = ({string: &profile::Function})::new()
    let (b, err) = syms(source, strings::join(a, "+"))
    if err != nil {
        return err
    }
    let mutable buf = bytes::new_buffer(b)
    loop {
        let (l, err) = buf.read_string('\n')
        if err != nil {
            if err == io::eof {
                break
            }
            return err
        }
        {
            let symbol = symbolz_re.find_string_submatch(l)
            if symbol.length() == 3 {
                let (orig_addr, err) = strconv::parse_uint(symbol[1], 0, 64)
                if err != nil {
                    return fmt::errorf("unexpected parse failure %s: %v", symbol[1], err)
                }
                let (addr, overflow) = adjust(orig_addr, -offset)
                if overflow {
                    return fmt::errorf("cannot adjust symbolz address %d by %d, it would overflow", orig_addr, -offset)
                }
                let name = symbol[2]
                let mutable fn = functions[name]
                if fn == nil {
                    fn = &profile::Function { id: (p.function.length() + 1) as uint64, name: name, system_name: name }
                    functions[name] = fn
                    p.function = p.function.appending(fn)
                }
                lines[addr] = profile::Line { function: fn }
            }
        }
    }
    for l in p.location {
        if l.mapping != m {
            continue
        }
        {
            let (line, ok) = lines[l.address]
            if ok {
                l.line = [line]
            }
        }
    }
    return nil
}

// adjust shifts the specified address by the signed offset. It returns the
// adjusted address. It signals that the address cannot be adjusted without an
// overflow by returning true in the second return value.
function adjust(addr: uint64, offset: int64) -> (uint64, boolean) {
    let adj = ((addr as int64) + offset) as uint64
    if offset < 0 {
        if adj >= addr {
            return (0, true)
        }
    } else {
        if adj < addr {
            return (0, true)
        }
    }
    return (adj, false)
}
