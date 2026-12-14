// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/archive/zip/zip64_test.go
module zip

import bytes
import encoding.binary
import errors
import fmt
import io
import path.filepath
import slices
import strings
import testing

// test_zip64_writer_cd_goldens checks that the archive/zip Writer emits a Central
// Directory that matches the Zip64 conventions used by Info-ZIP, libarchive,
// and the pre-CL archive/zip writer (go126-*), for archives at or above 4 GiB,
// except where we intentionally diverged.
// For each golden in testdata/zip64/*.zsparse (see `SparseFile` for the
// committed format), the test:
// 1. Parses the golden's CD into a producer-independent snapshot — which
// fields hold 0xFFFFFFFF placeholders, which Zip64 extra sub-fields are
// present and in what order, and the EOCD/EOCD64 values.
// 2. Verifies the production `new_reader` parses the same archive.
// 3. Replays the same entries through a fresh `Writer` into a `SparseBuffer`
// and parses our own CD.
// 4. Verifies the production `new_reader` parses our reproduced archive too.
// 5. Compares the two snapshots field-by-field, ignoring producer-specific
// details (creator version, external attrs, non-Zip64 extras, absolute
// byte offsets that depend on LFH/data-descriptor layout).
export function test_zip64_writer_cd_goldens(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode; each golden replays a multi-GiB write")
    }
    let (matches, err) = filepath::glob("testdata/zip64/*.zsparse")
    if err != nil {
        t.common.fatal(err)
    }
    if matches.length() == 0 {
        t.common.fatal("missing Zip64 goldens in testdata/zip64")
    }
    // Tail materialized for parseCD. Goldens have ≤ 2 entries; their CD
    // plus EOCD records fits in well under 1 MiB.
    const TAIL_KEEP = 1 << 20
    let expected_diff = {
        "infozip-store-4g-minus-1": true,
        "infozip-offset-eq-4g": true,
        "libarchive-deflate-zeros-5g": true,
        "libarchive-store-just-under-4g": true,
        "go126-store-5g": true,
        "go126-deflate-zeros-5g": true,
        "go126-store-4g-minus-1": true,
        "go126-store-4g-minus-2": true,
        "go126-store-exact-4g": true,
        "go126-offset-past-4g": true,
        "go126-offset-eq-4g": true,
        "go126-store-just-under-4g": false,
    }
    for path in matches {
        let name = strings::trim_suffix(filepath::base(path), ".zsparse")
        t.run(name, function(mutable t: &testing::T) {
            t.parallel()
            let (mutable golden_sf, mutable err) = read_sparse_file(path)
            if err != nil {
                t.common.fatalf("read golden: %v", err)
            }
            let (golden_data, golden_base) = golden_sf.materialize_tail(TAIL_KEEP)
            let mutable golden: &CdSnapshot = nil
            (golden, err) = parse_cd(golden_data, golden_base)
            if err != nil {
                t.common.fatalf("parse golden CD: %v", err)
            }
            check_reader_matches_snapshot(t, "golden", golden_sf, golden)
            let mutable ours_sf = reproduce_cd(t, golden)
            let (ours_data, ours_base) = ours_sf.materialize_tail(TAIL_KEEP)
            let mutable got: &CdSnapshot = nil
            (got, err) = parse_cd(ours_data, ours_base)
            if err != nil {
                t.common.fatalf("parse reproduced CD: %v\nbytes:\n%s", err, hex_dump(ours_data))
            }
            check_reader_matches_snapshot(t, "reproduced", ours_sf, got)
            if expected_diff[name] {
                let mutable cap = CaptureReporter {}
                compare_cd_snapshots(&cap, golden, got)
                if not cap.failed {
                    t.common.errorf("expected this golden to fail equivalence, but it passed")
                } else {
                    t.common.logf("expected mismatch:\n%s", indent(cap.msg.string(), "  "))
                }
                return
            }
            compare_cd_snapshots(t, golden, got)
        })
    }
}

