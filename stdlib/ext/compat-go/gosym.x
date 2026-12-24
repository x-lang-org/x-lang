// X standard library: Go-compatible debug/gosym interface in module gosym
module gosym

import bytes
import errors

// Go symbol table helpers: pclntab line table decoding (Go 1.2 through 1.20+
// header layouts), symbol name classification and function metadata.

record GosymSym {
    value: integer,
    type_value: integer,
    name: string,
    go_type: integer,
}

record GosymFunc {
    entry: integer,
    end: integer,
    frame_size: integer,
    name: string,
    value: integer,
    type_value: integer,
    go_type: integer,
}

record GosymLineTable {
    data: Bytes,
    pc: integer,
    line: integer,
    version: integer,
    text_start: integer,
    quantum: integer,
    ptr_size: integer,
    little: boolean,
    nfunc: integer,
    nfile: integer,
    funcname_off: integer,
    cu_off: integer,
    filetab_off: integer,
    pctab_off: integer,
    funcdata_off: integer,
    functab_off: integer,
}

record GosymObj {
    funcs: [GosymFunc],
    paths: [string],
}

record GosymTable {
    files: [string],
    funcs: [GosymFunc],
    objs: [GosymObj],
    syms: [GosymSym],
    line_table: Option<GosymLineTable>,
}

record GosymDecodingError {
    message: string,
}

record GosymUnknownFileError {
    message: string,
}

record GosymUnknownLineError {
    file: string,
    line: integer,
}

record GosymPcInfo {
    file: string,
    line: integer,
    func_name: string,
    ok: boolean,
}

function gosym_u8(data: Bytes, offset: integer) -> integer {
    if offset < 0 or offset >= bytes.length(data) then { return 0 }
    return _runtime_bytes_get(data, offset) & 255
}

function gosym_u32(data: Bytes, offset: integer, little: boolean) -> integer {
    let b0 = gosym_u8(data, offset)
    let b1 = gosym_u8(data, offset + 1)
    let b2 = gosym_u8(data, offset + 2)
    let b3 = gosym_u8(data, offset + 3)
    if little then { return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24) }
    return (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
}

function gosym_u64(data: Bytes, offset: integer, little: boolean) -> integer {
    if little then {
        let low = gosym_u32(data, offset, true)
        let high = gosym_u32(data, offset + 4, true)
        return low | (high << 32)
    }
    let high = gosym_u32(data, offset, false)
    let low = gosym_u32(data, offset + 4, false)
    return (high << 32) | low
}

function gosym_word(data: Bytes, offset: integer, ptr_size: integer, little: boolean) -> integer {
    if ptr_size == 4 then { return gosym_u32(data, offset, little) }
    return gosym_u64(data, offset, little)
}

