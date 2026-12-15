// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/debug/dwarf/line.x
module dwarf

import errors
import fmt
import io
import path
import strings

// A LineReader reads a sequence of `LineEntry` structures from a DWARF
// "line" section for a single compilation unit. LineEntries occur in
// order of increasing PC and each `LineEntry` gives metadata for the
// instructions from that `LineEntry`'s PC to just before the next
// `LineEntry`'s PC. The last entry will have the `LineEntry.end_sequence` field set.
export struct LineReader {
    buf: Buf,
    section: [byte],
    str: [byte],
    line_str: [byte],
    version: uint16,
    addrsize: integer,
    segment_selector_size: integer,
    min_instruction_length: integer,
    max_ops_per_instruction: integer,
    default_is_stmt: boolean,
    line_base: integer,
    line_range: integer,
    opcode_base: integer,
    opcode_lengths: [integer],
    directories: [string],
    file_entries: [&LineFile],
    program_offset: Offset,
    end_offset: Offset,
    initial_file_entries: integer,
    state: LineEntry,
    file_index: integer,
}

// A LineEntry is a row in a DWARF line table.
export struct LineEntry {
    export address: uint64,
    export op_index: integer,
    export file: &LineFile,
    export line: integer,
    export column: integer,
    export is_stmt: boolean,
    export basic_block: boolean,
    export prologue_end: boolean,
    export epilogue_begin: boolean,
    export isa: integer,
    export discriminator: integer,
    export end_sequence: boolean,
}

// A LineFile is a source file referenced by a DWARF line table entry.
export struct LineFile {
    export name: string,
    export mtime: uint64,
    export length: integer,
}

// Data.line_reader returns a new reader for the line table of compilation
// unit cu, which must be an `Entry` with tag `TAG_COMPILE_UNIT`.
// If this compilation unit has no line table, it returns nil, nil.
export function (mutable d: &Data).line_reader(mutable cu: &Entry) -> (&LineReader, Error) {
    if d.line == nil {
        return (nil, nil)
    }
    let (off, ok) = try_as<int64>(cu.val(ATTR_STMT_LIST))
    if not ok {
        return (nil, nil)
    }
    if off < 0 or off > d.line.length() as int64 {
        return (nil, errors::new("AttrStmtList value out of range"))
    }
    let (comp_dir, _) = try_as<string>(cu.val(ATTR_COMP_DIR))
    let u = &d.unit[d.offset_to_unit(cu.offset)]
    let buf = make_buf(d, u, "line", off as Offset, d.line[off..])
    let mutable r = LineReader { buf: buf, section: d.line, str: d.str, line_str: d.line_str }
    {
        let err = r.read_header(comp_dir)
        if err != nil {
            return (nil, err)
        }
    }
    r.reset()
    return (&r, nil)
}

