// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/xcoff/ar.go
module xcoff

import encoding.binary
import fmt
import io
import os
import strconv
import strings

export const SAIAMAG = 0x8

export const AIAFMAG = "`\n"

export const AIAMAG = "<aiaff>\n"

export const AIAMAGBIG = "<bigaf>\n"

// Sizeof
export const FL_HSZ_BIG = 0x80

export const AR_HSZ_BIG = 0x70

struct BigarFileHeader {
    export flmagic: [byte; SAIAMAG],
    export flmemoff: [byte; 20],
    export flgstoff: [byte; 20],
    export flgst64off: [byte; 20],
    export flfstmoff: [byte; 20],
    export fllstmoff: [byte; 20],
    export flfreeoff: [byte; 20],
}

struct BigarMemberHeader {
    export arsize: [byte; 20],
    export arnxtmem: [byte; 20],
    export arprvmem: [byte; 20],
    export ardate: [byte; 12],
    export aruid: [byte; 12],
    export argid: [byte; 12],
    export armode: [byte; 12],
    export arnamlen: [byte; 4],
}

// Archive represents an open AIX big archive.
export struct Archive {
    export archive_header: ArchiveHeader,
    export members: [&Member],
    closer: io::Closer,
}

// ArchiveHeader holds information about a big archive file header
export struct ArchiveHeader {
    magic: string,
}

// Member represents a member of an AIX big archive.
export struct Member {
    export member_header: MemberHeader,
    sr: &io::SectionReader,
}

// MemberHeader holds information about a big archive member
export struct MemberHeader {
    export name: string,
    export size: uint64,
}

// open_archive opens the named archive using os.Open and prepares it for use
// as an AIX big archive.
export function open_archive(name: string) -> (&Archive, Error) {
    let (mutable f, mutable err) = os::open(name)
    if err != nil {
        return (nil, err)
    }
    let mutable arch: &Archive = nil
    (arch, err) = new_archive(f)
    if err != nil {
        f.close()
        return (nil, err)
    }
    arch.closer = f
    return (arch, nil)
}

// Archive.close closes the Archive.
// If the Archive was created using NewArchive directly instead of OpenArchive,
// Close has no effect.
export function (mutable a: &Archive).close() -> Error {
    let mutable err: Error = nil
    if a.closer != nil {
        err = a.closer.close()
        a.closer = nil
    }
    return err
}

// new_archive creates a new Archive for accessing an AIX big archive in an underlying reader.
export function new_archive(r: io::ReaderAt) -> (&Archive, Error) {
    let parse_decimal_bytes = function(b: [byte]) -> (int64, Error) {
        return strconv::parse_int(strings::trim_space(b as string), 10, 64)
    }
    let mutable sr = io::new_section_reader(r, 0, (1 << 63) - 1)
    let magic: [byte; SAIAMAG] = ([byte; 8])::zero()
    {
        let (_, err) = sr.read_at(magic[..], 0)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable arch = &Archive {}
    when magic[..] as string is {
        AIAMAGBIG => {
            arch.archive_header.magic = magic[..] as string
        }
        AIAMAG => {
            return (nil, fmt::errorf("small AIX archive not supported"))
        }
        _ => {
            return (nil, fmt::errorf("unrecognised archive magic: 0x%x", magic))
        }
    }
    let mutable fhdr = BigarFileHeader {}
    {
        let (_, err) = sr.seek(0, io::SEEK_START)
        if err != nil {
            return (nil, err)
        }
    }
    {
        let err = binary::read(sr, binary::big_endian, &fhdr)
        if err != nil {
            return (nil, err)
        }
    }
    let (mutable off, mutable err) = parse_decimal_bytes(fhdr.flfstmoff[..])
    if err != nil {
        return (nil, fmt::errorf("error parsing offset of first member in archive header(%q); %v", fhdr, err))
    }
    if off == 0 {
        return (arch, nil)
    }
    let mutable lastoff: int64 = 0
    (lastoff, err) = parse_decimal_bytes(fhdr.fllstmoff[..])
    if err != nil {
        return (nil, fmt::errorf("error parsing offset of first member in archive header(%q); %v", fhdr, err))
    }
    loop {
        {
            let (_, err) = sr.seek(off, io::SEEK_START)
            if err != nil {
                return (nil, err)
            }
        }
        let mutable mhdr = BigarMemberHeader {}
        {
            let err = binary::read(sr, binary::big_endian, &mhdr)
            if err != nil {
                return (nil, err)
            }
        }
        let mutable member = &Member {}
        arch.members = arch.members.appending(member)
        let (size, mutable err) = parse_decimal_bytes(mhdr.arsize[..])
        if err != nil {
            return (nil, fmt::errorf("error parsing size in member header(%q); %v", mhdr, err))
        }
        member.member_header.size = size as uint64
        let mutable namlen: int64 = 0
        (namlen, err) = parse_decimal_bytes(mhdr.arnamlen[..])
        if err != nil {
            return (nil, fmt::errorf("error parsing name length in member header(%q); %v", mhdr, err))
        }
        let name = ([byte])::with_length(namlen)
        {
            let err = binary::read(sr, binary::big_endian, name)
            if err != nil {
                return (nil, err)
            }
        }
        member.member_header.name = name as string
        let mutable fileoff = off + AR_HSZ_BIG + namlen
        if fileoff & 1 != 0 {
            fileoff += 1
            {
                let (_, err) = sr.seek(1, io::SEEK_CURRENT)
                if err != nil {
                    return (nil, err)
                }
            }
        }
        let mutable fmag: [byte; 2] = ([byte; 2])::zero()
        {
            let err = binary::read(sr, binary::big_endian, &fmag)
            if err != nil {
                return (nil, err)
            }
        }
        if fmag[..] as string != AIAFMAG {
            return (nil, fmt::errorf("AIAFMAG not found after member header"))
        }
        fileoff += 2
        member.sr = io::new_section_reader(sr, fileoff, size)
        if off == lastoff {
            break
        }
        (off, err) = parse_decimal_bytes(mhdr.arnxtmem[..])
        if err != nil {
            return (nil, fmt::errorf("error parsing offset of first member in archive header(%q); %v", fhdr, err))
        }
    }
    return (arch, nil)
}

// Archive.get_file returns the XCOFF file defined by member name.
// FIXME: This doesn't work if an archive has two members with the same
// name which can occur if an archive has both 32-bits and 64-bits files.
export function (arch: &Archive).get_file(name: string) -> (&File, Error) {
    for mem in arch.members {
        if mem.member_header.name == name {
            return new_file(mem.sr)
        }
    }
    return (nil, fmt::errorf("unknown member %s in archive", name))
}