// ErrReporter is the subset of `testing::TB` that `compare_cd_snapshots` uses.
// The captureReporter implementation lets the test capture mismatches for
// expected-failure cases instead of propagating them to the outer t.
interface ErrReporter {
    function errorf(format: string, args: [any]...)
    function helper()
}

struct CaptureReporter {
    failed: boolean,
    msg: strings::Builder,
}

export function (mutable c: &CaptureReporter).errorf(format: string, args: [any]...) {
    c.failed = true
    fmt::fprintf(&c.msg, format + "\n", args...)
}

export function (c: &CaptureReporter).helper() {
}

// check_reader_matches_snapshot opens the archive backed by the sparseFile
// using the production `new_reader` and asserts that the entry list it
// returns matches the `CdSnapshot` (entry count, names, resolved 64-bit
// sizes).
function check_reader_matches_snapshot(mutable t: &testing::T, label: string, f: &SparseFile, mutable snap: &CdSnapshot) {
    t.common.helper()
    let (zr, err) = new_reader(f, f.size)
    if err != nil {
        t.common.fatalf("%s: NewReader: %v", label, err)
    }
    {
        let g = zr.file.length()
        let w = snap.entries.length()
        if g != w {
            t.common.errorf("%s: NewReader returned %d files, parseCD found %d", label, g, w)
            return
        }
    }
    for (i, f) in zr.file {
        let want = &snap.entries[i]
        if f.file_header.name != want.name {
            t.common.errorf("%s entry %d: Name = %q, want %q", label, i, f.file_header.name, want.name)
        }
        if f.file_header.uncompressed_size64 != want.u_size64 {
            t.common.errorf("%s entry %d %q: UncompressedSize64 = %d, want %d", label, i, want.name, f.file_header.uncompressed_size64, want.u_size64)
        }
        if f.file_header.compressed_size64 != want.c_size64 {
            t.common.errorf("%s entry %d %q: CompressedSize64 = %d, want %d", label, i, want.name, f.file_header.compressed_size64, want.c_size64)
        }
    }
}

// indent prefixes every line of s with prefix.
function indent(s: string, prefix: string) -> string {
    if s == "" {
        return s
    }
    let mutable lines = strings::split(strings::trim_right(s, "\n"), "\n")
    for (i, l) in lines {
        lines[i] = prefix + l
    }
    return strings::join(lines, "\n") + "\n"
}

// reproduce_cd writes a zip archive with the same logical entries as golden
// into a `SparseBuffer` (which drops all-zero chunks, so pushing multi-GiB
// streams of zeros through the writer is essentially free) and returns the
// resulting `SparseFile`.
// For entries where compressed == uncompressed (Store, or other 1:1 cases)
// we drive the Writer through `Writer.create_header` so that the data
// descriptor, offset accounting, and Close-time CD emission all exercise
// the production streaming path. The CRC32 hasher is replaced with
// `FakeHash32` to avoid hashing many GiB of zeros.
// For entries where compressed ≪ uncompressed (Method=Deflate over zeros),
// actually deflating multi-GiB streams at test time is prohibitively slow,
// so we fall back to `Writer.create_raw` and declare the sizes directly.
// The Central Directory output is identical either way.
function reproduce_cd(mutable t: &testing::T, golden: &CdSnapshot) -> &SparseFile {
    t.common.helper()
    let mutable sb = &SparseBuffer {}
    let mutable w = new_writer(sb)
    for (i, e) in golden.entries {
        if e.c_size64 == e.u_size64 {
            let fh = &FileHeader { name: e.name, method: e.method }
            let (fw, err) = w.create_header(fh)
            if err != nil {
                t.common.fatalf("CreateHeader[%d %q]: %v", i, e.name, err)
            }
            (assert_as<&FileWriter>(fw)).crc32 = FakeHash32 {}
            {
                let (_, err) = io::copy_n(fw, Zeros {}, e.u_size64 as int64)
                if err != nil {
                    t.common.fatalf("CopyN[%d %q]: %v", i, e.name, err)
                }
            }
            continue
        }
        let fh = &FileHeader { name: e.name, method: e.method, compressed_size64: e.c_size64, uncompressed_size64: e.u_size64 }
        let (fw, err) = w.create_raw(fh)
        if err != nil {
            t.common.fatalf("CreateRaw[%d %q]: %v", i, e.name, err)
        }
        {
            let (_, err) = io::copy_n(fw, Zeros {}, e.c_size64 as int64)
            if err != nil {
                t.common.fatalf("CopyN[%d %q]: %v", i, e.name, err)
            }
        }
    }
    {
        let err = w.close()
        if err != nil {
            t.common.fatalf("Close: %v", err)
        }
    }
    return &sb.f
}

