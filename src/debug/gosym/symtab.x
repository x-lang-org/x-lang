// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package gosym implements access to the Go symbol
// and line number tables embedded in Go binaries generated
// by the gc compilers.

// Translated from go1.27.5 src/debug/gosym/symtab.go
module gosym

import bytes
import encoding.binary
import fmt
import strconv
import strings

// A Sym represents a single symbol table entry.
export struct Sym {
    export value: uint64,
    export type: byte,
    export name: string,
    export go_type: uint64,
    export func: &Func,
    go_version: Version,
}

// Sym.static reports whether this symbol is static (not visible outside its file).
export function (s: &Sym).static() -> boolean {
    return s.type >= 'a'
}

// Sym.name_without_inst returns s.Name with all bracketed expressions masked by
// underscores. This is useful to ignore any extra slashes or dots inside the
// brackets from the string searches below, while preserving the byte indices
// of the characters outside the brackets.
// s.Name is returned as-is if the brackets are imbalanced.
function (s: &Sym).name_without_inst() -> string {
    let mutable n = 0
    let mutable b = s.name as [byte]
    for (i, r) in b {
        when r is {
            '[' => {
                n += 1
            }
            ']' => {
                n -= 1
                if n < 0 {
                    return s.name
                }
            }
            _ => {
                if n > 0 {
                    b[i] = '_'
                }
            }
        }
    }
    if n > 0 {
        return s.name
    }
    return b as string
}

// Sym.package_name returns the package part of the symbol name,
// or the empty string if there is none.
export function (mutable s: &Sym).package_name() -> string {
    let name = s.name_without_inst()
    if s.go_version >= VER120 and (strings::has_prefix(name, "go:") or strings::has_prefix(name, "type:")) {
        return ""
    }
    if s.go_version <= VER118 and (strings::has_prefix(name, "go.") or strings::has_prefix(name, "type.")) {
        return ""
    }
    let mutable pathend = strings::last_index(name, "/")
    if pathend < 0 {
        pathend = 0
    }
    {
        let i = strings::index(name[pathend..], ".")
        if i != -1 {
            return s.name[..<pathend + i]
        }
    }
    return ""
}

// Sym.receiver_name returns the receiver type name of this symbol,
// or the empty string if there is none.  A receiver name is only detected in
// the case that s.Name is fully-specified with a package name.
export function (mutable s: &Sym).receiver_name() -> string {
    let name = s.name_without_inst()
    let mutable pathend = strings::last_index(name, "/")
    if pathend < 0 {
        pathend = 0
    }
    let l = strings::index(name[pathend..], ".")
    let r = strings::last_index(name[pathend..], ".")
    if l == -1 or r == -1 or l == r {
        return ""
    }
    return s.name[pathend + l + 1..<pathend + r]
}

// Sym.base_name returns the symbol name without the package or receiver name.
export function (mutable s: &Sym).base_name() -> string {
    let name = s.name_without_inst()
    {
        let i = strings::last_index(name, ".")
        if i != -1 {
            return s.name[i + 1..]
        }
    }
    return s.name
}

// A Func collects information about a single function.
export struct Func {
    export entry: uint64,
    export sym: &Sym,
    export end: uint64,
    export params: [&Sym],
    export locals: [&Sym],
    export frame_size: integer,
    export line_table: &LineTable,
    export obj: &Obj,
}

export function (self_recv: Func).base_name() -> string {
    return self_recv.sym.base_name()
}

export function (self_recv: Func).package_name() -> string {
    return self_recv.sym.package_name()
}

export function (self_recv: Func).receiver_name() -> string {
    return self_recv.sym.receiver_name()
}

export function (self_recv: Func).static() -> boolean {
    return self_recv.sym.static()
}

function (self_recv: Func).name_without_inst() -> string {
    return self_recv.sym.name_without_inst()
}

// An Obj represents a collection of functions in a symbol table.
// The exact method of division of a binary into separate Objs is an internal detail
// of the symbol table format.
// In early versions of Go each source file became a different Obj.
// In Go 1 and Go 1.1, each package produced one Obj for all Go sources
// and one Obj per C source file.
// In Go 1.2, there is a single Obj for the entire program.
export struct Obj {
    export funcs: [Func],
    export paths: [Sym],
}

// Table represents a Go symbol table. It stores all of the
// symbols decoded from the program and provides methods to translate
// between symbols, names, and addresses.
export struct Table {
    export syms: [Sym],
    export funcs: [Func],
    export files: {string: &Obj},
    export objs: [Obj],
    go12line: &LineTable,
}

