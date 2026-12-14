// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/archive/tar/writer.go
module tar

import errors
import fmt
import io
import io.fs
import maps
import path
import slices
import strings
import time

// Writer provides sequential writing of a tar archive.
// `Writer.write_header` begins a new file with the provided `Header`,
// and then Writer can be treated as an io.Writer to supply that file's data.
export struct Writer {
    w: io::Writer,
    pad: int64,
    curr: FileWriter,
    hdr: Header,
    blk: Block,
    err: Error,
}

// new_writer creates a new Writer writing to w.
export function new_writer(w: io::Writer) -> &Writer {
    return &Writer { w: w, curr: &RegFileWriter { w: w, nb: 0 } }
}

interface FileWriter extends io::Writer, FileState {
    function read_from(_: io::Reader) -> (int64, Error)
}

// Writer.flush finishes writing the current file's block padding.
// The current file must be fully written before Flush can be called.
// This is unnecessary as the next call to `Writer.write_header` or `Writer.close`
// will implicitly flush out the file's padding.
export function (mutable tw: &Writer).flush() -> Error {
    if tw.err != nil {
        return tw.err
    }
    {
        let nb = tw.curr.logical_remaining()
        if nb > 0 {
            return fmt::errorf("archive/tar: missed writing %d bytes", nb)
        }
    }
    {
        (_, tw.err) = tw.w.write(zero_block[..<tw.pad])
        if tw.err != nil {
            return tw.err
        }
    }
    tw.pad = 0
    return nil
}

// Writer.write_header writes hdr and prepares to accept the file's contents.
// The Header.Size determines how many bytes can be written for the next file.
// If the current file is not fully written, then this returns an error.
// This implicitly flushes any padding necessary before writing the header.
export function (mutable tw: &Writer).write_header(hdr: &Header) -> Error {
    {
        let err = tw.flush()
        if err != nil {
            return err
        }
    }
    tw.hdr = *hdr
    if tw.hdr.typeflag == TYPE_REG_A {
        if strings::has_suffix(tw.hdr.name, "/") {
            tw.hdr.typeflag = TYPE_DIR
        } else {
            tw.hdr.typeflag = TYPE_REG
        }
    }
    if tw.hdr.format == FORMAT_UNKNOWN {
        tw.hdr.mod_time = tw.hdr.mod_time.round(time::SECOND)
        tw.hdr.access_time = time::Time {}
        tw.hdr.change_time = time::Time {}
    }
    let (allowed_formats, pax_hdrs, err) = tw.hdr.allowed_formats()
    when {
        allowed_formats.has(FORMAT_USTAR) => {
            tw.err = tw.write_ustar_header(&tw.hdr)
            return tw.err
        }
        allowed_formats.has(FORMAT_PAX) => {
            tw.err = tw.write_pax_header(&tw.hdr, pax_hdrs)
            return tw.err
        }
        allowed_formats.has(FORMAT_GNU) => {
            tw.err = tw.write_gnu_header(&tw.hdr)
            return tw.err
        }
        _ => {
            return err
        }
    }
}

function (mutable tw: &Writer).write_ustar_header(mutable hdr: &Header) -> Error {
    let mutable name_prefix: string = ""
    {
        let (prefix, suffix, ok) = split_ustar_path(hdr.name)
        if ok {
            (name_prefix, hdr.name) = (prefix, suffix)
        }
    }
    let mutable f = Formatter {}
    let mutable blk = tw.template_v7_plus(hdr, f.format_string, f.format_octal)
    f.format_string(blk.to_ustar().prefix(), name_prefix)
    blk.set_format(FORMAT_USTAR)
    if f.err != nil {
        return f.err
    }
    return tw.write_raw_header(blk, hdr.size, hdr.typeflag)
}

