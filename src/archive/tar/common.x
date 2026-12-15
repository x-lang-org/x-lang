// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package tar implements access to tar archives.
//
// Tape archives (tar) are a file format for storing a sequence of files that
// can be read and written in a streaming manner.
// This package aims to cover most variations of the format,
// including those produced by GNU and BSD tar tools.

// X 0.0.1 — src/archive/tar/common.x
module tar

import errors
import fmt
import internal.godebug
import io.fs
import maps
import math
import path
import reflect
import strconv
import strings
import time

let mutable tarinsecurepath = godebug::new("tarinsecurepath")

export let err_header = errors::new("archive/tar: invalid tar header")

export let err_write_too_long = errors::new("archive/tar: write too long")

export let err_field_too_long = errors::new("archive/tar: header field too long")

export let err_write_after_close = errors::new("archive/tar: write after close")

export let err_insecure_path = errors::new("archive/tar: insecure file path")

let err_miss_data = errors::new("archive/tar: sparse file references non-existent data")

let err_unref_data = errors::new("archive/tar: sparse file contains unreferenced data")

let err_write_hole = errors::new("archive/tar: write non-NUL byte in sparse hole")

let err_sparse_too_long = errors::new("archive/tar: sparse map too long")

type HeaderError = [string]

export function (he: HeaderError).error() -> string {
    const PREFIX = "archive/tar: cannot encode header"
    let mutable ss: [string] = nil
    for s in he {
        if s != "" {
            ss = ss.appending(s)
        }
    }
    if ss.length() == 0 {
        return PREFIX
    }
    return fmt::sprintf("%s: %v", PREFIX, strings::join(ss, "; and "))
}

// Type '0' indicates a regular file.
export const TYPE_REG = '0'

// Deprecated: Use TypeReg instead.
export const TYPE_REG_A = '\x00'

// Type '1' to '6' are header-only flags and may not have a data body.
export const TYPE_LINK = '1'

export const TYPE_SYMLINK = '2'

export const TYPE_CHAR = '3'

export const TYPE_BLOCK = '4'

export const TYPE_DIR = '5'

export const TYPE_FIFO = '6'

// Type '7' is reserved.
export const TYPE_CONT = '7'

// Type 'x' is used by the PAX format to store key-value records that
// are only relevant to the next file.
// This package transparently handles these types.
export const TYPE_X_HEADER = 'x'

// Type 'g' is used by the PAX format to store key-value records that
// are relevant to all subsequent files.
// This package only supports parsing and composing such headers,
// but does not currently support persisting the global state across files.
export const TYPE_X_GLOBAL_HEADER = 'g'

// Type 'S' indicates a sparse file in the GNU format.
export const TYPE_GNU_SPARSE = 'S'

// Types 'L' and 'K' are used by the GNU format for a meta file
// used to store the path or link name for the next file.
// This package transparently handles these types.
export const TYPE_GNU_LONG_NAME = 'L'

export const TYPE_GNU_LONG_LINK = 'K'

const PAX_NONE = ""

const PAX_PATH = "path"

const PAX_LINKPATH = "linkpath"

const PAX_SIZE = "size"

const PAX_UID = "uid"

const PAX_GID = "gid"

const PAX_UNAME = "uname"

const PAX_GNAME = "gname"

const PAX_MTIME = "mtime"

const PAX_ATIME = "atime"

const PAX_CTIME = "ctime"

const PAX_CHARSET = "charset"

const PAX_COMMENT = "comment"

const PAX_SCHILY_XATTR = "SCHILY.xattr."

// Keywords for GNU sparse files in a PAX extended header.
const PAX_GNU_SPARSE = "GNU.sparse."

const PAX_GNU_SPARSE_NUM_BLOCKS = "GNU.sparse.numblocks"

const PAX_GNU_SPARSE_OFFSET = "GNU.sparse.offset"

const PAX_GNU_SPARSE_NUM_BYTES = "GNU.sparse.numbytes"

const PAX_GNU_SPARSE_MAP = "GNU.sparse.map"

const PAX_GNU_SPARSE_NAME = "GNU.sparse.name"

const PAX_GNU_SPARSE_MAJOR = "GNU.sparse.major"

const PAX_GNU_SPARSE_MINOR = "GNU.sparse.minor"

