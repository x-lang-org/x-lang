// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/mvs/mvs_test.go
module mvs

import fmt
import reflect
import strings
import testing
import "golang.org/x/mod/module" as module_val

let tests = "\n# Scenario from blog.\nname: blog\nA: B1 C2\nB1: D3\nC1: D2\nC2: D4\nC3: D5\nC4: G1\nD2: E1\nD3: E2\nD4: E2 F1\nD5: E2\nG1: C4\nA2: B1 C4 D4\nbuild A:       A B1 C2 D4 E2 F1\nupgrade* A:    A B1 C4 D5 E2 F1 G1\nupgrade A C4:  A B1 C4 D4 E2 F1 G1\nbuild A2:     A2 B1 C4 D4 E2 F1 G1\ndowngrade A2 D2: A2 C4 D2 E2 F1 G1\n\nname: trim\nA: B1 C2\nB1: D3\nC2: B2\nB2:\nbuild A: A B2 C2 D3\n\n# Cross-dependency between D and E.\n# No matter how it arises, should get result of merging all build lists via max,\n# which leads to including both D2 and E2.\n\nname: cross1\nA: B C\nB: D1\nC: D2\nD1: E2\nD2: E1\nbuild A: A B C D2 E2\n\nname: cross1V\nA: B2 C D2 E1\nB1:\nB2: D1\nC: D2\nD1: E2\nD2: E1\nbuild A: A B2 C D2 E2\n\nname: cross1U\nA: B1 C\nB1:\nB2: D1\nC: D2\nD1: E2\nD2: E1\nbuild A:      A B1 C D2 E1\nupgrade A B2: A B2 C D2 E2\n\nname: cross1R\nA: B C\nB: D2\nC: D1\nD1: E2\nD2: E1\nbuild A: A B C D2 E2\n\nname: cross1X\nA: B C\nB: D1 E2\nC: D2\nD1: E2\nD2: E1\nbuild A: A B C D2 E2\n\nname: cross2\nA: B D2\nB: D1\nD1: E2\nD2: E1\nbuild A: A B D2 E2\n\nname: cross2X\nA: B D2\nB: D1 E2\nC: D2\nD1: E2\nD2: E1\nbuild A: A B D2 E2\n\nname: cross3\nA: B D2 E1\nB: D1\nD1: E2\nD2: E1\nbuild A: A B D2 E2\n\nname: cross3X\nA: B D2 E1\nB: D1 E2\nD1: E2\nD2: E1\nbuild A: A B D2 E2\n\n# Should not get E2 here, because B has been updated\n# not to depend on D1 anymore.\nname: cross4\nA1: B1 D2\nA2: B2 D2\nB1: D1\nB2: D2\nD1: E2\nD2: E1\nbuild A1: A1 B1 D2 E2\nbuild A2: A2 B2 D2 E1\n\n# But the upgrade from A1 preserves the E2 dep explicitly.\nupgrade A1 B2: A1 B2 D2 E2\nupgradereq A1 B2: B2 E2\n\nname: cross5\nA: D1\nD1: E2\nD2: E1\nbuild A:       A D1 E2\nupgrade* A:    A D2 E2\nupgrade A D2:  A D2 E2\nupgradereq A D2: D2 E2\n\nname: cross6\nA: D2\nD1: E2\nD2: E1\nbuild A:      A D2 E1\nupgrade* A:   A D2 E2\nupgrade A E2: A D2 E2\n\nname: cross7\nA: B C\nB: D1\nC: E1\nD1: E2\nE1: D2\nbuild A: A B C D2 E2\n\n# golang.org/issue/31248:\n# Even though we select X2, the requirement on I1\n# via X1 should be preserved.\nname: cross8\nM: A1 B1\nA1: X1\nB1: X2\nX1: I1\nX2:\nbuild M: M A1 B1 I1 X2\n\n# Upgrade from B1 to B2 should not drop the transitive dep on D.\nname: drop\nA: B1 C1\nB1: D1\nB2:\nC2:\nD2:\nbuild A:    A B1 C1 D1\nupgrade* A: A B2 C2 D2\n\nname: simplify\nA: B1 C1\nB1: C2\nC1: D1\nC2:\nbuild A: A B1 C2 D1\n\nname: up1\nA: B1 C1\nB1:\nB2:\nB3:\nB4:\nB5.hidden:\nC2:\nC3:\nbuild A:    A B1 C1\nupgrade* A: A B4 C3\n\nname: up2\nA: B5.hidden C1\nB1:\nB2:\nB3:\nB4:\nB5.hidden:\nC2:\nC3:\nbuild A:    A B5.hidden C1\nupgrade* A: A B5.hidden C3\n\nname: down1\nA: B2\nB1: C1\nB2: C2\nbuild A:        A B2 C2\ndowngrade A C1: A B1 C1\n\nname: down2\nA: B2 E2\nB1:\nB2: C2 F2\nC1:\nD1:\nC2: D2 E2\nD2: B2\nE2: D2\nE1:\nF1:\nbuild A:        A B2 C2 D2 E2 F2\ndowngrade A F1: A B1 C1 D1 E1 F1\n\n# https://research.swtch.com/vgo-mvs#algorithm_4:\n# “[D]owngrades are constrained to only downgrade packages, not also upgrade\n# them; if an upgrade before downgrade is needed, the user must ask for it\n# explicitly.”\n#\n# Here, downgrading B2 to B1 upgrades C1 to C2, and C2 does not depend on D2.\n# However, C2 would be an upgrade — not a downgrade — so B1 must also be\n# rejected.\nname: downcross1\nA: B2 C1\nB1: C2\nB2: C1\nC1: D2\nC2:\nD1:\nD2:\nbuild A:        A B2 C1 D2\ndowngrade A D1: A       D1\n\n# https://research.swtch.com/vgo-mvs#algorithm_4:\n# “Unlike upgrades, downgrades must work by removing requirements, not adding\n# them.”\n#\n# However, downgrading a requirement may introduce a new requirement on a\n# previously-unrequired module. If each dependency's requirements are complete\n# (“tidy”), that can't change the behavior of any other package whose version is\n# not also being downgraded, so we should allow it.\nname: downcross2\nA: B2\nB1: C1\nB2: D2\nC1:\nD1:\nD2:\nbuild A:        A B2    D2\ndowngrade A D1: A B1 C1 D1\n\nname: downcycle\nA: A B2\nB2: A\nB1:\nbuild A:        A B2\ndowngrade A B1: A B1\n\n# Both B3 and C2 require D2.\n# If we downgrade D to D1, then in isolation B3 would downgrade to B1,\n# because B2 is hidden — B1 is the next-highest version that is not hidden.\n# However, if we downgrade D, we will also downgrade C to C1.\n# And C1 requires B2.hidden, and B2.hidden also meets our requirements:\n# it is compatible with D1 and a strict downgrade from B3.\n#\n# Since neither the initial nor the final build list includes B1,\n# and the nothing in the final downgraded build list requires E at all,\n# no dependency on E1 (required by only B1) should be introduced.\n#\nname: downhiddenartifact\nA: B3 C2\nA1: B3\nB1: E1\nB2.hidden:\nB3: D2\nC1: B2.hidden\nC2: D2\nD1:\nD2:\nbuild A1: A1 B3 D2\ndowngrade A1 D1: A1 B1 D1 E1\nbuild A: A B3 C2 D2\ndowngrade A D1: A B2.hidden C1 D1\n\n# Both B3 and C3 require D2.\n# If we downgrade D to D1, then in isolation B3 would downgrade to B1,\n# and C3 would downgrade to C1.\n# But C1 requires B2.hidden, and B1 requires C2.hidden, so we can't\n# downgrade to either of those without pulling the other back up a little.\n#\n# B2.hidden and C2.hidden are both compatible with D1, so that still\n# meets our requirements — but then we're in an odd state in which\n# B and C have both been downgraded to hidden versions, without any\n# remaining requirements to explain how those hidden versions got there.\n#\n# TODO(bcmills): Would it be better to force downgrades to land on non-hidden\n# versions?\n# In this case, that would remove the dependencies on B and C entirely.\n#\nname: downhiddencross\nA: B3 C3\nB1: C2.hidden\nB2.hidden:\nB3: D2\nC1: B2.hidden\nC2.hidden:\nC3: D2\nD1:\nD2:\nbuild A: A B3 C3 D2\ndowngrade A D1: A B2.hidden C2.hidden D1\n\n# golang.org/issue/25542.\nname: noprev1\nA: B4 C2\nB2.hidden:\nC2:\nbuild A:               A B4        C2\ndowngrade A B2.hidden: A B2.hidden C2\n\nname: noprev2\nA: B4 C2\nB2.hidden:\nB1:\nC2:\nbuild A:               A B4        C2\ndowngrade A B2.hidden: A B2.hidden C2\n\nname: noprev3\nA: B4 C2\nB3:\nB2.hidden:\nC2:\nbuild A:               A B4        C2\ndowngrade A B2.hidden: A B2.hidden C2\n\n# Cycles involving the target.\n\n# The target must be the newest version of itself.\nname: cycle1\nA: B1\nB1: A1\nB2: A2\nB3: A3\nbuild A:      A B1\nupgrade A B2: A B2\nupgrade* A:   A B3\n\n# golang.org/issue/29773:\n# Requirements of older versions of the target\n# must be carried over.\nname: cycle2\nA: B1\nA1: C1\nA2: D1\nB1: A1\nB2: A2\nC1: A2\nC2:\nD2:\nbuild A:    A B1 C1 D1\nupgrade* A: A B2 C2 D2\n\n# Cycles with multiple possible solutions.\n# (golang.org/issue/34086)\nname: cycle3\nM: A1 C2\nA1: B1\nB1: C1\nB2: C2\nC1:\nC2: B2\nbuild M: M A1 B2 C2\nreq M:     A1 B2\nreq M A:   A1 B2\nreq M C:   A1 C2\n\n# Requirement minimization.\n\nname: req1\nA: B1 C1 D1 E1 F1\nB1: C1 E1 F1\nreq A:   B1    D1\nreq A C: B1 C1 D1\n\nname: req2\nA: G1 H1\nG1: H1\nH1: G1\nreq A:   G1\nreq A G: G1\nreq A H: H1\n\nname: req3\nM: A1 B1\nA1: X1\nB1: X2\nX1: I1\nX2:\nreq M: A1 B1\n\nname: reqnone\nM: Anone B1 D1 E1\nB1: Cnone D1\nE1: Fnone\nbuild M: M B1 D1 E1\nreq M:     B1    E1\n\nname: reqdup\nM: A1 B1\nA1: B1\nB1:\nreq M A A: A1\n\nname: reqcross\nM: A1 B1 C1\nA1: B1 C1\nB1: C1\nC1:\nreq M A B: A1 B1\n"

