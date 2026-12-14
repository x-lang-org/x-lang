// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/archive/zip/writer.go
module zip

import bufio
import encoding.binary
import errors
import hash
import hash.crc32
import io
import io.fs
import strings
import unicode.utf8
import time

let err_long_name = errors::new("zip: FileHeader.Name too long")

let err_long_extra = errors::new("zip: FileHeader.Extra too long")

// Writer implements a zip file writer.
export struct Writer {
    cw: &CountWriter,
    dir: [&Header],
    last: &FileWriter,
    closed: boolean,
    compressors: {uint16: Compressor},
    comment: string,
    test_hook_close_size_offset: (uint64, uint64) -> unit,
}

struct Header {
    export file_header: &FileHeader,
    offset: uint64,
    raw: boolean,
}

export function (self_recv: Header).file_info() -> fs::FileInfo {
    return self_recv.file_header.file_info()
}

export function (self_recv: Header).mod_time() -> time::Time {
    return self_recv.file_header.mod_time()
}

export function (self_recv: Header).mode() -> fs::FileMode {
    return self_recv.file_header.mode()
}

export function (self_recv: Header).set_mod_time(t: time::Time) {
    self_recv.file_header.set_mod_time(t)
}

export function (self_recv: Header).set_mode(mode: fs::FileMode) {
    self_recv.file_header.set_mode(mode)
}

function (self_recv: Header).has_data_descriptor() -> boolean {
    return self_recv.file_header.has_data_descriptor()
}

// new_writer returns a new `Writer` writing a zip file to w.
// Note that the exact bytes written to w are not covered by the Go 1
// compatibility promise. Callers, including tests, should not depend on the
// exact written bytes.
export function new_writer(w: io::Writer) -> &Writer {
    return &Writer { cw: &CountWriter { w: bufio::new_writer(w) } }
}

// Writer.set_offset sets the offset of the beginning of the zip data within the
// underlying writer. It should be used when the zip data is appended to an
// existing file, such as a binary executable.
// It must be called before any data is written.
export function (mutable w: &Writer).set_offset(n: int64) {
    if w.cw.count != 0 {
        panic("zip: SetOffset called after data was written")
    }
    w.cw.count = n
}

// Writer.flush flushes any buffered data to the underlying writer.
// Calling Flush is not normally necessary; calling Close is sufficient.
export function (w: &Writer).flush() -> Error {
    return (assert_as<&bufio::Writer>(w.cw.w)).flush()
}

// Writer.set_comment sets the end-of-central-directory comment field.
// It can only be called before `Writer.close`.
export function (mutable w: &Writer).set_comment(comment: string) -> Error {
    if comment.length() > UINT16MAX {
        return errors::new("zip: Writer.Comment too long")
    }
    w.comment = comment
    return nil
}