struct Sym_inner {
    value: uint64,
    gotype: uint64,
    typ: byte,
    name: [byte],
}

let little_endian_symtab: [byte] = [0xFD, 0xFF, 0xFF, 0xFF, 0x00, 0x00, 0x00]

let big_endian_symtab: [byte] = [0xFF, 0xFF, 0xFF, 0xFD, 0x00, 0x00, 0x00]

let old_little_endian_symtab: [byte] = [0xFE, 0xFF, 0xFF, 0xFF, 0x00, 0x00]

function walksymtab(mutable data: [byte], fn: (Sym_inner) -> Error) -> Error {
    if data.length() == 0 {
        return nil
    }
    let mutable order: binary::ByteOrder = binary::big_endian
    let mutable new_table = false
    when {
        bytes::has_prefix(data, old_little_endian_symtab) => {
            data = data[6..]
            order = binary::little_endian
        }
        bytes::has_prefix(data, big_endian_symtab) => {
            new_table = true
        }
        bytes::has_prefix(data, little_endian_symtab) => {
            new_table = true
            order = binary::little_endian
        }
    }
    let mutable ptrsz: integer = 0
    if new_table {
        if data.length() < 8 {
            return &DecodingError { off: data.length(), msg: "unexpected EOF", val: nil }
        }
        ptrsz = data[7] as integer
        if ptrsz != 4 and ptrsz != 8 {
            return &DecodingError { off: 7, msg: "invalid pointer size", val: ptrsz }
        }
        data = data[8..]
    }
    let mutable s = Sym_inner {}
    let mutable p = data
    while p.length() >= 4 {
        let mutable typ: byte = 0
        if new_table {
            typ = p[0] & 0x3F
            let wide_value = p[0] & 0x40 != 0
            let go_type = p[0] & 0x80 != 0
            if typ < 26 {
                typ += 'A'
            } else {
                typ += 'a' - 26
            }
            s.typ = typ
            p = p[1..]
            if wide_value {
                if p.length() < ptrsz {
                    return &DecodingError { off: data.length(), msg: "unexpected EOF", val: nil }
                }
                if ptrsz == 8 {
                    s.value = order.uint64(p[0..<8])
                    p = p[8..]
                } else {
                    s.value = order.uint32(p[0..<4]) as uint64
                    p = p[4..]
                }
            } else {
                s.value = 0
                let mutable shift = 0 as uint
                while p.length() > 0 and p[0] & 0x80 != 0 {
                    s.value |= ((p[0] & 0x7F) as uint64) << shift
                    shift += 7
                    p = p[1..]
                }
                if p.length() == 0 {
                    return &DecodingError { off: data.length(), msg: "unexpected EOF", val: nil }
                }
                s.value |= (p[0] as uint64) << shift
                p = p[1..]
            }
            if go_type {
                if p.length() < ptrsz {
                    return &DecodingError { off: data.length(), msg: "unexpected EOF", val: nil }
                }
                if ptrsz == 8 {
                    s.gotype = order.uint64(p[0..<8])
                    p = p[8..]
                } else {
                    s.gotype = order.uint32(p[0..<4]) as uint64
                    p = p[4..]
                }
            }
        } else {
            s.value = order.uint32(p[0..<4]) as uint64
            if p.length() < 5 {
                return &DecodingError { off: data.length(), msg: "unexpected EOF", val: nil }
            }
            typ = p[4]
            if typ & 0x80 == 0 {
                return &DecodingError { off: data.length() - p.length() + 4, msg: "bad symbol type", val: typ }
            }
            typ &= ~(0x80 as byte)
            s.typ = typ
            p = p[5..]
        }
        let mutable i: integer = 0
        let mutable nnul: integer = 0
        {
            i = 0
            while i < p.length() {
                if p[i] == 0 {
                    nnul = 1
                    break
                }
                i += 1
            }
        }
        when typ is {
            'z' | 'Z' => {
                p = p[i + nnul..]
                {
                    i = 0
                    while i + 2 <= p.length() {
                        if p[i] == 0 and p[i + 1] == 0 {
                            nnul = 2
                            break
                        }
                        i += 2
                    }
                }
            }
        }
        if p.length() < i + nnul {
            return &DecodingError { off: data.length(), msg: "unexpected EOF", val: nil }
        }
        s.name = p[0..<i]
        i += nnul
        p = p[i..]
        if not new_table {
            if p.length() < 4 {
                return &DecodingError { off: data.length(), msg: "unexpected EOF", val: nil }
            }
            s.gotype = order.uint32(p[..<4]) as uint64
            p = p[4..]
        }
        fn(s)
    }
    return nil
}