const PAX_GNU_SPARSE_SIZE = "GNU.sparse.size"

const PAX_GNU_SPARSE_REAL_SIZE = "GNU.sparse.realsize"

// basic_keys is a set of the PAX keys for which we have built-in support.
// This does not contain "charset" or "comment", which are both PAX-specific,
// so adding them as first-class features of Header is unlikely.
// Users can use the PAXRecords field to set it themselves.
let basic_keys: {string: boolean} = {
    PAX_PATH: true,
    PAX_LINKPATH: true,
    PAX_SIZE: true,
    PAX_UID: true,
    PAX_GID: true,
    PAX_UNAME: true,
    PAX_GNAME: true,
    PAX_MTIME: true,
    PAX_ATIME: true,
    PAX_CTIME: true,
}

// A Header represents a single header in a tar archive.
// Some fields may not be populated.
// For forward compatibility, users that retrieve a Header from Reader.Next,
// mutate it in some ways, and then pass it back to Writer.WriteHeader
// should do so by creating a new Header and copying the fields
// that they are interested in preserving.
export struct Header {
    export typeflag: byte,
    export name: string,
    export linkname: string,
    export size: int64,
    export mode: int64,
    export uid: integer,
    export gid: integer,
    export uname: string,
    export gname: string,
    export mod_time: time::Time,
    export access_time: time::Time,
    export change_time: time::Time,
    export devmajor: int64,
    export devminor: int64,
    export xattrs: {string: string},
    export pax_records: {string: string},
    export format: Format,
}

// SparseEntry represents a Length-sized fragment at Offset in the file.
struct SparseEntry {
    export offset: int64,
    export length: int64,
}

function (s: SparseEntry).end_offset() -> int64 {
    return s.offset + s.length
}

type SparseDatas = [SparseEntry]

type SparseHoles = [SparseEntry]

// validate_sparse_entries reports whether sp is a valid sparse map.
// It does not matter whether sp represents data fragments or hole fragments.
function validate_sparse_entries(sp: [SparseEntry], size: int64) -> boolean {
    if size < 0 {
        return false
    }
    let mutable pre = SparseEntry {}
    for cur in sp {
        when {
            cur.offset < 0 or cur.length < 0 => {
                return false
            }
            cur.offset > math::MAX_INT64 - cur.length => {
                return false
            }
            cur.end_offset() > size => {
                return false
            }
            pre.end_offset() > cur.offset => {
                return false
            }
        }
        pre = cur
    }
    return true
}

// align_sparse_entries mutates src and returns dst where each fragment's
// starting offset is aligned up to the nearest block edge, and each
// ending offset is aligned down to the nearest block edge.
// Even though the Go tar Reader and the BSD tar utility can handle entries
// with arbitrary offsets and lengths, the GNU tar utility can only handle
// offsets and lengths that are multiples of blockSize.
function align_sparse_entries(src: [SparseEntry], size: int64) -> [SparseEntry] {
    let mutable dst = src[..<0]
    for s in src {
        let mutable pos = s.offset
        let mutable end = s.end_offset()
        pos += block_padding(+pos)
        if end != size {
            end -= block_padding(-end)
        }
        if pos < end {
            dst = dst.appending(SparseEntry { offset: pos, length: end - pos })
        }
    }
    return dst
}

// invert_sparse_entries converts a sparse map from one form to the other.
// If the input is sparseHoles, then it will output sparseDatas and vice-versa.
// The input must have been already validated.
// This function mutates src and returns a normalized map where:
// - adjacent fragments are coalesced together
// - only the last fragment may be empty
// - the endOffset of the last fragment is the total size
function invert_sparse_entries(src: [SparseEntry], size: int64) -> [SparseEntry] {
    let mutable dst = src[..<0]
    let mutable pre = SparseEntry {}
    for cur in src {
        if cur.length == 0 {
            continue
        }
        pre.length = cur.offset - pre.offset
        if pre.length > 0 {
            dst = dst.appending(pre)
        }
        pre.offset = cur.end_offset()
    }
    pre.length = size - pre.offset
    return dst.appending(pre)
}

