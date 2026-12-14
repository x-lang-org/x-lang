// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/cpufeatures.go
module ssa

import cmd.compile.internal.types
import cmd.internal.obj
import fmt
import internal.goarch
import unsafe as _

struct LocalEffect {
    start: CPUfeatures,
    internal: CPUfeatures,
    end: [CPUfeatures; 2],
    visited: boolean,
}

export function (e: LocalEffect).string() -> string {
    return fmt::sprintf("visited=%v, start=%v, internal=%v, end[0]=%v, end[1]=%v", e.visited, e.start, e.internal, e.end[0], e.end[1])
}

//go:linkname if_effect cmd/compile/internal/ssa.ifEffect
// if_effect pattern matches for a BlockIf conditional on a load
// of a field from internal/cpu.X86 and returns the corresponding
// effect.
function if_effect(mutable b: &Block) -> (CPUfeatures, integer) {
    let mutable features: CPUfeatures = 0
    let mutable taken: integer = 0
    if b.kind != BLOCK_IF {
        return (features, taken)
    }
    let mutable c = b.controls[0]
    if c.op == OP_NOT {
        taken = 1
        c = c.args[0]
    }
    if c.op != OP_LOAD {
        return (features, taken)
    }
    let off_ptr = c.args[0]
    if off_ptr.op != OP_OFF_PTR {
        return (features, taken)
    }
    let addr = off_ptr.args[0]
    if addr.op != OP_ADDR or addr.args[0].op != OP_SB {
        return (features, taken)
    }
    let sym = assert_as<&obj::LSym>(addr.aux)
    if sym.name != "internal/cpu.X86" {
        return (features, taken)
    }
    let o = off_ptr.aux_int
    let mutable t = addr.type
    if not t.is_ptr() {
        b.func.fatalf("The symbol %s is not a pointer, found %v instead", sym.name, t)
    }
    t = t.elem()
    if not t.is_struct() {
        b.func.fatalf("The referent of symbol %s is not a struct, found %v instead", sym.name, t)
    }
    let mutable match = ""
    for f in t.fields() {
        if o == f.offset and f.sym != nil {
            match = f.sym.name
            break
        }
    }
    when match is {
        "HasAVX" => {
            features = CP_UAVX
        }
        "HasAVXVNNI" => {
            features = CP_UAVX | CP_UAVXVNNI
        }
        "HasAVX2" => {
            features = CP_UAVX2 | CP_UAVX
        }
        "HasAVX512" | "HasAVX512F" | "HasAVX512CD" | "HasAVX512BW" | "HasAVX512DQ" | "HasAVX512VL" | "HasAVX512VPCLMULQDQ" => {
            features = CP_UAVX512 | CP_UAVX2 | CP_UAVX
        }
        "HasAVX512GFNI" => {
            features = CP_UAVX512 | CP_UGFNI | CP_UAVX2 | CP_UAVX
        }
        "HasAVX512VNNI" => {
            features = CP_UAVX512 | CP_UAVX512VNNI | CP_UAVX2 | CP_UAVX
        }
        "HasAVX512VBMI" => {
            features = CP_UAVX512 | CP_UVBMI | CP_UAVX2 | CP_UAVX
        }
        "HasAVX512VBMI2" => {
            features = CP_UAVX512 | CP_UVBMI2 | CP_UAVX2 | CP_UAVX
        }
        "HasAVX512BITALG" => {
            features = CP_UAVX512 | CP_UBITALG | CP_UAVX2 | CP_UAVX
        }
        "HasAVX512VPOPCNTDQ" => {
            features = CP_UAVX512 | CP_UVPOPCNTDQ | CP_UAVX2 | CP_UAVX
        }
        "HasBMI1" => {
            features = CP_UVBMI
        }
        "HasBMI2" => {
            features = CP_UVBMI2
        }
        "HasAES" | "HasADX" | "HasERMS" | "HasFSRM" | "HasFMA" | "HasGFNI" | "HasOSXSAVE" | "HasPCLMULQDQ" | "HasPOPCNT" | "HasRDTSCP" | "HasSHA" | "HasSSE3" | "HasSSSE3" | "HasSSE41" | "HasSSE42" => {
        }
    }
    if b.func.pass.debug > 2 {
        b.func.warnl(b.pos, "%s, block b%v has features offset %d, match is %s, features is %v", b.func.name, b.id, o, match, features)
    }
    return (features, taken)
}