// new_table decodes the Go symbol table (the ".gosymtab" section in ELF),
// returning an in-memory representation.
// Starting with Go 1.3, the Go symbol table no longer includes symbol data;
// callers should pass nil for the symtab parameter.
export function new_table(symtab: [byte], mutable pcln: &LineTable) -> (&Table, Error) {
    let mutable n: integer = 0
    let mutable err = walksymtab(symtab, function(s: Sym_inner) -> Error {
        n += 1
        return nil
    })
    if err != nil {
        return (nil, err)
    }
    let mutable t = Table {}
    if pcln.is_go12() {
        t.go12line = pcln
    }
    let mutable fname = ({uint16: string})::new()
    t.syms = ([Sym])::with_capacity(n)
    let mutable nf = 0
    let mutable nz = 0
    let mutable lasttyp = 0 as uint8
    err = walksymtab(symtab, function(s: Sym_inner) -> Error {
        let n = t.syms.length()
        t.syms = t.syms[0..<n + 1]
        let mutable ts = &t.syms[n]
        ts.type = s.typ
        ts.value = s.value
        ts.go_type = s.gotype
        ts.go_version = pcln.version
        when s.typ is {
            'z' | 'Z' => {
                if lasttyp != 'z' and lasttyp != 'Z' {
                    nz += 1
                }
                {
                    let mutable i = 0
                    while i < s.name.length() {
                        let elt_idx = binary::big_endian.uint16(s.name[i..<i + 2])
                        let (elt, ok) = fname[elt_idx]
                        if not ok {
                            return &DecodingError { off: -1, msg: "bad filename code", val: elt_idx }
                        }
                        {
                            let n = ts.name.length()
                            if n > 0 and ts.name[n - 1] != '/' {
                                ts.name += "/"
                            }
                        }
                        ts.name += elt
                        i += 2
                    }
                }
            }
            _ => {
                let mutable w = 0
                let mutable b = s.name
                {
                    let mutable i = 0
                    while i < b.length() {
                        if b[i] == 0xc2 and i + 1 < b.length() and b[i + 1] == 0xb7 {
                            i += 1
                            b[i] = '.'
                        }
                        b[w] = b[i]
                        w += 1
                        i += 1
                    }
                }
                ts.name = s.name[0..<w] as string
            }
        }
        when s.typ is {
            'T' | 't' | 'L' | 'l' => {
                nf += 1
            }
            'f' => {
                fname[s.value as uint16] = ts.name
            }
        }
        lasttyp = s.typ
        return nil
    })
    if err != nil {
        return (nil, err)
    }
    t.funcs = ([Func])::with_capacity(nf)
    t.files = ({string: &Obj})::new()
    let mutable obj: &Obj = nil
    if t.go12line != nil {
        t.objs = ([Obj])::with_length(1)
        obj = &t.objs[0]
        t.go12line.go12_map_files(t.files, obj)
    } else {
        t.objs = ([Obj])::with_capacity(nz)
    }
    let mutable lastf = 0
    {
        let mutable i = 0
        while i < t.syms.length() {
            let mutable sym = &t.syms[i]
            when sym.type is {
                'Z' | 'z' => {
                    if t.go12line != nil {
                        break
                    }
                    if obj != nil {
                        obj.funcs = t.funcs[lastf..]
                    }
                    lastf = t.funcs.length()
                    let n = t.objs.length()
                    t.objs = t.objs[0..<n + 1]
                    obj = &t.objs[n]
                    let mutable end: integer = 0
                    {
                        end = i + 1
                        while end < t.syms.length() {
                            {
                                let c = t.syms[end].type
                                if c != 'Z' and c != 'z' {
                                    break
                                }
                            }
                            end += 1
                        }
                    }
                    obj.paths = t.syms[i..<end]
                    i = end - 1
                    let mutable depth = 0
                    for j in 0..<obj.paths.length() {
                        let s = &obj.paths[j]
                        if s.name == "" {
                            depth -= 1
                        } else {
                            if depth == 0 {
                                t.files[s.name] = obj
                            }
                            depth += 1
                        }
                    }
                }
                'T' | 't' | 'L' | 'l' => {
                    {
                        let n = t.funcs.length()
                        if n > 0 {
                            t.funcs[n - 1].end = sym.value
                        }
                    }
                    if sym.name == "runtime.etext" or sym.name == "etext" {
                        i += 1
                        continue
                    }
                    let mutable np: integer = 0
                    let mutable na: integer = 0
                    let mutable end: integer = 0
                    label 'countloop:
                    end = i + 1
                    while end < t.syms.length() {
                        when t.syms[end].type is {
                            'T' | 't' | 'L' | 'l' | 'Z' | 'z' => {
                                break 'countloop
                            }
                            'p' => {
                                np += 1
                            }
                            'a' => {
                                na += 1
                            }
                        }
                        end += 1
                    }
                    let n = t.funcs.length()
                    t.funcs = t.funcs[0..<n + 1]
                    let mutable fn = &t.funcs[n]
                    sym.func = fn
                    fn.params = ([&Sym])::with_capacity(np)
                    fn.locals = ([&Sym])::with_capacity(na)
                    fn.sym = sym
                    fn.entry = sym.value
                    fn.obj = obj
                    if t.go12line != nil {
                        fn.line_table = t.go12line
                    } else if pcln != nil {
                        fn.line_table = pcln.slice(fn.entry)
                        pcln = fn.line_table
                    }
                    {
                        let mutable j = i
                        while j < end {
                            let s = &t.syms[j]
                            when s.type is {
                                'm' => {
                                    fn.frame_size = s.value as integer
                                }
                                'p' => {
                                    let n = fn.params.length()
                                    fn.params = fn.params[0..<n + 1]
                                    fn.params[n] = s
                                }
                                'a' => {
                                    let n = fn.locals.length()
                                    fn.locals = fn.locals[0..<n + 1]
                                    fn.locals[n] = s
                                }
                            }
                            j += 1
                        }
                    }
                    i = end - 1
                }
            }
            i += 1
        }
    }
    if t.go12line != nil and nf == 0 {
        t.funcs = t.go12line.go12_funcs()
    }
    if obj != nil {
        obj.funcs = t.funcs[lastf..]
    }
    return (&t, nil)
}