// FileState tracks the number of logical (includes sparse holes) and physical
// (actual in tar archive) bytes remaining for the current file.
// Invariant: logicalRemaining >= physicalRemaining
interface FileState {
    private function logical_remaining() -> int64
    private function physical_remaining() -> int64
}

// Header.allowed_formats determines which formats can be used.
// The value returned is the logical OR of multiple possible formats.
// If the value is FormatUnknown, then the input Header cannot be encoded
// and an error is returned explaining why.
// As a by-product of checking the fields, this function returns paxHdrs, which
// contain all fields that could not be directly encoded.
// A value receiver ensures that this method does not mutate the source Header.
function (h: Header).allowed_formats() -> (Format, {string: string}, Error) {
    let mutable format: Format = 0
    let mutable pax_hdrs: {string: string} = nil
    let mutable err: Error = nil
    format = FORMAT_USTAR | FORMAT_PAX | FORMAT_GNU
    pax_hdrs = ({string: string})::new()
    let mutable why_no_ustar: string = ""
    let mutable why_no_pax: string = ""
    let mutable why_no_gnu: string = ""
    let mutable prefer_pax: boolean = false
    let verify_string = function(s: string, size: integer, name: string, pax_key: string) {
        let too_long = s.length() > size
        let allow_long_gnu = pax_key == PAX_PATH or pax_key == PAX_LINKPATH
        if has_nul(s) or (too_long and not allow_long_gnu) {
            why_no_gnu = fmt::sprintf("GNU cannot encode %s=%q", name, s)
            format.must_not_be(FORMAT_GNU)
        }
        if not is_ascii(s) or too_long {
            let can_split_ustar = pax_key == PAX_PATH
            {
                let (_, _, ok) = split_ustar_path(s)
                if not can_split_ustar or not ok {
                    why_no_ustar = fmt::sprintf("USTAR cannot encode %s=%q", name, s)
                    format.must_not_be(FORMAT_USTAR)
                }
            }
            if pax_key == PAX_NONE {
                why_no_pax = fmt::sprintf("PAX cannot encode %s=%q", name, s)
                format.must_not_be(FORMAT_PAX)
            } else {
                pax_hdrs[pax_key] = s
            }
        }
        {
            let (v, ok) = h.pax_records[pax_key]
            if ok and v == s {
                pax_hdrs[pax_key] = v
            }
        }
    }
    let verify_numeric = function(n: int64, size: integer, name: string, pax_key: string) {
        if not fits_in_base256(size, n) {
            why_no_gnu = fmt::sprintf("GNU cannot encode %s=%d", name, n)
            format.must_not_be(FORMAT_GNU)
        }
        if not fits_in_octal(size, n) {
            why_no_ustar = fmt::sprintf("USTAR cannot encode %s=%d", name, n)
            format.must_not_be(FORMAT_USTAR)
            if pax_key == PAX_NONE {
                why_no_pax = fmt::sprintf("PAX cannot encode %s=%d", name, n)
                format.must_not_be(FORMAT_PAX)
            } else {
                pax_hdrs[pax_key] = strconv::format_int(n, 10)
            }
        }
        {
            let (v, ok) = h.pax_records[pax_key]
            if ok and v == strconv::format_int(n, 10) {
                pax_hdrs[pax_key] = v
            }
        }
    }
    let verify_time = function(ts: time::Time, size: integer, name: string, pax_key: string) {
        if ts.is_zero() {
            return
        }
        if not fits_in_base256(size, ts.unix()) {
            why_no_gnu = fmt::sprintf("GNU cannot encode %s=%v", name, ts)
            format.must_not_be(FORMAT_GNU)
        }
        let is_mtime = pax_key == PAX_MTIME
        let fits_octal = fits_in_octal(size, ts.unix())
        if (is_mtime and not fits_octal) or not is_mtime {
            why_no_ustar = fmt::sprintf("USTAR cannot encode %s=%v", name, ts)
            format.must_not_be(FORMAT_USTAR)
        }
        let needs_nano = ts.nanosecond() != 0
        if not is_mtime or not fits_octal or needs_nano {
            prefer_pax = true
            if pax_key == PAX_NONE {
                why_no_pax = fmt::sprintf("PAX cannot encode %s=%v", name, ts)
                format.must_not_be(FORMAT_PAX)
            } else {
                pax_hdrs[pax_key] = format_pax_time(ts)
            }
        }
        {
            let (v, ok) = h.pax_records[pax_key]
            if ok and v == format_pax_time(ts) {
                pax_hdrs[pax_key] = v
            }
        }
    }
    let mutable blk: Block = Block::zero()
    let mutable v7 = blk.to_v7()
    let mutable ustar = blk.to_ustar()
    let mutable gnu = blk.to_gnu()
    verify_string(h.name, v7.name().length(), "Name", PAX_PATH)
    verify_string(h.linkname, v7.link_name().length(), "Linkname", PAX_LINKPATH)
    verify_string(h.uname, ustar.user_name().length(), "Uname", PAX_UNAME)
    verify_string(h.gname, ustar.group_name().length(), "Gname", PAX_GNAME)
    verify_numeric(h.mode, v7.mode().length(), "Mode", PAX_NONE)
    verify_numeric(h.uid as int64, v7.uid().length(), "Uid", PAX_UID)
    verify_numeric(h.gid as int64, v7.gid().length(), "Gid", PAX_GID)
    verify_numeric(h.size, v7.size().length(), "Size", PAX_SIZE)
    verify_numeric(h.devmajor, ustar.dev_major().length(), "Devmajor", PAX_NONE)
    verify_numeric(h.devminor, ustar.dev_minor().length(), "Devminor", PAX_NONE)
    verify_time(h.mod_time, v7.mod_time().length(), "ModTime", PAX_MTIME)
    verify_time(h.access_time, gnu.access_time().length(), "AccessTime", PAX_ATIME)
    verify_time(h.change_time, gnu.change_time().length(), "ChangeTime", PAX_CTIME)
    let mutable why_only_pax: string = ""
    let why_only_gnu: string = ""
    when h.typeflag is {
        TYPE_REG | TYPE_CHAR | TYPE_BLOCK | TYPE_FIFO | TYPE_GNU_SPARSE => {
            if strings::has_suffix(h.name, "/") {
                return (FORMAT_UNKNOWN, nil, HeaderError { "filename may not have trailing slash" })
            }
        }
        TYPE_X_HEADER | TYPE_GNU_LONG_NAME | TYPE_GNU_LONG_LINK => {
            return (FORMAT_UNKNOWN, nil, HeaderError { "cannot manually encode TypeXHeader, TypeGNULongName, or TypeGNULongLink headers" })
        }
        TYPE_X_GLOBAL_HEADER => {
            let h2 = Header { name: h.name, typeflag: h.typeflag, xattrs: h.xattrs, pax_records: h.pax_records, format: h.format }
            if not reflect::deep_equal(h, h2) {
                return (FORMAT_UNKNOWN, nil, HeaderError { "only PAXRecords should be set for TypeXGlobalHeader" })
            }
            why_only_pax = "only PAX supports TypeXGlobalHeader"
            format.may_only_be(FORMAT_PAX)
        }
    }
    if not is_header_only_type(h.typeflag) and h.size < 0 {
        return (FORMAT_UNKNOWN, nil, HeaderError { "negative size on header-only type" })
    }
    if h.xattrs.length() > 0 {
        for (k, v) in h.xattrs {
            pax_hdrs[PAX_SCHILY_XATTR + k] = v
        }
        why_only_pax = "only PAX supports Xattrs"
        format.may_only_be(FORMAT_PAX)
    }
    if h.pax_records.length() > 0 {
        for (k, v) in h.pax_records {
            {
                let (_, exists) = pax_hdrs[k]
                when {
                    exists => {
                        continue
                    }
                    h.typeflag == TYPE_X_GLOBAL_HEADER => {
                        pax_hdrs[k] = v
                    }
                    not basic_keys[k] and not strings::has_prefix(k, PAX_GNU_SPARSE) => {
                        pax_hdrs[k] = v
                    }
                }
            }
        }
        why_only_pax = "only PAX supports PAXRecords"
        format.may_only_be(FORMAT_PAX)
    }
    for (k, v) in pax_hdrs {
        if not valid_pax_record(k, v) {
            return (FORMAT_UNKNOWN, nil, HeaderError { fmt::sprintf("invalid PAX record: %q", k + " = " + v) })
        }
    }
    {
        let mutable want_format = h.format
        if want_format != FORMAT_UNKNOWN {
            if want_format.has(FORMAT_PAX) and not prefer_pax {
                want_format.may_be(FORMAT_USTAR)
            }
            format.may_only_be(want_format)
        }
    }
    if format == FORMAT_UNKNOWN {
        when h.format is {
            FORMAT_USTAR => {
                err = HeaderError { "Format specifies USTAR", why_no_ustar, why_only_pax, why_only_gnu }
            }
            FORMAT_PAX => {
                err = HeaderError { "Format specifies PAX", why_no_pax, why_only_gnu }
            }
            FORMAT_GNU => {
                err = HeaderError { "Format specifies GNU", why_no_gnu, why_only_pax }
            }
            _ => {
                err = HeaderError { why_no_ustar, why_no_pax, why_no_gnu, why_only_pax, why_only_gnu }
            }
        }
    }
    return (format, pax_hdrs, err)
}

