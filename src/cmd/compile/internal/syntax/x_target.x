// Copyright 2026 The X Language Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/compile/internal/syntax/x_target.x
module syntax

import internal.buildcfg

let x_unix_os: {string: boolean} = {
    "aix": true,
    "android": true,
    "darwin": true,
    "dragonfly": true,
    "freebsd": true,
    "hurd": true,
    "illumos": true,
    "ios": true,
    "linux": true,
    "netbsd": true,
    "openbsd": true,
    "solaris": true,
}

function eval_x_target_tag(tag: string) -> boolean {
    let goos = buildcfg::goos
    let goarch = buildcfg::goarch
    when tag is {
        "gc" => {
            return true
        }
        "gccgo" | "cgo" | "faketime" | "boringcrypto" | "race" | "msan" | "asan" | "netgo" | "osusergo" | "math_big_pure_go" | "quicbasicnet" => {
            return false
        }
        "unix" => {
            return x_unix_os[goos]
        }
        "android" | "darwin" | "ios" | "linux" | "windows" | "freebsd" | "openbsd" | "netbsd" | "dragonfly" | "solaris" | "illumos" | "aix" | "plan9" | "js" | "wasip1" | "hurd" | "zos" | "tamago" => {
            return goos == tag
        }
        "386" | "amd64" | "amd64p32" | "arm" | "armbe" | "arm64" | "arm64be" | "loong64" | "mips" | "mipsle" | "mips64" | "mips64le" | "ppc" | "ppc64" | "ppc64le" | "riscv" | "riscv64" | "s390" | "s390x" | "sparc" | "sparc64" | "wasm" => {
            return goarch == tag
        }
        _ => {
            return false
        }
    }
}

// XParser.parse_and_eval_target_attr parses the interior of `@target( ... )` after `(` is consumed,
// stopping right after consuming the matching `)`.
function (mutable p: &XParser).parse_and_eval_target_attr() -> boolean {
    let res = p.parse_target_or()
    p.want(XT_RPAREN)
    return res
}

function (mutable p: &XParser).parse_target_or() -> boolean {
    let mutable lhs = p.parse_target_and()
    while p.tok == XT_OR_KW {
        p.next()
        let rhs = p.parse_target_and()
        lhs = lhs or rhs
    }
    return lhs
}

function (mutable p: &XParser).parse_target_and() -> boolean {
    let mutable lhs = p.parse_target_unary()
    while p.tok == XT_AND_KW {
        p.next()
        let rhs = p.parse_target_unary()
        lhs = lhs and rhs
    }
    return lhs
}

function (mutable p: &XParser).parse_target_unary() -> boolean {
    if p.tok == XT_NOT_KW or (p.tok == XT_OP and p.op == NOT) {
        p.next()
        return not p.parse_target_unary()
    }
    return p.parse_target_primary()
}

function (mutable p: &XParser).parse_target_primary() -> boolean {
    if p.tok == XT_LPAREN {
        p.next()
        let v = p.parse_target_or()
        p.want(XT_RPAREN)
        return v
    }
    if p.tok == XT_NAME {
        let key = p.lit
        p.next()
        if p.tok == XT_IS {
            p.next()
            let mutable val: string = ""
            if p.tok == XT_NAME or p.tok == XT_LIT {
                val = p.lit
                p.next()
            } else {
                p.syntax_error("expected identifier in @target")
                return false
            }
            when key is {
                "platform" => {
                    if val == "unix" {
                        return x_unix_os[buildcfg::goos]
                    }
                    return buildcfg::goos == val
                }
                "architecture" => {
                    return buildcfg::goarch == val
                }
                _ => {
                    return eval_x_target_tag(val)
                }
            }
        }
        return eval_x_target_tag(key)
    }
    if p.tok == XT_LIT and p.kind == INT_LIT {
        let val = p.lit
        p.next()
        return eval_x_target_tag(val)
    }
    p.syntax_error("unexpected token in @target: " + p.tok.string())
    p.next()
    return false
}