export function test(mutable t: &testing::T) {
    let mutable name: string = ""
    let mutable reqs: ReqsMap = nil
    let mutable fns: [(&testing::T) -> unit] = nil
    let flush = function() {
        if name != "" {
            t.run(name, function(mutable t: &testing::T) {
                for fn in fns {
                    fn(t)
                }
                if fns.length() == 0 {
                    t.common.errorf("no functions tested")
                }
            })
        }
    }
    let m = function(s: string) -> module_val::Version {
        return module_val::Version { path: s[..<1], version: s[1..] }
    }
    let ms = function(list: [string]) -> [module_val::Version] {
        let mutable mlist: [module_val::Version] = nil
        for s in list {
            mlist = mlist.appending(m(s))
        }
        return mlist
    }
    let check_list = function(mutable t: &testing::T, desc: string, list: [module_val::Version], err: Error, val: string) {
        if err != nil {
            t.common.fatalf("%s: %v", desc, err)
        }
        let vs = ms(strings::fields(val))
        if not reflect::deep_equal(list, vs) {
            t.common.errorf("%s = %v, want %v", desc, list, vs)
        }
    }
    for line in strings::split(tests, "\n") {
        line = strings::trim_space(line)
        if strings::has_prefix(line, "#") or line == "" {
            continue
        }
        let i = strings::index(line, ":")
        if i < 0 {
            t.common.fatalf("missing colon: %q", line)
        }
        let key = strings::trim_space(line[..<i])
        let val = strings::trim_space(line[i + 1..])
        if key == "" {
            t.common.fatalf("missing key: %q", line)
        }
        let kf = strings::fields(key)
        when kf[0] is {
            "name" => {
                if kf.length() != 1 {
                    t.common.fatalf("name takes no arguments: %q", line)
                }
                flush()
                reqs = ReqsMap::new()
                fns = nil
                name = val
                continue
            }
            "build" => {
                if kf.length() != 2 {
                    t.common.fatalf("build takes one argument: %q", line)
                }
                fns = fns.appending(function(t: &testing::T) {
                    let (list, err) = build_list([m(kf[1])], reqs)
                    check_list(t, key, list, err, val)
                })
                continue
            }
            "upgrade*" => {
                if kf.length() != 2 {
                    t.common.fatalf("upgrade* takes one argument: %q", line)
                }
                fns = fns.appending(function(t: &testing::T) {
                    let (list, err) = upgrade_all(m(kf[1]), reqs)
                    check_list(t, key, list, err, val)
                })
                continue
            }
            "upgradereq" => {
                if kf.length() < 2 {
                    t.common.fatalf("upgrade takes at least one argument: %q", line)
                }
                fns = fns.appending(function(t: &testing::T) {
                    let (mutable list, mutable err) = upgrade(m(kf[1]), reqs, ms(kf[2..])...)
                    if err == nil {
                        let mutable up_reqs = ReqsMap::with_capacity(reqs.length())
                        for (m, r) in reqs {
                            up_reqs[m] = r
                        }
                        up_reqs[m(kf[1])] = list
                        (list, err) = req(m(kf[1]), nil, up_reqs)
                    }
                    check_list(t, key, list, err, val)
                })
                continue
            }
            "upgrade" => {
                if kf.length() < 2 {
                    t.common.fatalf("upgrade takes at least one argument: %q", line)
                }
                fns = fns.appending(function(t: &testing::T) {
                    let (list, err) = upgrade(m(kf[1]), reqs, ms(kf[2..])...)
                    check_list(t, key, list, err, val)
                })
                continue
            }
            "downgrade" => {
                if kf.length() < 2 {
                    t.common.fatalf("downgrade takes at least one argument: %q", line)
                }
                fns = fns.appending(function(t: &testing::T) {
                    let (list, err) = downgrade(m(kf[1]), reqs, ms(kf[1..])...)
                    check_list(t, key, list, err, val)
                })
                continue
            }
            "req" => {
                if kf.length() < 2 {
                    t.common.fatalf("req takes at least one argument: %q", line)
                }
                fns = fns.appending(function(t: &testing::T) {
                    let (list, err) = req(m(kf[1]), kf[2..], reqs)
                    check_list(t, key, list, err, val)
                })
                continue
            }
        }
        if kf.length() == 1 and 'A' <= key[0] and key[0] <= 'Z' {
            let mutable rs: [module_val::Version] = nil
            for f in strings::fields(val) {
                let r = m(f)
                if reqs[r] == nil {
                    reqs[r] = []
                }
                rs = rs.appending(r)
            }
            reqs[m(key)] = rs
            continue
        }
        t.common.fatalf("bad line: %q", line)
    }
    flush()
}

