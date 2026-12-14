// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/archive/zip/reader.go
module zip

import bufio
import encoding.binary
import errors
import fmt
import hash
import hash.crc32
import internal.godebug
import io
import io.fs
import os
import path
import path.filepath
import slices
import strings
import sync
import time

let mutable zipinsecurepath = godebug::new("zipinsecurepath")

export let err_format = errors::new("zip: not a valid zip file")

export let err_algorithm = errors::new("zip: unsupported compression algorithm")

export let err_checksum = errors::new("zip: checksum error")

export let err_insecure_path = errors::new("zip: insecure file path")

// A Reader serves content from a ZIP archive.
export struct Reader {
    r: io::ReaderAt,
    export file: [&File],
    export comment: string,
    decompressors: {uint16: Decompressor},
    base_offset: int64,
    file_list_once: sync::Once,
    file_list: [FileListEntry],
}

// A ReadCloser is a `Reader` that must be closed when no longer needed.
export struct ReadCloser {
    f: &os::File,
    export reader: Reader,
}

export function (self_recv: &ReadCloser).open(name: string) -> (fs::File, Error) {
    return self_recv.reader.open(name)
}

export function (self_recv: &ReadCloser).register_decompressor(method: uint16, dcomp: Decompressor) {
    self_recv.reader.register_decompressor(method, dcomp)
}

function (self_recv: &ReadCloser).decompressor(method: uint16) -> Decompressor {
    return self_recv.reader.decompressor(method)
}

function (self_recv: &ReadCloser).init(rdr: io::ReaderAt, size: int64) -> Error {
    return self_recv.reader.init(rdr, size)
}

function (self_recv: &ReadCloser).init_file_list() {
    self_recv.reader.init_file_list()
}

function (self_recv: &ReadCloser).open_lookup(name: string) -> &FileListEntry {
    return self_recv.reader.open_lookup(name)
}

function (self_recv: &ReadCloser).open_read_dir(dir: string) -> [FileListEntry] {
    return self_recv.reader.open_read_dir(dir)
}

// A File is a single file in a ZIP archive.
// The file information is in the embedded `FileHeader`.
// The file content can be accessed by calling `File.open`.
export struct File {
    export file_header: FileHeader,
    zip: &Reader,
    zipr: io::ReaderAt,
    header_offset: int64,
}

export function (self_recv: &File).file_info() -> fs::FileInfo {
    return self_recv.file_header.file_info()
}

export function (self_recv: &File).mod_time() -> time::Time {
    return self_recv.file_header.mod_time()
}

export function (self_recv: &File).mode() -> fs::FileMode {
    return self_recv.file_header.mode()
}

export function (self_recv: &File).set_mod_time(t: time::Time) {
    self_recv.file_header.set_mod_time(t)
}

export function (self_recv: &File).set_mode(mode: fs::FileMode) {
    self_recv.file_header.set_mode(mode)
}

function (self_recv: &File).has_data_descriptor() -> boolean {
    return self_recv.file_header.has_data_descriptor()
}

// open_reader will open the Zip file specified by name and return a ReadCloser.
// If any file inside the archive uses a non-local name
// (as defined by `filepath::is_local`) or a name containing backslashes
// and the GODEBUG environment variable contains `zipinsecurepath=0`,
// OpenReader returns the reader with an ErrInsecurePath error.
// A future version of Go may introduce this behavior by default.
// Programs that want to accept non-local names can ignore
// the ErrInsecurePath error and use the returned reader.
export function open_reader(name: string) -> (&ReadCloser, Error) {
    let (mutable f, mutable err) = os::open(name)
    if err != nil {
        return (nil, err)
    }
    let mutable fi: os::FileInfo = nil
    (fi, err) = f.stat()
    if err != nil {
        f.close()
        return (nil, err)
    }
    let mutable r = &ReadCloser {}
    {
        err = r.reader.init(f, fi.size())
        if err != nil and err != err_insecure_path {
            f.close()
            return (nil, err)
        }
    }
    r.f = f
    return (r, err)
}