// Writer.close finishes writing the zip file by writing the central directory.
// It does not close the underlying writer.
export function (mutable w: &Writer).close() -> Error {
    if w.last != nil and not w.last.closed {
        {
            let err = w.last.close()
            if err != nil {
                return err
            }
        }
        w.last = nil
    }
    if w.closed {
        return errors::new("zip: writer closed twice")
    }
    w.closed = true
    let start = w.cw.count
    let mutable used_zip64 = false
    for h in w.dir {
        let mutable reader_version = h.file_header.reader_version
        if h.file_header.compressed_size64 >= UINT32MAX or h.file_header.uncompressed_size64 >= UINT32MAX or h.offset >= UINT32MAX {
            used_zip64 = true
            reader_version = max(reader_version, ZIP_VERSION45)
            let mutable size: uint16 = 0
            let buf: [byte; 28] = ([byte; 28])::zero()
            let mutable eb = buf[..] as WriteBuf
            eb.uint16(ZIP64_EXTRA_ID)
            eb.uint16(0)
            if h.file_header.uncompressed_size64 >= UINT32MAX {
                eb.uint64(h.file_header.uncompressed_size64)
                size += 8
            }
            if h.file_header.compressed_size64 >= UINT32MAX {
                eb.uint64(h.file_header.compressed_size64)
                size += 8
            }
            if h.offset >= UINT32MAX {
                eb.uint64(h.offset)
                size += 8
            }
            let mutable sb = buf[2..] as WriteBuf
            sb.uint16(size)
            h.file_header.extra = h.file_header.extra.extend(buf[..<4 + size])
        }
        let buf: [byte; DIRECTORY_HEADER_LEN] = ([byte; 46])::zero()
        let mutable b = buf[..] as WriteBuf
        b.uint32(DIRECTORY_HEADER_SIGNATURE as uint32)
        b.uint16(h.file_header.creator_version)
        b.uint16(reader_version)
        b.uint16(h.file_header.flags)
        b.uint16(h.file_header.method)
        b.uint16(h.file_header.modified_time)
        b.uint16(h.file_header.modified_date)
        b.uint32(h.file_header.crc32)
        b.uint32(min(h.file_header.compressed_size64, UINT32MAX) as uint32)
        b.uint32(min(h.file_header.uncompressed_size64, UINT32MAX) as uint32)
        b.uint16(h.file_header.name.length() as uint16)
        b.uint16(h.file_header.extra.length() as uint16)
        b.uint16(h.file_header.comment.length() as uint16)
        b = b[4..]
        b.uint32(h.file_header.external_attrs)
        b.uint32(min(h.offset, UINT32MAX) as uint32)
        {
            let (_, err) = w.cw.write(buf[..])
            if err != nil {
                return err
            }
        }
        {
            let (_, err) = io::write_string(w.cw, h.file_header.name)
            if err != nil {
                return err
            }
        }
        {
            let (_, err) = w.cw.write(h.file_header.extra)
            if err != nil {
                return err
            }
        }
        {
            let (_, err) = io::write_string(w.cw, h.file_header.comment)
            if err != nil {
                return err
            }
        }
    }
    let end = w.cw.count
    let records = w.dir.length() as uint64
    let size = (end - start) as uint64
    let offset = start as uint64
    {
        let f = w.test_hook_close_size_offset
        if f != nil {
            f(size, offset)
        }
    }
    if used_zip64 or records >= UINT16MAX or size >= UINT32MAX or offset >= UINT32MAX {
        let buf: [byte; DIRECTORY64_END_LEN + DIRECTORY64_LOC_LEN] = ([byte; 76])::zero()
        let mutable b = buf[..] as WriteBuf
        b.uint32(DIRECTORY64_END_SIGNATURE)
        b.uint64(DIRECTORY64_END_LEN - 12)
        b.uint16(ZIP_VERSION45)
        b.uint16(ZIP_VERSION45)
        b.uint32(0)
        b.uint32(0)
        b.uint64(records)
        b.uint64(records)
        b.uint64(size)
        b.uint64(offset)
        b.uint32(DIRECTORY64_LOC_SIGNATURE)
        b.uint32(0)
        b.uint64(end as uint64)
        b.uint32(1)
        {
            let (_, err) = w.cw.write(buf[..])
            if err != nil {
                return err
            }
        }
    }
    let buf: [byte; DIRECTORY_END_LEN] = ([byte; 22])::zero()
    let mutable b = buf[..] as WriteBuf
    b.uint32(DIRECTORY_END_SIGNATURE as uint32)
    b = b[4..]
    b.uint16(min(UINT16MAX, records) as uint16)
    b.uint16(min(UINT16MAX, records) as uint16)
    b.uint32(min(UINT32MAX, size) as uint32)
    b.uint32(min(UINT32MAX, offset) as uint32)
    b.uint16(w.comment.length() as uint16)
    {
        let (_, err) = w.cw.write(buf[..])
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = io::write_string(w.cw, w.comment)
        if err != nil {
            return err
        }
    }
    return (assert_as<&bufio::Writer>(w.cw.w)).flush()
}