// LineReader.read_header reads the line number program header from r.buf and sets
// all of the header fields in r.
function (mutable r: &LineReader).read_header(comp_dir: string) -> Error {
    let mutable buf = &r.buf
    let hdr_offset = buf.off
    let (unit_length, dwarf64) = buf.unit_length()
    r.end_offset = buf.off + unit_length
    if r.end_offset > buf.off + (buf.data.length() as Offset) {
        return DecodeError { name: "line", offset: hdr_offset, err: fmt::sprintf("line table end %d exceeds section size %d", r.end_offset, buf.off + (buf.data.length() as Offset)) }
    }
    r.version = buf.uint16()
    if buf.err == nil and (r.version < 2 or r.version > 5) {
        return DecodeError { name: "line", offset: hdr_offset, err: fmt::sprintf("unknown line table version %d", r.version) }
    }
    if r.version >= 5 {
        r.addrsize = buf.uint8() as integer
        r.segment_selector_size = buf.uint8() as integer
    } else {
        r.addrsize = buf.format.addrsize()
        r.segment_selector_size = 0
    }
    let mutable header_length: Offset = 0
    if dwarf64 {
        header_length = buf.uint64() as Offset
    } else {
        header_length = buf.uint32() as Offset
    }
    let program_offset = buf.off + header_length
    if program_offset > r.end_offset {
        return DecodeError { name: "line", offset: hdr_offset, err: fmt::sprintf("malformed line table: program offset %d exceeds end offset %d", program_offset, r.end_offset) }
    }
    r.program_offset = program_offset
    r.min_instruction_length = buf.uint8() as integer
    if r.version >= 4 {
        r.max_ops_per_instruction = buf.uint8() as integer
    } else {
        r.max_ops_per_instruction = 1
    }
    r.default_is_stmt = buf.uint8() != 0
    r.line_base = buf.uint8() as int8 as integer
    r.line_range = buf.uint8() as integer
    if buf.err != nil {
        return buf.err
    }
    if r.max_ops_per_instruction == 0 {
        return DecodeError { name: "line", offset: hdr_offset, err: "invalid maximum operations per instruction: 0" }
    }
    if r.line_range == 0 {
        return DecodeError { name: "line", offset: hdr_offset, err: "invalid line range: 0" }
    }
    r.opcode_base = buf.uint8() as integer
    r.opcode_lengths = ([integer])::with_length(r.opcode_base)
    {
        let mutable i = 1
        while i < r.opcode_base {
            r.opcode_lengths[i] = buf.uint8() as integer
            i += 1
        }
    }
    if buf.err != nil {
        return buf.err
    }
    for (i, length) in r.opcode_lengths {
        {
            let (known, ok) = known_opcode_lengths[i]
            if ok and known != length {
                return DecodeError { name: "line", offset: hdr_offset, err: fmt::sprintf("opcode %d expected to have length %d, but has length %d", i, known, length) }
            }
        }
    }
    if r.version < 5 {
        r.directories = [comp_dir]
        loop {
            let mutable directory = buf.string()
            if buf.err != nil {
                return buf.err
            }
            if directory.length() == 0 {
                break
            }
            if not path_is_abs(directory) {
                directory = path_join_inner(comp_dir, directory)
            }
            r.directories = r.directories.appending(directory)
        }
        r.file_entries = ([&LineFile])::with_length(1)
        loop {
            {
                let (done, err) = r.read_file_entry()
                if err != nil {
                    return err
                } else if done {
                    break
                }
            }
        }
    } else {
        let dir_format = r.read_lnct_format()
        let mutable c = buf.uint()
        r.directories = ([string])::with_length(c)
        for i in 0..<r.directories.length() {
            let (dir, _, _, err) = r.read_lnct(dir_format, dwarf64)
            if err != nil {
                return err
            }
            r.directories[i] = dir
        }
        let file_format = r.read_lnct_format()
        c = buf.uint()
        r.file_entries = ([&LineFile])::with_length(c)
        for i in 0..<r.file_entries.length() {
            let (name, mtime, size, err) = r.read_lnct(file_format, dwarf64)
            if err != nil {
                return err
            }
            r.file_entries[i] = &LineFile { name: name, mtime: mtime, length: size as integer }
        }
    }
    r.initial_file_entries = r.file_entries.length()
    return buf.err
}

// LnctForm is a pair of an LNCT code and a form. This represents an
// entry in the directory name or file name description in the DWARF 5
//line number program header.
struct LnctForm {
    lnct: integer,
    form: Format,
}

// LineReader.read_lnct_format reads an LNCT format description.
function (mutable r: &LineReader).read_lnct_format() -> [LnctForm] {
    let c = r.buf.uint8()
    let mutable ret = ([LnctForm])::with_length(c)
    for i in 0..<ret.length() {
        ret[i].lnct = r.buf.uint() as integer
        ret[i].form = r.buf.uint() as Format
    }
    return ret
}

