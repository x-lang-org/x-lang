// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/unicode/norm/composition.go
module norm

import unicode.utf8

const MAX_NON_STARTERS = 30

// The maximum number of characters needed for a buffer is
// maxNonStarters + 1 for the starter + 1 for the GCJ
const MAX_BUFFER_SIZE = MAX_NON_STARTERS + 2

const MAX_NFC_EXPANSION = 3

const MAX_NFKC_EXPANSION = 18

const MAX_BYTE_BUFFER_SIZE = utf8::UTF_MAX * MAX_BUFFER_SIZE

// SsState is used for reporting the segment state after inserting a character.
// It is returned by streamSafe.next.
type SsState = integer

// Indicates a character was successfully added to the segment.
const SS_SUCCESS: SsState = 0

// Indicates a character starts a new segment and should not be added.
const SS_STARTER: SsState = 1

// Indicates a character caused a segment overflow and a CGJ should be inserted.
const SS_OVERFLOW: SsState = 2

// StreamSafe implements the policy of when a CGJ should be inserted.
type StreamSafe = uint8

// StreamSafe.first inserts the first character of a segment. It is a faster version of next if
// it is known p represents the first character in a segment.
function (mutable ss: &StreamSafe).first(p: Properties) {
    *ss = p.n_trailing_non_starters() as StreamSafe
}

// insert returns a ssState value to indicate whether a character represented by p
// can be inserted.
function (mutable ss: &StreamSafe).next(p: Properties) -> SsState {
    if *ss > MAX_NON_STARTERS {
        panic("streamSafe was not reset")
    }
    let n = p.n_leading_non_starters()
    {
        *ss += n as StreamSafe
        if *ss > MAX_NON_STARTERS {
            *ss = 0
            return SS_OVERFLOW
        }
    }
    if n == 0 {
        *ss = p.n_trailing_non_starters() as StreamSafe
        return SS_STARTER
    }
    return SS_SUCCESS
}

// StreamSafe.backwards is used for checking for overflow and segment starts
// when traversing a string backwards. Users do not need to call first
// for the first character. The state of the streamSafe retains the count of
// the non-starters loaded.
function (mutable ss: &StreamSafe).backwards(p: Properties) -> SsState {
    if *ss > MAX_NON_STARTERS {
        panic("streamSafe was not reset")
    }
    let c = *ss + (p.n_trailing_non_starters() as StreamSafe)
    if c > MAX_NON_STARTERS {
        return SS_OVERFLOW
    }
    *ss = c
    if p.n_leading_non_starters() == 0 {
        return SS_STARTER
    }
    return SS_SUCCESS
}

function (ss: StreamSafe).is_max() -> boolean {
    return ss == MAX_NON_STARTERS
}

// GRAPHEME_JOINER is inserted after maxNonStarters non-starter characters.
export const GRAPHEME_JOINER = "\u034F"

// ReorderBuffer is used to normalize a single segment.  Characters inserted with
// insert are decomposed and reordered based on CCC. The compose method can
// be used to recombine characters.  Note that the byte buffer does not hold
// the UTF-8 characters in order.  Only the character array is maintained in sorted
// order. flush writes the resulting segment to a byte array.
struct ReorderBuffer {
    rune: [Properties; MAX_BUFFER_SIZE],
    byte: [byte; MAX_BYTE_BUFFER_SIZE],
    nbyte: uint8,
    ss: StreamSafe,
    nrune: integer,
    f: FormInfo,
    src: Input,
    nsrc: integer,
    tmp_bytes: Input,
    out: [byte],
    flush_f: (&ReorderBuffer) -> boolean,
}

function (mutable rb: &ReorderBuffer).init(f: Form, src: [byte]) {
    rb.f = *form_table[f]
    rb.src.set_bytes(src)
    rb.nsrc = src.length()
    rb.ss = 0
}

function (mutable rb: &ReorderBuffer).init_string(f: Form, src: string) {
    rb.f = *form_table[f]
    rb.src.set_string(src)
    rb.nsrc = src.length()
    rb.ss = 0
}

function (mutable rb: &ReorderBuffer).set_flusher(out: [byte], f: (&ReorderBuffer) -> boolean) {
    rb.out = out
    rb.flush_f = f
}

// ReorderBuffer.reset discards all characters from the buffer.
function (mutable rb: &ReorderBuffer).reset() {
    rb.nrune = 0
    rb.nbyte = 0
}

function (mutable rb: &ReorderBuffer).do_flush() -> boolean {
    if rb.f.composing {
        rb.compose()
    }
    let res = rb.flush_f(rb)
    rb.reset()
    return res
}