// Writer.create adds a file to the zip file using the provided name.
// It returns a `Writer` to which the file contents should be written.
// The file contents will be compressed using the `DEFLATE` method.
// The name must be a relative path: it must not start with a drive
// letter (e.g. C:) or leading slash, and only forward slashes are
// allowed. To create a directory instead of a file, add a trailing
// slash to the name. Duplicate names will not overwrite previous entries
// and are appended to the zip file.
// The file's contents must be written to the `io::Writer` before the next
// call to `Writer.create`, `Writer.create_header`, or `Writer.close`.
export function (mutable w: &Writer).create(name: string) -> (io::Writer, Error) {
    let header = &FileHeader { name: name, method: DEFLATE }
    return w.create_header(header)
}

// detect_utf8 reports whether s is a valid UTF-8 string, and whether the string
// must be considered UTF-8 encoding (i.e., not compatible with CP-437, ASCII,
// or any other common encoding).
function detect_utf8(s: string) -> (boolean, boolean) {
    let mutable require: boolean = false
    {
        let mutable i = 0
        while i < s.length() {
            let (r, size) = utf8::decode_rune_in_string(s[i..])
            i += size
            if r < 0x20 or r > 0x7d or r == 0x5c {
                if not utf8::valid_rune(r) or (r == utf8::RUNE_ERROR and size == 1) {
                    return (false, false)
                }
                require = true
            }
        }
    }
    return (true, require)
}

// Writer.prepare performs the bookkeeping operations required at the start of
// CreateHeader and CreateRaw.
function (mutable w: &Writer).prepare(fh: &FileHeader) -> Error {
    if w.last != nil and not w.last.closed {
        {
            let err = w.last.close()
            if err != nil {
                return err
            }
        }
    }
    if w.dir.length() > 0 and w.dir[w.dir.length() - 1].file_header == fh {
        return errors::new("archive/zip: invalid duplicate FileHeader")
    }
    return nil
}

// Writer.create_header adds a file to the zip archive using the provided `FileHeader`
// for the file metadata. `Writer` takes ownership of fh and may mutate
// its fields. The caller must not modify fh after calling `Writer.create_header`.
// This returns a `Writer` to which the file contents should be written.
// The file's contents must be written to the io.Writer before the next
// call to `Writer.create`, `Writer.create_header`, `Writer.create_raw`, or `Writer.close`.
export function (mutable w: &Writer).create_header(mutable fh: &FileHeader) -> (io::Writer, Error) {
    {
        let err = w.prepare(fh)
        if err != nil {
            return (nil, err)
        }
    }
    let (utf8_valid1, utf8_require1) = detect_utf8(fh.name)
    let (utf8_valid2, utf8_require2) = detect_utf8(fh.comment)
    when {
        fh.non_utf8 => {
            fh.flags &= ~(0x800 as uint16)
        }
        (utf8_require1 or utf8_require2) and utf8_valid1 and utf8_valid2 => {
            fh.flags |= 0x800
        }
    }
    fh.creator_version = (fh.creator_version & 0xff00) | ZIP_VERSION20
    fh.reader_version = ZIP_VERSION20
    if not fh.modified.is_zero() {
        (fh.modified_date, fh.modified_time) = time_to_ms_dos_time(fh.modified)
        let mbuf: [byte; 9] = ([byte; 9])::zero()
        let mt = fh.modified.unix() as uint32
        let mutable eb = mbuf[..] as WriteBuf
        eb.uint16(EXT_TIME_EXTRA_ID)
        eb.uint16(5)
        eb.uint8(1)
        eb.uint32(mt)
        fh.extra = fh.extra.extend(mbuf[..])
    }
    let mutable ow: io::Writer = nil
    let mutable fw: &FileWriter = nil
    let h = &Header { file_header: fh, offset: w.cw.count as uint64 }
    if strings::has_suffix(fh.name, "/") {
        fh.method = STORE
        fh.flags &= ~(0x8 as uint16)
        fh.compressed_size = 0
        fh.compressed_size64 = 0
        fh.uncompressed_size = 0
        fh.uncompressed_size64 = 0
        ow = DirWriter {}
    } else {
        fh.flags |= 0x8
        fw = &FileWriter { zipw: w.cw, comp_count: &CountWriter { w: w.cw }, crc32: crc32::new_ieee() }
        let comp = w.compressor(fh.method)
        if comp == nil {
            return (nil, err_algorithm)
        }
        let mutable err: Error = nil
        (fw.comp, err) = comp(fw.comp_count)
        if err != nil {
            return (nil, err)
        }
        fw.raw_count = &CountWriter { w: fw.comp }
        fw.header = h
        ow = fw
    }
    w.dir = w.dir.appending(h)
    {
        let err = write_header(w.cw, h)
        if err != nil {
            return (nil, err)
        }
    }
    w.last = fw
    return (ow, nil)
}