// LineReader.read_lnct reads a sequence of LNCT entries and returns path information.
function (mutable r: &LineReader).read_lnct(s: [LnctForm], dwarf64: boolean) -> (string, uint64, uint64, Error) {
    let mutable path: string = ""
    let mutable mtime: uint64 = 0
    let mutable size: uint64 = 0
    let mutable dir: string = ""
    for lf in s {
        let mutable str: string = ""
        let mutable val: uint64 = 0
        when lf.form is {
            FORM_STRING => {
                str = r.buf.string()
            }
            FORM_STRP | FORM_LINE_STRP => {
                let mutable off: uint64 = 0
                if dwarf64 {
                    off = r.buf.uint64()
                } else {
                    off = r.buf.uint32() as uint64
                }
                if off as integer as uint64 != off {
                    return ("", 0, 0, DecodeError { name: "line", offset: r.buf.off, err: "strp/line_strp offset out of range" })
                }
                let mutable b1 = Buf {}
                if lf.form == FORM_STRP {
                    b1 = make_buf(r.buf.dwarf, r.buf.format, "str", 0, r.str)
                } else {
                    b1 = make_buf(r.buf.dwarf, r.buf.format, "line_str", 0, r.line_str)
                }
                b1.skip(off as integer)
                str = b1.string()
                if b1.err != nil {
                    return ("", 0, 0, DecodeError { name: "line", offset: r.buf.off, err: b1.err.error() })
                }
            }
            FORM_STRP_SUP => {
                if dwarf64 {
                    r.buf.uint64()
                } else {
                    r.buf.uint32()
                }
            }
            FORM_STRX => {
                r.buf.uint()
            }
            FORM_STRX1 => {
                r.buf.uint8()
            }
            FORM_STRX2 => {
                r.buf.uint16()
            }
            FORM_STRX3 => {
                r.buf.uint24()
            }
            FORM_STRX4 => {
                r.buf.uint32()
            }
            FORM_DATA1 => {
                val = r.buf.uint8() as uint64
            }
            FORM_DATA2 => {
                val = r.buf.uint16() as uint64
            }
            FORM_DATA4 => {
                val = r.buf.uint32() as uint64
            }
            FORM_DATA8 => {
                val = r.buf.uint64()
            }
            FORM_DATA16 => {
                r.buf.bytes(16)
            }
            FORM_DWARF_BLOCK => {
                r.buf.bytes(r.buf.uint() as integer)
            }
            FORM_UDATA => {
                val = r.buf.uint()
            }
        }
        when lf.lnct is {
            LNCT_PATH => {
                path = str
            }
            LNCT_DIRECTORY_INDEX => {
                if val >= r.directories.length() as uint64 {
                    return ("", 0, 0, DecodeError { name: "line", offset: r.buf.off, err: "directory index out of range" })
                }
                dir = r.directories[val]
            }
            LNCT_TIMESTAMP => {
                mtime = val
            }
            LNCT_SIZE => {
                size = val
            }
            LNCT_MD5 => {
            }
        }
    }
    if dir != "" and path != "" {
        path = path_join_inner(dir, path)
    }
    return (path, mtime, size, nil)
}

// LineReader.read_file_entry reads a file entry from either the header or a
// DW_LNE_define_file extended opcode and adds it to r.fileEntries. A
// true return value indicates that there are no more entries to read.
function (mutable r: &LineReader).read_file_entry() -> (boolean, Error) {
    let mutable name = r.buf.string()
    if r.buf.err != nil {
        return (false, r.buf.err)
    }
    if name.length() == 0 {
        return (true, nil)
    }
    let off = r.buf.off
    let dir_index = r.buf.uint() as integer
    if not path_is_abs(name) {
        if dir_index >= r.directories.length() {
            return (false, DecodeError { name: "line", offset: off, err: "directory index too large" })
        }
        name = path_join_inner(r.directories[dir_index], name)
    }
    let mtime = r.buf.uint()
    let length = r.buf.uint() as integer
    if r.file_entries.length() < r.file_entries.capacity() {
        let fe = r.file_entries[..<r.file_entries.length() + 1]
        if fe[fe.length() - 1] != nil {
            r.file_entries = fe
            return (false, nil)
        }
    }
    r.file_entries = r.file_entries.appending(&LineFile { name: name, mtime: mtime, length: length })
    return (false, nil)
}

