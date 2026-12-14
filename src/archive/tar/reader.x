// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/archive/tar/reader.go
module tar

import bytes
import io
import path.filepath
import strconv
import strings
import time

// Reader provides sequential access to the contents of a tar archive.
// Reader.Next advances to the next file in the archive (including the first),
// and then Reader can be treated as an io.Reader to access the file's data.
export struct Reader {
    r: io::Reader,
    pad: int64,
    curr: FileReader,
    blk: Block,
    err: Error,
}

interface FileReader extends io::Reader, FileState {
    function write_to(_: io::Writer) -> (int64, Error)
}

// new_reader creates a new `Reader` reading from r.
export function new_reader(r: io::Reader) -> &Reader {
    return &Reader { r: r, curr: &RegFileReader { r: r, nb: 0 } }
}

// Reader.next advances to the next entry in the tar archive.
// The Header.Size determines how many bytes can be read for the next file.
// Any remaining data in the current file is automatically discarded.
// At the end of the archive, Next returns the error io.EOF.
// If Next encounters a non-local file name (as defined by `filepath::is_local`)
// and the GODEBUG environment variable contains `tarinsecurepath=0`,
// Only file names are validated, not link targets.
// Next returns the header with an `err_insecure_path` error.
// A future version of Go may introduce this behavior by default.
// Programs that want to accept non-local names can ignore
// the `err_insecure_path` error and use the returned header.
export function (mutable tr: &Reader).next() -> (&Header, Error) {
    if tr.err != nil {
        return (nil, tr.err)
    }
    let (hdr, mutable err) = tr.next_inner()
    tr.err = err
    if err == nil and not filepath::is_local(hdr.name) {
        if tarinsecurepath.value() == "0" {
            tarinsecurepath.inc_non_default()
            err = err_insecure_path
        }
    }
    return (hdr, err)
}

function (mutable tr: &Reader).next_inner() -> (&Header, Error) {
    let mutable pax_hdrs: {string: string} = nil
    let mutable gnu_long_name: string = ""
    let mutable gnu_long_link: string = ""
    let mutable format = FORMAT_USTAR | FORMAT_PAX | FORMAT_GNU
    loop {
        {
            let err = discard(tr.r, tr.curr.physical_remaining())
            if err != nil {
                return (nil, err)
            }
        }
        {
            let (_, err) = try_read_full(tr.r, tr.blk[..<tr.pad])
            if err != nil {
                return (nil, err)
            }
        }
        tr.pad = 0
        let (mutable hdr, raw_hdr, mutable err) = tr.read_header()
        if err != nil {
            return (nil, err)
        }
        {
            let err = tr.handle_regular_file(hdr)
            if err != nil {
                return (nil, err)
            }
        }
        format.may_only_be(hdr.format)
        when hdr.typeflag is {
            TYPE_X_HEADER | TYPE_X_GLOBAL_HEADER => {
                format.may_only_be(FORMAT_PAX)
                (pax_hdrs, err) = parse_pax(tr)
                if err != nil {
                    return (nil, err)
                }
                if hdr.typeflag == TYPE_X_GLOBAL_HEADER {
                    merge_pax(hdr, pax_hdrs)
                    return (&Header { name: hdr.name, typeflag: hdr.typeflag, xattrs: hdr.xattrs, pax_records: hdr.pax_records, format: format }, nil)
                }
                continue
            }
            TYPE_GNU_LONG_NAME | TYPE_GNU_LONG_LINK => {
                format.may_only_be(FORMAT_GNU)
                let (realname, err) = read_special_file(tr)
                if err != nil {
                    return (nil, err)
                }
                let mutable p = Parser {}
                when hdr.typeflag is {
                    TYPE_GNU_LONG_NAME => {
                        gnu_long_name = p.parse_string(realname)
                    }
                    TYPE_GNU_LONG_LINK => {
                        gnu_long_link = p.parse_string(realname)
                    }
                }
                continue
            }
            _ => {
                {
                    let err = merge_pax(hdr, pax_hdrs)
                    if err != nil {
                        return (nil, err)
                    }
                }
                if gnu_long_name != "" {
                    hdr.name = gnu_long_name
                }
                if gnu_long_link != "" {
                    hdr.linkname = gnu_long_link
                }
                if hdr.typeflag == TYPE_REG_A {
                    if strings::has_suffix(hdr.name, "/") {
                        hdr.typeflag = TYPE_DIR
                    } else {
                        hdr.typeflag = TYPE_REG
                    }
                }
                {
                    let err = tr.handle_regular_file(hdr)
                    if err != nil {
                        return (nil, err)
                    }
                }
                {
                    let err = tr.handle_sparse_file(hdr, raw_hdr)
                    if err != nil {
                        return (nil, err)
                    }
                }
                if format.has(FORMAT_USTAR) and format.has(FORMAT_PAX) {
                    format.may_only_be(FORMAT_USTAR)
                }
                hdr.format = format
                return (hdr, nil)
            }
        }
    }
}

