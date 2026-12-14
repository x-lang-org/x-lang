// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/pkgbits/encoder.go
module pkgbits

import bytes
import crypto.sha256
import encoding.binary
import go.constant
import io
import math.big
import runtime
import strings

// A PkgEncoder provides methods for encoding a package's Unified IR
//export data.
export struct PkgEncoder {
    version: Version,
    elems: [[string]; NUM_RELOCS],
    strings_idx: {string: RelElemIdx},
    sync_frames: integer,
}

// PkgEncoder.sync_markers reports whether pw uses sync markers.
export function (pw: &PkgEncoder).sync_markers() -> boolean {
    return pw.sync_frames >= 0
}

// new_pkg_encoder returns an initialized PkgEncoder.
// syncFrames is the number of caller frames that should be serialized
// at Sync points. Serializing additional frames results in larger
//export data files, but can help diagnosing desync errors in
// higher-level Unified IR reader/writer code. If syncFrames is
// negative, then sync markers are omitted entirely.
export function new_pkg_encoder(version: Version, sync_frames: integer) -> PkgEncoder {
    return PkgEncoder { version: version, strings_idx: ({string: RelElemIdx})::new(), sync_frames: sync_frames }
}

// PkgEncoder.dump_to writes the package's encoded data to out0 and returns the
// package fingerprint.
export function (mutable pw: &PkgEncoder).dump_to(out0: io::Writer) -> [byte; 8] {
    let fingerprint: [byte; 8] = ([byte; 8])::zero()
    let h = sha256::new()
    let out = io::multi_writer(out0, h)
    let write_uint32 = function(x: uint32) {
        assert(binary::write(out, binary::little_endian, x) == nil)
    }
    write_uint32(pw.version as uint32)
    if pw.version.has(FLAGS) {
        let mutable flags: uint32 = 0
        if pw.sync_markers() {
            flags |= FLAG_SYNC_MARKERS
        }
        write_uint32(flags)
    }
    let mutable sum: uint32 = 0
    for elems in &pw.elems {
        sum += elems.length() as uint32
        write_uint32(sum)
    }
    sum = 0
    for elems in &pw.elems {
        for elem in elems {
            sum += elem.length() as uint32
            write_uint32(sum)
        }
    }
    for elems in &pw.elems {
        for elem in elems {
            let (_, err) = io::write_string(out, elem)
            assert(err == nil)
        }
    }
    fingerprint[..].copy_from(h.sum(nil))
    let (_, err) = out0.write(fingerprint[..])
    assert(err == nil)
    return fingerprint
}

// PkgEncoder.string_idx adds a string value to the strings section, if not
// already present, and returns its index.
export function (mutable pw: &PkgEncoder).string_idx(s: string) -> RelElemIdx {
    {
        let (idx, ok) = pw.strings_idx[s]
        if ok {
            assert(pw.elems[SECTION_STRING][idx] == s)
            return idx
        }
    }
    let idx = pw.elems[SECTION_STRING].length() as RelElemIdx
    pw.elems[SECTION_STRING] = pw.elems[SECTION_STRING].appending(s)
    pw.strings_idx[s] = idx
    return idx
}

// PkgEncoder.new_encoder returns an Encoder for a new element within the given
// section, and encodes the given SyncMarker as the start of the
// element bitstream.
export function (mutable pw: &PkgEncoder).new_encoder(k: SectionKind, marker: SyncMarker) -> &Encoder {
    let mutable e = pw.new_encoder_raw(k)
    e.sync(marker)
    return e
}

// PkgEncoder.new_encoder_raw returns an Encoder for a new element within the given
// section.
// Most callers should use NewEncoder instead.
export function (mutable pw: &PkgEncoder).new_encoder_raw(k: SectionKind) -> &Encoder {
    let idx = pw.elems[k].length() as RelElemIdx
    pw.elems[k] = pw.elems[k].appending("")
    return &Encoder { p: pw, k: k, idx: idx }
}