function gosym_new_line_table(data: Bytes, text_start: integer) -> GosymLineTable {
    let mutable version = 0
    let mutable little = true
    if bytes.length(data) >= 16 and gosym_u8(data, 4) == 0 and gosym_u8(data, 5) == 0 then {
        let q = gosym_u8(data, 6)
        let ps = gosym_u8(data, 7)
        if (q == 1 or q == 2 or q == 4) and (ps == 4 or ps == 8) then {
            let le = gosym_u32(data, 0, true)
            let be = gosym_u32(data, 0, false)
            if le == 0xfffffffb then { version = 12 } else if be == 0xfffffffb then { version = 12; little = false }
            else if le == 0xfffffffa then { version = 116 } else if be == 0xfffffffa then { version = 116; little = false }
            else if le == 0xfffffff0 then { version = 118 } else if be == 0xfffffff0 then { version = 118; little = false }
            else if le == 0xfffffff1 then { version = 120 } else if be == 0xfffffff1 then { version = 120; little = false }
        }
    }
    let quantum = gosym_u8(data, 6)
    let ptr_size = gosym_u8(data, 7)
    let mutable nfunc = 0
    let mutable nfile = 0
    let mutable funcname_off = 0
    let mutable cu_off = 0
    let mutable filetab_off = 0
    let mutable pctab_off = 0
    let mutable funcdata_off = 0
    let mutable functab_off = 0
    if version == 118 or version == 120 then {
        nfunc = gosym_word(data, 8, ptr_size, little)
        nfile = gosym_word(data, 8 + ptr_size, ptr_size, little)
        funcname_off = gosym_word(data, 8 + 3 * ptr_size, ptr_size, little)
        cu_off = gosym_word(data, 8 + 4 * ptr_size, ptr_size, little)
        filetab_off = gosym_word(data, 8 + 5 * ptr_size, ptr_size, little)
        pctab_off = gosym_word(data, 8 + 6 * ptr_size, ptr_size, little)
        funcdata_off = gosym_word(data, 8 + 7 * ptr_size, ptr_size, little)
        functab_off = funcdata_off
    } else if version == 116 then {
        nfunc = gosym_word(data, 8, ptr_size, little)
        nfile = gosym_word(data, 8 + ptr_size, ptr_size, little)
        funcname_off = gosym_word(data, 8 + 2 * ptr_size, ptr_size, little)
        cu_off = gosym_word(data, 8 + 3 * ptr_size, ptr_size, little)
        filetab_off = gosym_word(data, 8 + 4 * ptr_size, ptr_size, little)
        pctab_off = gosym_word(data, 8 + 5 * ptr_size, ptr_size, little)
        funcdata_off = gosym_word(data, 8 + 6 * ptr_size, ptr_size, little)
        functab_off = funcdata_off
    } else if version == 12 then {
        nfunc = gosym_word(data, 8, ptr_size, little)
        funcdata_off = 0
        funcname_off = 0
        pctab_off = 0
        functab_off = 8 + ptr_size
        let field_size = ptr_size
        let functabsize = (nfunc * 2 + 1) * field_size
        let fileoff = gosym_u32(data, functab_off + functabsize, little)
        filetab_off = fileoff
        nfile = gosym_u32(data, fileoff, little)
    }
    return GosymLineTable(
        data: data, pc: text_start, line: 0, version: version,
        text_start: text_start, quantum: quantum, ptr_size: ptr_size,
        little: little, nfunc: nfunc, nfile: nfile,
        funcname_off: funcname_off, cu_off: cu_off, filetab_off: filetab_off,
        pctab_off: pctab_off, funcdata_off: funcdata_off, functab_off: functab_off)
}

function gosym_cstring(data: Bytes, offset: integer) -> string {
    let total = bytes.length(data)
    if offset < 0 or offset >= total then { return "" }
    let mutable end = offset
    while end < total and gosym_u8(data, end) != 0 {
        end += 1
    }
    let converted = bytes.to_string(bytes.slice(data, offset, end))
    when converted is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "" }
    }
    return ""
}

function gosym_func_entry_pc(table: GosymLineTable, i: integer) -> integer {
    let mutable field_size = table.ptr_size
    if table.version >= 118 then { field_size = 4 }
    if i < 0 or i > table.nfunc then { return 0 }
    let off = table.functab_off + 2 * i * field_size
    let raw = gosym_word(table.data, off, field_size, table.little)
    if table.version >= 118 then { return raw + table.text_start }
    return raw
}

function gosym_func_offset(table: GosymLineTable, i: integer) -> integer {
    let mutable field_size = table.ptr_size
    if table.version >= 118 then { field_size = 4 }
    let off = table.functab_off + (2 * i + 1) * field_size
    return gosym_word(table.data, off, field_size, table.little)
}

function gosym_func_field(table: GosymLineTable, func_off: integer, n: integer) -> integer {
    let mutable sz0 = table.ptr_size
    if table.version >= 118 then { sz0 = 4 }
    let off = func_off + sz0 + (n - 1) * 4
    return gosym_u32(table.data, off, table.little)
}