// Reader.handle_regular_file sets up the current file reader and padding such that it
// can only read the following logical data section. It will properly handle
// special headers that contain no data section.
function (mutable tr: &Reader).handle_regular_file(hdr: &Header) -> Error {
    let mutable nb = hdr.size
    if is_header_only_type(hdr.typeflag) {
        nb = 0
    }
    if nb < 0 {
        return err_header
    }
    tr.pad = block_padding(nb)
    tr.curr = &RegFileReader { r: tr.r, nb: nb }
    return nil
}

// Reader.handle_sparse_file checks if the current file is a sparse format of any type
// and sets the curr reader appropriately.
function (mutable tr: &Reader).handle_sparse_file(hdr: &Header, raw_hdr: &Block) -> Error {
    let mutable spd: SparseDatas = nil
    let mutable err: Error = nil
    if hdr.typeflag == TYPE_GNU_SPARSE {
        (spd, err) = tr.read_old_gnu_sparse_map(hdr, raw_hdr)
    } else {
        (spd, err) = tr.read_gnu_sparse_pax_headers(hdr)
    }
    if err == nil and spd != nil {
        if is_header_only_type(hdr.typeflag) or not validate_sparse_entries(spd, hdr.size) {
            return err_header
        }
        let sph = invert_sparse_entries(spd, hdr.size)
        tr.curr = &SparseFileReader { fr: tr.curr, sp: sph, pos: 0 }
    }
    return err
}

// Reader.read_gnu_sparse_pax_headers checks the PAX headers for GNU sparse headers.
// If they are found, then this function reads the sparse map and returns it.
// This assumes that 0.0 headers have already been converted to 0.1 headers
// by the PAX header parsing logic.
function (tr: &Reader).read_gnu_sparse_pax_headers(mutable hdr: &Header) -> (SparseDatas, Error) {
    let mutable is1x0: boolean = false
    let major = hdr.pax_records[PAX_GNU_SPARSE_MAJOR]
    let minor = hdr.pax_records[PAX_GNU_SPARSE_MINOR]
    when {
        major == "0" and (minor == "0" or minor == "1") => {
            is1x0 = false
        }
        major == "1" and minor == "0" => {
            is1x0 = true
        }
        major != "" or minor != "" => {
            return (nil, nil)
        }
        hdr.pax_records[PAX_GNU_SPARSE_MAP] != "" => {
            is1x0 = false
        }
        _ => {
            return (nil, nil)
        }
    }
    hdr.format.may_only_be(FORMAT_PAX)
    {
        let name = hdr.pax_records[PAX_GNU_SPARSE_NAME]
        if name != "" {
            hdr.name = name
        }
    }
    let mutable size = hdr.pax_records[PAX_GNU_SPARSE_SIZE]
    if size == "" {
        size = hdr.pax_records[PAX_GNU_SPARSE_REAL_SIZE]
    }
    if size != "" {
        let (n, err) = strconv::parse_int(size, 10, 64)
        if err != nil {
            return (nil, err_header)
        }
        hdr.size = n
    }
    if is1x0 {
        return read_gnu_sparse_map1x0(tr.curr)
    }
    return read_gnu_sparse_map0x1(hdr.pax_records)
}

