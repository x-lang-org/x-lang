// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// Package zip provides support for reading and writing ZIP archives.
// 
// See the [ZIP specification] for details.
// 
// This package does not support disk spanning.
// 
// A note about ZIP64:
// 
// To be backwards compatible the FileHeader has both 32 and 64 bit Size
// fields. The 64 bit fields will always contain the correct value and
// for normal archives both fields will be the same. For files requiring
// the ZIP64 format the 32 bit fields will be 0xffffffff and the 64 bit
// fields must be used instead.
// 
// [ZIP specification]: https://support.pkware.com/pkzip/appnote
// 

// Translated from go1.27.5 src/archive/zip/struct.go
module zip

import io.fs
import path
import time

export const STORE: uint16 = 0

export const DEFLATE: uint16 = 8

const FILE_HEADER_SIGNATURE = 0x04034b50

const DIRECTORY_HEADER_SIGNATURE = 0x02014b50

const DIRECTORY_END_SIGNATURE = 0x06054b50

const DIRECTORY64_LOC_SIGNATURE = 0x07064b50

const DIRECTORY64_END_SIGNATURE = 0x06064b50

const DATA_DESCRIPTOR_SIGNATURE = 0x08074b50

const FILE_HEADER_LEN = 30

const DIRECTORY_HEADER_LEN = 46

const DIRECTORY_END_LEN = 22

const DATA_DESCRIPTOR_LEN = 16

const DATA_DESCRIPTOR64_LEN = 24

const DIRECTORY64_LOC_LEN = 20

const DIRECTORY64_END_LEN = 56

// Constants for the first byte in CreatorVersion.
const CREATOR_FAT = 0

const CREATOR_UNIX = 3

const CREATOR_NTFS = 11

const CREATOR_VFAT = 14

const CREATOR_MAC_OSX = 19

// Version numbers.
const ZIP_VERSION20 = 20

const ZIP_VERSION45 = 45

// Limits for non zip64 files.
const UINT16MAX = (1 << 16) - 1

const UINT32MAX = (1 << 32) - 1

// Extra header IDs.
// IDs 0..31 are reserved for official use by PKWARE.
// IDs above that range are defined by third-party vendors.
// Since ZIP lacked high precision timestamps (nor an official specification
// of the timezone used for the date fields), many competing extra fields
// have been invented. Pervasive use effectively makes them "official".
// See http://mdfs.net/Docs/Comp/Archiving/Zip/ExtraField
const ZIP64_EXTRA_ID = 0x0001

const NTFS_EXTRA_ID = 0x000a

const UNIX_EXTRA_ID = 0x000d

const EXT_TIME_EXTRA_ID = 0x5455

const INFO_ZIP_UNIX_EXTRA_ID = 0x5855

// FileHeader describes a file within a ZIP file.
// See the [ZIP specification] for details.
// [ZIP specification]: https://support.pkware.com/pkzip/appnote
export struct FileHeader {
    export name: string,
    export comment: string,
    export non_utf8: boolean,
    export creator_version: uint16,
    export reader_version: uint16,
    export flags: uint16,
    export method: uint16,
    export modified: time::Time,
    export modified_time: uint16,
    export modified_date: uint16,
    export crc32: uint32,
    export compressed_size: uint32,
    export uncompressed_size: uint32,
    export compressed_size64: uint64,
    export uncompressed_size64: uint64,
    export extra: [byte],
    export external_attrs: uint32,
}

// FileHeader.file_info returns an fs.FileInfo for the `FileHeader`.
export function (h: &FileHeader).file_info() -> fs::FileInfo {
    return HeaderFileInfo { fh: h }
}

// HeaderFileInfo implements `fs::FileInfo`.
struct HeaderFileInfo {
    fh: &FileHeader,
}

export function (fi: HeaderFileInfo).name() -> string {
    return path::base(fi.fh.name)
}

export function (fi: HeaderFileInfo).size() -> int64 {
    if fi.fh.uncompressed_size64 > 0 {
        return fi.fh.uncompressed_size64 as int64
    }
    return fi.fh.uncompressed_size as int64
}

export function (fi: HeaderFileInfo).is_dir() -> boolean {
    return fi.mode().is_dir()
}

export function (mutable fi: HeaderFileInfo).mod_time() -> time::Time {
    if fi.fh.modified.is_zero() {
        return fi.fh.mod_time()
    }
    return fi.fh.modified.utc()
}

