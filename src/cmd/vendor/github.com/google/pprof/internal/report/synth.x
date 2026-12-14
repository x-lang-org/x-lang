// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/report/synth.go
module report

import "github.com/google/pprof/profile"

// SynthCode assigns addresses to locations without an address.
struct SynthCode {
    next: uint64,
    addr: {&profile::Location: uint64},
}

function new_synth_code(mappings: [&profile::Mapping]) -> &SynthCode {
    let mutable s = &SynthCode { next: 1 }
    for m in mappings {
        if s.next < m.limit {
            s.next = m.limit
        }
    }
    return s
}

// SynthCode.address returns the synthetic address for loc, creating one if needed.
function (mutable s: &SynthCode).address(loc: &profile::Location) -> uint64 {
    if loc.address != 0 {
        panic("can only synthesize addresses for locations without an address")
    }
    {
        let (addr, ok) = s.addr[loc]
        if ok {
            return addr
        }
    }
    if s.addr == nil {
        s.addr = ({&profile::Location: uint64})::new()
    }
    let addr = s.next
    s.next += 1
    s.addr[loc] = addr
    return addr
}