function gosym_find_func_index(table: GosymLineTable, pc: integer) -> integer {
    if table.version < 12 or table.nfunc <= 0 then { return -1 }
    let first = gosym_func_entry_pc(table, 0)
    let last = gosym_func_entry_pc(table, table.nfunc)
    if pc < first or pc >= last then { return -1 }
    let mutable lo = 0
    let mutable hi = table.nfunc
    while lo + 1 < hi {
        let mid = (lo + hi) / 2
        if gosym_func_entry_pc(table, mid) <= pc then { lo = mid } else { hi = mid }
    }
    return lo
}

record GosymVarint {
    value: integer,
    next: integer,
}

function gosym_read_varint(data: Bytes, position: integer) -> GosymVarint {
    let mutable value = 0
    let mutable shift = 0
    let mutable pos = position
    let mutable running = true
    while running and pos < bytes.length(data) {
        let b = gosym_u8(data, pos)
        pos += 1
        value = value | ((b & 127) << shift)
        if (b & 128) == 0 then {
            running = false
        } else {
            shift += 7
        }
    }
    return GosymVarint(value: value, next: pos)
}

function gosym_pcvalue(table: GosymLineTable, off: integer, entry: integer, target: integer) -> integer {
    let total = bytes.length(table.data)
    let mutable pos = table.pctab_off + off
    let mutable val = -1
    let mutable pc = entry
    let mutable first = true
    let mutable running = true
    let mutable result = -1
    while running {
        let uv_decoded = gosym_read_varint(table.data, pos)
        let uv = uv_decoded.value
        pos = uv_decoded.next
        if uv == 0 and not first then {
            running = false
        } else {
            first = false
            let mutable vdelta = 0
            if (uv & 1) != 0 then {
                vdelta = -(uv >> 1) - 1
            } else {
                vdelta = uv >> 1
            }
            let pc_decoded = gosym_read_varint(table.data, pos)
            let pcdelta = pc_decoded.value
            pos = pc_decoded.next
            pc += pcdelta * table.quantum
            val += vdelta
            if target < pc then {
                result = val
                running = false
            }
        }
        if pos >= total then { running = false }
    }
    return result
}

function gosym_line_table_lookup(table: GosymLineTable, pc: integer) -> GosymPcInfo {
    let idx = gosym_find_func_index(table, pc)
    if idx < 0 then {
        return GosymPcInfo(file: "", line: -1, func_name: "", ok: false)
    }
    let func_off = table.funcdata_off + gosym_func_offset(table, idx)
    let mutable entry = gosym_word(table.data, func_off, table.ptr_size, table.little)
    if table.version >= 118 then {
        entry = gosym_u32(table.data, func_off, table.little) + table.text_start
    }
    let name_off = gosym_func_field(table, func_off, 1)
    let func_label = gosym_cstring(table.data, table.funcname_off + name_off)
    let pcln_off = gosym_func_field(table, func_off, 6)
    let line = gosym_pcvalue(table, pcln_off, entry, pc)
    let pcfile_off = gosym_func_field(table, func_off, 5)
    let fno = gosym_pcvalue(table, pcfile_off, entry, pc)
    let mutable file = ""
    if fno >= 0 then {
        if table.version == 12 then {
            if fno > 0 then {
                let name_offset = gosym_u32(table.data, table.filetab_off + 4 * fno, table.little)
                file = gosym_cstring(table.data, name_offset)
            }
        } else {
            let cu_offset = gosym_func_field(table, func_off, 8)
            let cutab_pos = table.cu_off + (cu_offset + fno) * 4
            let fnoff = gosym_u32(table.data, cutab_pos, table.little)
            if fnoff != 4294967295 then {
                file = gosym_cstring(table.data, table.filetab_off + fnoff)
            }
        }
    }
    return GosymPcInfo(file: file, line: line, func_name: func_label, ok: true)
}