function (mutable tw: &Writer).write_pax_header(hdr: &Header, pax_hdrs: {string: string}) -> Error {
    let real_name = hdr.name
    let real_size = hdr.size
    _ = real_size
    let is_global = hdr.typeflag == TYPE_X_GLOBAL_HEADER
    if pax_hdrs.length() > 0 or is_global {
        let mutable buf = strings::Builder {}
        for k in slices::sorted(maps::keys(pax_hdrs)) {
            let (rec, err) = format_pax_record(k, pax_hdrs[k])
            if err != nil {
                return err
            }
            buf.write_string(rec)
        }
        let mutable name: string = ""
        let mutable flag: byte = 0
        if is_global {
            name = real_name
            if name == "" {
                name = "GlobalHead.0.0"
            }
            flag = TYPE_X_GLOBAL_HEADER
        } else {
            let (dir, file) = path::split(real_name)
            name = path::join(dir, "PaxHeaders.0", file)
            flag = TYPE_X_HEADER
        }
        let data = buf.string()
        if data.length() > MAX_SPECIAL_FILE_SIZE {
            return err_field_too_long
        }
        {
            let err = tw.write_raw_file(name, data, flag, FORMAT_PAX)
            if err != nil or is_global {
                return err
            }
        }
    }
    let mutable f = Formatter {}
    let fmt_str = function(b: [byte], s: string) {
        f.format_string(b, to_ascii(s))
    }
    let mutable blk = tw.template_v7_plus(hdr, fmt_str, f.format_octal)
    blk.set_format(FORMAT_PAX)
    {
        let err = tw.write_raw_header(blk, hdr.size, hdr.typeflag)
        if err != nil {
            return err
        }
    }
    return nil
}

function (mutable tw: &Writer).write_gnu_header(hdr: &Header) -> Error {
    // Use long-link files if Name or Linkname exceeds the field size.
    const LONG_NAME = "././@LongLink"
    if hdr.name.length() > NAME_SIZE {
        let data = hdr.name + "\x00"
        {
            let err = tw.write_raw_file(LONG_NAME, data, TYPE_GNU_LONG_NAME, FORMAT_GNU)
            if err != nil {
                return err
            }
        }
    }
    if hdr.linkname.length() > NAME_SIZE {
        let data = hdr.linkname + "\x00"
        {
            let err = tw.write_raw_file(LONG_NAME, data, TYPE_GNU_LONG_LINK, FORMAT_GNU)
            if err != nil {
                return err
            }
        }
    }
    let mutable f = Formatter {}
    let spd: SparseDatas = nil
    let spb: [byte] = nil
    let mutable blk = tw.template_v7_plus(hdr, f.format_string, f.format_numeric)
    if not hdr.access_time.is_zero() {
        f.format_numeric(blk.to_gnu().access_time(), hdr.access_time.unix())
    }
    if not hdr.change_time.is_zero() {
        f.format_numeric(blk.to_gnu().change_time(), hdr.change_time.unix())
    }
    blk.set_format(FORMAT_GNU)
    {
        let err = tw.write_raw_header(blk, hdr.size, hdr.typeflag)
        if err != nil {
            return err
        }
    }
    if spd.length() > 0 {
        {
            let (_, err) = tw.w.write(spb)
            if err != nil {
                return err
            }
        }
        tw.curr = &SparseFileWriter { fw: tw.curr, sp: spd, pos: 0 }
    }
    return nil
}

type StringFormatter = ([byte], string) -> unit

type NumberFormatter = ([byte], int64) -> unit

// Writer.template_v7_plus fills out the V7 fields of a block using values from hdr.
// It also fills out fields (uname, gname, devmajor, devminor) that are
// shared in the USTAR, PAX, and GNU formats using the provided formatters.
// The block returned is only valid until the next call to
// templateV7Plus or writeRawFile.
function (mutable tw: &Writer).template_v7_plus(hdr: &Header, fmt_str: StringFormatter, fmt_num: NumberFormatter) -> &Block {
    tw.blk.reset()
    let mutable mod_time = hdr.mod_time
    if mod_time.is_zero() {
        mod_time = time::unix(0, 0)
    }
    let mutable v7 = tw.blk.to_v7()
    v7.type_flag()[0] = hdr.typeflag
    fmt_str(v7.name(), hdr.name)
    fmt_str(v7.link_name(), hdr.linkname)
    fmt_num(v7.mode(), hdr.mode)
    fmt_num(v7.uid(), hdr.uid as int64)
    fmt_num(v7.gid(), hdr.gid as int64)
    fmt_num(v7.size(), hdr.size)
    fmt_num(v7.mod_time(), mod_time.unix())
    let mutable ustar = tw.blk.to_ustar()
    fmt_str(ustar.user_name(), hdr.uname)
    fmt_str(ustar.group_name(), hdr.gname)
    fmt_num(ustar.dev_major(), hdr.devmajor)
    fmt_num(ustar.dev_minor(), hdr.devminor)
    return &tw.blk
}

