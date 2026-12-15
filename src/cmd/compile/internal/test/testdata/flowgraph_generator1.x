// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import strings

let labels: string = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"

function blocks(mutable spec: string) -> ([string], string) {
    let mutable blocks_1: [string] = nil
    let mutable fname_base: string = ""
    spec = strings::to_upper(spec)
    blocks_1 = strings::split(spec, ",")
    fname_base = strings::replace_all(spec, ",", "_")
    return (blocks_1, fname_base)
}

function make_function_from_flow_graph(mutable blocks_1: [Blo], mutable fname: string) -> string {
    let mutable s_1 = ""
    for j in 0..<blocks_1.length() {
        if j == 0 {
            s_1 += ("\nfunc " + fname) + "(x int64) int64 {\n\ty := int64(0)\n\tvar b int64\n\t_ = b"
        } else {
            let mutable l = labels[j..<j + 1]
            let mutable yeq = "\n\t// no y increment"
            if blocks_1[j].inc != 0 {
                yeq = "\n\ty += " + fmt::sprintf("%d", blocks_1[j].inc)
            }
            s_1 += (("\n" + l) + ":\n\tglob = !glob") + yeq
        }
        if blocks_1[j].cond {
            s_1 += (("\n\tb = x & 1\n\tx = x >> 1\n\tif b != 0 {" + "\n\t\tgoto ") + (labels[blocks_1[j].succs[1]] as string)) + "\n\t}"
        }
        s_1 += "\n\tgoto " + (labels[blocks_1[j].succs[0]] as string)
    }
    s_1 += "\nZ:\n\treturn y\n}\n"
    return s_1
}

let graphs: [string] = ([string]) { "Z", "BZ,Z", "B,BZ", "BZ,BZ", "ZB,Z", "B,ZB", "ZB,BZ", "ZB,ZB", "BC,C,Z", "BC,BC,Z", "BC,BC,BZ", "BC,Z,Z", "BC,ZC,Z", "BC,ZC,BZ", "BZ,C,Z", "BZ,BC,Z", "BZ,CZ,Z", "BZ,C,BZ", "BZ,BC,BZ", "BZ,CZ,BZ", "BZ,C,CZ", "BZ,BC,CZ", "BZ,CZ,CZ", "BC,CD,BE,BZ,CZ", "BC,BD,CE,CZ,BZ", "BC,BD,CE,FZ,GZ,F,G", "BC,BD,CE,FZ,GZ,G,F", "BC,DE,BE,FZ,FZ,Z", "BC,DE,BE,FZ,ZF,Z", "BC,DE,BE,ZF,FZ,Z", "BC,DE,EB,FZ,FZ,Z", "BC,ED,BE,FZ,FZ,Z", "CB,DE,BE,FZ,FZ,Z", "CB,ED,BE,FZ,FZ,Z", "BC,ED,EB,FZ,ZF,Z", "CB,DE,EB,ZF,FZ,Z", "CB,ED,EB,FZ,FZ,Z", "BZ,CD,CD,CE,BZ", "EC,DF,FG,ZC,GB,BE,FD", "BH,CF,DG,HE,BF,CG,DH,BZ" }

// blo describes a block in the generated/interpreted code
struct Blo {
    inc: int64,
    cond: boolean,
    succs: [int64; 2],
}

// strings2blocks converts a slice of strings specifying
// successors into a slice of blo encoding the blocks in a
// common form easy to execute or interpret.
function strings2blocks(mutable blocks_1: [string], mutable fname: string, mutable i: integer) -> ([Blo], uint) {
    let mutable bs: [Blo] = nil
    let mutable cond: uint = 0
    bs = ([Blo])::with_length(blocks_1.length())
    let mutable edge = (1 as int64)
    cond = 0
    let mutable k = (0 as uint)
    for (j, s_1) in blocks_1 {
        if j == 0 {
        } else {
            if ((i >> k) & 1) != 0 {
                bs[j].inc = edge
                edge *= 10
            }
            k += 1
        }
        if s_1.length() > 1 {
            bs[j].succs[1] = ((blocks_1[j][1] - 'A') as int64)
            bs[j].cond = true
            cond += 1
        }
        bs[j].succs[0] = ((blocks_1[j][0] - 'A') as int64)
    }
    return (bs, cond)
}

// fmtBlocks writes out the blocks for consumption in the generated test
function fmt_blocks(mutable bs: [Blo]) -> string {
    let mutable s_1 = "[]blo{"
    for b_1 in bs {
        s_1 += fmt::sprintf("blo{inc:%d, cond:%v, succs:[2]int64{%d, %d}},", b_1.inc, b_1.cond, b_1.succs[0], b_1.succs[1])
    }
    s_1 += "}"
    return s_1
}

function main() {
    fmt::printf("// This is a machine-generated test file from flowgraph_generator1.go.\npackage main\nimport \"fmt\"\nvar glob bool\n")
    let mutable s_1 = "var funs []fun = []fun{"
    for g_1 in graphs {
        let (mutable split, mutable fname_base) = blocks(g_1)
        let mutable nconfigs = 1 << ((split.length() - 1) as uint)
        {
            let mutable i = 0
            while i < nconfigs {
                let mutable fname = fname_base + fmt::sprintf("%b", i)
                let (mutable bs, mutable k) = strings2blocks(split, fname, i)
                fmt::printf("%s", make_function_from_flow_graph(bs, fname))
                s_1 += ((((("\n\t\t{f:" + fname) + ", maxin:") + fmt::sprintf("%d", 1 << k)) + ", blocks:") + fmt_blocks(bs)) + "},"
                i += 1
            }
        }
    }
    s_1 += "}\n"
    fmt::printf("%s", "\ntype blo struct {\n\tinc   int64\n\tcond  bool\n\tsuccs [2]int64\n}\ntype fun struct {\n\tf      func(int64) int64\n\tmaxin  int64\n\tblocks []blo\n}\n")
    fmt::printf("%s", s_1)
    fmt::printf("%s", "\nfunc interpret(blocks []blo, x int64) (int64, bool) {\n\ty := int64(0)\n\tlast := int64(25) // 'Z'-'A'\n\tj := int64(0)\n\tfor i := 0; i < 4*len(blocks); i++ {\n\t\tb := blocks[j]\n\t\ty += b.inc\n\t\tnext := b.succs[0]\n\t\tif b.cond {\n\t\t\tc := x&1 != 0\n\t\t\tx = x>>1\n\t\t\tif c {\n\t\t\t\tnext = b.succs[1]\n\t\t\t}\n\t\t}\n\t\tif next == last {\n\t\t\treturn y, true\n\t\t}\n\t\tj = next\n\t}\n\treturn -1, false\n}\n\nfunc main() {\n\tsum := int64(0)\n\tfor i, f := range funs {\n\t\tfor x := int64(0); x < 16*f.maxin; x++ {\n\t\t\ty, ok := interpret(f.blocks, x)\n\t\t\tif ok {\n\t\t\t\tyy := f.f(x)\n\t\t\t\tif y != yy {\n\t\t\t\t\tfmt.Printf(\"y(%d) != yy(%d), x=%b, i=%d, blocks=%v\\n\", y, yy, x, i, f.blocks)\n\t\t\t\t\treturn\n\t\t\t\t}\n\t\t\t\tsum += y\n\t\t\t}\n\t\t}\n\t}\n//\tfmt.Printf(\"Sum of all returns over all terminating inputs is %d\\n\", sum)\n}\n")
}