// merge_pax merges paxHdrs into hdr for all relevant fields of Header.
function merge_pax(mutable hdr: &Header, pax_hdrs: {string: string}) -> Error {
    let mutable err: Error = nil
    for (k, v) in pax_hdrs {
        if v == "" {
            continue
        }
        let mutable id64: int64 = 0
        when k is {
            PAX_PATH => {
                hdr.name = v
            }
            PAX_LINKPATH => {
                hdr.linkname = v
            }
            PAX_UNAME => {
                hdr.uname = v
            }
            PAX_GNAME => {
                hdr.gname = v
            }
            PAX_UID => {
                (id64, err) = strconv::parse_int(v, 10, 64)
                hdr.uid = id64 as integer
            }
            PAX_GID => {
                (id64, err) = strconv::parse_int(v, 10, 64)
                hdr.gid = id64 as integer
            }
            PAX_ATIME => {
                (hdr.access_time, err) = parse_pax_time(v)
            }
            PAX_MTIME => {
                (hdr.mod_time, err) = parse_pax_time(v)
            }
            PAX_CTIME => {
                (hdr.change_time, err) = parse_pax_time(v)
            }
            PAX_SIZE => {
                (hdr.size, err) = strconv::parse_int(v, 10, 64)
            }
            _ => {
                if strings::has_prefix(k, PAX_SCHILY_XATTR) {
                    if hdr.xattrs == nil {
                        hdr.xattrs = ({string: string})::new()
                    }
                    hdr.xattrs[k[PAX_SCHILY_XATTR.length()..]] = v
                }
            }
        }
        if err != nil {
            return err_header
        }
    }
    hdr.pax_records = pax_hdrs
    return nil
}

// parse_pax parses PAX headers.
// If an extended header (type 'x') is invalid, ErrHeader is returned.
function parse_pax(r: io::Reader) -> ({string: string}, Error) {
    let (buf, err) = read_special_file(r)
    if err != nil {
        return (nil, err)
    }
    let mutable sbuf = buf as string
    let mutable sparse_map: [string] = nil
    let mutable pax_hdrs = ({string: string})::new()
    while sbuf.length() > 0 {
        let (key, value, residual, err) = parse_pax_record(sbuf)
        if err != nil {
            return (nil, err_header)
        }
        sbuf = residual
        when key is {
            PAX_GNU_SPARSE_OFFSET | PAX_GNU_SPARSE_NUM_BYTES => {
                if (sparse_map.length() % 2 == 0 and key != PAX_GNU_SPARSE_OFFSET) or (sparse_map.length() % 2 == 1 and key != PAX_GNU_SPARSE_NUM_BYTES) or strings::contains(value, ",") {
                    return (nil, err_header)
                }
                sparse_map = sparse_map.appending(value)
            }
            _ => {
                pax_hdrs[key] = value
            }
        }
    }
    if sparse_map.length() > 0 {
        pax_hdrs[PAX_GNU_SPARSE_MAP] = strings::join(sparse_map, ",")
    }
    return (pax_hdrs, nil)
}