function cpufeatures(mutable f: &Func) {
    let arch = f.config.ctxt().arch.arch.family
    if arch != goarch::AMD64 {
        return
    }
    let po = f.postorder()
    let mutable effects = ([LocalEffect])::with_length_and_capacity(1 + f.num_blocks(), 1 + f.num_blocks())
    let features = function(mutable t: &types::Type) -> CPUfeatures {
        if t.is_simd() {
            when t.size() is {
                16 | 32 => {
                    return CP_UAVX
                }
                64 => {
                    return CP_UAVX512 | CP_UAVX2 | CP_UAVX
                }
            }
        }
        return CPU_NONE
    }
    {
        let mutable i = po.length() - 1
        while i >= 0 {
            let mutable b = po[i]
            let mutable feat: CPUfeatures = 0
            if b == f.entry {
                if f.type != nil {
                    for field in f.type.recv_params_results() {
                        feat |= features(field.type)
                    }
                }
            } else {
                feat = CPU_ALL
                for p in b.preds {
                    let pb = p.block()
                    if not effects[pb.id].visited {
                        continue
                    }
                    let mutable pi = p.index()
                    if pb.kind != BLOCK_IF {
                        pi = 0
                    }
                    feat &= effects[pb.id].end[pi]
                }
            }
            let mutable e = LocalEffect { start: feat, visited: true }
            let mutable internal: CPUfeatures = 0
            for v in b.values {
                let mutable t = v.type
                if t.is_results() {
                    {
                        let mutable i = 0
                        while i < t.num_fields() {
                            feat |= features(t.field_type(i))
                            i += 1
                        }
                    }
                } else {
                    internal |= features(v.type)
                }
            }
            e.internal = internal
            feat |= internal
            let (branch_effect, taken) = if_effect(b)
            e.end = ([CPUfeatures; 2]) { feat, feat }
            e.end[taken] |= branch_effect
            effects[b.id] = e
            if f.pass.debug > 1 and feat != CPU_NONE {
                f.warnl(b.pos, "%s, block b%v has features %v", b.func.name, b.id, feat)
            }
            b.cp_ufeatures = feat
            f.max_cpu_features |= feat
            i -= 1
        }
    }
    let mutable change = true
    while change {
        change = false
        {
            let mutable i = po.length() - 1
            while i >= 0 {
                let mutable b = po[i]
                if b == f.entry {
                    i -= 1
                    continue
                }
                let mutable feat = CPU_ALL
                for p in b.preds {
                    let pb = p.block()
                    let mutable pi = p.index()
                    if pb.kind != BLOCK_IF {
                        pi = 0
                    }
                    feat &= effects[pb.id].end[pi]
                }
                let mutable e = effects[b.id]
                if feat == e.start {
                    i -= 1
                    continue
                }
                e.start = feat
                effects[b.id] = e
                if f.pass.debug > 1 {
                    f.warnl(b.pos, "%s, block b%v saw predecessor feature change", b.func.name, b.id)
                }
                feat |= e.internal
                if feat == e.end[0] & e.end[1] {
                    i -= 1
                    continue
                }
                let (branch_effect, taken) = if_effect(b)
                e.end = ([CPUfeatures; 2]) { feat, feat }
                e.end[taken] |= branch_effect
                effects[b.id] = e
                b.cp_ufeatures = feat
                if f.pass.debug > 1 {
                    f.warnl(b.pos, "%s, block b%v has new features %v", b.func.name, b.id, feat)
                }
                change = true
                i -= 1
            }
        }
    }
    if f.pass.debug > 0 {
        for b in f.blocks {
            if b.cp_ufeatures != CPU_NONE {
                f.warnl(b.pos, "%s, block b%v has features %v", b.func.name, b.id, b.cp_ufeatures)
            }
        }
    }
}