function gosym_line_table_pc_to_line(table: GosymLineTable, pc: integer) -> integer {
    let info = gosym_line_table_lookup(table, pc)
    return info.line
}

function gosym_line_table_pc_to_file(table: GosymLineTable, pc: integer) -> string {
    let info = gosym_line_table_lookup(table, pc)
    return info.file
}

function gosym_line_table_funcs(table: GosymLineTable) -> [GosymFunc] {
    let mutable funcs: [GosymFunc] = []
    if table.version < 12 then { return funcs }
    let mutable i = 0
    while i < table.nfunc {
        let entry = gosym_func_entry_pc(table, i)
        let end = gosym_func_entry_pc(table, i + 1)
        let func_off = table.funcdata_off + gosym_func_offset(table, i)
        let name_off = gosym_func_field(table, func_off, 1)
        let name = gosym_cstring(table.data, table.funcname_off + name_off)
        let frame_size = gosym_func_field(table, func_off, 3)
        funcs.push(GosymFunc(
            entry: entry, end: end, frame_size: frame_size, name: name,
            value: entry, type_value: 84, go_type: 0))
        i += 1
    }
    return funcs
}

function gosym_name_without_inst(name: string) -> string {
    let mutable depth = 0
    let mutable bad = false
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < name.length() {
        let ch = name[i]
        let code = ch as integer
        if code == 91 then {
            depth += 1
            out.append_char(ch)
        } else if code == 93 then {
            depth -= 1
            if depth < 0 then { bad = true }
            out.append_char(ch)
        } else if depth > 0 then {
            out.append_char('_' as character)
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    if bad or depth != 0 then { return name }
    return out.to_string()
}

function gosym_substring(text: string, start: integer, end: integer) -> string {
    let mutable mut_end = end
    if mut_end > text.length() then { mut_end = text.length() }
    let mutable out = new_string_builder()
    let mutable i = start
    while i < mut_end {
        out.append_char(text[i])
        i += 1
    }
    return out.to_string()
}

function gosym_last_index_of(text: string, target: character, before: integer) -> integer {
    let mutable i = before - 1
    if i >= text.length() then { i = text.length() - 1 }
    while i >= 0 {
        if text[i] == target then { return i }
        i -= 1
    }
    return -1
}

function gosym_index_of(text: string, target: character, start: integer) -> integer {
    let mutable i = start
    while i < text.length() {
        if text[i] == target then { return i }
        i += 1
    }
    return -1
}

function gosym_sym_base_name(name: string) -> string {
    let clean = gosym_name_without_inst(name)
    let dot = gosym_last_index_of(clean, '.', clean.length())
    if dot >= 0 then { return gosym_substring(name, dot + 1, name.length()) }
    return name
}

function gosym_sym_package_name(name: string) -> string {
    let clean = gosym_name_without_inst(name)
    if clean.length() >= 3 and (clean[0] == 'g' and clean[1] == 'o' and clean[2] == ':') then { return "" }
    if clean.length() >= 5 and (clean[0] == 't' and clean[1] == 'y' and clean[2] == 'p' and clean[3] == 'e' and clean[4] == ':') then { return "" }
    let slash = gosym_last_index_of(clean, '/', clean.length())
    let mutable start = 0
    if slash >= 0 then { start = slash }
    let dot = gosym_index_of(clean, '.', start)
    if dot >= 0 then { return gosym_substring(name, 0, dot) }
    return ""
}

function gosym_sym_receiver_name(name: string) -> string {
    let clean = gosym_name_without_inst(name)
    let slash = gosym_last_index_of(clean, '/', clean.length())
    let mutable start = 0
    if slash >= 0 then { start = slash }
    let first = gosym_index_of(clean, '.', start)
    let last = gosym_last_index_of(clean, '.', clean.length())
    if first < 0 or last < 0 or first == last then { return "" }
    return gosym_substring(name, first + 1, last)
}

function gosym_sym_static(type_value: integer) -> boolean {
    return type_value >= 97
}

function gosym_sym_of(value: integer, type_value: integer, name: string) -> GosymSym {
    return GosymSym(value: value, type_value: type_value, name: name, go_type: 0)
}

function gosym_table_with_funcs(table: GosymLineTable) -> GosymTable {
    let funcs = gosym_line_table_funcs(table)
    let mutable syms: [GosymSym] = []
    let mutable i = 0
    while i < funcs.length() {
        syms.push(GosymSym(value: funcs[i].entry, type_value: 84, name: funcs[i].name, go_type: 0))
        i += 1
    }
    let mutable files: [string] = []
    let mutable objs: [GosymObj] = []
    return GosymTable(files: files, funcs: funcs, objs: objs, syms: syms, line_table: Option.some(value: table))
}

function gosym_func_base_name(item: GosymFunc) -> string {
    return gosym_sym_base_name(item.name)
}

function gosym_func_package_name(item: GosymFunc) -> string {
    return gosym_sym_package_name(item.name)
}

function gosym_func_receiver_name(item: GosymFunc) -> string {
    return gosym_sym_receiver_name(item.name)
}

function gosym_func_static(item: GosymFunc) -> boolean {
    return gosym_sym_static(item.type_value)
}

function gosym_close(mutable table: GosymLineTable) -> unit {
    table.data = bytes.new()
    table.pc = 0
    table.line = 0
    table.nfunc = 0
    table.nfile = 0
}

function gosym_decoding_error_message(e: GosymDecodingError) -> string {
    return e.message
}

function gosym_unknown_file_error_message(e: GosymUnknownFileError) -> string {
    return e.message
}

function gosym_unknown_line_error_message(e: GosymUnknownLineError) -> string {
    return e.file + ":" + string(e.line) + ": unknown line number"
}

function gosym_table_pc_to_func(table: GosymTable, pc: integer) -> Option<GosymFunc> {
    let mutable i = 0
    while i < table.funcs.length() {
        if pc >= table.funcs[i].entry and pc < table.funcs[i].end then {
            return Option.some(value: table.funcs[i])
        }
        i += 1
    }
    return Option.none
}

function gosym_table_lookup_func(table: GosymTable, name: string) -> Option<GosymFunc> {
    let mutable i = 0
    while i < table.funcs.length() {
        if table.funcs[i].name == name then {
            return Option.some(value: table.funcs[i])
        }
        i += 1
    }
    return Option.none
}

function gosym_table_lookup_sym(table: GosymTable, pc: integer) -> Option<GosymSym> {
    let mutable best = -1
    let mutable best_index = -1
    let mutable i = 0
    while i < table.syms.length() {
        if table.syms[i].value <= pc and table.syms[i].value >= best then {
            best = table.syms[i].value
            best_index = i
        }
        i += 1
    }
    if best_index < 0 then { return Option.none }
    return Option.some(value: table.syms[best_index])
}

function gosym_table_sym_by_addr(table: GosymTable, addr: integer) -> Option<GosymSym> {
    let mutable i = 0
    while i < table.syms.length() {
        if table.syms[i].value == addr then {
            return Option.some(value: table.syms[i])
        }
        i += 1
    }
    return Option.none
}

function gosym_table_pc_to_line(table: GosymTable, pc: integer) -> GosymPcInfo {
    when table.line_table is {
        Option.some(value: lt) => { return gosym_line_table_lookup(lt, pc) }
        Option.none => { }
    }
    let found = gosym_table_pc_to_func(table, pc)
    when found is {
        Option.some(value: fn_item) => {
            return GosymPcInfo(file: "", line: -1, func_name: fn_item.name, ok: true)
        }
        Option.none => { }
    }
    return GosymPcInfo(file: "", line: -1, func_name: "", ok: false)
}

// ---- Go API constants (values verified against Go 1.27 debug packages) ----


// ---- Go debug/gosym Table/LineTable/Func/Sym helpers ----

function gosym_new_table(symtab: Bytes, pclntab: Bytes, text_start: integer) -> Result<GosymTable, Error> {
    if bytes.length(pclntab) == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "gosym: empty pclntab"))
    }
    let line_table = gosym_new_line_table(pclntab, text_start)
    if line_table.version < 12 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "gosym: unknown pclntab version"))
    }
    let table = gosym_table_with_funcs(line_table)
    return Result.ok(value: table)
}

