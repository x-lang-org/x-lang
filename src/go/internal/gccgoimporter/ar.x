// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/internal/gccgoimporter/ar.go
module gccgoimporter

import bytes
import debug.elf
import errors
import fmt
import internal.xcoff
import io
import strconv
import strings

const ARMAG = "!<arch>\n"

const ARMAGT = "!<thin>\n"

const ARMAGB = "<bigaf>\n"

const AR_NAME_OFF = 0

const AR_NAME_SIZE = 16

const AR_DATE_OFF = AR_NAME_OFF + AR_NAME_SIZE

const AR_DATE_SIZE = 12

const AR_UID_OFF = AR_DATE_OFF + AR_DATE_SIZE

const AR_UID_SIZE = 6

const AR_GID_OFF = AR_UID_OFF + AR_UID_SIZE

const AR_GID_SIZE = 6

const AR_MODE_OFF = AR_GID_OFF + AR_GID_SIZE

const AR_MODE_SIZE = 8

const AR_SIZE_OFF = AR_MODE_OFF + AR_MODE_SIZE

const AR_SIZE_SIZE = 10

const AR_FMAG_OFF = AR_SIZE_OFF + AR_SIZE_SIZE

const AR_FMAG_SIZE = 2

const AR_HDR_SIZE = AR_FMAG_OFF + AR_FMAG_SIZE

// The contents of the fmag field of a standard archive header.
const ARFMAG = "`\n"

// ar_export_data takes an archive file and returns a ReadSeeker for the
//export data in that file. This assumes that there is only one
// object in the archive containing export data, which is not quite
// what gccgo does; gccgo concatenates together all the export data
// for all the objects in the file.  In practice that case does not arise.
function ar_export_data(archive: io::ReadSeeker) -> (io::ReadSeeker, Error) {
    {
        let (_, err) = archive.seek(0, io::SEEK_START)
        if err != nil {
            return (nil, err)
        }
    }
    let buf: [byte; ARMAG.length()] = ([byte; 8])::zero()
    {
        let (_, err) = archive.read(buf[..])
        if err != nil {
            return (nil, err)
        }
    }
    when buf[..] as string is {
        ARMAG => {
            return standard_ar_export_data(archive)
        }
        ARMAGT => {
            return (nil, errors::new("unsupported thin archive"))
        }
        ARMAGB => {
            return aix_big_ar_export_data(archive)
        }
        _ => {
            return (nil, fmt::errorf("unrecognized archive file format %q", buf[..]))
        }
    }
}

// standard_ar_export_data returns export data from a standard archive.
function standard_ar_export_data(archive: io::ReadSeeker) -> (io::ReadSeeker, Error) {
    let mutable off = ARMAG.length() as int64
    loop {
        let hdr_buf: [byte; AR_HDR_SIZE] = ([byte; 60])::zero()
        {
            let (_, err) = archive.read(hdr_buf[..])
            if err != nil {
                return (nil, err)
            }
        }
        off += AR_HDR_SIZE
        if not bytes::equal(hdr_buf[AR_FMAG_OFF..<AR_FMAG_OFF + AR_FMAG_SIZE], ARFMAG as [byte]) {
            return (nil, fmt::errorf("archive header format header (%q)", hdr_buf[..]))
        }
        let (mutable size, err) = strconv::parse_int(strings::trim_space(hdr_buf[AR_SIZE_OFF..<AR_SIZE_OFF + AR_SIZE_SIZE] as string), 10, 64)
        if err != nil {
            return (nil, fmt::errorf("error parsing size in archive header (%q): %v", hdr_buf[..], err))
        }
        let fn = hdr_buf[AR_NAME_OFF..<AR_NAME_OFF + AR_NAME_SIZE]
        if fn[0] == '/' and (fn[1] == ' ' or fn[1] == '/' or fn[..<8] as string == "/SYM64/ ") {
        } else {
            let archive_at = reader_at_from_seeker(archive)
            let (ret, err) = elf_from_ar(io::new_section_reader(archive_at, off, size))
            if ret != nil or err != nil {
                return (ret, err)
            }
        }
        if size & 1 != 0 {
            size += 1
        }
        off += size
        {
            let (_, err) = archive.seek(off, io::SEEK_START)
            if err != nil {
                return (nil, err)
            }
        }
    }
}

// elf_from_ar tries to get export data from an archive member as an ELF file.
// If there is no export data, this returns nil, nil.
function elf_from_ar(member: &io::SectionReader) -> (io::ReadSeeker, Error) {
    let (mutable ef, err) = elf::new_file(member)
    if err != nil {
        return (nil, err)
    }
    let mutable sec = ef.section(".go_export")
    if sec == nil {
        return (nil, nil)
    }
    return (sec.open(), nil)
}

// aix_big_ar_export_data returns export data from an AIX big archive.
function aix_big_ar_export_data(archive: io::ReadSeeker) -> (io::ReadSeeker, Error) {
    let archive_at = reader_at_from_seeker(archive)
    let (mutable arch, err) = xcoff::new_archive(archive_at)
    if err != nil {
        return (nil, err)
    }
    for mem in arch.members {
        let (mutable f, err) = arch.get_file(mem.member_header.name)
        if err != nil {
            return (nil, err)
        }
        let sdat = f.c_sect(".go_export")
        if sdat != nil {
            return (bytes::new_reader(sdat), nil)
        }
    }
    return (nil, fmt::errorf(".go_export not found in this archive"))
}

// reader_at_from_seeker turns an io.ReadSeeker into an io.ReaderAt.
// This is only safe because there won't be any concurrent seeks
// while this code is executing.
function reader_at_from_seeker(rs: io::ReadSeeker) -> io::ReaderAt {
    {
        let (ret, ok) = try_as<io::ReaderAt>(rs)
        if ok {
            return ret
        }
    }
    return SeekerReadAt { seeker: rs }
}

struct SeekerReadAt {
    seeker: io::ReadSeeker,
}

export function (sra: SeekerReadAt).read_at(p: [byte], off: int64) -> (integer, Error) {
    {
        let (_, err) = sra.seeker.seek(off, io::SEEK_START)
        if err != nil {
            return (0, err)
        }
    }
    return sra.seeker.read(p)
}
