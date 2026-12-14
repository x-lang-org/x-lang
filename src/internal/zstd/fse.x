// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/zstd/fse.go
module zstd

import math.bits

// FseEntry is one entry in an FSE table.
struct FseEntry {
    sym: uint8,
    bits: uint8,
    base: uint16,
}

// Reader.read_fse reads an FSE table from data starting at off.
// maxSym is the maximum symbol value.
// maxBits is the maximum number of bits permitted for symbols in the table.
// The FSE is written into table, which must be at least 1<<maxBits in size.
// This returns the number of bits in the FSE table and the new offset.
// RFC 4.1.1.
function (mutable r: &Reader).read_fse(data: Block, off: integer, max_sym: integer, max_bits: integer, table: [FseEntry]) -> (integer, integer, Error) {
    let mutable br = r.make_bit_reader(data, off)
    {
        let err = br.more_bits()
        if err != nil {
            return (0, 0, err)
        }
    }
    let accuracy_log = (br.val(4) as integer) + 5
    if accuracy_log > max_bits {
        return (0, 0, br.make_error("FSE accuracy log too large"))
    }
    let mutable remaining = (1 << accuracy_log) + 1
    let mutable threshold = 1 << accuracy_log
    let mutable bits_needed = accuracy_log + 1
    let mutable sym = 0
    let mutable prev0 = false
    let mutable norm: [int16; 256] = ([int16; 256])::zero()
    while remaining > 1 and sym <= max_sym {
        {
            let err = br.more_bits()
            if err != nil {
                return (0, 0, err)
            }
        }
        if prev0 {
            let mutable zsym = sym
            while br.bits & 0xfff == 0xfff {
                zsym += 3 * 6
                br.bits >>= 12
                br.cnt -= 12
                {
                    let err = br.more_bits()
                    if err != nil {
                        return (0, 0, err)
                    }
                }
            }
            while br.bits & 3 == 3 {
                zsym += 3
                br.bits >>= 2
                br.cnt -= 2
                {
                    let err = br.more_bits()
                    if err != nil {
                        return (0, 0, err)
                    }
                }
            }
            zsym += br.val(2) as integer
            if zsym > max_sym {
                return (0, 0, br.make_error("FSE symbol index overflow"))
            }
            while sym < zsym {
                norm[sym as uint8] = 0
                sym += 1
            }
            prev0 = false
            continue
        }
        let max = 2 * threshold - 1 - remaining
        let mutable count: integer = 0
        if (br.bits & ((threshold - 1) as uint32)) as integer < max {
            count = (br.bits & ((threshold - 1) as uint32)) as integer
            br.bits >>= bits_needed - 1
            br.cnt -= (bits_needed - 1) as uint32
        } else {
            count = (br.bits & ((2 * threshold - 1) as uint32)) as integer
            if count >= threshold {
                count -= max
            }
            br.bits >>= bits_needed
            br.cnt -= bits_needed as uint32
        }
        count -= 1
        if count >= 0 {
            remaining -= count
        } else {
            remaining -= 1
        }
        if sym >= 256 {
            return (0, 0, br.make_error("FSE sym overflow"))
        }
        norm[sym as uint8] = count as int16
        sym += 1
        prev0 = count == 0
        while remaining < threshold {
            bits_needed -= 1
            threshold >>= 1
        }
    }
    if remaining != 1 {
        return (0, 0, br.make_error("too many symbols in FSE table"))
    }
    while sym <= max_sym {
        norm[sym as uint8] = 0
        sym += 1
    }
    br.backup()
    {
        let err = r.build_fse(off, norm[..<max_sym + 1], table, accuracy_log)
        if err != nil {
            return (0, 0, err)
        }
    }
    return (accuracy_log, br.off as integer, nil)
}

