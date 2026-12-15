// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file contains some utility functions to help define Funcs for testing.
// As an example, the following func
//
//   b1:
//     v1 = InitMem <mem>
//     Plain -> b2
//   b2:
//     Exit v1
//   b3:
//     v2 = Const <bool> [true]
//     If v2 -> b3 b2
//
// can be defined as
//
//   fun := Fun("entry",
//       Bloc("entry",
//           Valu("mem", OpInitMem, types.TypeMem, 0, nil),
//           Goto("exit")),
//       Bloc("exit",
//           Exit("mem")),
//       Bloc("deadblock",
//          Valu("deadval", OpConstBool, c.config.Types.Bool, 0, true),
//          If("deadval", "deadblock", "exit")))
//
// and the Blocks or Values used in the Func can be accessed
// like this:
//   fun.blocks["entry"] or fun.values["deadval"]

// X 0.0.2 — src/cmd/compile/internal/ssa/func_test.x
module ssa

import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.src
import fmt
import reflect
import testing
import unsafe as _

//x:linkname equiv cmd/compile/internal/ssa.Equiv
// Compare two Funcs for equivalence. Their CFGs must be isomorphic,
// and their values must correspond.
// Requires that values and predecessors are in the same order, even
// though Funcs could be equivalent when they are not.
// TODO(matloob): Allow values and predecessors to be in different
// orders if the CFG are otherwise equivalent.
export function equiv(f: &Func, g: &Func) -> boolean {
    let mutable valcor = ({&Value: &Value})::new()
    let mutable check_val: (&Value, &Value) -> boolean = nil
    check_val = function(fv: &Value, gv: &Value) -> boolean {
        if fv == nil and gv == nil {
            return true
        }
        if valcor[fv] == nil and valcor[gv] == nil {
            valcor[fv] = gv
            valcor[gv] = fv
            if fv.op != gv.op or fv.type != gv.type or fv.aux_int != gv.aux_int {
                return false
            }
            if not reflect::deep_equal(fv.aux, gv.aux) {
                return false
            }
            if fv.args.length() != gv.args.length() {
                return false
            }
            for i in 0..<fv.args.length() {
                if not check_val(fv.args[i], gv.args[i]) {
                    return false
                }
            }
        }
        return valcor[fv] == gv and valcor[gv] == fv
    }
    let mutable blkcor = ({&Block: &Block})::new()
    let mutable check_blk: (&Block, &Block) -> boolean = nil
    check_blk = function(fb: &Block, gb: &Block) -> boolean {
        if blkcor[fb] == nil and blkcor[gb] == nil {
            blkcor[fb] = gb
            blkcor[gb] = fb
            if fb.kind != gb.kind {
                return false
            }
            if fb.values.length() != gb.values.length() {
                return false
            }
            for i in 0..<fb.values.length() {
                if not check_val(fb.values[i], gb.values[i]) {
                    return false
                }
            }
            if fb.succs.length() != gb.succs.length() {
                return false
            }
            for i in 0..<fb.succs.length() {
                if not check_blk(fb.succs[i].b, gb.succs[i].b) {
                    return false
                }
            }
            if fb.preds.length() != gb.preds.length() {
                return false
            }
            for i in 0..<fb.preds.length() {
                if not check_blk(fb.preds[i].b, gb.preds[i].b) {
                    return false
                }
            }
            return true
        }
        return blkcor[fb] == gb and blkcor[gb] == fb
    }
    return check_blk(f.entry, g.entry)
}

// Fun is the return type of Fun. It contains the created func
// itself as well as indexes from block and value names into the
// corresponding Blocks and Values.
struct Fun {
    f: &Func,
    blocks: {string: &Block},
    values: {string: &Value},
}

//x:linkname empty_pass cmd/compile/internal/ssa.emptyPass
let mutable empty_pass = Pass { name: "empty pass" }

