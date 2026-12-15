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

// X 0.0.3 — src/cmd/vendor/github.com/google/pprof/internal/binutils/disasm.x
module binutils

import bytes
import io
import regexp
import strconv
import strings
import "github.com/google/pprof/internal/plugin"
import "github.com/ianlancetaylor/demangle"

let mutable nm_output_re = regexp::must_compile("^\\s*([[:xdigit:]]+)\\s+(.)\\s+(.*)")

let mutable objdump_asm_output_re = regexp::must_compile("^\\s*([[:xdigit:]]+):\\s+(.*)")

let mutable objdump_output_file_line = regexp::must_compile("^;?\\s?(.*):([0-9]+)")

let mutable objdump_output_function = regexp::must_compile("^;?\\s?(\\S.*)\\(\\):")

let mutable objdump_output_function_llvm = regexp::must_compile("^([[:xdigit:]]+)?\\s?(.*):")

function find_symbols(syms: [byte], file: string, r: &regexp::Regexp, address: uint64) -> ([&plugin::Sym], Error) {
    let mutable symbols: [&plugin::Sym] = nil
    let mutable names = ([string])::with_length(0)
    let mutable start = 0 as uint64
    let buf = bytes::new_buffer(syms)
    loop {
        let (sym_addr, name, err) = next_symbol(buf)
        if err == io::eof {
            if names.length() != 0 {
                {
                    let match = match_symbol(names, start, sym_addr - 1, r, address)
                    if match != nil {
                        symbols = symbols.appending(&plugin::Sym { name: match, file: file, start: start, end: sym_addr - 1 })
                    }
                }
            }
            return (symbols, nil)
        }
        if err != nil {
            return (nil, err)
        }
        if sym_addr == start {
            names = names.appending(name)
            continue
        }
        {
            let match = match_symbol(names, start, sym_addr - 1, r, address)
            if match != nil {
                symbols = symbols.appending(&plugin::Sym { name: match, file: file, start: start, end: sym_addr - 1 })
            }
        }
        (names, start) = ([name], sym_addr)
    }
}

// match_symbol checks if a symbol is to be selected by checking its
// name to the regexp and optionally its address. It returns the name(s)
// to be used for the matched symbol, or nil if no match
function match_symbol(names: [string], start: uint64, end: uint64, mutable r: &regexp::Regexp, address: uint64) -> [string] {
    if address != 0 and address >= start and address <= end {
        return names
    }
    for name in names {
        if r == nil or r.match_string(name) {
            return [name]
        }
        for o in (([[demangle::Option]]) { [demangle::NO_CLONES], [demangle::NO_PARAMS, demangle::NO_ENCLOSING_PARAMS], [demangle::NO_PARAMS, demangle::NO_ENCLOSING_PARAMS, demangle::NO_TEMPLATE_PARAMS] }) {
            {
                let (demangled, err) = demangle::to_string(name, o...)
                if err == nil and r.match_string(demangled) {
                    return [demangled]
                }
            }
        }
    }
    return nil
}

// disassemble parses the output of the objdump command and returns
// the assembly instructions in a slice.
function disassemble(asm: [byte]) -> ([plugin::Inst], Error) {
    let mutable buf = bytes::new_buffer(asm)
    let mutable func_val = ""
    let mutable file = ""
    let mutable line = 0
    let mutable assembly: [plugin::Inst] = nil
    loop {
        let (mutable input, err) = buf.read_string('\n')
        if err != nil {
            if err != io::eof {
                return (nil, err)
            }
            if input == "" {
                break
            }
        }
        input = strings::trim_space(input)
        {
            let fields = objdump_asm_output_re.find_string_submatch(input)
            if fields.length() == 3 {
                {
                    let (address, err) = strconv::parse_uint(fields[1], 16, 64)
                    if err == nil {
                        assembly = assembly.appending(plugin::Inst { addr: address, text: fields[2], function: func_val, file: file, line: line })
                        continue
                    }
                }
            }
        }
        {
            let fields = objdump_output_file_line.find_string_submatch(input)
            if fields.length() == 3 {
                {
                    let (l, err) = strconv::parse_uint(fields[2], 10, 32)
                    if err == nil {
                        (file, line) = (fields[1], l as integer)
                    }
                }
                continue
            }
        }
        {
            let fields = objdump_output_function.find_string_submatch(input)
            if fields.length() == 2 {
                func_val = fields[1]
                continue
            } else {
                {
                    let fields = objdump_output_function_llvm.find_string_submatch(input)
                    if fields.length() == 3 {
                        func_val = fields[2]
                        continue
                    }
                }
            }
        }
        (func_val, file, line) = ("", "", 0)
    }
    return (assembly, nil)
}

// next_symbol parses the nm output to find the next symbol listed.
// Skips over any output it cannot recognize.
function next_symbol(mutable buf: &bytes::Buffer) -> (uint64, string, Error) {
    loop {
        let (mutable line, err) = buf.read_string('\n')
        if err != nil {
            if err != io::eof or line == "" {
                return (0, "", err)
            }
        }
        line = strings::trim_space(line)
        {
            let fields = nm_output_re.find_string_submatch(line)
            if fields.length() == 4 {
                {
                    let (address, err) = strconv::parse_uint(fields[1], 16, 64)
                    if err == nil {
                        return (address, fields[3], nil)
                    }
                }
            }
        }
    }
}