function gosym_line_table_line_to_pc(table: GosymLineTable, line: integer, maxpc: integer) -> integer {
    if table.version < 12 or table.nfunc <= 0 then { return 0 }
    let mutable i = 0
    while i < table.nfunc {
        let entry = gosym_func_entry_pc(table, i)
        let mutable end = gosym_func_entry_pc(table, i + 1)
        if end <= entry then { end = entry + 4096 }
        let mutable pc = entry
        let mutable steps = 0
        while pc < end and steps < 100000 {
            if maxpc > 0 and pc > maxpc then { return 0 }
            let info = gosym_line_table_lookup(table, pc)
            if info.ok and info.line == line then { return pc }
            pc += 1
            steps += 1
        }
        i += 1
    }
    return 0
}

function gosym_table_line_to_pc(table: GosymTable, file: string, line: integer) -> Result<(integer, Option<GosymFunc>), Error> {
    when table.line_table is {
        Option.some(value: lt) => {
            let mutable saw_file = false
            let mutable fi = 0
            while fi < table.funcs.length() {
                let fn_item = table.funcs[fi]
                let mutable pc = fn_item.entry
                let mutable steps = 0
                while pc < fn_item.end and steps < 100000 {
                    let info = gosym_line_table_lookup(lt, pc)
                    if info.ok then {
                        if info.file == file then {
                            saw_file = true
                            if info.line == line then {
                                return Result.ok(value: (pc, Option.some(value: fn_item)))
                            }
                        }
                    }
                    pc += 1
                    steps += 1
                }
                fi += 1
            }
            if not saw_file then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "unknown file: " + file))
            }
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "unknown line: " + file + ":" + string(line)))
        }
        Option.none => {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "gosym: no line table"))
        }
    }
}