// new_reader returns a new `Reader` reading from r, which is assumed to
// have the given size in bytes.
// If any file inside the archive uses a non-local name
// (as defined by `filepath::is_local`) or a name containing backslashes
// and the GODEBUG environment variable contains `zipinsecurepath=0`,
// NewReader returns the reader with an `err_insecure_path` error.
// A future version of Go may introduce this behavior by default.
// Programs that want to accept non-local names can ignore
// the `err_insecure_path` error and use the returned reader.
export function new_reader(r: io::ReaderAt, size: int64) -> (&Reader, Error) {
    if size < 0 {
        return (nil, errors::new("zip: size cannot be negative"))
    }
    let mutable zr = &Reader {}
    let mutable err: Error = nil
    {
        err = zr.init(r, size)
        if err != nil and err != err_insecure_path {
            return (nil, err)
        }
    }
    return (zr, err)
}

function (mutable r: &Reader).init(rdr: io::ReaderAt, size: int64) -> Error {
    let (end, base_offset, mutable err) = read_directory_end(rdr, size)
    if err != nil {
        return err
    }
    r.r = rdr
    r.base_offset = base_offset
    if end.directory_size < size as uint64 and ((size as uint64) - end.directory_size) / 30 >= end.directory_records {
        r.file = ([&File])::with_capacity(end.directory_records)
    }
    r.comment = end.comment
    let mutable rs = io::new_section_reader(rdr, 0, size)
    {
        (_, err) = rs.seek(r.base_offset + (end.directory_offset as int64), io::SEEK_START)
        if err != nil {
            return err
        }
    }
    let buf = bufio::new_reader(rs)
    loop {
        let mutable f = &File { zip: r, zipr: rdr }
        err = read_directory_header(f, buf)
        if err == err_format or err == io::err_unexpected_eof {
            break
        }
        if err != nil {
            return err
        }
        f.header_offset += r.base_offset
        r.file = r.file.appending(f)
    }
    if r.file.length() as uint16 != end.directory_records as uint16 {
        return err
    }
    if zipinsecurepath.value() == "0" {
        for f in r.file {
            if f.file_header.name == "" {
                continue
            }
            if not filepath::is_local(f.file_header.name) or strings::contains(f.file_header.name, "\\") {
                zipinsecurepath.inc_non_default()
                return err_insecure_path
            }
        }
    }
    return nil
}

// Reader.register_decompressor registers or overrides a custom decompressor for a
// specific method ID. If a decompressor for a given method is not found,
// `Reader` will default to looking up the decompressor at the package level.
export function (mutable r: &Reader).register_decompressor(method: uint16, dcomp: Decompressor) {
    if r.decompressors == nil {
        r.decompressors = ({uint16: Decompressor})::new()
    }
    r.decompressors[method] = dcomp
}

function (r: &Reader).decompressor(method: uint16) -> Decompressor {
    let mutable dcomp = r.decompressors[method]
    if dcomp == nil {
        dcomp = decompressor(method)
    }
    return dcomp
}

// ReadCloser.close closes the Zip file, rendering it unusable for I/O.
export function (mutable rc: &ReadCloser).close() -> Error {
    return rc.f.close()
}

// File.data_offset returns the offset of the file's possibly-compressed
// data, relative to the beginning of the zip file.
// Most callers should instead use `File.open`, which transparently
// decompresses data and verifies checksums.
export function (mutable f: &File).data_offset() -> (int64, Error) {
    let offset: int64 = 0
    let mutable err: Error = nil
    let mutable body_offset: int64 = 0
    (body_offset, err) = f.find_body_offset()
    if err != nil {
        return (offset, err)
    }
    return (f.header_offset + body_offset, nil)
}