// Reader.build_fse builds an FSE decoding table from a list of probabilities.
// The probabilities are in norm. next is scratch space. The number of bits
// in the table is tableBits.
function (mutable r: &Reader).build_fse(off: integer, norm: [int16], mutable table: [FseEntry], table_bits: integer) -> Error {
    let table_size = 1 << table_bits
    let mutable high_threshold = table_size - 1
    let mutable next: [uint16; 256] = ([uint16; 256])::zero()
    for (i, n) in norm {
        if n >= 0 {
            next[i as uint8] = n as uint16
        } else {
            table[high_threshold].sym = i as uint8
            high_threshold -= 1
            next[i as uint8] = 1
        }
    }
    let mutable pos = 0
    let step = (table_size >> 1) + (table_size >> 3) + 3
    let mask = table_size - 1
    for (i, n) in norm {
        {
            let mutable j = 0
            while j < n as integer {
                table[pos].sym = i as uint8
                pos = (pos + step) & mask
                while pos > high_threshold {
                    pos = (pos + step) & mask
                }
                j += 1
            }
        }
    }
    if pos != 0 {
        return r.make_error(off, "FSE count error")
    }
    {
        let mutable i = 0
        while i < table_size {
            let sym = table[i].sym
            let next_state = next[sym]
            next[sym] += 1
            if next_state == 0 {
                return r.make_error(off, "FSE state error")
            }
            let high_bit = 15 - bits::leading_zeros16(next_state)
            let bits = table_bits - high_bit
            table[i].bits = bits as uint8
            table[i].base = (next_state << bits) - (table_size as uint16)
            i += 1
        }
    }
    return nil
}

// FseBaselineEntry is an entry in an FSE baseline table.
// We use these for literal/match/length values.
// Those require mapping the symbol to a baseline value,
// and then reading zero or more bits and adding the value to the baseline.
// Rather than looking these up in separate tables,
// we convert the FSE table to an FSE baseline table.
struct FseBaselineEntry {
    baseline: uint32,
    basebits: uint8,
    bits: uint8,
    base: uint16,
}

const LITERAL_LENGTH_OFFSET = 16

let literal_length_base: [uint32] = [
    16 | (1 << 24), 18 | (1 << 24), 20 | (1 << 24), 22 | (1 << 24), 24 | (2 << 24),
    28 | (2 << 24), 32 | (3 << 24), 40 | (3 << 24), 48 | (4 << 24), 64 | (6 << 24),
    128 | (7 << 24), 256 | (8 << 24), 512 | (9 << 24), 1024 | (10 << 24), 2048 | (11 << 24),
    4096 | (12 << 24), 8192 | (13 << 24), 16384 | (14 << 24), 32768 | (15 << 24),
    65536 | (16 << 24)
]

// Reader.make_literal_baseline_fse converts the literal length fseTable to baselineTable.
function (mutable r: &Reader).make_literal_baseline_fse(off: integer, fse_table: [FseEntry], mutable baseline_table: [FseBaselineEntry]) -> Error {
    for (i, e) in fse_table {
        let mutable be = FseBaselineEntry { bits: e.bits, base: e.base }
        if e.sym < LITERAL_LENGTH_OFFSET {
            be.baseline = e.sym as uint32
            be.basebits = 0
        } else {
            if e.sym > 35 {
                return r.make_error(off, "FSE baseline symbol overflow")
            }
            let idx = e.sym - LITERAL_LENGTH_OFFSET
            let basebits = literal_length_base[idx]
            be.baseline = basebits & 0xffffff
            be.basebits = (basebits >> 24) as uint8
        }
        baseline_table[i] = be
    }
    return nil
}

// Reader.make_offset_baseline_fse converts the offset length fseTable to baselineTable.
function (mutable r: &Reader).make_offset_baseline_fse(off: integer, fse_table: [FseEntry], mutable baseline_table: [FseBaselineEntry]) -> Error {
    for (i, e) in fse_table {
        let mutable be = FseBaselineEntry { bits: e.bits, base: e.base }
        if e.sym > 31 {
            return r.make_error(off, "FSE offset symbol overflow")
        }
        be.baseline = 1 << e.sym
        if e.sym >= 2 {
            be.baseline -= 3
        }
        be.basebits = e.sym
        baseline_table[i] = be
    }
    return nil
}