// Writer.write_raw_file writes a minimal file with the given name and flag type.
// It uses format to encode the header format and will write data as the body.
// It uses default values for all of the other fields (as BSD and GNU tar does).
function (mutable tw: &Writer).write_raw_file(mutable name: string, data: string, flag: byte, format: Format) -> Error {
    tw.blk.reset()
    name = to_ascii(name)
    if name.length() > NAME_SIZE {
        name = name[..<NAME_SIZE]
    }
    name = strings::trim_right(name, "/")
    let mutable f = Formatter {}
    let mutable v7 = tw.blk.to_v7()
    v7.type_flag()[0] = flag
    f.format_string(v7.name(), name)
    f.format_octal(v7.mode(), 0)
    f.format_octal(v7.uid(), 0)
    f.format_octal(v7.gid(), 0)
    f.format_octal(v7.size(), data.length() as int64)
    f.format_octal(v7.mod_time(), 0)
    tw.blk.set_format(format)
    if f.err != nil {
        return f.err
    }
    {
        let err = tw.write_raw_header(&tw.blk, data.length() as int64, flag)
        if err != nil {
            return err
        }
    }
    let (_, err) = io::write_string(tw, data)
    return err
}

// Writer.write_raw_header writes the value of blk, regardless of its value.
// It sets up the Writer such that it can accept a file of the given size.
// If the flag is a special header-only flag, then the size is treated as zero.
function (mutable tw: &Writer).write_raw_header(blk: &Block, mutable size: int64, flag: byte) -> Error {
    {
        let err = tw.flush()
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = tw.w.write(blk[..])
        if err != nil {
            return err
        }
    }
    if is_header_only_type(flag) {
        size = 0
    }
    tw.curr = &RegFileWriter { w: tw.w, nb: size }
    tw.pad = block_padding(size)
    return nil
}

// Writer.add_fs adds the files from fs.FS to the archive.
// It walks the directory tree starting at the root of the filesystem
// adding each file to the tar archive while maintaining the directory structure.
export function (mutable tw: &Writer).add_fs(fsys: fs::FS) -> Error {
    return fs::walk_dir(fsys, ".", function(name: string, d: fs::DirEntry, mutable err: Error) -> Error {
        if err != nil {
            return err
        }
        if name == "." {
            return nil
        }
        let mutable info: fs::FileInfo = nil
        (info, err) = d.info()
        if err != nil {
            return err
        }
        let mutable link_target = ""
        {
            let typ = d.type()
            if typ == fs::MODE_SYMLINK {
                let mutable err: Error = nil
                (link_target, err) = fs::read_link(fsys, name)
                if err != nil {
                    return err
                }
            } else if not typ.is_regular() and typ != fs::MODE_DIR {
                return errors::new("tar: cannot add non-regular file")
            }
        }
        let mutable h: &Header = nil
        (h, err) = file_info_header(info, link_target)
        if err != nil {
            return err
        }
        h.name = name
        if d.is_dir() {
            h.name += "/"
        }
        {
            let err = tw.write_header(h)
            if err != nil {
                return err
            }
        }
        if not d.type().is_regular() {
            return nil
        }
        let mutable f: fs::File = nil
        (f, err) = fsys.open(name)
        if err != nil {
            return err
        }
        defer f.close()
        (_, err) = io::copy(tw, f)
        return err
    })
}

