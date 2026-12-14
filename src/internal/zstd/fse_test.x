// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/zstd/fse_test.go
module zstd

import slices
import testing

// literal_predefined_distribution is the predefined distribution table
// for literal lengths. RFC 3.1.1.3.2.2.1.
let literal_predefined_distribution: [int16] = [
    4, 3, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 2, 1, 1, 1,
    1, 1, -1, -1, -1, -1
]

// offset_predefined_distribution is the predefined distribution table
// for offsets. RFC 3.1.1.3.2.2.3.
let offset_predefined_distribution: [int16] = [1, 1, 1, 1, 1, 1, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, -1, -1, -1, -1, -1]

// match_predefined_distribution is the predefined distribution table
// for match lengths. RFC 3.1.1.3.2.2.2.
let match_predefined_distribution: [int16] = [
    1, 4, 3, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, -1, -1, -1, -1, -1, -1, -1
]

// test_predefined_tables verifies that we can generate the predefined
// literal/offset/match tables from the input data in RFC 8878.
// This serves as a test of the predefined tables, and also of buildFSE
// and the functions that make baseline FSE tables.
export function test_predefined_tables(mutable t: &testing::T) {
    let tests: [struct { name: string, distribution: [int16], table_bits: integer, to_baseline: (&Reader, integer, [FseEntry], [FseBaselineEntry]) -> Error, predef: [FseBaselineEntry] }] = [struct { name: string, distribution: [int16], table_bits: integer, to_baseline: (&Reader, integer, [FseEntry], [FseBaselineEntry]) -> Error, predef: [FseBaselineEntry] } {
        name: "literal",
        distribution: literal_predefined_distribution,
        table_bits: 6,
        to_baseline: &Reader::make_literal_baseline_fse,
        predef: predefined_literal_table[..],
    }, struct { name: string, distribution: [int16], table_bits: integer, to_baseline: (&Reader, integer, [FseEntry], [FseBaselineEntry]) -> Error, predef: [FseBaselineEntry] } {
        name: "offset",
        distribution: offset_predefined_distribution,
        table_bits: 5,
        to_baseline: &Reader::make_offset_baseline_fse,
        predef: predefined_offset_table[..],
    }, struct { name: string, distribution: [int16], table_bits: integer, to_baseline: (&Reader, integer, [FseEntry], [FseBaselineEntry]) -> Error, predef: [FseBaselineEntry] } {
        name: "match",
        distribution: match_predefined_distribution,
        table_bits: 6,
        to_baseline: &Reader::make_match_baseline_fse,
        predef: predefined_match_table[..],
    }]
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            let mutable r = Reader {}
            let table = ([FseEntry])::with_length(1 << test.table_bits)
            {
                let err = r.build_fse(0, test.distribution, table, test.table_bits)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let baseline_table = ([FseBaselineEntry])::with_length(table.length())
            {
                let err = test.to_baseline(&r, 0, table, baseline_table)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            if not slices::equal(baseline_table, test.predef) {
                t.common.errorf("got %v, want %v", baseline_table, test.predef)
            }
        })
    }
}
