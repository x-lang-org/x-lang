// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/debugflags_test.go
module inlheur

import testing

export function test_inl_score_adj_flag_parse(mutable t: &testing::T) {
    let scenarios: [struct { value: string, expok: boolean }] = [
        struct { value: string, expok: boolean } { value: "returnFeedsConcreteToInterfaceCallAdj:9", expok: true },
        struct { value: string, expok: boolean } { value: "panicPathAdj:-1/initFuncAdj:9", expok: true },
        struct { value: string, expok: boolean } { value: "", expok: false },
        struct { value: string, expok: boolean } { value: "nonsenseAdj:10", expok: false },
        struct { value: string, expok: boolean } { value: "inLoopAdj:", expok: false },
        struct { value: string, expok: boolean } { value: "inLoopAdj:10:10", expok: false },
        struct { value: string, expok: boolean } { value: "inLoopAdj:blah", expok: false },
        struct { value: string, expok: boolean } { value: "/", expok: false }
    ]
    for scenario in scenarios {
        let err = parse_score_adj(scenario.value)
        t.common.logf("for value=%q err is %v\n", scenario.value, err)
        if scenario.expok {
            if err != nil {
                t.common.errorf("expected parseScoreAdj(%s) ok, got err %v", scenario.value, err)
            }
        } else {
            if err == nil {
                t.common.errorf("expected parseScoreAdj(%s) failure, got success", scenario.value)
            }
        }
    }
}
