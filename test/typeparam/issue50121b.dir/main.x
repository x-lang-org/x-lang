// X 0.0.1 — test/typeparam/issue50121b.dir/main.x
module main

import "./d"
import fmt

function main() {
    {
        let got = d::build_int()
        let want = 42
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
}
