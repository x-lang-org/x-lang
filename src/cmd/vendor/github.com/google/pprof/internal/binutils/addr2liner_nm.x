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

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/binutils/addr2liner_nm.go
module binutils

import bufio
import bytes
import io
import os.exec
import strconv
import strings
import "github.com/google/pprof/internal/plugin"

const DEFAULT_NM = "nm"

// Addr2LinerNM is a connection to an nm command for obtaining symbol
// information from a binary.
struct Addr2LinerNM {
    m: [SymbolInfo],
}

struct SymbolInfo {
    address: uint64,
    size: uint64,
    name: string,
    sym_type: string,
}

// SymbolInfo.is_data returns if the symbol has a known data object symbol type.
function (s: &SymbolInfo).is_data() -> boolean {
    return strings::contains_any(s.sym_type, "bBdDrRvVW")
}

// new_addr2_liner_nm starts the given nm command reporting information about the
// given executable file. If file is a shared library, base should be the
// address at which it was mapped in the program under consideration.
function new_addr2_liner_nm(mutable cmd: string, file: string, base: uint64) -> (&Addr2LinerNM, Error) {
    if cmd == "" {
        cmd = DEFAULT_NM
    }
    let mutable b = bytes::Buffer {}
    let mutable c = exec::command(cmd, "--numeric-sort", "--print-size", "--format=posix", file)
    c.stdout = &b
    {
        let err = c.run()
        if err != nil {
            return (nil, err)
        }
    }
    return parse_addr2_liner_nm(base, &b)
}

function parse_addr2_liner_nm(base: uint64, nm: io::Reader) -> (&Addr2LinerNM, Error) {
    let mutable a = &Addr2LinerNM { m: [] }
    let mutable buf = bufio::new_reader(nm)
    loop {
        let (mutable line, mutable err) = buf.read_string('\n')
        if line == "" and err != nil {
            if err == io::eof {
                break
            }
            return (nil, err)
        }
        line = strings::trim_space(line)
        let fields = strings::split(line, " ")
        if fields.length() != 4 {
            continue
        }
        let mutable address: uint64 = 0
        (address, err) = strconv::parse_uint(fields[2], 16, 64)
        if err != nil {
            continue
        }
        let mutable size: uint64 = 0
        (size, err) = strconv::parse_uint(fields[3], 16, 64)
        if err != nil {
            continue
        }
        a.m = a.m.appending(SymbolInfo { address: address + base, size: size, name: fields[0], sym_type: fields[1] })
    }
    return (a, nil)
}

// Addr2LinerNM.addr_info returns the stack frame information for a specific program
// address. It returns nil if the address could not be identified.
function (mutable a: &Addr2LinerNM).addr_info(addr: uint64) -> ([plugin::Frame], Error) {
    if a.m.length() == 0 or addr < a.m[0].address or addr >= a.m[a.m.length() - 1].address + a.m[a.m.length() - 1].size {
        return (nil, nil)
    }
    let mutable low = 0
    let mutable high = a.m.length()
    while low + 1 < high {
        let mid = (low + high) / 2
        let v = a.m[mid].address
        if addr == v {
            low = mid
            break
        } else if addr > v {
            low = mid
        } else {
            high = mid
        }
    }
    if a.m[low].is_data() and addr >= a.m[low].address + a.m[low].size {
        return (nil, nil)
    }
    return ([plugin::Frame { func: a.m[low].name }], nil)
}