//x:linkname aux_call_l_sym cmd/compile/internal/ssa.AuxCallLSym
// aux_call_l_sym returns an AuxCall initialized with an LSym that should pass "check"
// as the Aux of a static call.
export function aux_call_l_sym(name: string) -> &AuxCall {
    return &AuxCall { fn: &obj::LSym {} }
}

// Conf.fun takes the name of an entry bloc and a series of Bloc calls, and
// returns a fun containing the composed Func. entry must be a name
// supplied to one of the Bloc functions. Each of the bloc names and
// valu names should be unique across the Fun.
export function (mutable c: &Conf).fun(entry: string, blocs: [Bloc]...) -> Fun {
    let mutable f = c.config.new_func(c.frontend(), &Cache {})
    f.pass = &empty_pass
    f.cached_line_starts = new_xposmap({
        0: LineRange { first: 0, last: 100 },
        1: LineRange { first: 0, last: 100 },
        2: LineRange { first: 0, last: 100 },
        3: LineRange { first: 0, last: 100 },
        4: LineRange { first: 0, last: 100 },
    })
    let mutable blocks = ({string: &Block})::new()
    let mutable values = ({string: &Value})::new()
    for bloc in blocs {
        let mutable b = f.new_block(bloc.control.kind)
        blocks[bloc.name] = b
        for valu in bloc.valus {
            values[valu.name] = b.new_value0_ia(src::no_x_pos, valu.op, valu.t, valu.auxint, valu.aux)
        }
    }
    f.entry = blocks[entry]
    for bloc in blocs {
        let mutable b = blocks[bloc.name]
        let c = bloc.control
        if c.control != "" {
            let (cval, ok) = values[c.control]
            if not ok {
                f.fatalf("control value for block %s missing", bloc.name)
            }
            b.set_control(cval)
        }
        for valu in bloc.valus {
            let mutable v = values[valu.name]
            for arg in valu.args {
                let (a, ok) = values[arg]
                if not ok {
                    b.fatalf("arg %s missing for value %s in block %s", arg, valu.name, bloc.name)
                }
                v.add_arg(a)
            }
        }
        for succ in c.succs {
            b.add_edge_to(blocks[succ])
        }
    }
    return Fun { f: f, blocks: blocks, values: values }
}

//x:linkname bloc cmd/compile/internal/ssa.Bloc
// bloc defines a block for Fun. The bloc name should be unique
// across the containing Fun. entries should consist of calls to valu,
// as well as one call to Goto, If, or Exit to specify the block kind.
export function bloc(name: string, entries: [any]...) -> Bloc {
    let mutable b = Bloc {}
    b.name = name
    let mutable seen_ctrl = false
    for e in entries {
        when e is {
            Ctrl as v => {
                if seen_ctrl {
                    panic(fmt::sprintf("already seen control for block %s", name))
                }
                b.control = v
                seen_ctrl = true
            }
            Valu as v => {
                b.valus = b.valus.appending(v)
            }
        }
    }
    if not seen_ctrl {
        panic(fmt::sprintf("block %s doesn't have control", b.name))
    }
    return b
}

//x:linkname valu cmd/compile/internal/ssa.Valu
// valu defines a value in a block.
export function valu(name: string, op: Op, t: &types::Type, auxint: int64, aux: Aux, args: [string]...) -> Valu {
    return Valu { name: name, op: op, t: t, auxint: auxint, aux: aux, args: args }
}

//x:linkname goto cmd/compile/internal/ssa.Goto
// goto specifies that this is a BlockPlain and names the single successor.
// TODO(matloob): choose a better name.
export function goto(succ: string) -> Ctrl {
    return Ctrl { kind: BLOCK_PLAIN, control: "", succs: [succ] }
}

//x:linkname if_cond cmd/compile/internal/ssa.If
// if_cond specifies a BlockIf.
export function if_cond(cond: string, sub: string, alt: string) -> Ctrl {
    return Ctrl { kind: BLOCK_IF, control: cond, succs: [sub, alt] }
}