function write_header(w: io::Writer, mutable h: &Header) -> Error {
    const MAX_UINT16 = (1 << 16) - 1
    if h.file_header.name.length() > MAX_UINT16 {
        return err_long_name
    }
    if h.file_header.extra.length() > MAX_UINT16 {
        return err_long_extra
    }
    let mutable zip64_extra_info: [byte] = nil
    let mutable reader_version = h.file_header.reader_version
    let no_data_descriptor = h.raw and not h.file_header.has_data_descriptor()
    if no_data_descriptor and (h.file_header.compressed_size64 > UINT32MAX or h.file_header.uncompressed_size64 > UINT32MAX) {
        reader_version = max(reader_version, ZIP_VERSION45)
        zip64_extra_info = ([byte])::with_length(20)
        let mutable b = zip64_extra_info as WriteBuf
        b.uint16(ZIP64_EXTRA_ID)
        b.uint16(16)
        b.uint64(h.file_header.uncompressed_size64)
        b.uint64(h.file_header.compressed_size64)
    }
    let buf: [byte; FILE_HEADER_LEN] = ([byte; 30])::zero()
    let mutable b = buf[..] as WriteBuf
    b.uint32(FILE_HEADER_SIGNATURE as uint32)
    b.uint16(reader_version)
    b.uint16(h.file_header.flags)
    b.uint16(h.file_header.method)
    b.uint16(h.file_header.modified_time)
    b.uint16(h.file_header.modified_date)
    if no_data_descriptor {
        b.uint32(h.file_header.crc32)
        if zip64_extra_info != nil {
            b.uint32(UINT32MAX)
            b.uint32(UINT32MAX)
        } else {
            b.uint32(h.file_header.compressed_size64 as uint32)
            b.uint32(h.file_header.uncompressed_size64 as uint32)
        }
    } else {
        b.uint32(0)
        b.uint32(0)
        b.uint32(0)
    }
    b.uint16(h.file_header.name.length() as uint16)
    b.uint16((h.file_header.extra.length() + zip64_extra_info.length()) as uint16)
    {
        let (_, err) = w.write(buf[..])
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = io::write_string(w, h.file_header.name)
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = w.write(h.file_header.extra)
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = w.write(zip64_extra_info)
        if err != nil {
            return err
        }
    }
    return nil
}