// File.open returns a `ReadCloser` that provides access to the `File`'s contents.
// Multiple files may be read concurrently.
export function (mutable f: &File).open() -> (io::ReadCloser, Error) {
    let (body_offset, err) = f.find_body_offset()
    if err != nil {
        return (nil, err)
    }
    if strings::has_suffix(f.file_header.name, "/") {
        if f.file_header.uncompressed_size64 != 0 {
            return (&DirReader { err: err_format }, nil)
        } else {
            return (&DirReader { err: io::eof }, nil)
        }
    }
    let size = f.file_header.compressed_size64 as int64
    let r = io::new_section_reader(f.zipr, f.header_offset + body_offset, size)
    let dcomp = f.zip.decompressor(f.file_header.method)
    if dcomp == nil {
        return (nil, err_algorithm)
    }
    let mutable rc: io::ReadCloser = dcomp(r)
    let mutable desr: io::Reader = nil
    if f.file_header.has_data_descriptor() {
        desr = io::new_section_reader(f.zipr, f.header_offset + body_offset + size, DATA_DESCRIPTOR_LEN)
    }
    rc = &ChecksumReader { rc: rc, hash: crc32::new_ieee(), f: f, desr: desr }
    return (rc, nil)
}

// File.open_raw returns a `Reader` that provides access to the `File`'s contents without
// decompression.
export function (mutable f: &File).open_raw() -> (io::Reader, Error) {
    let (body_offset, err) = f.find_body_offset()
    if err != nil {
        return (nil, err)
    }
    let r = io::new_section_reader(f.zipr, f.header_offset + body_offset, f.file_header.compressed_size64 as int64)
    return (r, nil)
}

struct DirReader {
    err: Error,
}

export function (r: &DirReader).read(_: [byte]) -> (integer, Error) {
    return (0, r.err)
}

export function (r: &DirReader).close() -> Error {
    return nil
}

struct ChecksumReader {
    rc: io::ReadCloser,
    hash: hash::Hash32,
    nread: uint64,
    f: &File,
    desr: io::Reader,
    err: Error,
}

export function (mutable r: &ChecksumReader).stat() -> (fs::FileInfo, Error) {
    return (HeaderFileInfo { fh: &r.f.file_header }, nil)
}

export function (mutable r: &ChecksumReader).read(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if r.err != nil {
        return (0, r.err)
    }
    (n, err) = r.rc.read(b)
    r.hash.write(b[..<n])
    r.nread += n as uint64
    if r.nread > r.f.file_header.uncompressed_size64 {
        return (0, err_format)
    }
    if err == nil {
        return (n, err)
    }
    if err == io::eof {
        if r.nread != r.f.file_header.uncompressed_size64 {
            return (0, io::err_unexpected_eof)
        }
        if r.desr != nil {
            {
                let err1 = read_data_descriptor(r.desr, r.f)
                if err1 != nil {
                    if err1 == io::eof {
                        err = io::err_unexpected_eof
                    } else {
                        err = err1
                    }
                } else if r.hash.sum32() != r.f.file_header.crc32 {
                    err = err_checksum
                }
            }
        } else {
            if r.f.file_header.crc32 != 0 and r.hash.sum32() != r.f.file_header.crc32 {
                err = err_checksum
            }
        }
    }
    r.err = err
    return (n, err)
}

export function (r: &ChecksumReader).close() -> Error {
    return r.rc.close()
}

// File.find_body_offset does the minimum work to verify the file has a header
// and returns the file body offset.
function (f: &File).find_body_offset() -> (int64, Error) {
    let buf: [byte; FILE_HEADER_LEN] = ([byte; 30])::zero()
    {
        let (_, err) = f.zipr.read_at(buf[..], f.header_offset)
        if err != nil {
            return (0, err)
        }
    }
    let mutable b = buf[..] as ReadBuf
    {
        let sig = b.uint32()
        if sig != FILE_HEADER_SIGNATURE {
            return (0, err_format)
        }
    }
    b = b[22..]
    let filename_len = b.uint16() as integer
    let extra_len = b.uint16() as integer
    return ((FILE_HEADER_LEN + filename_len + extra_len) as int64, nil)
}