// append_flush appends the normalized segment to rb.out.
function append_flush(mutable rb: &ReorderBuffer) -> boolean {
    {
        let mutable i = 0
        while i < rb.nrune {
            let start = rb.rune[i].pos
            let end = start + rb.rune[i].size_field
            rb.out = rb.out.extend(rb.byte[start..<end])
            i += 1
        }
    }
    return true
}

// ReorderBuffer.flush appends the normalized segment to out and resets rb.
function (mutable rb: &ReorderBuffer).flush(mutable out: [byte]) -> [byte] {
    {
        let mutable i = 0
        while i < rb.nrune {
            let start = rb.rune[i].pos
            let end = start + rb.rune[i].size_field
            out = out.extend(rb.byte[start..<end])
            i += 1
        }
    }
    rb.reset()
    return out
}

// ReorderBuffer.flush_copy copies the normalized segment to buf and resets rb.
// It returns the number of bytes written to buf.
function (mutable rb: &ReorderBuffer).flush_copy(buf: [byte]) -> integer {
    let mutable p = 0
    {
        let mutable i = 0
        while i < rb.nrune {
            let runep = rb.rune[i]
            p += buf[p..].copy_from(rb.byte[runep.pos..<runep.pos + runep.size_field])
            i += 1
        }
    }
    rb.reset()
    return p
}

// ReorderBuffer.insert_ordered inserts a character in the buffer, ordered by Canonical Combining Class.
// It returns false if the buffer is not large enough to hold the character.
// It is used internally by insert and insertString only.
function (mutable rb: &ReorderBuffer).insert_ordered(mutable info: Properties) {
    let mutable n = rb.nrune
    let mutable b = rb.rune[..]
    let cc = info.ccc_field
    if cc > 0 {
        while n > 0 {
            if b[n - 1].ccc_field <= cc {
                break
            }
            b[n] = b[n - 1]
            n -= 1
        }
    }
    rb.nrune += 1
    let pos = rb.nbyte as uint8
    rb.nbyte += utf8::UTF_MAX
    info.pos = pos
    b[n] = info
}

// InsertErr is an error code returned by insert. Using this type instead
// of error improves performance up to 20% for many of the benchmarks.
type InsertErr = integer

const I_SUCCESS: InsertErr = 0

const I_SHORT_DST: InsertErr = -1

const I_SHORT_SRC: InsertErr = -2

// ReorderBuffer.insert_flush inserts the given character in the buffer ordered by CCC.
// If a decomposition with multiple segments are encountered, they leading
// ones are flushed.
// It returns a non-zero error code if the character was not inserted.
function (mutable rb: &ReorderBuffer).insert_flush(mutable src: Input, i: integer, info: Properties) -> InsertErr {
    {
        let rune_val = src.hangul(i)
        if rune_val != 0 {
            rb.decompose_hangul(rune_val)
            return I_SUCCESS
        }
    }
    if info.has_decomposition() {
        return rb.insert_decomposed(info.decomposition())
    }
    rb.insert_single(src, i, info)
    return I_SUCCESS
}

// ReorderBuffer.insert_unsafe inserts the given character in the buffer ordered by CCC.
// It is assumed there is sufficient space to hold the characters. It is the
// responsibility of the caller to ensure this. This can be done by checking
// the state returned by the streamSafe type.
function (mutable rb: &ReorderBuffer).insert_unsafe(mutable src: Input, i: integer, info: Properties) {
    {
        let rune_val = src.hangul(i)
        if rune_val != 0 {
            rb.decompose_hangul(rune_val)
        }
    }
    if info.has_decomposition() {
        rb.insert_decomposed(info.decomposition())
    } else {
        rb.insert_single(src, i, info)
    }
}

// ReorderBuffer.insert_decomposed inserts an entry in to the reorderBuffer for each character
// in dcomp. dcomp must be a sequence of decomposed UTF-8-encoded characters.
// It flushes the buffer on each new segment start.
function (mutable rb: &ReorderBuffer).insert_decomposed(dcomp: [byte]) -> InsertErr {
    rb.tmp_bytes.set_bytes(dcomp)
    {
        let mutable i = 0
        while i < dcomp.length() {
            let info = rb.f.info(rb.tmp_bytes, i)
            if info.boundary_before() and rb.nrune > 0 and not rb.do_flush() {
                return I_SHORT_DST
            }
            i += rb.byte[rb.nbyte..].copy_from(dcomp[i..<i + (info.size_field as integer)])
            rb.insert_ordered(info)
        }
    }
    return I_SUCCESS
}

