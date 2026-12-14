// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2/intern_test.go
module json

import bytes
import fmt
import io
import testing
import encoding.json.internal.jsontest
import encoding.json.jsontext

export function test_intern(mutable t: &testing::T) {
    let mutable sc: StringCache = StringCache::zero()
    const ALPHABET = "abcdefghijklmnopqrstuvwxyz"
    for i in 0..<ALPHABET.length() + 1 {
        let want = ALPHABET[i..]
        {
            let got = make_string(&sc, want as [byte])
            if got != want {
                t.common.fatalf("make = %v, want %v", got, want)
            }
        }
    }
    for i in 0..<1000 {
        let want = fmt::sprintf("test%b", i)
        {
            let got = make_string(&sc, want as [byte])
            if got != want {
                t.common.fatalf("make = %v, want %v", got, want)
            }
        }
    }
}

let mutable sink: string = ""

export function benchmark_intern(mutable b: &testing::B) {
    let dataset_strings = function(name: string) -> [[byte]] {
        let mutable out: [[byte]] = nil
        let mutable data: [byte] = nil
        for ts in jsontest::data {
            if ts.name == name {
                data = ts.data()
            }
        }
        let mutable dec = jsontext::new_decoder(bytes::new_reader(data))
        loop {
            let (k, n) = dec.stack_index(dec.stack_depth())
            let is_object_name = k == '{' and n % 2 == 0
            let (tok, err) = dec.read_token()
            if err != nil {
                if err == io::eof {
                    break
                }
                b.common.fatalf("ReadToken error: %v", err)
            }
            if tok.kind() == '"' and not is_object_name {
                out = out.appending(tok.string() as [byte])
            }
        }
        return out
    }
    let tests: [struct { label: string, data: [[byte]] }] = [struct { label: string, data: [[byte]] } { label: "Best", data: function() -> [[byte]] {
        let mutable out: [[byte]] = nil
        for _ in 0..<1000 {
            out = out.appending("hello, world!" as [byte])
        }
        return out
    }() }, struct { label: string, data: [[byte]] } { label: "Repeat", data: function() -> [[byte]] {
        let mutable out: [[byte]] = nil
        for _ in 0..<100 {
            for s in [
                "first_name", "last_name", "age", "address", "street_address", "city", "state",
                "postal_code", "phone_numbers", "gender"
            ] {
                out = out.appending(s as [byte])
            }
        }
        return out
    }() }, struct { label: string, data: [[byte]] } { label: "Synthea", data: dataset_strings("SyntheaFhir") }, struct { label: string, data: [[byte]] } { label: "Twitter", data: dataset_strings("TwitterStatus") }, struct { label: string, data: [[byte]] } { label: "Worst", data: function() -> [[byte]] {
        let mutable out: [[byte]] = nil
        for i in 0..<1000 {
            out = out.appending(fmt::sprintf("%016x", i) as [byte])
        }
        return out
    }() }]
    for tt in tests {
        b.run(tt.label, function(mutable b: &testing::B) {
            b.run("Alloc", function(mutable b: &testing::B) {
                b.report_allocs()
                for _ in 0..<b.n {
                    for b in tt.data {
                        sink = b as string
                    }
                }
            })
            b.run("Cache", function(mutable b: &testing::B) {
                b.report_allocs()
                for _ in 0..<b.n {
                    let mutable sc: StringCache = StringCache::zero()
                    for b in tt.data {
                        sink = make_string(&sc, b)
                    }
                }
            })
            b.run("GoMap", function(mutable b: &testing::B) {
                b.report_allocs()
                for _ in 0..<b.n {
                    let mutable m = ({string: string})::new()
                    for b in tt.data {
                        let (mutable s, ok) = m[b as string]
                        if not ok {
                            s = b as string
                            m[s] = s
                        }
                        sink = s
                    }
                }
            })
        })
    }
}