// read_directory_header attempts to read a directory header from r.
// It returns io.ErrUnexpectedEOF if it cannot read a complete header,
// and ErrFormat if it doesn't find a valid header signature.
function read_directory_header(mutable f: &File, r: io::Reader) -> Error {
    let buf: [byte; DIRECTORY_HEADER_LEN] = ([byte; 46])::zero()
    {
        let (_, err) = io::read_full(r, buf[..])
        if err != nil {
            return err
        }
    }
    let mutable b = buf[..] as ReadBuf
    {
        let sig = b.uint32()
        if sig != DIRECTORY_HEADER_SIGNATURE {
            return err_format
        }
    }
    f.file_header.creator_version = b.uint16()
    f.file_header.reader_version = b.uint16()
    f.file_header.flags = b.uint16()
    f.file_header.method = b.uint16()
    f.file_header.modified_time = b.uint16()
    f.file_header.modified_date = b.uint16()
    f.file_header.crc32 = b.uint32()
    f.file_header.compressed_size = b.uint32()
    f.file_header.uncompressed_size = b.uint32()
    f.file_header.compressed_size64 = f.file_header.compressed_size as uint64
    f.file_header.uncompressed_size64 = f.file_header.uncompressed_size as uint64
    let filename_len = b.uint16() as integer
    let extra_len = b.uint16() as integer
    let comment_len = b.uint16() as integer
    b = b[4..]
    f.file_header.external_attrs = b.uint32()
    f.header_offset = b.uint32() as int64
    let d = ([byte])::with_length(filename_len + extra_len + comment_len)
    {
        let (_, err) = io::read_full(r, d)
        if err != nil {
            return err
        }
    }
    f.file_header.name = d[..<filename_len] as string
    f.file_header.extra = d[filename_len..<filename_len + extra_len]
    f.file_header.comment = d[filename_len + extra_len..] as string
    let (utf8_valid1, utf8_require1) = detect_utf8(f.file_header.name)
    let (utf8_valid2, utf8_require2) = detect_utf8(f.file_header.comment)
    when {
        not utf8_valid1 or not utf8_valid2 => {
            f.file_header.non_utf8 = true
        }
        not utf8_require1 and not utf8_require2 => {
            f.file_header.non_utf8 = false
        }
        _ => {
            f.file_header.non_utf8 = f.file_header.flags & 0x800 == 0
        }
    }
    let mutable modified = time::Time {}
    label 'parse_extras:
    let mutable extra = f.file_header.extra as ReadBuf
    while extra.length() >= 4 {
        let field_tag = extra.uint16()
        let field_size = extra.uint16() as integer
        if extra.length() < field_size {
            break
        }
        let mutable field_buf = extra.sub(field_size)
        when field_tag is {
            ZIP64_EXTRA_ID => {
                if f.file_header.uncompressed_size == ~(0 as uint32) {
                    if field_buf.length() < 8 {
                        return err_format
                    }
                    f.file_header.uncompressed_size64 = field_buf.uint64()
                }
                if f.file_header.compressed_size == ~(0 as uint32) {
                    if field_buf.length() < 8 {
                        return err_format
                    }
                    f.file_header.compressed_size64 = field_buf.uint64()
                }
                if f.header_offset == (~(0 as uint32)) as int64 {
                    if field_buf.length() < 8 {
                        return err_format
                    }
                    f.header_offset = field_buf.uint64() as int64
                }
            }
            NTFS_EXTRA_ID => {
                if field_buf.length() < 4 {
                    continue 'parse_extras
                }
                field_buf.uint32()
                while field_buf.length() >= 4 {
                    let attr_tag = field_buf.uint16()
                    let attr_size = field_buf.uint16() as integer
                    if field_buf.length() < attr_size {
                        continue 'parse_extras
                    }
                    let mutable attr_buf = field_buf.sub(attr_size)
                    if attr_tag != 1 or attr_size != 24 {
                        continue
                    }
                    const TICKS_PER_SECOND = 1e7
                    let ts = attr_buf.uint64() as int64
                    let secs = ts / TICKS_PER_SECOND
                    let nsecs = 1e9 / TICKS_PER_SECOND * ts % TICKS_PER_SECOND
                    let epoch = time::date(1601, time::JANUARY, 1, 0, 0, 0, 0, time::utc)
                    modified = time::unix(epoch.unix() + secs, nsecs)
                }
            }
            UNIX_EXTRA_ID | INFO_ZIP_UNIX_EXTRA_ID => {
                if field_buf.length() < 8 {
                    continue 'parse_extras
                }
                field_buf.uint32()
                let ts = field_buf.uint32() as int64
                modified = time::unix(ts, 0)
            }
            EXT_TIME_EXTRA_ID => {
                if field_buf.length() < 5 or field_buf.uint8() & 1 == 0 {
                    continue 'parse_extras
                }
                let ts = field_buf.uint32() as int64
                modified = time::unix(ts, 0)
            }
        }
    }
    let msdos_modified = ms_dos_time_to_time(f.file_header.modified_date, f.file_header.modified_time)
    f.file_header.modified = msdos_modified
    if not modified.is_zero() {
        f.file_header.modified = modified.utc()
        if f.file_header.modified_time != 0 or f.file_header.modified_date != 0 {
            f.file_header.modified = modified.in(time_zone(msdos_modified.sub(modified)))
        }
    }
    return nil
}