// LineReader.update_file updates r.state.File after r.fileIndex has
// changed or r.fileEntries has changed.
function (mutable r: &LineReader).update_file() {
    if r.file_index < r.file_entries.length() {
        r.state.file = r.file_entries[r.file_index]
    } else {
        r.state.file = nil
    }
}

// LineReader.next sets *entry to the next row in this line table and moves to
// the next row. If there are no more entries and the line table is
// properly terminated, it returns `io::eof`.
// Rows are always in order of increasing entry.Address, but
// entry.Line may go forward or backward.
export function (mutable r: &LineReader).next(entry: &LineEntry) -> Error {
    if r.buf.err != nil {
        return r.buf.err
    }
    loop {
        if r.buf.data.length() == 0 {
            return io::eof
        }
        let emit = r.step(entry)
        if r.buf.err != nil {
            return r.buf.err
        }
        if emit {
            return nil
        }
    }
}

// known_opcode_lengths gives the opcode lengths (in varint arguments)
// of known standard opcodes.
let known_opcode_lengths: {integer: integer} = {
    LNS_COPY: 0,
    LNS_ADVANCE_PC: 1,
    LNS_ADVANCE_LINE: 1,
    LNS_SET_FILE: 1,
    LNS_NEGATE_STMT: 0,
    LNS_SET_BASIC_BLOCK: 0,
    LNS_CONST_ADD_PC: 0,
    LNS_SET_PROLOGUE_END: 0,
    LNS_SET_EPILOGUE_BEGIN: 0,
    LNS_SET_ISA: 1,
}

// LineReader.step processes the next opcode and updates r.state. If the opcode
// emits a row in the line table, this updates *entry and returns
// true.
function (mutable r: &LineReader).step(mutable entry: &LineEntry) -> boolean {
    let opcode = r.buf.uint8() as integer
    if opcode >= r.opcode_base {
        let adjusted_opcode = opcode - r.opcode_base
        r.advance_pc(adjusted_opcode / r.line_range)
        let line_delta = r.line_base + adjusted_opcode % r.line_range
        r.state.line += line_delta
        jump 'emit
    }
    when opcode is {
        0 => {
            let length = r.buf.uint() as Offset
            let start_off = r.buf.off
            let opcode = r.buf.uint8()
            when opcode is {
                LNE_END_SEQUENCE => {
                    r.state.end_sequence = true
                    *entry = r.state
                    r.reset_state()
                }
                LNE_SET_ADDRESS => {
                    when r.addrsize is {
                        1 => {
                            r.state.address = r.buf.uint8() as uint64
                        }
                        2 => {
                            r.state.address = r.buf.uint16() as uint64
                        }
                        4 => {
                            r.state.address = r.buf.uint32() as uint64
                        }
                        8 => {
                            r.state.address = r.buf.uint64()
                        }
                        _ => {
                            r.buf.error("unknown address size")
                        }
                    }
                }
                LNE_DEFINE_FILE => {
                    {
                        let (done, err) = r.read_file_entry()
                        if err != nil {
                            r.buf.err = err
                            return false
                        } else if done {
                            r.buf.err = DecodeError { name: "line", offset: start_off, err: "malformed DW_LNE_define_file operation" }
                            return false
                        }
                    }
                    r.update_file()
                }
                LNE_SET_DISCRIMINATOR => {
                    r.state.discriminator = r.buf.uint() as integer
                }
            }
            r.buf.skip((start_off + length - r.buf.off) as integer)
            if opcode == LNE_END_SEQUENCE {
                return true
            }
        }
        LNS_COPY => {
            jump 'emit
        }
        LNS_ADVANCE_PC => {
            r.advance_pc(r.buf.uint() as integer)
        }
        LNS_ADVANCE_LINE => {
            r.state.line += r.buf.int() as integer
        }
        LNS_SET_FILE => {
            r.file_index = r.buf.uint() as integer
            r.update_file()
        }
        LNS_SET_COLUMN => {
            r.state.column = r.buf.uint() as integer
        }
        LNS_NEGATE_STMT => {
            r.state.is_stmt = not r.state.is_stmt
        }
        LNS_SET_BASIC_BLOCK => {
            r.state.basic_block = true
        }
        LNS_CONST_ADD_PC => {
            r.advance_pc((255 - r.opcode_base) / r.line_range)
        }
        LNS_FIXED_ADVANCE_PC => {
            r.state.address += r.buf.uint16() as uint64
        }
        LNS_SET_PROLOGUE_END => {
            r.state.prologue_end = true
        }
        LNS_SET_EPILOGUE_BEGIN => {
            r.state.epilogue_begin = true
        }
        LNS_SET_ISA => {
            r.state.isa = r.buf.uint() as integer
        }
        _ => {
            {
                let mutable i = 0
                while i < r.opcode_lengths[opcode] {
                    r.buf.uint()
                    i += 1
                }
            }
        }
    }
    return false
    label 'emit:
    *entry = r.state
    r.state.basic_block = false
    r.state.prologue_end = false
    r.state.epilogue_begin = false
    r.state.discriminator = 0
    return true
}