// An Encoder provides methods for encoding an individual element's
// bitstream data.
export struct Encoder {
    p: &PkgEncoder,
    export relocs: [RefTableEntry],
    export reloc_map: {RefTableEntry: uint32},
    export data: bytes::Buffer,
    encoding_reloc_header: boolean,
    k: SectionKind,
    export idx: RelElemIdx,
}

// Encoder.flush finalizes the element's bitstream and returns its `RelElemIdx`.
export function (mutable w: &Encoder).flush() -> RelElemIdx {
    let mutable sb = strings::Builder {}
    let mutable tmp = bytes::Buffer {}
    io::copy(&tmp, &w.data)
    if w.encoding_reloc_header {
        panic("encodingRelocHeader already true; recursive flush?")
    }
    w.encoding_reloc_header = true
    w.sync(SYNC_RELOCS)
    w.len(w.relocs.length())
    for r_ent in w.relocs {
        w.sync(SYNC_RELOC)
        w.len(r_ent.kind as integer)
        w.len(r_ent.idx as integer)
    }
    io::copy(&sb, &w.data)
    io::copy(&sb, &tmp)
    w.p.elems[w.k][w.idx] = sb.string()
    return w.idx
}

function (w: &Encoder).check_err(err: Error) {
    if err != nil {
        panicf("unexpected encoding error: %v", err)
    }
}

function (mutable w: &Encoder).raw_uvarint(x: uint64) {
    let buf: [byte; binary::MAX_VARINT_LEN64] = ([byte; 10])::zero()
    let n = binary::put_uvarint(buf[..], x)
    let (_, err) = w.data.write(buf[..<n])
    w.check_err(err)
}

function (mutable w: &Encoder).raw_varint(x: int64) {
    let mutable ux = (x as uint64) << 1
    if x < 0 {
        ux = ~ux
    }
    w.raw_uvarint(ux)
}

function (mutable w: &Encoder).raw_reloc(k: SectionKind, idx: RelElemIdx) -> integer {
    let e = RefTableEntry { kind: k, idx: idx }
    if w.reloc_map != nil {
        {
            let (i, ok) = w.reloc_map[e]
            if ok {
                return i as integer
            }
        }
    } else {
        w.reloc_map = ({RefTableEntry: uint32})::new()
    }
    let i = w.relocs.length()
    w.reloc_map[e] = i as uint32
    w.relocs = w.relocs.appending(e)
    return i
}

export function (mutable w: &Encoder).sync(m: SyncMarker) {
    if not w.p.sync_markers() {
        return
    }
    let mutable frames: [string] = nil
    if not w.encoding_reloc_header and w.p.sync_frames > 0 {
        let pcs = ([uintptr])::with_length(w.p.sync_frames)
        let n = runtime::callers(2, pcs)
        frames = fmt_frames(pcs[..<n]...)
    }
    w.raw_uvarint(m as uint64)
    w.raw_uvarint(frames.length() as uint64)
    for frame in frames {
        w.raw_uvarint(w.raw_reloc(SECTION_STRING, w.p.string_idx(frame)) as uint64)
    }
}

// Encoder.bool encodes and writes a bool value into the element bitstream,
// and then returns the bool value.
// For simple, 2-alternative encodings, the idiomatic way to call Bool
// is something like:
// if w.Bool(x != 0) {
// // alternative #1
// } else {
// // alternative #2
// }
// For multi-alternative encodings, use Code instead.
export function (mutable w: &Encoder).bool(b: boolean) -> boolean {
    w.sync(SYNC_BOOL)
    let mutable x: byte = 0
    if b {
        x = 1
    }
    let err = w.data.write_byte(x)
    w.check_err(err)
    return b
}

// Encoder.int64 encodes and writes an int64 value into the element bitstream.
export function (mutable w: &Encoder).int64(x: int64) {
    w.sync(SYNC_INT64)
    w.raw_varint(x)
}