function read_data_descriptor(r: io::Reader, f: &File) -> Error {
    let buf: [byte; DATA_DESCRIPTOR_LEN] = ([byte; 16])::zero()
    {
        let (_, err) = io::read_full(r, buf[..<4])
        if err != nil {
            return err
        }
    }
    let mutable off = 0
    let mutable maybe_sig = buf[..<4] as ReadBuf
    if maybe_sig.uint32() != DATA_DESCRIPTOR_SIGNATURE {
        off += 4
    }
    {
        let (_, err) = io::read_full(r, buf[off..<12])
        if err != nil {
            return err
        }
    }
    let mutable b = buf[..<12] as ReadBuf
    if b.uint32() != f.file_header.crc32 {
        return err_checksum
    }
    return nil
}

function read_directory_end(r: io::ReaderAt, size: int64) -> (&DirectoryEnd, int64, Error) {
    let mutable base_offset: int64 = 0
    let mutable buf: [byte] = nil
    let mutable directory_end_offset: int64 = 0
    for (i, b_len) in [1024, 65 * 1024] {
        if b_len > size {
            b_len = size
        }
        buf = ([byte])::with_length(b_len as integer)
        {
            let (_, err) = r.read_at(buf, size - b_len)
            if err != nil and err != io::eof {
                return (nil, 0, err)
            }
        }
        {
            let p = find_signature_in_block(buf)
            if p >= 0 {
                buf = buf[p..]
                directory_end_offset = size - b_len + (p as int64)
                break
            }
        }
        if i == 1 or b_len == size {
            return (nil, 0, err_format)
        }
    }
    let mutable b = buf[4..] as ReadBuf
    let mutable d = &DirectoryEnd {
        disk_nbr: b.uint16() as uint32,
        dir_disk_nbr: b.uint16() as uint32,
        dir_records_this_disk: b.uint16() as uint64,
        directory_records: b.uint16() as uint64,
        directory_size: b.uint32() as uint64,
        directory_offset: b.uint32() as uint64,
        comment_len: b.uint16(),
    }
    let l = d.comment_len as integer
    if l > b.length() {
        return (nil, 0, errors::new("zip: invalid comment length"))
    }
    d.comment = b[..<l] as string
    if d.directory_records == 0xffff or d.directory_size == 0xffffffff or d.directory_offset == 0xffffffff {
        let (p, mutable err) = find_directory64_end(r, directory_end_offset)
        if err == nil and p >= 0 {
            directory_end_offset = p
            err = read_directory64_end(r, p, d)
        }
        if err != nil {
            return (nil, 0, err)
        }
    }
    let max_int64 = ((1 << 63) - 1) as uint64
    if d.directory_size > max_int64 or d.directory_offset > max_int64 {
        return (nil, 0, err_format)
    }
    base_offset = directory_end_offset - (d.directory_size as int64) - (d.directory_offset as int64)
    {
        let o = base_offset + (d.directory_offset as int64)
        if o < 0 or o >= size {
            return (nil, 0, err_format)
        }
    }
    if base_offset > 0 {
        let off = d.directory_offset as int64
        let rs = io::new_section_reader(r, off, size - off)
        if read_directory_header(&File {}, rs) == nil {
            base_offset = 0
        }
    }
    return (d, base_offset, nil)
}