const MATCH_LENGTH_OFFSET = 32

let match_length_base: [uint32] = [
    35 | (1 << 24), 37 | (1 << 24), 39 | (1 << 24), 41 | (1 << 24), 43 | (2 << 24),
    47 | (2 << 24), 51 | (3 << 24), 59 | (3 << 24), 67 | (4 << 24), 83 | (4 << 24),
    99 | (5 << 24), 131 | (7 << 24), 259 | (8 << 24), 515 | (9 << 24), 1027 | (10 << 24),
    2051 | (11 << 24), 4099 | (12 << 24), 8195 | (13 << 24), 16387 | (14 << 24),
    32771 | (15 << 24), 65539 | (16 << 24)
]

// Reader.make_match_baseline_fse converts the match length fseTable to baselineTable.
function (mutable r: &Reader).make_match_baseline_fse(off: integer, fse_table: [FseEntry], mutable baseline_table: [FseBaselineEntry]) -> Error {
    for (i, e) in fse_table {
        let mutable be = FseBaselineEntry { bits: e.bits, base: e.base }
        if e.sym < MATCH_LENGTH_OFFSET {
            be.baseline = (e.sym as uint32) + 3
            be.basebits = 0
        } else {
            if e.sym > 52 {
                return r.make_error(off, "FSE baseline symbol overflow")
            }
            let idx = e.sym - MATCH_LENGTH_OFFSET
            let basebits = match_length_base[idx]
            be.baseline = basebits & 0xffffff
            be.basebits = (basebits >> 24) as uint8
        }
        baseline_table[i] = be
    }
    return nil
}

// predefined_literal_table is the predefined table to use for literal lengths.
// Generated from table in RFC 3.1.1.3.2.2.1.
// Checked by TestPredefinedTables.
let predefined_literal_table: [FseBaselineEntry; 64] = [
    FseBaselineEntry { baseline: 0, basebits: 0, bits: 4, base: 0 },
    FseBaselineEntry { baseline: 0, basebits: 0, bits: 4, base: 16 },
    FseBaselineEntry { baseline: 1, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 3, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 4, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 6, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 7, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 9, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 10, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 12, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 14, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 16, basebits: 1, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 20, basebits: 1, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 22, basebits: 1, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 28, basebits: 2, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 32, basebits: 3, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 48, basebits: 4, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 64, basebits: 6, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 128, basebits: 7, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 256, basebits: 8, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 1024, basebits: 10, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 4096, basebits: 12, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 0, basebits: 0, bits: 4, base: 32 },
    FseBaselineEntry { baseline: 1, basebits: 0, bits: 4, base: 0 },
    FseBaselineEntry { baseline: 2, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 4, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 5, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 7, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 8, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 10, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 11, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 13, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 16, basebits: 1, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 18, basebits: 1, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 22, basebits: 1, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 24, basebits: 2, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 32, basebits: 3, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 40, basebits: 3, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 64, basebits: 6, bits: 4, base: 0 },
    FseBaselineEntry { baseline: 64, basebits: 6, bits: 4, base: 16 },
    FseBaselineEntry { baseline: 128, basebits: 7, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 512, basebits: 9, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 2048, basebits: 11, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 0, basebits: 0, bits: 4, base: 48 },
    FseBaselineEntry { baseline: 1, basebits: 0, bits: 4, base: 16 },
    FseBaselineEntry { baseline: 2, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 3, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 5, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 6, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 8, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 9, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 11, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 12, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 15, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 18, basebits: 1, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 20, basebits: 1, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 24, basebits: 2, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 28, basebits: 2, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 40, basebits: 3, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 48, basebits: 4, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 65536, basebits: 16, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 32768, basebits: 15, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 16384, basebits: 14, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 8192, basebits: 13, bits: 6, base: 0 }
]