// compare_cd_snapshots asserts that got matches want on Zip64-relevant fields.
// Per-entry size fields (RawCSize, RawUSize, CSize64, USize64) are compared
// exactly — we feed them in from the golden when reproducing, so the writer
// has no excuse to disagree. Per-entry RawOffset and the EOCD records/size/
// offset fields are compared only as placeholder-or-not: their absolute
// values depend on producer-specific LFH layout (Info-ZIP packs sizes into
// the LFH; archive/zip's streaming path uses a data descriptor; libarchive
// adds UT extras) and that's not what this test is pinning down.
function compare_cd_snapshots(t: ErrReporter, mutable want: &CdSnapshot, mutable got: &CdSnapshot) {
    t.helper()
    {
        let g = got.entries.length()
        let w = want.entries.length()
        if g != w {
            t.errorf("entry count = %d, want %d", g, w)
            return
        }
    }
    for i in 0..<want.entries.length() {
        let we = &want.entries[i]
        let ge = &got.entries[i]
        if we.raw_c_size != ge.raw_c_size {
            t.errorf("entry %d %q: RawCSize = %#08x, want %#08x", i, we.name, ge.raw_c_size, we.raw_c_size)
        }
        if we.raw_u_size != ge.raw_u_size {
            t.errorf("entry %d %q: RawUSize = %#08x, want %#08x", i, we.name, ge.raw_u_size, we.raw_u_size)
        }
        if we.c_size64 != ge.c_size64 {
            t.errorf("entry %d %q: CSize64 = %d, want %d", i, we.name, ge.c_size64, we.c_size64)
        }
        if we.u_size64 != ge.u_size64 {
            t.errorf("entry %d %q: USize64 = %d, want %d", i, we.name, ge.u_size64, we.u_size64)
        }
        if is_placeholder32(we.raw_offset) != is_placeholder32(ge.raw_offset) {
            t.errorf("entry %d %q: RawOffset placeholder = %#08x, want %#08x", i, we.name, ge.raw_offset, we.raw_offset)
        }
        if not slices::equal(we.z64_extra_fields, ge.z64_extra_fields) {
            t.errorf("entry %d %q: Zip64 sub-field order = %v, want %v", i, we.name, ge.z64_extra_fields, we.z64_extra_fields)
        }
        if we.z64_extra_fields.length() > 0 and ge.reader_version < ZIP_VERSION45 {
            t.errorf("entry %d %q: ReaderVersion = %d, want ≥ %d (Zip64 extra present)", i, we.name, ge.reader_version, ZIP_VERSION45)
        }
    }
    if is_placeholder16(want.eocd.records) != is_placeholder16(got.eocd.records) {
        t.errorf("EOCD records placeholder = %#x, want %#x", got.eocd.records, want.eocd.records)
    }
    if is_placeholder32(want.eocd.size) != is_placeholder32(got.eocd.size) {
        t.errorf("EOCD size placeholder = %#x, want %#x", got.eocd.size, want.eocd.size)
    }
    if is_placeholder32(want.eocd.offset) != is_placeholder32(got.eocd.offset) {
        t.errorf("EOCD offset placeholder = %#x, want %#x", got.eocd.offset, want.eocd.offset)
    }
    if got.has_eocd64 != want.has_eocd64 {
        t.errorf("EOCD64 present = %v, want %v", got.has_eocd64, want.has_eocd64)
    }
    if want.has_eocd64 and got.has_eocd64 {
        if got.eocd64.records != want.eocd64.records {
            t.errorf("EOCD64 records = %d, want %d", got.eocd64.records, want.eocd64.records)
        }
    }
}