// Header.file_info returns an fs.FileInfo for the Header.
export function (h: &Header).file_info() -> fs::FileInfo {
    return HeaderFileInfo { h: h }
}

// HeaderFileInfo implements fs.FileInfo.
struct HeaderFileInfo {
    h: &Header,
}

export function (fi: HeaderFileInfo).size() -> int64 {
    return fi.h.size
}

export function (fi: HeaderFileInfo).is_dir() -> boolean {
    return fi.mode().is_dir()
}

export function (fi: HeaderFileInfo).mod_time() -> time::Time {
    return fi.h.mod_time
}

export function (fi: HeaderFileInfo).sys() -> any {
    return fi.h
}

// HeaderFileInfo.name returns the base name of the file.
export function (fi: HeaderFileInfo).name() -> string {
    if fi.is_dir() {
        return path::base(path::clean(fi.h.name))
    }
    return path::base(fi.h.name)
}

// HeaderFileInfo.mode returns the permission and mode bits for the headerFileInfo.
export function (fi: HeaderFileInfo).mode() -> fs::FileMode {
    let mutable mode: fs::FileMode = 0
    mode = (fi.h.mode as fs::FileMode).perm()
    if fi.h.mode & C_ISUID != 0 {
        mode |= fs::MODE_SETUID
    }
    if fi.h.mode & C_ISGID != 0 {
        mode |= fs::MODE_SETGID
    }
    if fi.h.mode & C_ISVTX != 0 {
        mode |= fs::MODE_STICKY
    }
    {
        let m = (fi.h.mode as fs::FileMode) & ~(0o7777 as fs::FileMode)
        when m is {
            C_ISDIR => {
                mode |= fs::MODE_DIR
            }
            C_ISFIFO => {
                mode |= fs::MODE_NAMED_PIPE
            }
            C_ISLNK => {
                mode |= fs::MODE_SYMLINK
            }
            C_ISBLK => {
                mode |= fs::MODE_DEVICE
            }
            C_ISCHR => {
                mode |= fs::MODE_DEVICE
                mode |= fs::MODE_CHAR_DEVICE
            }
            C_ISSOCK => {
                mode |= fs::MODE_SOCKET
            }
        }
    }
    when fi.h.typeflag is {
        TYPE_SYMLINK => {
            mode |= fs::MODE_SYMLINK
        }
        TYPE_CHAR => {
            mode |= fs::MODE_DEVICE
            mode |= fs::MODE_CHAR_DEVICE
        }
        TYPE_BLOCK => {
            mode |= fs::MODE_DEVICE
        }
        TYPE_DIR => {
            mode |= fs::MODE_DIR
        }
        TYPE_FIFO => {
            mode |= fs::MODE_NAMED_PIPE
        }
    }
    return mode
}