// Writer.create_raw adds a file to the zip archive using the provided `FileHeader` and
// returns a `Writer` to which the file contents should be written. The file's
// contents must be written to the io.Writer before the next call to `Writer.create`,
// `Writer.create_header`, `Writer.create_raw`, or `Writer.close`.
// In contrast to `Writer.create_header`, the bytes passed to Writer are not compressed.
// CreateRaw's argument is stored in w. If the argument is a pointer to the embedded
// `FileHeader` in a `File` obtained from a `Reader` created from in-memory data,
// then w will refer to all of that memory.
export function (mutable w: &Writer).create_raw(mutable fh: &FileHeader) -> (io::Writer, Error) {
    {
        let err = w.prepare(fh)
        if err != nil {
            return (nil, err)
        }
    }
    fh.compressed_size = min(fh.compressed_size64, UINT32MAX) as uint32
    fh.uncompressed_size = min(fh.uncompressed_size64, UINT32MAX) as uint32
    let h = &Header { file_header: fh, offset: w.cw.count as uint64, raw: true }
    w.dir = w.dir.appending(h)
    {
        let err = write_header(w.cw, h)
        if err != nil {
            return (nil, err)
        }
    }
    if strings::has_suffix(fh.name, "/") {
        w.last = nil
        return (DirWriter {}, nil)
    }
    let fw = &FileWriter { header: h, zipw: w.cw }
    w.last = fw
    return (fw, nil)
}

// Writer.copy copies the file f (obtained from a `Reader`) into w. It copies the raw
// form directly bypassing decompression, compression, and validation.
export function (mutable w: &Writer).copy(mutable f: &File) -> Error {
    let (r, mutable err) = f.open_raw()
    if err != nil {
        return err
    }
    let mutable fh = f.file_header
    let mutable fw: io::Writer = nil
    (fw, err) = w.create_raw(&fh)
    if err != nil {
        return err
    }
    (_, err) = io::copy(fw, r)
    return err
}

// Writer.register_compressor registers or overrides a custom compressor for a specific
// method ID. If a compressor for a given method is not found, `Writer` will
// default to looking up the compressor at the package level.
export function (mutable w: &Writer).register_compressor(method: uint16, comp: Compressor) {
    if w.compressors == nil {
        w.compressors = ({uint16: Compressor})::new()
    }
    w.compressors[method] = comp
}

// Writer.add_fs adds the files from fs.FS to the archive.
// It walks the directory tree starting at the root of the filesystem
// adding each file to the zip using deflate while maintaining the directory structure.
export function (mutable w: &Writer).add_fs(fsys: fs::FS) -> Error {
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
        if not d.is_dir() and not info.mode().is_regular() {
            return errors::new("zip: cannot add non-regular file")
        }
        let mutable h: &FileHeader = nil
        (h, err) = file_info_header(info)
        if err != nil {
            return err
        }
        h.name = name
        if d.is_dir() {
            h.name += "/"
        }
        h.method = DEFLATE
        let mutable fw: io::Writer = nil
        (fw, err) = w.create_header(h)
        if err != nil {
            return err
        }
        if d.is_dir() {
            return nil
        }
        let mutable f: fs::File = nil
        (f, err) = fsys.open(name)
        if err != nil {
            return err
        }
        defer f.close()
        (_, err) = io::copy(fw, f)
        return err
    })
}

function (w: &Writer).compressor(method: uint16) -> Compressor {
    let mutable comp = w.compressors[method]
    if comp == nil {
        comp = compressor(method)
    }
    return comp
}

struct DirWriter {}

export function (DirWriter).write(b: [byte]) -> (integer, Error) {
    if b.length() == 0 {
        return (0, nil)
    }
    return (0, errors::new("zip: write to directory"))
}

struct FileWriter {
    export header: &Header,
    zipw: io::Writer,
    raw_count: &CountWriter,
    comp: io::WriteCloser,
    comp_count: &CountWriter,
    crc32: hash::Hash32,
    closed: boolean,
}

export function (self_recv: FileWriter).file_info() -> fs::FileInfo {
    return self_recv.header.file_header.file_info()
}

export function (self_recv: FileWriter).mod_time() -> time::Time {
    return self_recv.header.file_header.mod_time()
}

export function (self_recv: FileWriter).mode() -> fs::FileMode {
    return self_recv.header.file_header.mode()
}