function is_placeholder32(v: uint32) -> boolean {
    return v == UINT32MAX
}

function is_placeholder16(v: uint16) -> boolean {
    return v == UINT16MAX
}

// Zip64SubID identifies one of the three sub-fields that may appear in a
// Zip64 extended-information extra field, in the spec-defined order.
type Zip64SubID = integer

const Z64_U_SIZE: Zip64SubID = 1

const Z64_C_SIZE: Zip64SubID = 2

const Z64_OFFSET: Zip64SubID = 3

export function (s: Zip64SubID).string() -> string {
    when s is {
        Z64_U_SIZE => {
            return "usize"
        }
        Z64_C_SIZE => {
            return "csize"
        }
        Z64_OFFSET => {
            return "offset"
        }
    }
    return fmt::sprintf("zip64SubID(%d)", s as integer)
}

struct CdEntry {
    export name: string,
    export method: uint16,
    export reader_version: uint16,
    export raw_c_size: uint32,
    export raw_u_size: uint32,
    export raw_offset: uint32,
    export c_size64: uint64,
    export u_size64: uint64,
    export offset64: uint64,
    export z64_extra_fields: [Zip64SubID],
}

struct EocdRec {
    export records: uint16,
    export size: uint32,
    export offset: uint32,
}

struct Eocd64Rec {
    export records: uint64,
    export size: uint64,
    export offset: uint64,
}

struct CdSnapshot {
    export entries: [CdEntry],
    export eocd: EocdRec,
    export has_eocd64: boolean,
    export eocd64: Eocd64Rec,
}

let le = binary::little_endian