// split_ustar_path splits a path according to USTAR prefix and suffix rules.
// If the path is not splittable, then it will return ("", "", false).
function split_ustar_path(name: string) -> (string, string, boolean) {
    let mutable length = name.length()
    if length <= NAME_SIZE or not is_ascii(name) {
        return ("", "", false)
    } else if length > PREFIX_SIZE + 1 {
        length = PREFIX_SIZE + 1
    } else if name[length - 1] == '/' {
        length -= 1
    }
    let i = strings::last_index(name[..<length], "/")
    let nlen = name.length() - i - 1
    let plen = i
    if i <= 0 or nlen > NAME_SIZE or nlen == 0 or plen > PREFIX_SIZE {
        return ("", "", false)
    }
    return (name[..<i], name[i + 1..], true)
}

// Writer.write writes to the current file in the tar archive.
// Write returns the error `err_write_too_long` if more than
// Header.Size bytes are written after `Writer.write_header`.
// Calling Write on special types like `TYPE_LINK`, `TYPE_SYMLINK`, `TYPE_CHAR`,
// `TYPE_BLOCK`, `TYPE_DIR`, and `TYPE_FIFO` returns (0, `err_write_too_long`) regardless
// of what the `Header.size` claims.
export function (mutable tw: &Writer).write(b: [byte]) -> (integer, Error) {
    if tw.err != nil {
        return (0, tw.err)
    }
    let (n, err) = tw.curr.write(b)
    if err != nil and err != err_write_too_long {
        tw.err = err
    }
    return (n, err)
}

// Writer.read_from populates the content of the current file by reading from r.
// The bytes read must match the number of remaining bytes in the current file.
// If the current file is sparse and r is an io.ReadSeeker,
// then readFrom uses Seek to skip past holes defined in Header.SparseHoles,
// assuming that skipped regions are all NULs.
// This always reads the last byte to ensure r is the right size.
// TODO(dsnet): Re-export this when adding sparse file support.
// See https://golang.org/issue/22735
function (mutable tw: &Writer).read_from(r: io::Reader) -> (int64, Error) {
    if tw.err != nil {
        return (0, tw.err)
    }
    let (n, err) = tw.curr.read_from(r)
    if err != nil and err != err_write_too_long {
        tw.err = err
    }
    return (n, err)
}

// Writer.close closes the tar archive by flushing the padding, and writing the footer.
// If the current file (from a prior call to `Writer.write_header`) is not fully written,
// then this returns an error.
export function (mutable tw: &Writer).close() -> Error {
    if tw.err == err_write_after_close {
        return nil
    }
    if tw.err != nil {
        return tw.err
    }
    let mutable err = tw.flush()
    {
        let mutable i = 0
        while i < 2 and err == nil {
            (_, err) = tw.w.write(zero_block[..])
            i += 1
        }
    }
    tw.err = err_write_after_close
    return err
}

// RegFileWriter is a fileWriter for writing data to a regular file entry.
struct RegFileWriter {
    w: io::Writer,
    nb: int64,
}

export function (mutable fw: &RegFileWriter).write(mutable b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let overwrite = b.length() as int64 > fw.nb
    if overwrite {
        b = b[..<fw.nb]
    }
    if b.length() > 0 {
        (n, err) = fw.w.write(b)
        fw.nb -= n as int64
    }
    when {
        err != nil => {
            return (n, err)
        }
        overwrite => {
            return (n, err_write_too_long)
        }
        _ => {
            return (n, nil)
        }
    }
}

export function (fw: &RegFileWriter).read_from(r: io::Reader) -> (int64, Error) {
    return io::copy(Anon_writer_0 { writer: fw }, r)
}

// RegFileWriter.logical_remaining implements fileState.logicalRemaining.
function (fw: RegFileWriter).logical_remaining() -> int64 {
    return fw.nb
}

// RegFileWriter.physical_remaining implements fileState.physicalRemaining.
function (fw: RegFileWriter).physical_remaining() -> int64 {
    return fw.nb
}

// SparseFileWriter is a fileWriter for writing data to a sparse file entry.
struct SparseFileWriter {
    fw: FileWriter,
    sp: SparseDatas,
    pos: int64,
}

