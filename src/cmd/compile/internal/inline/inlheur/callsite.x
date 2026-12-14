// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/callsite.go
module inlheur

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.internal.src
import fmt
import io
import path.filepath
import sort
import strings

// CallSite records useful information about a potentially inlinable
// (direct) function call. "Callee" is the target of the call, "Call"
// is the ir node corresponding to the call itself, "Assign" is
// the top-level assignment statement containing the call (if the call
// appears in the form of a top-level statement, e.g. "x := foo()"),
// "Flags" contains properties of the call that might be useful for
// making inlining decisions, "Score" is the final score assigned to
// the site, and "ID" is a numeric ID for the site within its
// containing function.
export struct CallSite {
    export callee: &ir::Func,
    export call: &ir::CallExpr,
    parent: &CallSite,
    export assign: ir::Node,
    export flags: CSPropBits,
    export arg_props: [ActualExprPropBits],
    export score: integer,
    export score_mask: ScoreAdjustTyp,
    export id: uint,
    aux: uint8,
}

// CallSiteTab is a table of call sites, keyed by call expr.
// Ideally it would be nice to key the table by src.XPos, but
// this results in collisions for calls on very long lines (the
// front end saturates column numbers at 255). We also wind up
// with many calls that share the same auto-generated pos.
export type CallSiteTab = {&ir::CallExpr: &CallSite}

// ActualExprPropBits describes a property of an actual expression (value
// passed to some specific func argument at a call site).
export type ActualExprPropBits = uint8

export const ACTUAL_EXPR_CONSTANT: ActualExprPropBits = 1

export const ACTUAL_EXPR_IS_CONCRETE_CONV_IFACE: ActualExprPropBits = 2

export const ACTUAL_EXPR_IS_FUNC: ActualExprPropBits = 4

export const ACTUAL_EXPR_IS_INLINABLE_FUNC: ActualExprPropBits = 8

export type CSPropBits = uint32

export const CALL_SITE_IN_LOOP: CSPropBits = 1

export const CALL_SITE_ON_PANIC_PATH: CSPropBits = 2

export const CALL_SITE_IN_INIT_FUNC: CSPropBits = 4

type CsAuxBits = uint8

const CS_AUX_INLINED = 1

// EncodedCallSiteTab is a table keyed by "encoded" callsite
// (stringified src.XPos plus call site ID) mapping to a value of call
// property bits and score.
type EncodedCallSiteTab = {string: PropsAndScore}

struct PropsAndScore {
    props: CSPropBits,
    score: integer,
    mask: ScoreAdjustTyp,
}

export function (pas: PropsAndScore).string() -> string {
    return fmt::sprintf("P=%s|S=%d|M=%s", pas.props.string(), pas.score, pas.mask.string())
}

function (mutable cst: CallSiteTab).merge(other: CallSiteTab) -> Error {
    for (k, v) in other {
        {
            let (mutable prev, ok) = cst[k]
            if ok {
                return fmt::errorf("internal error: collision during call site table merge, fn=%s callsite=%s", prev.callee.sym().name, fmt_full_pos(prev.call.mini_expr.mini_node.pos()))
            }
        }
        cst[k] = v
    }
    return nil
}

function fmt_full_pos(p: src::XPos) -> string {
    let mutable sb = strings::Builder {}
    let mutable sep = ""
    base::ctxt.all_pos(p, function(pos: src::Pos) {
        sb.write_string(sep)
        sep = "|"
        let file = filepath::base(pos.filename())
        fmt::fprintf(&sb, "%s:%d:%d", file, pos.lico.line(), pos.lico.col())
    })
    return sb.string()
}

export function encode_call_site_key(mutable cs: &CallSite) -> string {
    let mutable sb = strings::Builder {}
    sb.write_string(fmt_full_pos(cs.call.mini_expr.mini_node.pos()))
    fmt::fprintf(&sb, "|%d", cs.id)
    return sb.string()
}

function build_encoded_call_site_tab(tab: CallSiteTab) -> EncodedCallSiteTab {
    let mutable r = EncodedCallSiteTab::new()
    for cs in tab.values() {
        let k = encode_call_site_key(cs)
        r[k] = PropsAndScore { props: cs.flags, score: cs.score, mask: cs.score_mask }
    }
    return r
}

// dump_call_site_comments emits comments into the dump file for the
// callsites in the function of interest. If "ecst" is non-nil, we use
// that, otherwise generated a fresh encodedCallSiteTab from "tab".
function dump_call_site_comments(w: io::Writer, tab: CallSiteTab, mutable ecst: EncodedCallSiteTab) {
    if ecst == nil {
        ecst = build_encoded_call_site_tab(tab)
    }
    let mutable tags = ([string])::with_capacity(ecst.length())
    for k in ecst.keys() {
        tags = tags.appending(k)
    }
    sort::strings(tags)
    for s in tags {
        let v = ecst[s]
        fmt::fprintf(w, "// callsite: %s flagstr %q flagval %d score %d mask %d maskstr %q\n", s, v.props.string(), v.props, v.score, v.mask, v.mask.string())
    }
    fmt::fprintf(w, "// %s\n", CS_DELIMITER)
}