// Table.pc_to_func returns the function containing the program counter pc,
// or nil if there is no such function.
export function (t: &Table).pc_to_func(pc: uint64) -> &Func {
    let mutable funcs = t.funcs
    while funcs.length() > 0 {
        let m = funcs.length() / 2
        let fn = &funcs[m]
        when {
            pc < fn.entry => {
                funcs = funcs[0..<m]
            }
            fn.entry <= pc and pc < fn.end => {
                return fn
            }
            _ => {
                funcs = funcs[m + 1..]
            }
        }
    }
    return nil
}

// Table.pc_to_line looks up line number information for a program counter.
// If there is no information, it returns fn == nil.
export function (mutable t: &Table).pc_to_line(pc: uint64) -> (string, integer, &Func) {
    let mutable file: string = ""
    let mutable line: integer = 0
    let mutable fn: &Func = nil
    {
        fn = t.pc_to_func(pc)
        if fn == nil {
            return (file, line, fn)
        }
    }
    if t.go12line != nil {
        file = t.go12line.go12_pc_to_file(pc)
        line = t.go12line.go12_pc_to_line(pc)
    } else {
        (file, line) = fn.obj.line_from_aline(fn.line_table.pc_to_line(pc))
    }
    return (file, line, fn)
}

// Table.line_to_pc looks up the first program counter on the given line in
// the named file. It returns `UnknownFileError` or `UnknownLineError` if
// there is an error looking up this line.
export function (mutable t: &Table).line_to_pc(file: string, line: integer) -> (uint64, &Func, Error) {
    let pc: uint64 = 0
    let fn: &Func = nil
    let mutable err: Error = nil
    let (mutable obj, ok) = t.files[file]
    if not ok {
        return (0, nil, file as UnknownFileError)
    }
    if t.go12line != nil {
        let pc = t.go12line.go12_line_to_pc(file, line)
        if pc == 0 {
            return (0, nil, &UnknownLineError { file: file, line: line })
        }
        return (pc, t.pc_to_func(pc), nil)
    }
    let mutable abs: integer = 0
    (abs, err) = obj.aline_from_line(file, line)
    if err != nil {
        return (pc, fn, err)
    }
    for i in 0..<obj.funcs.length() {
        let mutable f = &obj.funcs[i]
        let pc = f.line_table.line_to_pc(abs, f.end)
        if pc != 0 {
            return (pc, f, nil)
        }
    }
    return (0, nil, &UnknownLineError { file: file, line: line })
}