// predefined_offset_table is the predefined table to use for offsets.
// Generated from table in RFC 3.1.1.3.2.2.3.
// Checked by TestPredefinedTables.
let predefined_offset_table: [FseBaselineEntry; 32] = [
    FseBaselineEntry { baseline: 1, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 61, basebits: 6, bits: 4, base: 0 },
    FseBaselineEntry { baseline: 509, basebits: 9, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 32765, basebits: 15, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 2097149, basebits: 21, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 5, basebits: 3, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 125, basebits: 7, bits: 4, base: 0 },
    FseBaselineEntry { baseline: 4093, basebits: 12, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 262141, basebits: 18, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 8388605, basebits: 23, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 29, basebits: 5, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 253, basebits: 8, bits: 4, base: 0 },
    FseBaselineEntry { baseline: 16381, basebits: 14, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 1048573, basebits: 20, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 1, basebits: 2, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 125, basebits: 7, bits: 4, base: 16 },
    FseBaselineEntry { baseline: 2045, basebits: 11, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 131069, basebits: 17, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 4194301, basebits: 22, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 13, basebits: 4, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 253, basebits: 8, bits: 4, base: 16 },
    FseBaselineEntry { baseline: 8189, basebits: 13, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 524285, basebits: 19, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 2, basebits: 1, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 61, basebits: 6, bits: 4, base: 16 },
    FseBaselineEntry { baseline: 1021, basebits: 10, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 65533, basebits: 16, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 268435453, basebits: 28, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 134217725, basebits: 27, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 67108861, basebits: 26, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 33554429, basebits: 25, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 16777213, basebits: 24, bits: 5, base: 0 }
]

// predefined_match_table is the predefined table to use for match lengths.
// Generated from table in RFC 3.1.1.3.2.2.2.
// Checked by TestPredefinedTables.
let predefined_match_table: [FseBaselineEntry; 64] = [
    FseBaselineEntry { baseline: 3, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 4, basebits: 0, bits: 4, base: 0 },
    FseBaselineEntry { baseline: 5, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 6, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 8, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 9, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 11, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 13, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 16, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 19, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 22, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 25, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 28, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 31, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 34, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 37, basebits: 1, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 41, basebits: 1, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 47, basebits: 2, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 59, basebits: 3, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 83, basebits: 4, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 131, basebits: 7, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 515, basebits: 9, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 4, basebits: 0, bits: 4, base: 16 },
    FseBaselineEntry { baseline: 5, basebits: 0, bits: 4, base: 0 },
    FseBaselineEntry { baseline: 6, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 7, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 9, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 10, basebits: 0, bits: 5, base: 0 },
    FseBaselineEntry { baseline: 12, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 15, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 18, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 21, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 24, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 27, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 30, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 33, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 35, basebits: 1, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 39, basebits: 1, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 43, basebits: 2, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 51, basebits: 3, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 67, basebits: 4, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 99, basebits: 5, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 259, basebits: 8, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 4, basebits: 0, bits: 4, base: 32 },
    FseBaselineEntry { baseline: 4, basebits: 0, bits: 4, base: 48 },
    FseBaselineEntry { baseline: 5, basebits: 0, bits: 4, base: 16 },
    FseBaselineEntry { baseline: 7, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 8, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 10, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 11, basebits: 0, bits: 5, base: 32 },
    FseBaselineEntry { baseline: 14, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 17, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 20, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 23, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 26, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 29, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 32, basebits: 0, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 65539, basebits: 16, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 32771, basebits: 15, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 16387, basebits: 14, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 8195, basebits: 13, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 4099, basebits: 12, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 2051, basebits: 11, bits: 6, base: 0 },
    FseBaselineEntry { baseline: 1027, basebits: 10, bits: 6, base: 0 }
]