//x:linkname exit cmd/compile/internal/ssa.Exit
// exit specifies a BlockExit.
export function exit(arg: string) -> Ctrl {
    return Ctrl { kind: BLOCK_EXIT, control: arg, succs: ([string])::with_length(0) }
}

//x:linkname ret cmd/compile/internal/ssa.Ret
// ret specifies a BlockRet.
export function ret(arg: string) -> Ctrl {
    return Ctrl { kind: BLOCK_RET, control: arg, succs: ([string])::with_length(0) }
}

//x:linkname eq cmd/compile/internal/ssa.Eq
// eq specifies a BlockAMD64EQ.
export function eq(cond: string, sub: string, alt: string) -> Ctrl {
    return Ctrl { kind: BLOCK_AMD64_EQ, control: cond, succs: [sub, alt] }
}

//x:linkname lt cmd/compile/internal/ssa.Lt
// lt specifies a BlockAMD64LT.
export function lt(cond: string, yes: string, no: string) -> Ctrl {
    return Ctrl { kind: BLOCK_AMD64_LT, control: cond, succs: [yes, no] }
}

struct Bloc {
    name: string,
    control: Ctrl,
    valus: [Valu],
}

struct Ctrl {
    kind: BlockKind,
    control: string,
    succs: [string],
}

struct Valu {
    name: string,
    op: Op,
    t: &types::Type,
    auxint: int64,
    aux: Aux,
    args: [string],
}

//x:linkname test_args cmd/compile/internal/ssa.TestArgs
export function test_args(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("entry", bloc("entry", valu("a", OP_CONST64, c.config.types.int64, 14, nil), valu("b", OP_CONST64, c.config.types.int64, 26, nil), valu("sum", OP_ADD64, c.config.types.int64, 0, nil, "a", "b"), valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), goto("exit")), bloc("exit", exit("mem")))
    let sum = fun.values["sum"]
    for (i, name) in (([string]) { "a", "b" }) {
        if sum.args[i] != fun.values[name] {
            t.errorf("arg %d for sum is incorrect: want %s, got %s", i, sum.args[i], fun.values[name])
        }
    }
}