// Encoder.uint64 encodes and writes a uint64 value into the element bitstream.
export function (mutable w: &Encoder).uint64(x: uint64) {
    w.sync(SYNC_UINT64)
    w.raw_uvarint(x)
}

// Encoder.len encodes and writes a non-negative int value into the element bitstream.
export function (mutable w: &Encoder).len(x: integer) {
    assert(x >= 0)
    w.uint64(x as uint64)
}

// Encoder.int encodes and writes an int value into the element bitstream.
export function (mutable w: &Encoder).int(x: integer) {
    w.int64(x as int64)
}

// Encoder.uint encodes and writes a uint value into the element bitstream.
export function (mutable w: &Encoder).uint(x: uint) {
    w.uint64(x as uint64)
}

// Encoder.reloc encodes and writes a relocation for the given (section,
// index) pair into the element bitstream.
// Note: Only the index is formally written into the element
// bitstream, so bitstream decoders must know from context which
// section an encoded relocation refers to.
export function (mutable w: &Encoder).reloc(k: SectionKind, idx: RelElemIdx) {
    w.sync(SYNC_USE_RELOC)
    w.len(w.raw_reloc(k, idx))
}

// Encoder.code encodes and writes a Code value into the element bitstream.
export function (mutable w: &Encoder).code(c: Code) {
    w.sync(c.marker())
    w.len(c.value())
}

// Encoder.string encodes and writes a string value into the element
// bitstream.
// Internally, strings are deduplicated by adding them to the strings
// section (if not already present), and then writing a relocation
// into the element bitstream.
export function (mutable w: &Encoder).string(s: string) {
    w.string_ref(w.p.string_idx(s))
}

// Encoder.string_ref writes a reference to the given index, which must be a
// previously encoded string value.
export function (mutable w: &Encoder).string_ref(idx: RelElemIdx) {
    w.sync(SYNC_STRING)
    w.reloc(SECTION_STRING, idx)
}

// Encoder.strings encodes and writes a variable-length slice of strings into
// the element bitstream.
export function (mutable w: &Encoder).strings(ss: [string]) {
    w.len(ss.length())
    for s in ss {
        w.string(s)
    }
}

// Encoder.value encodes and writes a constant.Value into the element
// bitstream.
export function (mutable w: &Encoder).value(val: constant::Value) {
    w.sync(SYNC_VALUE)
    if w.bool(val.kind() == constant::COMPLEX) {
        w.scalar(constant::real(val))
        w.scalar(constant::imag(val))
    } else {
        w.scalar(val)
    }
}

function (mutable w: &Encoder).scalar(val: constant::Value) {
    when constant::val(val) is {
        _ => {
            panicf("unhandled %v (%v)", val, val.kind())
        }
        boolean as v => {
            w.code(VAL_BOOL)
            w.bool(v)
        }
        string as v => {
            w.code(VAL_STRING)
            w.string(v)
        }
        int64 as v => {
            w.code(VAL_INT64)
            w.int64(v)
        }
        &big::Int as v => {
            w.code(VAL_BIG_INT)
            w.big_int(v)
        }
        &big::Rat as v => {
            w.code(VAL_BIG_RAT)
            w.big_int(v.num())
            w.big_int(v.denom())
        }
        &big::FloatValue as v => {
            w.code(VAL_BIG_FLOAT)
            w.big_float(v)
        }
    }
}

function (mutable w: &Encoder).big_int(mutable v: &big::Int) {
    let b = v.bytes()
    w.string(b as string)
    w.bool(v.sign() < 0)
}

function (mutable w: &Encoder).big_float(mutable v: &big::FloatValue) {
    let b = v.append(nil, 'p', -1)
    w.string(b as string)
}

// Encoder.version reports the version of the bitstream.
export function (w: &Encoder).version() -> Version {
    return w.p.version
}