type ReqsMap = {module_val::Version: [module_val::Version]}

export function (r: ReqsMap).max(_: string, v1: string, v2: string) -> string {
    if v1 == "none" or v2 == "" {
        return v2
    }
    if v2 == "none" or v1 == "" {
        return v1
    }
    if v1 < v2 {
        return v2
    }
    return v1
}

export function (r: ReqsMap).upgrade(m: module_val::Version) -> (module_val::Version, Error) {
    let mutable u = module_val::Version { version: "none" }
    for k in r.keys() {
        if k.path == m.path and r.max(k.path, u.version, k.version) == k.version and not strings::has_suffix(k.version, ".hidden") {
            u = k
        }
    }
    if u.path == "" {
        return (module_val::Version {}, fmt::errorf("missing module: %v", module_val::Version { path: m.path }))
    }
    return (u, nil)
}

export function (r: ReqsMap).previous(m: module_val::Version) -> (module_val::Version, Error) {
    let mutable p = module_val::Version {}
    for k in r.keys() {
        if k.path == m.path and p.version < k.version and k.version < m.version and not strings::has_suffix(k.version, ".hidden") {
            p = k
        }
    }
    if p.path == "" {
        return (module_val::Version { path: m.path, version: "none" }, nil)
    }
    return (p, nil)
}

export function (r: ReqsMap).required(m: module_val::Version) -> ([module_val::Version], Error) {
    let (rr, ok) = r[m]
    if not ok {
        return (nil, fmt::errorf("missing module: %v", m))
    }
    return (rr, nil)
}