export function (mutable fi: HeaderFileInfo).mode() -> fs::FileMode {
    return fi.fh.mode()
}

export function (mutable fi: HeaderFileInfo).type() -> fs::FileMode {
    return fi.fh.mode().type()
}

export function (fi: HeaderFileInfo).sys() -> any {
    return fi.fh
}

export function (fi: HeaderFileInfo).info() -> (fs::FileInfo, Error) {
    return (fi, nil)
}

export function (fi: HeaderFileInfo).string() -> string {
    return fs::format_file_info(fi)
}

// file_info_header creates a partially-populated `FileHeader` from an
// fs.FileInfo.
// Because fs.FileInfo's Name method returns only the base name of
// the file it describes, it may be necessary to modify the Name field
// of the returned header to provide the full path name of the file.
// If compression is desired, callers should set the FileHeader.Method
// field; it is unset by default.
export function file_info_header(fi: fs::FileInfo) -> (&FileHeader, Error) {
    let size = fi.size()
    let mutable fh = &FileHeader { name: fi.name(), uncompressed_size64: size as uint64 }
    fh.set_mod_time(fi.mod_time())
    fh.set_mode(fi.mode())
    if fh.uncompressed_size64 > UINT32MAX {
        fh.uncompressed_size = UINT32MAX
    } else {
        fh.uncompressed_size = fh.uncompressed_size64 as uint32
    }
    return (fh, nil)
}

struct DirectoryEnd {
    disk_nbr: uint32,
    dir_disk_nbr: uint32,
    dir_records_this_disk: uint64,
    directory_records: uint64,
    directory_size: uint64,
    directory_offset: uint64,
    comment_len: uint16,
    comment: string,
}

// time_zone returns a *time.Location based on the provided offset.
// If the offset is non-sensible, then this uses an offset of zero.
function time_zone(mutable offset: time::Duration) -> &time::Location {
    const MIN_OFFSET = -12 * time::HOUR
    const MAX_OFFSET = +14 * time::HOUR
    const OFFSET_ALIAS = 15 * time::MINUTE
    offset = offset.round(OFFSET_ALIAS)
    if offset < MIN_OFFSET or MAX_OFFSET < offset {
        offset = 0
    }
    return time::fixed_zone("", (offset / time::SECOND) as integer)
}

// ms_dos_time_to_time converts an MS-DOS date and time into a time.Time.
// The resolution is 2s.
// See: https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-dosdatetimetofiletime
function ms_dos_time_to_time(dos_date: uint16, dos_time: uint16) -> time::Time {
    return time::date(((dos_date >> 9) + 1980) as integer, ((dos_date >> 5) & 0xf) as time::Month, (dos_date & 0x1f) as integer, (dos_time >> 11) as integer, ((dos_time >> 5) & 0x3f) as integer, ((dos_time & 0x1f) * 2) as integer, 0, time::utc)
}

// time_to_ms_dos_time converts a time.Time to an MS-DOS date and time.
// The resolution is 2s.
// See: https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-filetimetodosdatetime
function time_to_ms_dos_time(t: time::Time) -> (uint16, uint16) {
    let mutable f_date: uint16 = 0
    let mutable f_time: uint16 = 0
    f_date = (t.day() + ((t.month() as integer) << 5) + ((t.year() - 1980) << 9)) as uint16
    f_time = (t.second() / 2 + (t.minute() << 5) + (t.hour() << 11)) as uint16
    return (f_date, f_time)
}

// FileHeader.mod_time returns the modification time in UTC using the legacy
// [ModifiedDate] and [ModifiedTime] fields.
// Deprecated: Use [Modified] instead.
export function (h: &FileHeader).mod_time() -> time::Time {
    return ms_dos_time_to_time(h.modified_date, h.modified_time)
}

// FileHeader.set_mod_time sets the [Modified], [ModifiedTime], and [ModifiedDate] fields
// to the given time in UTC.
// Deprecated: Use [Modified] instead.
export function (mutable h: &FileHeader).set_mod_time(mutable t: time::Time) {
    t = t.utc()
    h.modified = t
    (h.modified_date, h.modified_time) = time_to_ms_dos_time(t)
}

// Unix constants. The specification doesn't mention them,
// but these seem to be the values agreed on by tools.
const S_IFMT = 0xf000

