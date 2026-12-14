// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/csv/fuzz_test.go
module csv

import bytes
import reflect
import slices
import strings
import testing

export function fuzz_roundtrip(mutable f: &testing::F) {
    f.fuzz(function(mutable t: &testing::T, in: [byte]) {
        let mutable buf = &bytes::Buffer {}
        t.logf("input = %q", in)
        for tt in [
            Reader { comma: ',' }, Reader { comma: ';' }, Reader { comma: '\t' },
            Reader { comma: ',', lazy_quotes: true }, Reader { comma: ',', trim_leading_space: true },
            Reader { comma: ',', comment: '#' }, Reader { comma: ',', comment: ';' }
        ] {
            t.logf("With options:")
            t.logf("  Comma            = %q", tt.comma)
            t.logf("  LazyQuotes       = %t", tt.lazy_quotes)
            t.logf("  TrimLeadingSpace = %t", tt.trim_leading_space)
            t.logf("  Comment          = %q", tt.comment)
            let mutable r = new_reader(bytes::new_reader(in))
            r.comma = tt.comma
            r.comment = tt.comment
            r.lazy_quotes = tt.lazy_quotes
            r.trim_leading_space = tt.trim_leading_space
            let (mutable records, mutable err) = r.read_all()
            if err != nil {
                continue
            }
            t.logf("first records = %#v", records)
            buf.reset()
            let mutable w = new_writer(buf)
            w.comma = tt.comma
            err = w.write_all(records)
            if err != nil {
                t.logf("writer  = %#v\n", w)
                t.logf("records = %v\n", records)
                t.fatal(err)
            }
            if tt.comment != 0 {
                continue
            }
            t.logf("second input = %q", buf.bytes())
            r = new_reader(buf)
            r.comma = tt.comma
            r.comment = tt.comment
            r.lazy_quotes = tt.lazy_quotes
            r.trim_leading_space = tt.trim_leading_space
            let mutable result: [[string]] = nil
            (result, err) = r.read_all()
            if err != nil {
                t.logf("reader  = %#v\n", r)
                t.logf("records = %v\n", records)
                t.fatal(err)
            }
            for record in records {
                for (i, s) in record {
                    record[i] = strings::replace_all(s, "\r\n", "\n")
                }
            }
            records = slices::delete_func(records, function(record: [string]) -> boolean {
                return record.length() == 1 and record[0] == ""
            })
            if records.length() == 0 {
                records = nil
            }
            if not reflect::deep_equal(records, result) {
                t.fatalf("first read got %#v, second got %#v", records, result)
            }
        }
    })
}