export function (fi: HeaderFileInfo).string() -> string {
    return fs::format_file_info(fi)
}

// sysStat, if non-nil, populates h from system-dependent fields of fi.
let mutable sys_stat: (fs::FileInfo, &Header, boolean) -> Error

// Mode constants from the USTAR spec:
// See http://pubs.opengroup.org/onlinepubs/9699919799/utilities/pax.html#tag_20_92_13_06
const C_ISUID = 0o4000

const C_ISGID = 0o2000

const C_ISVTX = 0o1000

// Common Unix mode constants; these are not defined in any common tar standard.
// Header.FileInfo understands these, but FileInfoHeader will never produce these.
const C_ISDIR = 0o40000

const C_ISFIFO = 0o10000

const C_ISREG = 0o100000

const C_ISLNK = 0o120000

const C_ISBLK = 0o60000

const C_ISCHR = 0o20000

const C_ISSOCK = 0o140000

// file_info_header creates a partially-populated `Header` from fi.
// If fi describes a symlink, FileInfoHeader records link as the link target.
// If fi describes a directory, a slash is appended to the name.
// Since fs.FileInfo's Name method only returns the base name of
// the file it describes, it may be necessary to modify Header.Name
// to provide the full path name of the file.
// If fi implements `FileInfoNames`
// Header.Gname and Header.Uname
// are provided by the methods of the interface.
export function file_info_header(fi: fs::FileInfo, link: string) -> (&Header, Error) {
    if fi == nil {
        return (nil, errors::new("archive/tar: FileInfo is nil"))
    }
    let fm = fi.mode()
    let mutable h = &Header { name: fi.name(), mod_time: fi.mod_time(), mode: fm.perm() as int64 }
    when {
        fm.is_regular() => {
            h.typeflag = TYPE_REG
            h.size = fi.size()
        }
        fi.is_dir() => {
            h.typeflag = TYPE_DIR
            h.name += "/"
        }
        fm & fs::MODE_SYMLINK != 0 => {
            h.typeflag = TYPE_SYMLINK
            h.linkname = link
        }
        fm & fs::MODE_DEVICE != 0 => {
            if fm & fs::MODE_CHAR_DEVICE != 0 {
                h.typeflag = TYPE_CHAR
            } else {
                h.typeflag = TYPE_BLOCK
            }
        }
        fm & fs::MODE_NAMED_PIPE != 0 => {
            h.typeflag = TYPE_FIFO
        }
        fm & fs::MODE_SOCKET != 0 => {
            return (nil, fmt::errorf("archive/tar: sockets not supported"))
        }
        _ => {
            return (nil, fmt::errorf("archive/tar: unknown file mode %v", fm))
        }
    }
    if fm & fs::MODE_SETUID != 0 {
        h.mode |= C_ISUID
    }
    if fm & fs::MODE_SETGID != 0 {
        h.mode |= C_ISGID
    }
    if fm & fs::MODE_STICKY != 0 {
        h.mode |= C_ISVTX
    }
    {
        let (sys, ok) = try_as<&Header>(fi.sys())
        if ok {
            h.uid = sys.uid
            h.gid = sys.gid
            h.uname = sys.uname
            h.gname = sys.gname
            h.access_time = sys.access_time
            h.change_time = sys.change_time
            h.xattrs = maps::clone(sys.xattrs)
            if sys.typeflag == TYPE_LINK {
                h.typeflag = TYPE_LINK
                h.size = 0
                h.linkname = sys.linkname
            }
            h.pax_records = maps::clone(sys.pax_records)
        }
    }
    let mutable do_name_lookups = true
    {
        let (iface, ok) = try_as<FileInfoNames>(fi)
        if ok {
            do_name_lookups = false
            let mutable err: Error = nil
            (h.gname, err) = iface.gname()
            if err != nil {
                return (nil, err)
            }
            (h.uname, err) = iface.uname()
            if err != nil {
                return (nil, err)
            }
        }
    }
    if sys_stat != nil {
        return (h, sys_stat(fi, h, do_name_lookups))
    }
    return (h, nil)
}

// FileInfoNames extends `fs::FileInfo`.
// Passing an instance of this to `file_info_header` permits the caller
// to avoid a system-dependent name lookup by specifying the Uname and Gname directly.
export interface FileInfoNames extends fs::FileInfo {
    function uname() -> (string, Error)
    function gname() -> (string, Error)
}

// is_header_only_type checks if the given type flag is of the type that has no
// data section even if a size is specified.
function is_header_only_type(flag: byte) -> boolean {
    when flag is {
        TYPE_LINK | TYPE_SYMLINK | TYPE_CHAR | TYPE_BLOCK | TYPE_DIR | TYPE_FIFO => {
            return true
        }
        _ => {
            return false
        }
    }
}