const S_IFSOCK = 0xc000

const S_IFLNK = 0xa000

const S_IFREG = 0x8000

const S_IFBLK = 0x6000

const S_IFDIR = 0x4000

const S_IFCHR = 0x2000

const S_IFIFO = 0x1000

const S_ISUID = 0x800

const S_ISGID = 0x400

const S_ISVTX = 0x200

const MSDOS_DIR = 0x10

const MSDOS_READ_ONLY = 0x01

// FileHeader.mode returns the permission and mode bits for the `FileHeader`.
export function (h: &FileHeader).mode() -> fs::FileMode {
    let mutable mode: fs::FileMode = 0
    when h.creator_version >> 8 is {
        CREATOR_UNIX | CREATOR_MAC_OSX => {
            mode = unix_mode_to_file_mode(h.external_attrs >> 16)
        }
        CREATOR_NTFS | CREATOR_VFAT | CREATOR_FAT => {
            mode = msdos_mode_to_file_mode(h.external_attrs)
        }
    }
    if h.name.length() > 0 and h.name[h.name.length() - 1] == '/' {
        mode |= fs::MODE_DIR
    }
    return mode
}

// FileHeader.set_mode changes the permission and mode bits for the `FileHeader`.
export function (mutable h: &FileHeader).set_mode(mode: fs::FileMode) {
    h.creator_version = (h.creator_version & 0xff) | (CREATOR_UNIX << 8)
    h.external_attrs = file_mode_to_unix_mode(mode) << 16
    if mode & fs::MODE_DIR != 0 {
        h.external_attrs |= MSDOS_DIR
    }
    if mode & 0o200 == 0 {
        h.external_attrs |= MSDOS_READ_ONLY
    }
}

function (h: &FileHeader).has_data_descriptor() -> boolean {
    return h.flags & 0x8 != 0
}

function msdos_mode_to_file_mode(m: uint32) -> fs::FileMode {
    let mutable mode: fs::FileMode = 0
    if m & MSDOS_DIR != 0 {
        mode = fs::MODE_DIR | 0o777
    } else {
        mode = 0o666
    }
    if m & MSDOS_READ_ONLY != 0 {
        mode &= ~(0o222 as fs::FileMode)
    }
    return mode
}

function file_mode_to_unix_mode(mode: fs::FileMode) -> uint32 {
    let mutable m: uint32 = 0
    when mode & fs::MODE_TYPE is {
        fs::MODE_DIR => {
            m = S_IFDIR
        }
        fs::MODE_SYMLINK => {
            m = S_IFLNK
        }
        fs::MODE_NAMED_PIPE => {
            m = S_IFIFO
        }
        fs::MODE_SOCKET => {
            m = S_IFSOCK
        }
        fs::MODE_DEVICE => {
            m = S_IFBLK
        }
        (fs::MODE_DEVICE | fs::MODE_CHAR_DEVICE) => {
            m = S_IFCHR
        }
        _ => {
            m = S_IFREG
        }
    }
    if mode & fs::MODE_SETUID != 0 {
        m |= S_ISUID
    }
    if mode & fs::MODE_SETGID != 0 {
        m |= S_ISGID
    }
    if mode & fs::MODE_STICKY != 0 {
        m |= S_ISVTX
    }
    return m | ((mode & 0o777) as uint32)
}

function unix_mode_to_file_mode(m: uint32) -> fs::FileMode {
    let mutable mode = (m & 0o777) as fs::FileMode
    when m & S_IFMT is {
        S_IFBLK => {
            mode |= fs::MODE_DEVICE
        }
        S_IFCHR => {
            mode |= fs::MODE_DEVICE | fs::MODE_CHAR_DEVICE
        }
        S_IFDIR => {
            mode |= fs::MODE_DIR
        }
        S_IFIFO => {
            mode |= fs::MODE_NAMED_PIPE
        }
        S_IFLNK => {
            mode |= fs::MODE_SYMLINK
        }
        S_IFREG => {
        }
        S_IFSOCK => {
            mode |= fs::MODE_SOCKET
        }
    }
    if m & S_ISGID != 0 {
        mode |= fs::MODE_SETGID
    }
    if m & S_ISUID != 0 {
        mode |= fs::MODE_SETUID
    }
    if m & S_ISVTX != 0 {
        mode |= fs::MODE_STICKY
    }
    return mode
}