// Reader.read_header reads the next block header and assumes that the underlying reader
// is already aligned to a block boundary. It returns the raw block of the
// header in case further processing is required.
// The err will be set to io.EOF only when one of the following occurs:
// - Exactly 0 bytes are read and EOF is hit.
// - Exactly 1 block of zeros is read and EOF is hit.
// - At least 2 blocks of zeros are read.
function (mutable tr: &Reader).read_header() -> (&Header, &Block, Error) {
    {
        let (_, err) = io::read_full(tr.r, tr.blk[..])
        if err != nil {
            return (nil, nil, err)
        }
    }
    if bytes::equal(tr.blk[..], zero_block[..]) {
        {
            let (_, err) = io::read_full(tr.r, tr.blk[..])
            if err != nil {
                return (nil, nil, err)
            }
        }
        if bytes::equal(tr.blk[..], zero_block[..]) {
            return (nil, nil, io::eof)
        }
        return (nil, nil, err_header)
    }
    let format = tr.blk.get_format()
    if format == FORMAT_UNKNOWN {
        return (nil, nil, err_header)
    }
    let mutable p = Parser {}
    let mutable hdr = &Header {}
    let mutable v7 = tr.blk.to_v7()
    hdr.typeflag = v7.type_flag()[0]
    hdr.name = p.parse_string(v7.name())
    hdr.linkname = p.parse_string(v7.link_name())
    hdr.size = p.parse_numeric(v7.size())
    hdr.mode = p.parse_numeric(v7.mode())
    hdr.uid = p.parse_numeric(v7.uid()) as integer
    hdr.gid = p.parse_numeric(v7.gid()) as integer
    hdr.mod_time = time::unix(p.parse_numeric(v7.mod_time()), 0)
    if format > FORMAT_V7 {
        let mutable ustar = tr.blk.to_ustar()
        hdr.uname = p.parse_string(ustar.user_name())
        hdr.gname = p.parse_string(ustar.group_name())
        hdr.devmajor = p.parse_numeric(ustar.dev_major())
        hdr.devminor = p.parse_numeric(ustar.dev_minor())
        let mutable prefix: string = ""
        when {
            format.has(FORMAT_USTAR | FORMAT_PAX) => {
                hdr.format = format
                let mutable ustar = tr.blk.to_ustar()
                prefix = p.parse_string(ustar.prefix())
                let not_ascii = function(r: character) -> boolean {
                    return r >= 0x80
                }
                if bytes::index_func(tr.blk[..], not_ascii) >= 0 {
                    hdr.format = FORMAT_UNKNOWN
                }
                let nul = function(b: [byte]) -> boolean {
                    return b[b.length() - 1] as integer == 0
                }
                if not (nul(v7.size()) and nul(v7.mode()) and nul(v7.uid()) and nul(v7.gid()) and nul(v7.mod_time()) and nul(ustar.dev_major()) and nul(ustar.dev_minor())) {
                    hdr.format = FORMAT_UNKNOWN
                }
            }
            format.has(FORMAT_STAR) => {
                let mutable star = tr.blk.to_star()
                prefix = p.parse_string(star.prefix())
                hdr.access_time = time::unix(p.parse_numeric(star.access_time()), 0)
                hdr.change_time = time::unix(p.parse_numeric(star.change_time()), 0)
            }
            format.has(FORMAT_GNU) => {
                hdr.format = format
                let mutable p2 = Parser {}
                let mutable gnu = tr.blk.to_gnu()
                {
                    let b = gnu.access_time()
                    if b[0] != 0 {
                        hdr.access_time = time::unix(p2.parse_numeric(b), 0)
                    }
                }
                {
                    let b = gnu.change_time()
                    if b[0] != 0 {
                        hdr.change_time = time::unix(p2.parse_numeric(b), 0)
                    }
                }
                if p2.err != nil {
                    (hdr.access_time, hdr.change_time) = (time::Time {}, time::Time {})
                    let mutable ustar = tr.blk.to_ustar()
                    {
                        let s = p.parse_string(ustar.prefix())
                        if is_ascii(s) {
                            prefix = s
                        }
                    }
                    hdr.format = FORMAT_UNKNOWN
                }
            }
        }
        if prefix.length() > 0 {
            hdr.name = prefix + "/" + hdr.name
        }
    }
    return (hdr, &tr.blk, p.err)
}

// Reader.read_old_gnu_sparse_map reads the sparse map from the old GNU sparse format.
// The sparse map is stored in the tar header if it's small enough.
// If it's larger than four entries, then one or more extension headers are used
// to store the rest of the sparse map.
// The Header.Size does not reflect the size of any extended headers used.
// Thus, this function will read from the raw io.Reader to fetch extra headers.
// This method mutates blk in the process.
function (tr: &Reader).read_old_gnu_sparse_map(mutable hdr: &Header, mutable blk: &Block) -> (SparseDatas, Error) {
    if blk.get_format() != FORMAT_GNU {
        return (nil, err_header)
    }
    hdr.format.may_only_be(FORMAT_GNU)
    let mutable p = Parser {}
    hdr.size = p.parse_numeric(blk.to_gnu().real_size())
    if p.err != nil {
        return (nil, p.err)
    }
    let mutable s = blk.to_gnu().sparse()
    let mutable spd = SparseDatas::with_capacity(s.max_entries())
    let mutable total_size = s.length()
    while total_size < MAX_SPECIAL_FILE_SIZE {
        {
            let mutable i = 0
            while i < s.max_entries() {
                if s.entry(i).offset()[0] == 0x00 {
                    break
                }
                let offset = p.parse_numeric(s.entry(i).offset())
                let length = p.parse_numeric(s.entry(i).length())
                if p.err != nil {
                    return (nil, p.err)
                }
                let mutable err: Error = nil
                (spd, err) = append_sparse_entry(spd, SparseEntry { offset: offset, length: length })
                if err != nil {
                    return (nil, err)
                }
                i += 1
            }
        }
        if s.is_extended()[0] > 0 {
            {
                let (_, err) = must_read_full(tr.r, blk[..])
                if err != nil {
                    return (nil, err)
                }
            }
            s = blk.to_sparse()
            total_size += s.length()
            continue
        }
        return (spd, nil)
    }
    return (nil, err_sparse_too_long)
}

