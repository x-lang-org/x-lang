// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2_fuzz_test.go
module json

import bytes
import io
import testing

export function fuzz_unmarshal_json(mutable f: &testing::F) {
    f.add("{\n\"object\": {\n\t\"slice\": [\n\t\t1,\n\t\t2.0,\n\t\t\"3\",\n\t\t[4],\n\t\t{5: {}}\n\t]\n},\n\"slice\": [[]],\n\"string\": \":)\",\n\"int\": 1e5,\n\"float\": 3e-9\"\n}" as [byte])
    f.fuzz(function(mutable t: &testing::T, b: [byte]) {
        for typ in [function() -> any {
            return &any::zero()
        }, function() -> any {
            return &({string: any})::zero()
        }, function() -> any {
            return &([any])::zero()
        }] {
            let i = typ()
            {
                let err = unmarshal(b, i)
                if err != nil {
                    return
                }
            }
            let (encoded, err) = marshal(i)
            if err != nil {
                t.common.fatalf("failed to marshal: %s", err)
            }
            {
                let err = unmarshal(encoded, i)
                if err != nil {
                    t.common.fatalf("failed to roundtrip: %s", err)
                }
            }
        }
    })
}

export function fuzz_decoder_token(mutable f: &testing::F) {
    f.add("{\n\"object\": {\n\t\"slice\": [\n\t\t1,\n\t\t2.0,\n\t\t\"3\",\n\t\t[4],\n\t\t{5: {}}\n\t]\n},\n\"slice\": [[]],\n\"string\": \":)\",\n\"int\": 1e5,\n\"float\": 3e-9\"\n}" as [byte])
    f.fuzz(function(t: &testing::T, b: [byte]) {
        let r = bytes::new_reader(b)
        let mutable d = new_decoder(r)
        loop {
            let (_, err) = d.token()
            if err != nil {
                if err == io::eof {
                    break
                }
                return
            }
        }
    })
}