// Table.lookup_sym returns the text, data, or bss symbol with the given name,
// or nil if no such symbol is found.
export function (mutable t: &Table).lookup_sym(name: string) -> &Sym {
    for i in 0..<t.syms.length() {
        let s = &t.syms[i]
        when s.type is {
            'T' | 't' | 'L' | 'l' | 'D' | 'd' | 'B' | 'b' => {
                if s.name == name {
                    return s
                }
            }
        }
    }
    return nil
}

// Table.lookup_func returns the text, data, or bss symbol with the given name,
// or nil if no such symbol is found.
export function (mutable t: &Table).lookup_func(name: string) -> &Func {
    for i in 0..<t.funcs.length() {
        let f = &t.funcs[i]
        if f.sym.name == name {
            return f
        }
    }
    return nil
}

// Table.sym_by_addr returns the text, data, or bss symbol starting at the given address.
export function (mutable t: &Table).sym_by_addr(addr: uint64) -> &Sym {
    for i in 0..<t.syms.length() {
        let s = &t.syms[i]
        when s.type is {
            'T' | 't' | 'L' | 'l' | 'D' | 'd' | 'B' | 'b' => {
                if s.value == addr {
                    return s
                }
            }
        }
    }
    return nil
}

function (o: &Obj).line_from_aline(aline: integer) -> (string, integer) {
    struct StackEnt {
        path: string,
        start: integer,
        offset: integer,
        prev: &StackEnt,
    }
    let no_path = &StackEnt { path: "", start: 0, offset: 0, prev: nil }
    let mutable tos = no_path
    label 'pathloop:
    for s in o.paths {
        let val = s.value as integer
        when {
            val > aline => {
                break 'pathloop
            }
            val == 1 => {
                tos = &StackEnt { path: s.name, start: val, offset: 0, prev: no_path }
            }
            s.name == "" => {
                if tos == no_path {
                    return ("<malformed symbol table>", 0)
                }
                tos.prev.offset += val - tos.start
                tos = tos.prev
            }
            _ => {
                tos = &StackEnt { path: s.name, start: val, offset: 0, prev: tos }
            }
        }
    }
    if tos == no_path {
        return ("", 0)
    }
    return (tos.path, aline - tos.start - tos.offset + 1)
}

function (o: &Obj).aline_from_line(path: string, mutable line: integer) -> (integer, Error) {
    if line < 1 {
        return (0, &UnknownLineError { file: path, line: line })
    }
    for (i, s) in o.paths {
        if s.name != path {
            continue
        }
        let mutable depth = 0
        let mutable incstart: integer = 0
        line += s.value as integer
        label 'pathloop:
        for s in o.paths[i..] {
            let val = s.value as integer
            when {
                depth == 1 and val >= line => {
                    return (line - 1, nil)
                }
                s.name == "" => {
                    depth -= 1
                    if depth == 0 {
                        break 'pathloop
                    } else if depth == 1 {
                        line += val - incstart
                    }
                }
                _ => {
                    if depth == 1 {
                        incstart = val
                    }
                    depth += 1
                }
            }
        }
        return (0, &UnknownLineError { file: path, line: line })
    }
    return (0, path as UnknownFileError)
}

// UnknownFileError represents a failure to find the specific file in
// the symbol table.
export type UnknownFileError = string

export function (e: UnknownFileError).error() -> string {
    return "unknown file: " + (e as string)
}

// UnknownLineError represents a failure to map a line to a program
// counter, either because the line is beyond the bounds of the file
// or because there is no code on the given line.
export struct UnknownLineError {
    export file: string,
    export line: integer,
}

export function (e: &UnknownLineError).error() -> string {
    return "no code at " + e.file + ":" + strconv::itoa(e.line)
}

// DecodingError represents an error during the decoding of
// the symbol table.
export struct DecodingError {
    off: integer,
    msg: string,
    val: any,
}

export function (e: &DecodingError).error() -> string {
    let mutable msg = e.msg
    if e.val != nil {
        msg += fmt::sprintf(" '%v'", e.val)
    }
    msg += fmt::sprintf(" at byte %#x", e.off)
    return msg
}
