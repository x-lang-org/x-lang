// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/buildid/rewrite.go
module buildid

import bytes
import cmd.internal.codesign
import cmd.internal.macho as imacho
import crypto.sha256
import debug.elf
import debug.macho
import fmt
import io

// find_and_hash reads all of r and returns the offsets of occurrences of id.
// While reading, findAndHash also computes and returns
// a hash of the content of r, but with occurrences of id replaced by zeros.
// FindAndHash reads bufSize bytes from r at a time.
// If bufSize == 0, FindAndHash uses a reasonable default.
export function find_and_hash(mutable r: io::Reader, id: string, mutable buf_size: integer) -> ([int64], [byte; 32], Error) {
    let mutable matches: [int64] = nil
    let hash: [byte; 32] = ([byte; 32])::zero()
    if buf_size == 0 {
        buf_size = 31 * 1024
    }
    if id.length() == 0 {
        return (nil, ([byte; 32])::zero(), fmt::errorf("buildid.FindAndHash: no id specified"))
    }
    if id.length() > buf_size {
        return (nil, ([byte; 32])::zero(), fmt::errorf("buildid.FindAndHash: buffer too small"))
    }
    let zeros = ([byte])::with_length(id.length())
    let id_bytes = id as [byte]
    let r0 = r
    r = exclude_macho_code_signature(r)
    r = exclude_host_build_id(r, r0)
    let tiny = (id.length() + 127) & ~127
    let buf = ([byte])::with_length(tiny + buf_size)
    let h = sha256::new()
    let mutable start = tiny
    {
        let mutable offset = 0 as int64
        loop {
            let (n, err) = io::read_full(r, buf[tiny..])
            if err != io::err_unexpected_eof and err != io::eof and err != nil {
                return (nil, ([byte; 32])::zero(), err)
            }
            loop {
                let i = bytes::index(buf[start..<tiny + n], id_bytes)
                if i < 0 {
                    break
                }
                matches = matches.appending(offset + ((start + i - tiny) as int64))
                h.write(buf[start..<start + i])
                h.write(zeros)
                start += i + id.length()
            }
            if n < buf_size {
                h.write(buf[start..<tiny + n])
                break
            }
            if start < buf.length() - tiny {
                h.write(buf[start..<buf.length() - tiny])
                start = buf.length() - tiny
            }
            buf[0..].copy_from(buf[buf_size..])
            start -= buf_size
            offset += buf_size as int64
        }
    }
    h.sum(hash[..<0])
    return (matches, hash, nil)
}

export function rewrite(w: io::WriterAt, pos: [int64], id: string) -> Error {
    let b = id as [byte]
    for p in pos {
        {
            let (_, err) = w.write_at(b, p)
            if err != nil {
                return err
            }
        }
    }
    {
        let (mutable f, cmd, ok) = find_macho_code_signature(w)
        if ok {
            if codesign::size(cmd.dataoff as int64, "a.out") == cmd.datasize as int64 {
                let text = f.segment("__TEXT")
                let cs = ([byte])::with_length(cmd.datasize)
                codesign::sign(cs, assert_as<io::Reader>(w), "a.out", cmd.dataoff as int64, text.segment_header.offset as int64, text.segment_header.filesz as int64, f.file_header.type == macho::TYPE_EXEC)
                {
                    let (_, err) = w.write_at(cs, cmd.dataoff as int64)
                    if err != nil {
                        return err
                    }
                }
            }
        }
    }
    return nil
}

function exclude_macho_code_signature(r: io::Reader) -> io::Reader {
    let (_, cmd, ok) = find_macho_code_signature(r)
    if not ok {
        return r
    }
    return &ExcludedReader { r: r, off: 0, start: cmd.dataoff as int64, end: (cmd.dataoff + cmd.datasize) as int64 }
}

function exclude_host_build_id(r: io::Reader, r0: io::Reader) -> io::Reader {
    let (off, sz, ok) = find_host_build_id(r0)
    if not ok {
        return r
    }
    return &ExcludedReader { r: r, off: 0, start: off, end: off + sz }
}

// ExcludedReader wraps an io.Reader. Reading from it returns the bytes from
// the underlying reader, except that when the byte offset is within the
// range between start and end, it returns zero bytes.
struct ExcludedReader {
    r: io::Reader,
    off: int64,
    start: int64,
    end: int64,
}

export function (mutable r: &ExcludedReader).read(p: [byte]) -> (integer, Error) {
    let (n, err) = r.r.read(p)
    if n > 0 and r.off + (n as int64) > r.start and r.off < r.end {
        let mutable cstart = r.start - r.off
        if cstart < 0 {
            cstart = 0
        }
        let mutable cend = r.end - r.off
        if cend > n as int64 {
            cend = n as int64
        }
        let zeros = ([byte])::with_length(cend - cstart)
        p[cstart..<cend].copy_from(zeros)
    }
    r.off += n as int64
    return (n, err)
}

function find_macho_code_signature(r: any) -> (&macho::File, codesign::CodeSigCmd, boolean) {
    let (ra, mutable ok) = try_as<io::ReaderAt>(r)
    if not ok {
        return (nil, codesign::CodeSigCmd {}, false)
    }
    let (f, err) = macho::new_file(ra)
    if err != nil {
        return (nil, codesign::CodeSigCmd {}, false)
    }
    let mutable cmd = codesign::CodeSigCmd {}
    (cmd, ok) = codesign::find_code_sig_cmd(f)
    return (f, cmd, ok)
}

function find_host_build_id(r: io::Reader) -> (int64, int64, boolean) {
    let mutable ok: boolean = false
    let mutable ra: io::ReaderAt = nil
    (ra, ok) = try_as<io::ReaderAt>(r)
    if not ok {
        return (0, 0, false)
    }
    let (mutable ef, mutable err) = elf::new_file(ra)
    if err == nil {
        let sect = ef.section(".note.gnu.build-id")
        if sect == nil {
            return (0, 0, false)
        }
        return ((sect.section_header.offset + 16) as int64, (sect.section_header.size - 16) as int64, true)
    }
    let mutable mf: &macho::File = nil
    (mf, err) = macho::new_file(ra)
    if err != nil {
        return (0, 0, false)
    }
    let mutable reader = imacho::new_load_cmd_reader(io::new_section_reader(ra, 0, (1 << 63) - 1), mf.byte_order, imacho::file_header_size(mf))
    {
        let mutable i = 0 as uint32
        while i < mf.file_header.ncmd {
            let (cmd, err) = reader.next()
            if err != nil {
                break
            }
            if cmd.cmd == imacho::LC_UUID {
                return (reader.offset() + 8, (cmd.len - 8) as int64, true)
            }
            i += 1
        }
    }
    return (0, 0, false)
}