//x:linkname test_equiv cmd/compile/internal/ssa.TestEquiv
export function test_equiv(mutable t: &testing::T) {
    let mutable cfg = test_config(t)
    let equivalent_cases: [struct { f: Fun, g: Fun }] = [struct { f: Fun, g: Fun } { f: cfg.fun("entry", bloc("entry", valu("a", OP_CONST64, cfg.config.types.int64, 14, nil), valu("b", OP_CONST64, cfg.config.types.int64, 26, nil), valu("sum", OP_ADD64, cfg.config.types.int64, 0, nil, "a", "b"), valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), goto("exit")), bloc("exit", exit("mem"))), g: cfg.fun("entry", bloc("entry", valu("a", OP_CONST64, cfg.config.types.int64, 14, nil), valu("b", OP_CONST64, cfg.config.types.int64, 26, nil), valu("sum", OP_ADD64, cfg.config.types.int64, 0, nil, "a", "b"), valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), goto("exit")), bloc("exit", exit("mem"))) }, struct { f: Fun, g: Fun } { f: cfg.fun("entry", bloc("entry", valu("a", OP_CONST64, cfg.config.types.int64, 14, nil), valu("b", OP_CONST64, cfg.config.types.int64, 26, nil), valu("sum", OP_ADD64, cfg.config.types.int64, 0, nil, "a", "b"), valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), goto("exit")), bloc("exit", exit("mem"))), g: cfg.fun("entry", bloc("exit", exit("mem")), bloc("entry", valu("a", OP_CONST64, cfg.config.types.int64, 14, nil), valu("b", OP_CONST64, cfg.config.types.int64, 26, nil), valu("sum", OP_ADD64, cfg.config.types.int64, 0, nil, "a", "b"), valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), goto("exit"))) }]
    for c in equivalent_cases {
        if not equiv(c.f.f, c.g.f) {
            t.error("expected equivalence. Func definitions:")
            t.error(c.f.f)
            t.error(c.g.f)
        }
    }
    let different_cases: [struct { f: Fun, g: Fun }] = [
        struct { f: Fun, g: Fun } { f: cfg.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), goto("exit")), bloc("exit", exit("mem"))), g: cfg.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), exit("mem"))) },
        struct { f: Fun, g: Fun } { f: cfg.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("b", OP_CONST64, cfg.config.types.int64, 26, nil), valu("a", OP_CONST64, cfg.config.types.int64, 14, nil), exit("mem"))), g: cfg.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("a", OP_CONST64, cfg.config.types.int64, 14, nil), valu("b", OP_CONST64, cfg.config.types.int64, 26, nil), exit("mem"))) },
        struct { f: Fun, g: Fun } { f: cfg.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("a", OP_CONST64, cfg.config.types.int64, 14, nil), exit("mem"))), g: cfg.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("a", OP_CONST64, cfg.config.types.int64, 26, nil), exit("mem"))) },
        struct { f: Fun, g: Fun } { f: cfg.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("a", OP_CONST_STRING, cfg.config.types.string, 0, string_to_aux("foo")), exit("mem"))), g: cfg.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("a", OP_CONST_STRING, cfg.config.types.string, 0, string_to_aux("bar")), exit("mem"))) },
        struct { f: Fun, g: Fun } { f: cfg.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("a", OP_CONST64, cfg.config.types.int64, 14, nil), valu("b", OP_CONST64, cfg.config.types.int64, 26, nil), valu("sum", OP_ADD64, cfg.config.types.int64, 0, nil, "a", "b"), exit("mem"))), g: cfg.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("a", OP_CONST64, cfg.config.types.int64, 0, nil), valu("b", OP_CONST64, cfg.config.types.int64, 14, nil), valu("sum", OP_ADD64, cfg.config.types.int64, 0, nil, "b", "a"), exit("mem"))) }
    ]
    for c in different_cases {
        if equiv(c.f.f, c.g.f) {
            t.error("expected difference. Func definitions:")
            t.error(c.f.f)
            t.error(c.g.f)
        }
    }
}

//x:linkname test_const_cache cmd/compile/internal/ssa.TestConstCache
// test_const_cache ensures that the cache will not return
// reused free'd values with a non-matching AuxInt
export function test_const_cache(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let mutable f = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), exit("mem")))
    let v1 = f.f.const_bool(c.config.types.bool, false)
    let v2 = f.f.const_bool(c.config.types.bool, true)
    f.f.free_value(v1)
    f.f.free_value(v2)
    let mutable v3 = f.f.const_bool(c.config.types.bool, false)
    let mutable v4 = f.f.const_bool(c.config.types.bool, true)
    if v3.aux_int != 0 {
        t.errorf("expected %s to have auxint of 0\n", v3.long_string())
    }
    if v4.aux_int != 1 {
        t.errorf("expected %s to have auxint of 1\n", v4.long_string())
    }
}

//x:linkname opcode_map cmd/compile/internal/ssa.opcodeMap
// opcode_map returns a map from opcode to the number of times that opcode
// appears in the function.
function opcode_map(f: &Func) -> {Op: integer} {
    let mutable m = ({Op: integer})::new()
    for b in f.blocks {
        for v in b.values {
            m[v.op] += 1
        }
    }
    return m
}

//x:linkname check_opcode_counts cmd/compile/internal/ssa.checkOpcodeCounts
// check_opcode_counts checks that the number of opcodes listed in m agree with the
// number of opcodes that appear in the function.
function check_opcode_counts(mutable t: &testing::T, f: &Func, m: {Op: integer}) {
    let n = opcode_map(f)
    for (op, cnt) in m {
        if n[op] != cnt {
            t.errorf("%s appears %d times, want %d times", op, n[op], cnt)
        }
    }
}