// LineReader.advance_pc advances "operation pointer" (the combination of Address
// and OpIndex) in r.state by opAdvance steps.
function (mutable r: &LineReader).advance_pc(op_advance: integer) {
    let op_index = r.state.op_index + op_advance
    r.state.address += (r.min_instruction_length * (op_index / r.max_ops_per_instruction)) as uint64
    r.state.op_index = op_index % r.max_ops_per_instruction
}

// A LineReaderPos represents a position in a line table.
export struct LineReaderPos {
    off: Offset,
    num_file_entries: integer,
    state: LineEntry,
    file_index: integer,
}

// LineReader.tell returns the current position in the line table.
export function (r: &LineReader).tell() -> LineReaderPos {
    return LineReaderPos { off: r.buf.off, num_file_entries: r.file_entries.length(), state: r.state, file_index: r.file_index }
}

// LineReader.seek restores the line table reader to a position returned by `LineReader.tell`.
// The argument pos must have been returned by a call to `LineReader.tell` on this
//line table.
export function (mutable r: &LineReader).seek(pos: LineReaderPos) {
    r.buf.off = pos.off
    r.buf.data = r.section[r.buf.off..<r.end_offset]
    r.file_entries = r.file_entries[..<pos.num_file_entries]
    r.state = pos.state
    r.file_index = pos.file_index
}

// LineReader.reset repositions the line table reader at the beginning of the
//line table.
export function (mutable r: &LineReader).reset() {
    r.buf.off = r.program_offset
    r.buf.data = r.section[r.buf.off..<r.end_offset]
    r.file_entries = r.file_entries[..<r.initial_file_entries]
    r.reset_state()
}

// LineReader.reset_state resets r.state to its default values
function (mutable r: &LineReader).reset_state() {
    r.state = LineEntry {
        address: 0,
        op_index: 0,
        file: nil,
        line: 1,
        column: 0,
        is_stmt: r.default_is_stmt,
        basic_block: false,
        prologue_end: false,
        epilogue_begin: false,
        isa: 0,
        discriminator: 0,
    }
    r.file_index = 1
    r.update_file()
}

// LineReader.files returns the file name table of this compilation unit as of
// the current position in the line table. The file name table may be
// referenced from attributes in this compilation unit such as
// `ATTR_DECL_FILE`.
// Entry 0 is always nil, since file index 0 represents "no file".
// The file name table of a compilation unit is not fixed. Files
// returns the file table as of the current position in the line
// table. This may contain more entries than the file table at an
// earlier position in the line table, though existing entries never
// change.
export function (r: &LineReader).files() -> [&LineFile] {
    return r.file_entries
}