// find_directory64_end tries to read the zip64 locator just before the
// directory end and returns the offset of the zip64 directory end if
// found.
function find_directory64_end(r: io::ReaderAt, directory_end_offset: int64) -> (int64, Error) {
    let loc_offset = directory_end_offset - DIRECTORY64_LOC_LEN
    if loc_offset < 0 {
        return (-1, nil)
    }
    let buf = ([byte])::with_length(DIRECTORY64_LOC_LEN)
    {
        let (_, err) = r.read_at(buf, loc_offset)
        if err != nil {
            return (-1, err)
        }
    }
    let mutable b = buf as ReadBuf
    {
        let sig = b.uint32()
        if sig != DIRECTORY64_LOC_SIGNATURE {
            return (-1, nil)
        }
    }
    if b.uint32() != 0 {
        return (-1, nil)
    }
    let p = b.uint64()
    if b.uint32() != 1 {
        return (-1, nil)
    }
    return (p as int64, nil)
}

// read_directory64_end reads the zip64 directory end and updates the
// directory end with the zip64 directory end values.
function read_directory64_end(r: io::ReaderAt, offset: int64, mutable d: &DirectoryEnd) -> Error {
    let buf = ([byte])::with_length(DIRECTORY64_END_LEN)
    {
        let (_, err) = r.read_at(buf, offset)
        if err != nil {
            return err
        }
    }
    let mutable b = buf as ReadBuf
    {
        let sig = b.uint32()
        if sig != DIRECTORY64_END_SIGNATURE {
            return err_format
        }
    }
    b = b[12..]
    d.disk_nbr = b.uint32()
    d.dir_disk_nbr = b.uint32()
    d.dir_records_this_disk = b.uint64()
    d.directory_records = b.uint64()
    d.directory_size = b.uint64()
    d.directory_offset = b.uint64()
    return nil
}

function find_signature_in_block(b: [byte]) -> integer {
    {
        let mutable i = b.length() - DIRECTORY_END_LEN
        while i >= 0 {
            if b[i] == 'P' and b[i + 1] == 'K' and b[i + 2] == 0x05 and b[i + 3] == 0x06 {
                let n = (b[i + DIRECTORY_END_LEN - 2] as integer) | ((b[i + DIRECTORY_END_LEN - 1] as integer) << 8)
                if n + DIRECTORY_END_LEN + i > b.length() {
                    return -1
                }
                return i
            }
            i -= 1
        }
    }
    return -1
}

type ReadBuf = [byte]

function (mutable b: &ReadBuf).uint8() -> uint8 {
    let v = (*b)[0]
    *b = (*b)[1..]
    return v
}

function (mutable b: &ReadBuf).uint16() -> uint16 {
    let v = binary::little_endian.uint16(*b)
    *b = (*b)[2..]
    return v
}

function (mutable b: &ReadBuf).uint32() -> uint32 {
    let v = binary::little_endian.uint32(*b)
    *b = (*b)[4..]
    return v
}

function (mutable b: &ReadBuf).uint64() -> uint64 {
    let v = binary::little_endian.uint64(*b)
    *b = (*b)[8..]
    return v
}

function (mutable b: &ReadBuf).sub(n: integer) -> ReadBuf {
    let b2 = (*b)[..<n]
    *b = (*b)[n..]
    return b2
}

// A fileListEntry is a File and its ename.
// If file == nil, the fileListEntry describes a directory without metadata.
struct FileListEntry {
    name_field: string,
    file: &File,
    is_dir_field: boolean,
    is_dup: boolean,
}

