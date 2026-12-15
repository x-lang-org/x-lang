// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/test/abiutilsaux_test.x
module test

import cmd.compile.internal.abi
import cmd.compile.internal.ir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.src
import fmt
import strings
import testing
import text.scanner

function mk_param_result_field(t: &types::Type, s: &types::Sym, which: ir::Class) -> &types::Field {
    let mutable field = types::new_field(src::no_x_pos, s, t)
    let mutable n = ir::new_name_at(src::no_x_pos, s, t)
    n.class = which
    field.nname = n
    return field
}

// mkstruct is a helper routine to create a struct type with fields
// of the types specified in 'fieldtypes'.
function mkstruct(fieldtypes: [&types::Type]...) -> &types::Type {
    let mutable fields = ([&types::Field])::with_length(fieldtypes.length())
    for (k, t) in fieldtypes {
        if t == nil {
            panic("bad -- field has no type")
        }
        let f = types::new_field(src::no_x_pos, nil, t)
        fields[k] = f
    }
    let s = types::new_struct(fields)
    return s
}

function mk_func_type(rcvr: &types::Type, ins: [&types::Type], outs: [&types::Type]) -> &types::Type {
    let q = typecheck::lookup("?")
    let mutable inf = ([&types::Field])::with_length(0)
    for it in ins {
        inf = inf.appending(mk_param_result_field(it, q, ir::PPARAM))
    }
    let mutable outf = ([&types::Field])::with_length(0)
    for ot in outs {
        outf = outf.appending(mk_param_result_field(ot, q, ir::PPARAMOUT))
    }
    let mutable rf: &types::Field = nil
    if rcvr != nil {
        rf = mk_param_result_field(rcvr, q, ir::PPARAM)
    }
    return types::new_signature(rf, inf, outf)
}

struct ExpectedDump {
    dump: string,
    file: string,
    line: integer,
}

function tokenize(src: string) -> [string] {
    let mutable s = scanner::Scanner {}
    s.init(strings::new_reader(src))
    let mutable res = ([string])::with_length(0)
    {
        let mutable tok = s.scan()
        while tok != scanner::EOF {
            res = res.appending(s.token_text())
            tok = s.scan()
        }
    }
    return res
}

function verify_param_result_offset(mutable t: &testing::T, f: &types::Field, mutable r: abi::ABIParamAssignment, which: string, idx: integer) -> integer {
    let mutable n = assert_as<&ir::Name>(f.nname)
    if n.frame_offset() != r.offset() as int64 {
        t.errorf("%s %d: got offset %d wanted %d t=%v", which, idx, r.offset(), n.offset_, f.type)
        return 1
    }
    return 0
}

function make_expected_dump(e: string) -> ExpectedDump {
    return ExpectedDump { dump: e }
}

function difftokens(atoks: [string], etoks: [string]) -> string {
    if atoks.length() != etoks.length() {
        return fmt::sprintf("expected %d tokens got %d", etoks.length(), atoks.length())
    }
    {
        let mutable i = 0
        while i < etoks.length() {
            if etoks[i] == atoks[i] {
                i += 1
                continue
            }
            return fmt::sprintf("diff at token %d: expected %q got %q", i, etoks[i], atoks[i])
            i += 1
        }
    }
    return ""
}

function nrtest(mutable t: &testing::T, ft: &types::Type, expected: integer) {
    types::calc_size(ft)
    let got = config_amd64.num_param_regs(ft)
    if got != expected {
        t.errorf("]\nexpected num regs = %d, got %d, type %v", expected, got, ft)
    }
}

function abitest(mutable t: &testing::T, ft: &types::Type, exp: ExpectedDump) {
    types::calc_size(ft)
    let mutable reg_res = config_amd64.abi_analyze(ft, false)
    let reg_res_string = strings::trim_space(reg_res.string())
    let reason = difftokens(tokenize(reg_res_string), tokenize(exp.dump))
    if reason != "" {
        t.errorf("\nexpected:\n%s\ngot:\n%s\nreason: %s", strings::trim_space(exp.dump), reg_res_string, reason)
    }
}