// err_unknown_pc is the error returned by LineReader.ScanPC when the
// seek PC is not covered by any entry in the line table.
export let err_unknown_pc = errors::new("ErrUnknownPC")

// LineReader.seek_pc sets *entry to the `LineEntry` that includes pc and positions
// the reader on the next entry in the line table. If necessary, this
// will seek backwards to find pc.
// If pc is not covered by any entry in this line table, SeekPC
// returns `err_unknown_pc`. In this case, *entry and the final seek
// position are unspecified.
// Note that DWARF line tables only permit sequential, forward scans.
// Hence, in the worst case, this takes time linear in the size of the
//line table. If the caller wishes to do repeated fast PC lookups, it
// should build an appropriate index of the line table.
export function (mutable r: &LineReader).seek_pc(pc: uint64, mutable entry: &LineEntry) -> Error {
    {
        let err = r.next(entry)
        if err != nil {
            return err
        }
    }
    if entry.address > pc {
        r.reset()
        {
            let err = r.next(entry)
            if err != nil {
                return err
            }
        }
        if entry.address > pc {
            r.reset()
            return err_unknown_pc
        }
    }
    loop {
        let mutable next = LineEntry {}
        let pos = r.tell()
        {
            let err = r.next(&next)
            if err != nil {
                if err == io::eof {
                    return err_unknown_pc
                }
                return err
            }
        }
        if next.address > pc {
            if entry.end_sequence {
                return err_unknown_pc
            }
            r.seek(pos)
            return nil
        }
        *entry = next
    }
}

// path_is_abs reports whether path is an absolute path (or "full path
// name" in DWARF parlance). This is in "whatever form makes sense for
// the host system", so this accepts both UNIX-style and DOS-style
// absolute paths. We avoid the filepath package because we want this
// to behave the same regardless of our host system and because we
// don't know what system the paths came from.
function path_is_abs(mutable path: string) -> boolean {
    (_, path) = split_drive(path)
    return path.length() > 0 and (path[0] == '/' or path[0] == '\\')
}

// path_join_inner joins dirname and filename. filename must be relative.
// DWARF paths can be UNIX-style or DOS-style, so this handles both.
function path_join_inner(mutable dirname: string, mutable filename: string) -> string {
    if dirname.length() == 0 {
        return filename
    }
    let (drive, _re_0_1) = split_drive(dirname)
    dirname = _re_0_1
    if drive == "" {
        return path::join(dirname, filename)
    }
    let (drive2, _re_1_1) = split_drive(filename)
    filename = _re_1_1
    if drive2 != "" {
        if not strings::equal_fold(drive, drive2) {
            return drive2 + filename
        }
    }
    if not (strings::has_suffix(dirname, "/") or strings::has_suffix(dirname, "\\")) and dirname != "" {
        let mutable sep = "\\"
        if strings::has_prefix(dirname, "/") {
            sep = "/"
        }
        dirname += sep
    }
    return drive + dirname + filename
}

// split_drive splits the DOS drive letter or UNC share point from
// path, if any. path == drive + rest
function split_drive(path: string) -> (string, string) {
    if path.length() >= 2 and path[1] == ':' {
        {
            let c = path[0]
            if ('a' <= c and c <= 'z') or ('A' <= c and c <= 'Z') {
                return (path[..<2], path[2..])
            }
        }
    }
    if path.length() > 3 and (path[0] == '\\' or path[0] == '/') and (path[1] == '\\' or path[1] == '/') {
        let npath = strings::replace_all(path, "/", "\\")
        let slash1 = strings::index_byte(npath[2..], '\\') + 2
        if slash1 > 2 {
            let slash2 = strings::index_byte(npath[slash1 + 1..], '\\') + slash1 + 1
            if slash2 > slash1 {
                return (path[..<slash2], path[slash2..])
            }
        }
    }
    return ("", path)
}