interface FileInfoDirEntry extends fs::FileInfo, fs::DirEntry {}

function (mutable f: &FileListEntry).stat() -> (FileInfoDirEntry, Error) {
    if f.is_dup {
        return (nil, errors::new(f.name_field + ": duplicate entries in zip file"))
    }
    if not f.is_dir_field {
        return (HeaderFileInfo { fh: &f.file.file_header }, nil)
    }
    return (f, nil)
}

// Only used for directories.
export function (f: &FileListEntry).name() -> string {
    let (_, elem, _) = split(f.name_field)
    return elem
}

export function (f: &FileListEntry).size() -> int64 {
    return 0
}

export function (f: &FileListEntry).mode() -> fs::FileMode {
    return fs::MODE_DIR | 0o555
}

export function (f: &FileListEntry).type() -> fs::FileMode {
    return fs::MODE_DIR
}

export function (f: &FileListEntry).is_dir() -> boolean {
    return true
}

export function (f: &FileListEntry).sys() -> any {
    return nil
}

export function (f: &FileListEntry).mod_time() -> time::Time {
    if f.file == nil {
        return time::Time {}
    }
    return f.file.file_header.modified.utc()
}

export function (f: &FileListEntry).info() -> (fs::FileInfo, Error) {
    return (f, nil)
}

export function (f: &FileListEntry).string() -> string {
    return fs::format_dir_entry(f)
}

// to_valid_name coerces name to be a valid name for fs.FS.Open.
function to_valid_name(mutable name: string) -> string {
    name = strings::replace_all(name, "\\", "/")
    let mutable p = path::clean(name)
    p = strings::trim_prefix(p, "/")
    while strings::has_prefix(p, "../") {
        p = p["../".length()..]
    }
    return p
}

function (mutable r: &Reader).init_file_list() {
    r.file_list_once.do(function() {
        r.file_list = ([FileListEntry])::with_capacity(r.file.length())
        let mutable files = ({string: integer})::new()
        let mutable known_dirs = ({string: integer})::new()
        let mutable dirs = ({string: boolean})::new()
        for file in r.file {
            let is_dir = file.file_header.name.length() > 0 and file.file_header.name[file.file_header.name.length() - 1] == '/'
            let name = to_valid_name(file.file_header.name)
            if name == "" {
                continue
            }
            {
                let (idx, ok) = files[name]
                if ok {
                    r.file_list[idx].is_dup = true
                    continue
                }
            }
            {
                let (idx, ok) = known_dirs[name]
                if ok {
                    r.file_list[idx].is_dup = true
                    continue
                }
            }
            let mutable dir = name
            loop {
                {
                    let idx = strings::last_index(dir, "/")
                    if idx < 0 {
                        break
                    } else {
                        dir = dir[..<idx]
                    }
                }
                if dirs[dir] {
                    break
                }
                dirs[dir] = true
            }
            let idx = r.file_list.length()
            let entry = FileListEntry { name_field: name, file: file, is_dir_field: is_dir }
            r.file_list = r.file_list.appending(entry)
            if is_dir {
                known_dirs[name] = idx
            } else {
                files[name] = idx
            }
        }
        for dir in dirs.keys() {
            {
                let (_, ok) = known_dirs[dir]
                if not ok {
                    {
                        let (idx, ok) = files[dir]
                        if ok {
                            r.file_list[idx].is_dup = true
                        } else {
                            let entry = FileListEntry { name_field: dir, file: nil, is_dir_field: true }
                            r.file_list = r.file_list.appending(entry)
                        }
                    }
                }
            }
        }
        slices::sort_func(r.file_list, function(a: FileListEntry, b: FileListEntry) -> integer {
            return file_entry_compare(a.name_field, b.name_field)
        })
    })
}

function file_entry_compare(x: string, y: string) -> integer {
    let (xdir, xelem, _) = split(x)
    let (ydir, yelem, _) = split(y)
    if xdir != ydir {
        return strings::compare(xdir, ydir)
    }
    return strings::compare(xelem, yelem)
}