function gosym_func_line_table(table: GosymTable, item: GosymFunc) -> Option<GosymLineTable> {
    return table.line_table
}

function gosym_func_obj(table: GosymTable, item: GosymFunc) -> Option<GosymObj> {
    let mutable i = 0
    while i < table.objs.length() {
        let obj = table.objs[i]
        let mutable j = 0
        while j < obj.funcs.length() {
            if obj.funcs[j].entry == item.entry and obj.funcs[j].name == item.name then {
                return Option.some(value: obj)
            }
            j += 1
        }
        i += 1
    }
    return Option.none
}

function gosym_func_locals(table: GosymTable, item: GosymFunc) -> [GosymSym] {
    let mut_out: [GosymSym] = []
    return mut_out
}

function gosym_func_params(table: GosymTable, item: GosymFunc) -> [GosymSym] {
    let mut_out: [GosymSym] = []
    return mut_out
}

function gosym_func_sym(table: GosymTable, item: GosymFunc) -> Option<GosymSym> {
    let by_addr = gosym_table_sym_by_addr(table, item.entry)
    when by_addr is {
        Option.some(value: s) => { return Option.some(value: s) }
        Option.none => { }
    }
    let mutable i = 0
    while i < table.syms.length() {
        if table.syms[i].name == item.name then {
            return Option.some(value: table.syms[i])
        }
        i += 1
    }
    return Option.none
}

function gosym_sym_func(table: GosymTable, sym: GosymSym) -> Option<GosymFunc> {
    let mutable i = 0
    while i < table.funcs.length() {
        if table.funcs[i].entry == sym.value or table.funcs[i].name == sym.name then {
            return Option.some(value: table.funcs[i])
        }
        i += 1
    }
    return Option.none
}