// ReorderBuffer.insert_single inserts an entry in the reorderBuffer for the character at
// position i. info is the runeInfo for the character at position i.
function (mutable rb: &ReorderBuffer).insert_single(mutable src: Input, i: integer, info: Properties) {
    src.copy_slice(rb.byte[rb.nbyte..], i, i + (info.size_field as integer))
    rb.insert_ordered(info)
}

// ReorderBuffer.insert_cgj inserts a Combining Grapheme Joiner (0x034f) into rb.
function (mutable rb: &ReorderBuffer).insert_cgj() {
    rb.insert_single(Input { str: GRAPHEME_JOINER }, 0, Properties { size_field: GRAPHEME_JOINER.length() as uint8 })
}

// ReorderBuffer.append_rune inserts a character at the end of the buffer. It is used for Hangul.
function (mutable rb: &ReorderBuffer).append_rune(r: character) {
    let bn = rb.nbyte
    let sz = utf8::encode_rune(rb.byte[bn..], r as character)
    rb.nbyte += utf8::UTF_MAX
    rb.rune[rb.nrune] = Properties { pos: bn, size_field: sz as uint8 }
    rb.nrune += 1
}

// ReorderBuffer.assign_rune sets a character at position pos. It is used for Hangul and recomposition.
function (mutable rb: &ReorderBuffer).assign_rune(pos: integer, r: character) {
    let bn = rb.rune[pos].pos
    let sz = utf8::encode_rune(rb.byte[bn..], r as character)
    rb.rune[pos] = Properties { pos: bn, size_field: sz as uint8 }
}

// ReorderBuffer.rune_at returns the character at position n. It is used for Hangul and recomposition.
function (rb: &ReorderBuffer).rune_at(n: integer) -> character {
    let inf = rb.rune[n]
    let (r, _) = utf8::decode_rune(rb.byte[inf.pos..<inf.pos + inf.size_field])
    return r
}

// ReorderBuffer.bytes_at returns the UTF-8 encoding of the character at position n.
// It is used for Hangul and recomposition.
function (rb: &ReorderBuffer).bytes_at(n: integer) -> [byte] {
    let inf = rb.rune[n]
    return rb.byte[inf.pos..<(inf.pos as integer) + (inf.size_field as integer)]
}

const HANGUL_BASE = 0xAC00

const HANGUL_BASE0 = 0xEA

const HANGUL_BASE1 = 0xB0

const HANGUL_BASE2 = 0x80

const HANGUL_END = HANGUL_BASE + JAMO_LVT_COUNT

const HANGUL_END0 = 0xED

const HANGUL_END1 = 0x9E

const HANGUL_END2 = 0xA4

const JAMO_L_BASE = 0x1100

const JAMO_L_BASE0 = 0xE1

const JAMO_L_BASE1 = 0x84

const JAMO_L_END = 0x1113

const JAMO_V_BASE = 0x1161

const JAMO_V_END = 0x1176

const JAMO_T_BASE = 0x11A7

const JAMO_T_END = 0x11C3

const JAMO_T_COUNT = 28

const JAMO_V_COUNT = 21

const JAMO_VT_COUNT = 21 * 28

const JAMO_LVT_COUNT = 19 * 21 * 28

const HANGUL_UTF8_SIZE = 3

function is_hangul(b: [byte]) -> boolean {
    if b.length() < HANGUL_UTF8_SIZE {
        return false
    }
    let b0 = b[0]
    if b0 < HANGUL_BASE0 {
        return false
    }
    let b1 = b[1]
    when {
        b0 == HANGUL_BASE0 => {
            return b1 >= HANGUL_BASE1
        }
        b0 < HANGUL_END0 => {
            return true
        }
        b0 > HANGUL_END0 => {
            return false
        }
        b1 < HANGUL_END1 => {
            return true
        }
    }
    return b1 == HANGUL_END1 and b[2] < HANGUL_END2
}

function is_hangul_string(b: string) -> boolean {
    if b.length() < HANGUL_UTF8_SIZE {
        return false
    }
    let b0 = b[0]
    if b0 < HANGUL_BASE0 {
        return false
    }
    let b1 = b[1]
    when {
        b0 == HANGUL_BASE0 => {
            return b1 >= HANGUL_BASE1
        }
        b0 < HANGUL_END0 => {
            return true
        }
        b0 > HANGUL_END0 => {
            return false
        }
        b1 < HANGUL_END1 => {
            return true
        }
    }
    return b1 == HANGUL_END1 and b[2] < HANGUL_END2
}

// Caller must ensure b.length() >= 2.
function is_jamo_vt(b: [byte]) -> boolean {
    return b[0] == JAMO_L_BASE0 and b[1] & 0xFC == JAMO_L_BASE1
}