// Reader.open opens the named file in the ZIP archive,
// using the semantics of fs.FS.Open:
// paths are always slash separated, with no
// leading / or ../ elements.
export function (mutable r: &Reader).open(name: string) -> (fs::File, Error) {
    r.init_file_list()
    if not fs::valid_path(name) {
        return (nil, &fs::PathError { op: "open", path: name, err: fs::err_invalid })
    }
    let mutable e = r.open_lookup(name)
    if e == nil {
        return (nil, &fs::PathError { op: "open", path: name, err: fs::err_not_exist })
    }
    if e.is_dir_field {
        return (&OpenDir { e: e, files: r.open_read_dir(name), offset: 0 }, nil)
    }
    let (rc, err) = e.file.open()
    if err != nil {
        return (nil, err)
    }
    return (assert_as<fs::File>(rc), nil)
}

function split(mutable name: string) -> (string, string, boolean) {
    let mutable is_dir: boolean = false
    (name, is_dir) = strings::cut_suffix(name, "/")
    let i = strings::last_index_byte(name, '/')
    if i < 0 {
        return (".", name, is_dir)
    }
    return (name[..<i], name[i + 1..], is_dir)
}

let dot_file = &FileListEntry { name_field: "./", is_dir_field: true }

function (r: &Reader).open_lookup(name: string) -> &FileListEntry {
    if name == "." {
        return dot_file
    }
    let (dir, elem, _) = split(name)
    let mutable files = r.file_list
    let (i, _) = slices::binary_search_func(files, dir, function(a: FileListEntry, dir: string) -> integer {
        let (idir, ielem, _) = split(a.name_field)
        if dir != idir {
            return strings::compare(idir, dir)
        }
        return strings::compare(ielem, elem)
    })
    if i < files.length() {
        let fname = files[i].name_field
        if fname == name or (fname.length() == name.length() + 1 and fname[name.length()] == '/' and fname[..<name.length()] == name) {
            return &files[i]
        }
    }
    return nil
}

function (r: &Reader).open_read_dir(dir: string) -> [FileListEntry] {
    let files = r.file_list
    let (i, _) = slices::binary_search_func(files, dir, function(a: FileListEntry, dir: string) -> integer {
        let (idir, _, _) = split(a.name_field)
        if dir != idir {
            return strings::compare(idir, dir)
        }
        return +1
    })
    let (j, _) = slices::binary_search_func(files, dir, function(a: FileListEntry, dir: string) -> integer {
        let (jdir, _, _) = split(a.name_field)
        if dir != jdir {
            return strings::compare(jdir, dir)
        }
        return -1
    })
    return files[i..<j]
}

struct OpenDir {
    e: &FileListEntry,
    files: [FileListEntry],
    offset: integer,
}

export function (d: &OpenDir).close() -> Error {
    return nil
}

export function (mutable d: &OpenDir).stat() -> (fs::FileInfo, Error) {
    return d.e.stat()
}

export function (d: &OpenDir).read(_: [byte]) -> (integer, Error) {
    return (0, &fs::PathError { op: "read", path: d.e.name_field, err: errors::new("is a directory") })
}

export function (mutable d: &OpenDir).read_dir(count: integer) -> ([fs::DirEntry], Error) {
    let mutable n = d.files.length() - d.offset
    if count > 0 and n > count {
        n = count
    }
    if n == 0 {
        if count <= 0 {
            return (nil, nil)
        }
        return (nil, io::eof)
    }
    let mutable list = ([fs::DirEntry])::with_length(n)
    for i in 0..<list.length() {
        let (s, err) = d.files[d.offset + i].stat()
        if err != nil {
            return (nil, err)
        } else if s.name() == "." or not fs::valid_path(s.name()) {
            return (nil, &fs::PathError { op: "readdir", path: d.e.name_field, err: fmt::errorf("invalid file name: %v", d.files[d.offset + i].name_field) })
        }
        list[i] = s
    }
    d.offset += n
    return (list, nil)
}