export function (self_recv: FileWriter).set_mod_time(t: time::Time) {
    self_recv.header.file_header.set_mod_time(t)
}

export function (self_recv: FileWriter).set_mode(mode: fs::FileMode) {
    self_recv.header.file_header.set_mode(mode)
}

function (self_recv: FileWriter).has_data_descriptor() -> boolean {
    return self_recv.header.file_header.has_data_descriptor()
}

export function (mutable w: &FileWriter).write(p: [byte]) -> (integer, Error) {
    if w.closed {
        return (0, errors::new("zip: write to closed file"))
    }
    if w.header.raw {
        return w.zipw.write(p)
    }
    w.crc32.write(p)
    return w.raw_count.write(p)
}

function (mutable w: &FileWriter).close() -> Error {
    if w.closed {
        return errors::new("zip: file closed twice")
    }
    w.closed = true
    if w.header.raw {
        return w.write_data_descriptor()
    }
    {
        let err = w.comp.close()
        if err != nil {
            return err
        }
    }
    let mutable fh = w.header.file_header
    fh.crc32 = w.crc32.sum32()
    fh.compressed_size64 = w.comp_count.count as uint64
    fh.uncompressed_size64 = w.raw_count.count as uint64
    if w.header.file_header.compressed_size64 > UINT32MAX or w.header.file_header.uncompressed_size64 > UINT32MAX {
        fh.compressed_size = UINT32MAX
        fh.uncompressed_size = UINT32MAX
        fh.reader_version = ZIP_VERSION45
    } else {
        fh.compressed_size = fh.compressed_size64 as uint32
        fh.uncompressed_size = fh.uncompressed_size64 as uint32
    }
    return w.write_data_descriptor()
}

function (mutable w: &FileWriter).write_data_descriptor() -> Error {
    if not w.header.file_header.has_data_descriptor() {
        return nil
    }
    let mutable buf: [byte] = nil
    if w.header.file_header.compressed_size64 > UINT32MAX or w.header.file_header.uncompressed_size64 > UINT32MAX {
        buf = ([byte])::with_length(DATA_DESCRIPTOR64_LEN)
    } else {
        buf = ([byte])::with_length(DATA_DESCRIPTOR_LEN)
    }
    let mutable b = buf as WriteBuf
    b.uint32(DATA_DESCRIPTOR_SIGNATURE)
    b.uint32(w.header.file_header.crc32)
    if w.header.file_header.compressed_size64 > UINT32MAX or w.header.file_header.uncompressed_size64 > UINT32MAX {
        b.uint64(w.header.file_header.compressed_size64)
        b.uint64(w.header.file_header.uncompressed_size64)
    } else {
        b.uint32(w.header.file_header.compressed_size)
        b.uint32(w.header.file_header.uncompressed_size)
    }
    let (_, err) = w.zipw.write(buf)
    return err
}

struct CountWriter {
    w: io::Writer,
    count: int64,
}

export function (mutable w: &CountWriter).write(p: [byte]) -> (integer, Error) {
    let (n, err) = w.w.write(p)
    w.count += n as int64
    return (n, err)
}

struct NopCloser {
    export writer: io::Writer,
}

export function (self_recv: NopCloser).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

export function (w: NopCloser).close() -> Error {
    return nil
}

type WriteBuf = [byte]

function (mutable b: &WriteBuf).uint8(v: uint8) {
    (*b)[0] = v
    *b = (*b)[1..]
}

function (mutable b: &WriteBuf).uint16(v: uint16) {
    binary::little_endian.put_uint16(*b, v)
    *b = (*b)[2..]
}

function (mutable b: &WriteBuf).uint32(v: uint32) {
    binary::little_endian.put_uint32(*b, v)
    *b = (*b)[4..]
}

function (mutable b: &WriteBuf).uint64(v: uint64) {
    binary::little_endian.put_uint64(*b, v)
    *b = (*b)[8..]
}