export function (mutable sw: &SparseFileWriter).write(mutable b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let overwrite = b.length() as int64 > sw.logical_remaining()
    if overwrite {
        b = b[..<sw.logical_remaining()]
    }
    let b0 = b
    let end_pos = sw.pos + (b.length() as int64)
    while end_pos > sw.pos and err == nil {
        let mutable nf: integer = 0
        let data_start = sw.sp[0].offset
        let data_end = sw.sp[0].end_offset()
        if sw.pos < data_start {
            let bf = b[..<min(b.length() as int64, data_start - sw.pos)]
            (nf, err) = ZeroWriter {}.write(bf)
        } else {
            let bf = b[..<min(b.length() as int64, data_end - sw.pos)]
            (nf, err) = sw.fw.write(bf)
        }
        b = b[nf..]
        sw.pos += nf as int64
        if sw.pos >= data_end and sw.sp.length() > 1 {
            sw.sp = sw.sp[1..]
        }
    }
    n = b0.length() - b.length()
    when {
        err == err_write_too_long => {
            return (n, err_miss_data)
        }
        err != nil => {
            return (n, err)
        }
        sw.logical_remaining() == 0 and sw.physical_remaining() > 0 => {
            return (n, err_unref_data)
        }
        overwrite => {
            return (n, err_write_too_long)
        }
        _ => {
            return (n, nil)
        }
    }
}

export function (mutable sw: &SparseFileWriter).read_from(r: io::Reader) -> (int64, Error) {
    let mutable n: int64 = 0
    let mutable err: Error = nil
    let (rs, mutable ok) = try_as<io::ReadSeeker>(r)
    if ok {
        {
            let (_, err) = rs.seek(0, io::SEEK_CURRENT)
            if err != nil {
                ok = false
            }
        }
    }
    if not ok {
        return io::copy(Anon_writer_1 { writer: sw }, r)
    }
    let mutable read_last_byte: boolean = false
    let pos0 = sw.pos
    while sw.logical_remaining() > 0 and not read_last_byte and err == nil {
        let mutable nf: int64 = 0
        let data_start = sw.sp[0].offset
        let data_end = sw.sp[0].end_offset()
        if sw.pos < data_start {
            nf = data_start - sw.pos
            if sw.physical_remaining() == 0 {
                read_last_byte = true
                nf -= 1
            }
            (_, err) = rs.seek(nf, io::SEEK_CURRENT)
        } else {
            nf = data_end - sw.pos
            (nf, err) = io::copy_n(sw.fw, rs, nf)
        }
        sw.pos += nf
        if sw.pos >= data_end and sw.sp.length() > 1 {
            sw.sp = sw.sp[1..]
        }
    }
    if read_last_byte and err == nil {
        (_, err) = must_read_full(rs, [0])
        sw.pos += 1
    }
    n = sw.pos - pos0
    when {
        err == io::eof => {
            return (n, io::err_unexpected_eof)
        }
        err == err_write_too_long => {
            return (n, err_miss_data)
        }
        err != nil => {
            return (n, err)
        }
        sw.logical_remaining() == 0 and sw.physical_remaining() > 0 => {
            return (n, err_unref_data)
        }
        _ => {
            return (n, ensure_eof(rs))
        }
    }
}

function (sw: SparseFileWriter).logical_remaining() -> int64 {
    return sw.sp[sw.sp.length() - 1].end_offset() - sw.pos
}

function (sw: SparseFileWriter).physical_remaining() -> int64 {
    return sw.fw.physical_remaining()
}

// ZeroWriter may only be written with NULs, otherwise it returns errWriteHole.
struct ZeroWriter {}

export function (ZeroWriter).write(b: [byte]) -> (integer, Error) {
    for (i, c) in b {
        if c != 0 {
            return (i, err_write_hole)
        }
    }
    return (b.length(), nil)
}

// ensure_eof checks whether r is at EOF, reporting ErrWriteTooLong if not so.
function ensure_eof(r: io::Reader) -> Error {
    let (n, err) = try_read_full(r, [0])
    when {
        n > 0 => {
            return err_write_too_long
        }
        err == io::eof => {
            return nil
        }
        _ => {
            return err
        }
    }
}

struct Anon_writer_0 {
    export writer: io::Writer,
}

export function (self_recv: Anon_writer_0).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

struct Anon_writer_1 {
    export writer: io::Writer,
}

export function (self_recv: Anon_writer_1).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}