// parse_cd parses the Central Directory and EOCD records of a zip archive
// from its raw bytes. data must be the tail of the archive, with baseOffset
// indicating where data[0] sits in the original archive (0 for whole-archive
// input).
function parse_cd(data: [byte], base_offset: uint64) -> (&CdSnapshot, Error) {
    let (sig_off, err) = find_eocd(data)
    if err != nil {
        return (nil, err)
    }
    let mutable snap = &CdSnapshot {}
    snap.eocd.records = le.uint16(data[sig_off + 10..])
    snap.eocd.size = le.uint32(data[sig_off + 12..])
    snap.eocd.offset = le.uint32(data[sig_off + 16..])
    let mutable dir_offset = snap.eocd.offset as uint64
    let mutable n_records = snap.eocd.records as uint64
    let to_data = function(abs_off: uint64) -> (uint64, boolean) {
        if abs_off < base_offset {
            return (0, false)
        }
        return (abs_off - base_offset, true)
    }
    if sig_off >= DIRECTORY64_LOC_LEN {
        let loc_off = sig_off - DIRECTORY64_LOC_LEN
        if le.uint32(data[loc_off..]) == DIRECTORY64_LOC_SIGNATURE {
            let eocd64_off = le.uint64(data[loc_off + 8..])
            let (eocd64_data_off, ok) = to_data(eocd64_off)
            if not ok {
                return (nil, fmt::errorf("zip: EOCD64 at %#x before captured tail (base %#x)", eocd64_off, base_offset))
            }
            if eocd64_data_off + DIRECTORY64_END_LEN > data.length() as uint64 {
                return (nil, errors::new("zip: EOCD64 offset out of range"))
            }
            if le.uint32(data[eocd64_data_off..]) != DIRECTORY64_END_SIGNATURE {
                return (nil, errors::new("zip: EOCD64 signature mismatch"))
            }
            snap.has_eocd64 = true
            snap.eocd64.records = le.uint64(data[eocd64_data_off + 32..])
            snap.eocd64.size = le.uint64(data[eocd64_data_off + 40..])
            snap.eocd64.offset = le.uint64(data[eocd64_data_off + 48..])
            dir_offset = snap.eocd64.offset
            n_records = snap.eocd64.records
        }
    }
    let (mutable off, ok) = to_data(dir_offset)
    if not ok {
        return (nil, fmt::errorf("zip: CD at %#x before captured tail (base %#x)", dir_offset, base_offset))
    }
    {
        let mutable i = 0 as uint64
        while i < n_records {
            if off + DIRECTORY_HEADER_LEN > data.length() as uint64 {
                return (nil, fmt::errorf("zip: CD entry %d out of range", i))
            }
            let rec = data[off..]
            if le.uint32(rec) != DIRECTORY_HEADER_SIGNATURE {
                return (nil, fmt::errorf("zip: bad CD signature at offset %d", off))
            }
            let mutable e = CdEntry {}
            e.reader_version = le.uint16(rec[6..])
            e.method = le.uint16(rec[10..])
            e.raw_c_size = le.uint32(rec[20..])
            e.raw_u_size = le.uint32(rec[24..])
            let name_len = le.uint16(rec[28..]) as uint64
            let extra_len = le.uint16(rec[30..]) as uint64
            let comm_len = le.uint16(rec[32..]) as uint64
            e.raw_offset = le.uint32(rec[42..])
            let rec_len = (DIRECTORY_HEADER_LEN as uint64) + name_len + extra_len + comm_len
            if off + rec_len > data.length() as uint64 {
                return (nil, fmt::errorf("zip: CD entry %d truncated", i))
            }
            let name_off = off + DIRECTORY_HEADER_LEN
            let extra_off = name_off + name_len
            e.name = data[name_off..<extra_off] as string
            let mutable extra = data[extra_off..<extra_off + extra_len]
            e.c_size64 = e.raw_c_size as uint64
            e.u_size64 = e.raw_u_size as uint64
            e.offset64 = e.raw_offset as uint64
            while extra.length() >= 4 {
                let tag = le.uint16(extra)
                let size = le.uint16(extra[2..]) as uint64
                if 4 + size > extra.length() as uint64 {
                    break
                }
                let mutable field = extra[4..<4 + size]
                extra = extra[4 + size..]
                if tag != ZIP64_EXTRA_ID {
                    continue
                }
                if e.raw_u_size == UINT32MAX and field.length() >= 8 {
                    e.u_size64 = le.uint64(field)
                    e.z64_extra_fields = e.z64_extra_fields.appending(Z64_U_SIZE)
                    field = field[8..]
                }
                if e.raw_c_size == UINT32MAX and field.length() >= 8 {
                    e.c_size64 = le.uint64(field)
                    e.z64_extra_fields = e.z64_extra_fields.appending(Z64_C_SIZE)
                    field = field[8..]
                }
                if e.raw_offset == UINT32MAX and field.length() >= 8 {
                    e.offset64 = le.uint64(field)
                    e.z64_extra_fields = e.z64_extra_fields.appending(Z64_OFFSET)
                    field = field[8..]
                }
            }
            snap.entries = snap.entries.appending(e)
            off += rec_len
            i += 1
        }
    }
    return (snap, nil)
}