function is_hangul_without_jamo_t(b: [byte]) -> boolean {
    let (mutable c, _) = utf8::decode_rune(b)
    c -= HANGUL_BASE
    return c < JAMO_LVT_COUNT and c % JAMO_T_COUNT == 0
}

// decompose_hangul writes the decomposed Hangul to buf and returns the number
// of bytes written.  buf.length() should be at least 9.
function decompose_hangul(buf: [byte], mutable r: character) -> integer {
    const JAMO_UTF8_LEN = 3
    r -= HANGUL_BASE
    let x = r % JAMO_T_COUNT
    r /= JAMO_T_COUNT
    utf8::encode_rune(buf, JAMO_L_BASE + r / JAMO_V_COUNT)
    utf8::encode_rune(buf[JAMO_UTF8_LEN..], JAMO_V_BASE + r % JAMO_V_COUNT)
    if x != 0 {
        utf8::encode_rune(buf[2 * JAMO_UTF8_LEN..], JAMO_T_BASE + x)
        return 3 * JAMO_UTF8_LEN
    }
    return 2 * JAMO_UTF8_LEN
}

// ReorderBuffer.decompose_hangul algorithmically decomposes a Hangul character into
// its Jamo components.
// See https://unicode.org/reports/tr15/#Hangul for details on decomposing Hangul.
function (mutable rb: &ReorderBuffer).decompose_hangul(mutable r: character) {
    r -= HANGUL_BASE
    let x = r % JAMO_T_COUNT
    r /= JAMO_T_COUNT
    rb.append_rune(JAMO_L_BASE + r / JAMO_V_COUNT)
    rb.append_rune(JAMO_V_BASE + r % JAMO_V_COUNT)
    if x != 0 {
        rb.append_rune(JAMO_T_BASE + x)
    }
}

// ReorderBuffer.combine_hangul algorithmically combines Jamo character components into Hangul.
// See https://unicode.org/reports/tr15/#Hangul for details on combining Hangul.
function (mutable rb: &ReorderBuffer).combine_hangul(mutable s: integer, mutable i: integer, mutable k: integer) {
    let mutable b = rb.rune[..]
    let bn = rb.nrune
    while i < bn {
        let ccc_b = b[k - 1].ccc_field
        let ccc_c = b[i].ccc_field
        if ccc_b == 0 {
            s = k - 1
        }
        if s != k - 1 and ccc_b >= ccc_c {
            b[k] = b[i]
            k += 1
        } else {
            let l = rb.rune_at(s)
            let v = rb.rune_at(i)
            when {
                JAMO_L_BASE <= l and l < JAMO_L_END and JAMO_V_BASE <= v and v < JAMO_V_END => {
                    rb.assign_rune(s, HANGUL_BASE + (l - JAMO_L_BASE) * JAMO_VT_COUNT + (v - JAMO_V_BASE) * JAMO_T_COUNT)
                }
                HANGUL_BASE <= l and l < HANGUL_END and JAMO_T_BASE < v and v < JAMO_T_END and (l - HANGUL_BASE) % JAMO_T_COUNT == 0 => {
                    rb.assign_rune(s, l + v - JAMO_T_BASE)
                }
                _ => {
                    b[k] = b[i]
                    k += 1
                }
            }
        }
        i += 1
    }
    rb.nrune = k
}

// ReorderBuffer.compose recombines the characters in the buffer.
// It should only be used to recompose a single segment, as it will not
// handle alternations between Hangul and non-Hangul characters correctly.
function (mutable rb: &ReorderBuffer).compose() {
    recomp_map_once.do(build_recomp_map)
    let bn = rb.nrune
    if bn == 0 {
        return
    }
    let mutable k = 1
    let mutable b = rb.rune[..]
    {
        let mutable s = 0
        let mutable i = 1
        while i < bn {
            if is_jamo_vt(rb.bytes_at(i)) {
                rb.combine_hangul(s, i, k)
                return
            }
            let ii = b[i]
            if ii.combines_backward() {
                let ccc_b = b[k - 1].ccc_field
                let ccc_c = ii.ccc_field
                let mutable blocked = false
                if ccc_b == 0 {
                    s = k - 1
                } else {
                    blocked = s != k - 1 and ccc_b >= ccc_c
                }
                if not blocked {
                    let combined = combine(rb.rune_at(s), rb.rune_at(i))
                    if combined != 0 {
                        rb.assign_rune(s, combined)
                        i += 1
                        continue
                    }
                }
            }
            b[k] = b[i]
            k += 1
            i += 1
        }
    }
    rb.nrune = k
}