// read_gnu_sparse_map1x0 reads the sparse map as stored in GNU's PAX sparse format
// version 1.0. The format of the sparse map consists of a series of
// newline-terminated numeric fields. The first field is the number of entries
// and is always present. Following this are the entries, consisting of two
// fields (offset, length). This function must stop reading at the end
// boundary of the block containing the last newline.
// Note that the GNU manual says that numeric values should be encoded in octal
// format. However, the GNU tar utility itself outputs these values in decimal.
// As such, this library treats values as being encoded in decimal.
function read_gnu_sparse_map1x0(r: io::Reader) -> (SparseDatas, Error) {
    let mutable cnt_newline: int64 = 0
    let mutable buf = bytes::Buffer {}
    let blk: Block = Block::zero()
    let mutable total_size: integer = 0
    let feed_tokens = function(n: int64) -> Error {
        while cnt_newline < n {
            total_size += blk.length()
            if total_size > MAX_SPECIAL_FILE_SIZE {
                return err_sparse_too_long
            }
            {
                let (_, err) = must_read_full(r, blk[..])
                if err != nil {
                    return err
                }
            }
            buf.write(blk[..])
            for c in blk {
                if c == '\n' {
                    cnt_newline += 1
                }
            }
        }
        return nil
    }
    let next_token = function() -> string {
        cnt_newline -= 1
        let (tok, _) = buf.read_string('\n')
        return strings::trim_right(tok, "\n")
    }
    {
        let err = feed_tokens(1)
        if err != nil {
            return (nil, err)
        }
    }
    let (num_entries, mutable err) = strconv::parse_int(next_token(), 10, 0)
    if err != nil or num_entries < 0 or (2 * num_entries) as integer < num_entries as integer {
        return (nil, err_header)
    }
    {
        let err = feed_tokens(2 * num_entries)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable spd = SparseDatas::with_capacity(num_entries)
    {
        let mutable i = 0 as int64
        while i < num_entries {
            let (offset, err1) = strconv::parse_int(next_token(), 10, 64)
            let (length, err2) = strconv::parse_int(next_token(), 10, 64)
            if err1 != nil or err2 != nil {
                return (nil, err_header)
            }
            (spd, err) = append_sparse_entry(spd, SparseEntry { offset: offset, length: length })
            if err != nil {
                return (nil, err)
            }
            i += 1
        }
    }
    return (spd, nil)
}

// read_gnu_sparse_map0x1 reads the sparse map as stored in GNU's PAX sparse format
// version 0.1. The sparse map is stored in the PAX headers.
function read_gnu_sparse_map0x1(pax_hdrs: {string: string}) -> (SparseDatas, Error) {
    let num_entries_str = pax_hdrs[PAX_GNU_SPARSE_NUM_BLOCKS]
    let (num_entries, mutable err) = strconv::parse_int(num_entries_str, 10, 0)
    if err != nil or num_entries < 0 or (2 * num_entries) as integer < num_entries as integer {
        return (nil, err_header)
    }
    let mutable sparse_map = strings::split(pax_hdrs[PAX_GNU_SPARSE_MAP], ",")
    if sparse_map.length() == 1 and sparse_map[0] == "" {
        sparse_map = sparse_map[..<0]
    }
    if sparse_map.length() as int64 != 2 * num_entries {
        return (nil, err_header)
    }
    let mutable spd = SparseDatas::with_capacity(num_entries)
    while sparse_map.length() >= 2 {
        let (offset, err1) = strconv::parse_int(sparse_map[0], 10, 64)
        let (length, err2) = strconv::parse_int(sparse_map[1], 10, 64)
        if err1 != nil or err2 != nil {
            return (nil, err_header)
        }
        (spd, err) = append_sparse_entry(spd, SparseEntry { offset: offset, length: length })
        if err != nil {
            return (nil, err)
        }
        sparse_map = sparse_map[2..]
    }
    return (spd, nil)
}

function append_sparse_entry(spd: SparseDatas, ent: SparseEntry) -> (SparseDatas, Error) {
    if spd.length() >= MAX_SPARSE_FILE_ENTRIES {
        return (nil, err_sparse_too_long)
    }
    return (spd.appending(ent), nil)
}

// Reader.read reads from the current file in the tar archive.
// It returns (0, io.EOF) when it reaches the end of that file,
// until [Next] is called to advance to the next file.
// If the current file is sparse, then the regions marked as a hole
// are read back as NUL-bytes.
// Calling Read on special types like `TYPE_LINK`, `TYPE_SYMLINK`, `TYPE_CHAR`,
// `TYPE_BLOCK`, `TYPE_DIR`, and `TYPE_FIFO` returns (0, `io::eof`) regardless of what
// the `Header.size` claims.
export function (mutable tr: &Reader).read(b: [byte]) -> (integer, Error) {
    if tr.err != nil {
        return (0, tr.err)
    }
    let (n, err) = tr.curr.read(b)
    if err != nil and err != io::eof {
        tr.err = err
    }
    return (n, err)
}

// Reader.write_to writes the content of the current file to w.
// The bytes written matches the number of remaining bytes in the current file.
// If the current file is sparse and w is an io.WriteSeeker,
// then writeTo uses Seek to skip past holes defined in Header.SparseHoles,
// assuming that skipped regions are filled with NULs.
// This always writes the last byte to ensure w is the right size.
// TODO(dsnet): Re-export this when adding sparse file support.
// See https://golang.org/issue/22735
function (mutable tr: &Reader).write_to(w: io::Writer) -> (int64, Error) {
    if tr.err != nil {
        return (0, tr.err)
    }
    let (n, err) = tr.curr.write_to(w)
    if err != nil {
        tr.err = err
    }
    return (n, err)
}

// RegFileReader is a fileReader for reading data from a regular file entry.
struct RegFileReader {
    r: io::Reader,
    nb: int64,
}

export function (mutable fr: &RegFileReader).read(mutable b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if b.length() as int64 > fr.nb {
        b = b[..<fr.nb]
    }
    if b.length() > 0 {
        (n, err) = fr.r.read(b)
        fr.nb -= n as int64
    }
    when {
        err == io::eof and fr.nb > 0 => {
            return (n, io::err_unexpected_eof)
        }
        err == nil and fr.nb == 0 => {
            return (n, io::eof)
        }
        _ => {
            return (n, err)
        }
    }
}

export function (fr: &RegFileReader).write_to(w: io::Writer) -> (int64, Error) {
    return io::copy(w, Anon_reader_0 { reader: fr })
}

// RegFileReader.logical_remaining implements fileState.logicalRemaining.
function (fr: RegFileReader).logical_remaining() -> int64 {
    return fr.nb
}

// RegFileReader.physical_remaining implements fileState.physicalRemaining.
function (fr: RegFileReader).physical_remaining() -> int64 {
    return fr.nb
}

// SparseFileReader is a fileReader for reading data from a sparse file entry.
struct SparseFileReader {
    fr: FileReader,
    sp: SparseHoles,
    pos: int64,
}

export function (mutable sr: &SparseFileReader).read(mutable b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let finished = b.length() as int64 >= sr.logical_remaining()
    if finished {
        b = b[..<sr.logical_remaining()]
    }
    let b0 = b
    let end_pos = sr.pos + (b.length() as int64)
    while end_pos > sr.pos and err == nil {
        let mutable nf: integer = 0
        let hole_start = sr.sp[0].offset
        let hole_end = sr.sp[0].end_offset()
        if sr.pos < hole_start {
            let bf = b[..<min(b.length() as int64, hole_start - sr.pos)]
            (nf, err) = try_read_full(sr.fr, bf)
        } else {
            let bf = b[..<min(b.length() as int64, hole_end - sr.pos)]
            (nf, err) = try_read_full(ZeroReader {}, bf)
        }
        b = b[nf..]
        sr.pos += nf as int64
        if sr.pos >= hole_end and sr.sp.length() > 1 {
            sr.sp = sr.sp[1..]
        }
    }
    n = b0.length() - b.length()
    when {
        err == io::eof => {
            return (n, err_miss_data)
        }
        err != nil => {
            return (n, err)
        }
        sr.logical_remaining() == 0 and sr.physical_remaining() > 0 => {
            return (n, err_unref_data)
        }
        finished => {
            return (n, io::eof)
        }
        _ => {
            return (n, nil)
        }
    }
}

export function (mutable sr: &SparseFileReader).write_to(w: io::Writer) -> (int64, Error) {
    let mutable n: int64 = 0
    let mutable err: Error = nil
    let (ws, mutable ok) = try_as<io::WriteSeeker>(w)
    if ok {
        {
            let (_, err) = ws.seek(0, io::SEEK_CURRENT)
            if err != nil {
                ok = false
            }
        }
    }
    if not ok {
        return io::copy(w, Anon_reader_1 { reader: sr })
    }
    let mutable write_last_byte: boolean = false
    let pos0 = sr.pos
    while sr.logical_remaining() > 0 and not write_last_byte and err == nil {
        let mutable nf: int64 = 0
        let hole_start = sr.sp[0].offset
        let hole_end = sr.sp[0].end_offset()
        if sr.pos < hole_start {
            nf = hole_start - sr.pos
            (nf, err) = io::copy_n(ws, sr.fr, nf)
        } else {
            nf = hole_end - sr.pos
            if sr.physical_remaining() == 0 {
                write_last_byte = true
                nf -= 1
            }
            (_, err) = ws.seek(nf, io::SEEK_CURRENT)
        }
        sr.pos += nf
        if sr.pos >= hole_end and sr.sp.length() > 1 {
            sr.sp = sr.sp[1..]
        }
    }
    if write_last_byte and err == nil {
        (_, err) = ws.write([0])
        sr.pos += 1
    }
    n = sr.pos - pos0
    when {
        err == io::eof => {
            return (n, err_miss_data)
        }
        err != nil => {
            return (n, err)
        }
        sr.logical_remaining() == 0 and sr.physical_remaining() > 0 => {
            return (n, err_unref_data)
        }
        _ => {
            return (n, nil)
        }
    }
}

function (sr: SparseFileReader).logical_remaining() -> int64 {
    return sr.sp[sr.sp.length() - 1].end_offset() - sr.pos
}

function (sr: SparseFileReader).physical_remaining() -> int64 {
    return sr.fr.physical_remaining()
}

struct ZeroReader {}

export function (ZeroReader).read(b: [byte]) -> (integer, Error) {
    b.clear()
    return (b.length(), nil)
}

// must_read_full is like io.ReadFull except it returns
// io.ErrUnexpectedEOF when io.EOF is hit before b.length() bytes are read.
function must_read_full(r: io::Reader, b: [byte]) -> (integer, Error) {
    let (n, mutable err) = try_read_full(r, b)
    if err == io::eof {
        err = io::err_unexpected_eof
    }
    return (n, err)
}

// try_read_full is like io.ReadFull except it returns
// io.EOF when it is hit before b.length() bytes are read.
function try_read_full(r: io::Reader, b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    while b.length() > n and err == nil {
        let mutable nn: integer = 0
        (nn, err) = r.read(b[n..])
        n += nn
    }
    if b.length() == n and err == io::eof {
        err = nil
    }
    return (n, err)
}

// read_special_file is like io.ReadAll except it returns
// ErrFieldTooLong if more than maxSpecialFileSize is read.
function read_special_file(r: io::Reader) -> ([byte], Error) {
    let (buf, err) = io::read_all(io::limit_reader(r, MAX_SPECIAL_FILE_SIZE + 1))
    if buf.length() > MAX_SPECIAL_FILE_SIZE {
        return (nil, err_field_too_long)
    }
    return (buf, err)
}

// discard skips n bytes in r, reporting an error if unable to do so.
function discard(r: io::Reader, n: int64) -> Error {
    let mutable seek_skipped: int64 = 0
    {
        let (sr, ok) = try_as<io::Seeker>(r)
        if ok and n > 1 {
            let (pos1, err) = sr.seek(0, io::SEEK_CURRENT)
            if pos1 >= 0 and err == nil {
                let (pos2, err) = sr.seek(n - 1, io::SEEK_CURRENT)
                if pos2 < 0 or err != nil {
                    return err
                }
                seek_skipped = pos2 - pos1
            }
        }
    }
    let (copy_skipped, mutable err) = io::copy_n(io::discard, r, n - seek_skipped)
    if err == io::eof and seek_skipped + copy_skipped < n {
        err = io::err_unexpected_eof
    }
    return err
}

struct Anon_reader_0 {
    export reader: io::Reader,
}

export function (self_recv: Anon_reader_0).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

struct Anon_reader_1 {
    export reader: io::Reader,
}

export function (self_recv: Anon_reader_1).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}