// find_eocd locates the EOCD record by scanning back from the end of data,
// matching both the signature and the trailing comment-length field.
function find_eocd(data: [byte]) -> (uint64, Error) {
    if data.length() < DIRECTORY_END_LEN {
        return (0, errors::new("zip: too short for EOCD"))
    }
    let max_comment = UINT16MAX
    let mutable lo = data.length() - DIRECTORY_END_LEN
    let hi = lo
    if hi > max_comment {
        lo = hi - max_comment
    } else {
        lo = 0
    }
    {
        let mutable i = hi
        while i >= lo {
            if le.uint32(data[i..]) != DIRECTORY_END_SIGNATURE {
                i -= 1
                continue
            }
            let cl = le.uint16(data[i + 20..]) as integer
            if i + DIRECTORY_END_LEN + cl == data.length() {
                return (i as uint64, nil)
            }
            i -= 1
        }
    }
    return (0, errors::new("zip: EOCD not found"))
}

// hex_dump returns a short hex dump of data for failure messages.
function hex_dump(mutable data: [byte]) -> string {
    if data.length() > 4096 {
        data = data[data.length() - 4096..]
    }
    let mutable b = strings::Builder {}
    {
        let mutable i = 0
        while i < data.length() {
            let end = min(i + 16, data.length())
            fmt::fprintf(&b, "%04x  % x\n", i, data[i..<end])
            i += 16
        }
    }
    return b.string()
}

// test_zip64_lfh_both_placeholders covers the `Writer.create_raw` + no-data-
// descriptor path where the entry's uncompressed or compressed size exceeds
// 4 GiB. The Local File Header carries a Zip64 extra with both 8-byte
// USize64 and CSize64 sub-fields (matching Info-ZIP), so per APPNOTE 4.5.3
// both 32-bit size fields in the LFH must be the 0xFFFFFFFF placeholder —
// even if only one of the sizes actually overflows.
export function test_zip64_lfh_both_placeholders(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let mutable w = new_writer(&buf)
    let fh = &FileHeader { name: "x", method: DEFLATE, compressed_size64: 1024, uncompressed_size64: 5 << 30 }
    let (fw, err) = w.create_raw(fh)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (_, err) = io::copy_n(fw, Zeros {}, fh.compressed_size64 as int64)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = w.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let b = buf.bytes()
    {
        let got = le.uint32(b[14..<18])
        if got != fh.crc32 {
            t.common.errorf("LFH CRC32 = %#x, want %#x", got, fh.crc32)
        }
    }
    {
        let got = le.uint32(b[18..<22])
        if got != UINT32MAX {
            t.common.errorf("LFH CompressedSize = %#x, want %#x (placeholder)", got, UINT32MAX as uint32)
        }
    }
    {
        let got = le.uint32(b[22..<26])
        if got != UINT32MAX {
            t.common.errorf("LFH UncompressedSize = %#x, want %#x (placeholder)", got, UINT32MAX as uint32)
        }
    }
    let name_len = le.uint16(b[26..<28]) as uint64
    let extra_len = le.uint16(b[28..<30]) as uint64
    {
        let want = 20 as uint64
        if extra_len != want {
            t.common.fatalf("LFH extra length = %d, want %d", extra_len, want)
        }
    }
    let extra = b[30 + name_len..<30 + name_len + extra_len]
    {
        let tag = le.uint16(extra[..<2])
        if tag != ZIP64_EXTRA_ID {
            t.common.errorf("Zip64 extra tag = %#x, want %#x", tag, ZIP64_EXTRA_ID)
        }
    }
    {
        let data_len = le.uint16(extra[2..<4])
        if data_len != 16 {
            t.common.errorf("Zip64 extra data length = %d, want 16", data_len)
        }
    }
    {
        let got = le.uint64(extra[4..<12])
        if got != fh.uncompressed_size64 {
            t.common.errorf("Zip64 USize64 = %d, want %d", got, fh.uncompressed_size64)
        }
    }
    {
        let got = le.uint64(extra[12..<20])
        if got != fh.compressed_size64 {
            t.common.errorf("Zip64 CSize64 = %d, want %d", got, fh.compressed_size64)
        }
    }
}
