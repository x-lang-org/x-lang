// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/arch/x86/x86asm/intel.go
module x86asm

import fmt
import strings

// intel_syntax returns the Intel assembler syntax for the instruction, as defined by Intel's XED tool.
export function intel_syntax(mutable inst: Inst, pc: uint64, mutable symname: SymLookup) -> string {
    if symname == nil {
        symname = function(_: uint64) -> (string, uint64) {
            return ("", 0)
        }
    }
    let mutable iargs: [Arg] = nil
    for a in inst.args {
        if a == nil {
            break
        }
        iargs = iargs.appending(a)
    }
    when inst.op is {
        INSB | INSD | INSW | OUTSB | OUTSD | OUTSW | LOOPNE | JCXZ | JECXZ | JRCXZ | LOOP | LOOPE | MOV | XLATB => {
            if inst.op == MOV and (inst.opcode >> 16) & 0xFFFC != 0x0F20 {
                break
            }
            for (i, p) in inst.prefix {
                if p & 0xFF == PREFIX_ADDR_SIZE {
                    inst.prefix[i] &= ~(PREFIX_IMPLICIT as Prefix)
                }
            }
        }
    }
    when inst.op is {
        MOV => {
            let (dst, _) = try_as<Reg>(inst.args[0])
            let (mutable src, _) = try_as<Reg>(inst.args[1])
            if ES <= dst and dst <= GS and EAX <= src and src <= R15_L {
                src -= EAX - AX
                iargs[1] = src
            }
            if ES <= dst and dst <= GS and RAX <= src and src <= R15 {
                src -= RAX - AX
                iargs[1] = src
            }
            if (inst.opcode >> 24) & ~(3 as uint32) == 0xA0 {
                for (i, p) in inst.prefix {
                    if p & 0xFF == PREFIX_ADDR_SIZE {
                        inst.prefix[i] |= PREFIX_IMPLICIT
                    }
                }
            }
        }
    }
    when inst.op is {
        AAM | AAD => {
            {
                let (imm, ok) = try_as<Imm>(iargs[0])
                if ok {
                    if inst.data_size == 32 {
                        iargs[0] = imm as int8 as uint32 as Imm
                    } else if inst.data_size == 16 {
                        iargs[0] = imm as int8 as uint16 as Imm
                    }
                }
            }
        }
        PUSH => {
            {
                let (imm, ok) = try_as<Imm>(iargs[0])
                if ok {
                    iargs[0] = imm as uint32 as Imm
                }
            }
        }
    }
    for p in inst.prefix {
        if p & PREFIX_IMPLICIT != 0 {
            for (j, pj) in inst.prefix {
                if pj & 0xFF == p & 0xFF {
                    inst.prefix[j] |= PREFIX_IMPLICIT
                }
            }
        }
    }
    if inst.op != 0 {
        for (i, p) in inst.prefix {
            when p & ~(PREFIX_IGNORED as Prefix) is {
                PREFIX_DATA16 | PREFIX_DATA32 | PREFIX_CS | PREFIX_DS | PREFIX_ES | PREFIX_SS => {
                    inst.prefix[i] |= PREFIX_IMPLICIT
                }
            }
            if p.is_rex() {
                inst.prefix[i] |= PREFIX_IMPLICIT
            }
            if p.is_vex() {
                if p == PREFIX_VEX3_BYTES {
                    inst.prefix[i + 2] |= PREFIX_IMPLICIT
                }
                inst.prefix[i] |= PREFIX_IMPLICIT
                inst.prefix[i + 1] |= PREFIX_IMPLICIT
            }
            if p.is_evex() {
                inst.prefix[i] |= PREFIX_IMPLICIT
                inst.prefix[i + 1] |= PREFIX_IMPLICIT
                inst.prefix[i + 2] |= PREFIX_IMPLICIT
                inst.prefix[i + 3] |= PREFIX_IMPLICIT
            }
        }
    }
    if is_loop[inst.op] or inst.op == JCXZ or inst.op == JECXZ or inst.op == JRCXZ {
        for (i, p) in inst.prefix {
            if p == PREFIX_PT or p == PREFIX_PN {
                inst.prefix[i] |= PREFIX_IMPLICIT
            }
        }
    }
    when inst.op is {
        AAA | AAS | CBW | CDQE | CLC | CLD | CLI | CLTS | CMC | CPUID | CQO | CWD | DAA | DAS | FDECSTP | FINCSTP | FNCLEX | FNINIT | FNOP | FWAIT | HLT | ICEBP | INSB | INSD | INSW | INT | INTO | INVD | IRET | IRETQ | LAHF | LEAVE | LRET | MONITOR | MWAIT | NOP | OUTSB | OUTSD | OUTSW | PAUSE | POPA | POPF | POPFQ | PUSHA | PUSHF | PUSHFQ | RDMSR | RDPMC | RDTSC | RDTSCP | RET | RSM | SAHF | STC | STD | STI | SYSENTER | SYSEXIT | SYSRET | UD2 | WBINVD | WRMSR | XEND | XLATB | XTEST => {
            if inst.op == NOP and inst.opcode >> 24 != 0x90 {
                break
            }
            if inst.op == RET and inst.opcode >> 24 != 0xC3 {
                break
            }
            if inst.op == INT and inst.opcode >> 24 != 0xCC {
                break
            }
            if inst.op == LRET and inst.opcode >> 24 != 0xcb {
                break
            }
            for (i, p) in inst.prefix {
                if p & 0xFF == PREFIX_DATA_SIZE {
                    inst.prefix[i] &= ~((PREFIX_IMPLICIT | PREFIX_IGNORED) as Prefix)
                }
            }
        }
        0 => {
        }
    }
    when inst.op is {
        INSB | INSD | INSW | OUTSB | OUTSD | OUTSW | MONITOR | MWAIT | XLATB => {
            iargs = nil
        }
        STOSB | STOSW | STOSD | STOSQ => {
            iargs = iargs[..<1]
        }
        LODSB | LODSW | LODSD | LODSQ | SCASB | SCASW | SCASD | SCASQ => {
            iargs = iargs[1..]
        }
    }
    const HAVE_DATA16 = 1
    const HAVE_DATA32 = 2
    const HAVE_ADDR16 = 4
    const HAVE_ADDR32 = 8
    const HAVE_XACQUIRE = 16
    const HAVE_XRELEASE = 32
    const HAVE_LOCK = 64
    const HAVE_HINT_TAKEN = 128
    const HAVE_HINT_NOT_TAKEN = 256
    const HAVE_BND = 512
    let mutable prefix_bits: uint32 = 0
    let mutable prefix = ""
    for p in inst.prefix {
        if p == 0 {
            break
        }
        if p & 0xFF == 0xF3 {
            prefix_bits &= ~(HAVE_BND as uint32)
        }
        if p & (PREFIX_IMPLICIT | PREFIX_IGNORED) != 0 {
            continue
        }
        when p is {
            PREFIX_CS | PREFIX_DS | PREFIX_ES | PREFIX_FS | PREFIX_GS | PREFIX_SS => {
                if inst.op == 0 {
                    prefix += strings::to_lower(p.string()) + " "
                }
            }
            PREFIX_REPN => {
                prefix += "repne "
            }
            PREFIX_LOCK => {
                prefix_bits |= HAVE_LOCK
            }
            PREFIX_DATA16 | PREFIX_DATA_SIZE => {
                prefix_bits |= HAVE_DATA16
            }
            PREFIX_DATA32 => {
                prefix_bits |= HAVE_DATA32
            }
            PREFIX_ADDR_SIZE | PREFIX_ADDR16 => {
                prefix_bits |= HAVE_ADDR16
            }
            PREFIX_ADDR32 => {
                prefix_bits |= HAVE_ADDR32
            }
            PREFIX_XACQUIRE => {
                prefix_bits |= HAVE_XACQUIRE
            }
            PREFIX_XRELEASE => {
                prefix_bits |= HAVE_XRELEASE
            }
            PREFIX_PT => {
                prefix_bits |= HAVE_HINT_TAKEN
            }
            PREFIX_PN => {
                prefix_bits |= HAVE_HINT_NOT_TAKEN
            }
            PREFIX_BND => {
                prefix_bits |= HAVE_BND
            }
            _ => {
                prefix += strings::to_lower(p.string()) + " "
            }
        }
    }
    when inst.op is {
        JMP => {
            if inst.opcode >> 24 == 0xEB {
                prefix_bits &= ~(HAVE_BND as uint32)
            }
        }
        RET | LRET => {
            prefix_bits &= ~((HAVE_DATA16 | HAVE_DATA32) as uint32)
        }
    }
    if prefix_bits & HAVE_XACQUIRE != 0 {
        prefix += "xacquire "
    }
    if prefix_bits & HAVE_XRELEASE != 0 {
        prefix += "xrelease "
    }
    if prefix_bits & HAVE_LOCK != 0 {
        prefix += "lock "
    }
    if prefix_bits & HAVE_BND != 0 {
        prefix += "bnd "
    }
    if prefix_bits & HAVE_HINT_TAKEN != 0 {
        prefix += "hint-taken "
    }
    if prefix_bits & HAVE_HINT_NOT_TAKEN != 0 {
        prefix += "hint-not-taken "
    }
    if prefix_bits & HAVE_ADDR16 != 0 {
        prefix += "addr16 "
    }
    if prefix_bits & HAVE_ADDR32 != 0 {
        prefix += "addr32 "
    }
    if prefix_bits & HAVE_DATA16 != 0 {
        prefix += "data16 "
    }
    if prefix_bits & HAVE_DATA32 != 0 {
        prefix += "data32 "
    }
    if inst.op == 0 {
        if prefix == "" {
            return "<no instruction>"
        }
        return prefix[..<prefix.length() - 1]
    }
    let mutable args: [string] = nil
    for (i, a) in iargs {
        if a == nil {
            break
        }
        let mutable arg_str = intel_arg(&inst, pc, symname, a)
        if i == 1 {
            let (r, ok) = try_as<Reg>(a)
            if ok and K1 <= r and r <= K7 {
                if not strings::has_prefix(inst.op.string(), "K") {
                    let is_pf = strings::has_prefix(inst.op.string(), "VGATHERPF") or strings::has_prefix(inst.op.string(), "VSCATTERPF")
                    if is_pf {
                        args = [fmt::sprintf("{%s}", arg_str)].extend(args)
                    } else if args.length() > 0 {
                        args[args.length() - 1] += fmt::sprintf(" {%s}", arg_str)
                        if inst.zeroing {
                            args[args.length() - 1] += " {z}"
                        }
                    }
                    continue
                }
            } else if ok and r == K0 {
                if not strings::has_prefix(inst.op.string(), "K") {
                    let is_pf = strings::has_prefix(inst.op.string(), "VGATHERPF") or strings::has_prefix(inst.op.string(), "VSCATTERPF")
                    if is_pf {
                        args = [fmt::sprintf("{%s}", arg_str)].extend(args)
                    } else if inst.zeroing and args.length() > 0 {
                        args[args.length() - 1] += " {z}"
                    }
                    continue
                }
            }
        }
        {
            let (_, ok) = try_as<Mem>(a)
            if ok and inst.broadcast and args.length() > 0 {
                {
                    let (dst_reg, ok) = try_as<Reg>(iargs[0])
                    if ok {
                        let mutable v_bytes: integer = 0
                        if X0 <= dst_reg and dst_reg <= X31 {
                            v_bytes = 16
                        } else if Y0 <= dst_reg and dst_reg <= Y31 {
                            v_bytes = 32
                        } else if Z0 <= dst_reg and dst_reg <= Z31 {
                            v_bytes = 64
                        }
                        if v_bytes > 0 and inst.mem_bytes > 0 {
                            arg_str += fmt::sprintf("{1to%d}", v_bytes / inst.mem_bytes)
                        }
                    }
                }
            }
        }
        args = args.appending(arg_str)
    }
    let mutable op: string = ""
    when inst.op is {
        NOP => {
            if inst.opcode >> 24 == 0x0F {
                if inst.data_size == 16 {
                    args = args.appending("ax")
                } else {
                    args = args.appending("eax")
                }
            }
        }
        BLENDVPD | BLENDVPS | PBLENDVB => {
            args = args[..<2]
        }
        INT => {
            if inst.opcode >> 24 == 0xCC {
                args = nil
                op = "int3"
            }
        }
        LCALL | LJMP => {
            if args.length() == 2 {
                (args[0], args[1]) = (args[1], args[0])
            }
        }
        VCMPPD | VCMPPS | VCMPSD | VCMPSS | VCMPPH | VCMPSH | VCMPBF16 => {
            {
                let mutable i = inst.args.length() - 1
                while i >= 0 {
                    {
                        let (imm, ok) = try_as<Imm>(inst.args[i])
                        if ok {
                            if 0 <= imm and imm < 8 {
                                args = args[..<args.length() - 1]
                                let mutable base_op = intel_op[inst.op]
                                if base_op == "" {
                                    base_op = strings::to_lower(inst.op.string())
                                }
                                op = "v" + cmpps_ops[imm] + base_op[4..]
                            }
                            break
                        }
                    }
                    if inst.args[i] != nil {
                        break
                    }
                    i -= 1
                }
            }
        }
        FCHS | FABS | FTST | FLDPI | FLDL2_E | FLDLG2 | F2_XM1 | FXAM | FLD1 | FLDL2_T | FSQRT | FRNDINT | FCOS | FSIN => {
            if args.length() == 0 {
                args = args.appending("st0")
            }
        }
        FPTAN | FSINCOS | FUCOMPP | FCOMPP | FYL2_X | FPATAN | FXTRACT | FPREM1 | FPREM | FYL2_XP1 | FSCALE => {
            if args.length() == 0 {
                args = ["st0", "st1"]
            }
        }
        FST | FSTP | FISTTP | FIST | FISTP | FBSTP => {
            if args.length() == 1 {
                args = args.appending("st0")
            }
        }
        FLD | FXCH | FCOM | FCOMP | FIADD | FIMUL | FICOM | FICOMP | FISUBR | FIDIV | FUCOM | FUCOMP | FILD | FBLD | FADD | FMUL | FSUB | FSUBR | FISUB | FDIV | FDIVR | FIDIVR => {
            if args.length() == 1 {
                args = ["st0", args[0]]
            }
        }
        MASKMOVDQU | MASKMOVQ | XLATB | OUTSB | OUTSW | OUTSD => {
            label 'fix_segment:
            let mutable i = inst.prefix.length() - 1
            while i >= 0 {
                let p = inst.prefix[i] & 0xFF
                when p is {
                    PREFIX_CS | PREFIX_ES | PREFIX_FS | PREFIX_GS | PREFIX_SS => {
                        if inst.mode != 64 or p == PREFIX_FS or p == PREFIX_GS {
                            args = args.appending(strings::to_lower((inst.prefix[i] & 0xFF).string()))
                            break 'fix_segment
                        }
                    }
                    PREFIX_DS => {
                        if inst.mode != 64 {
                            break 'fix_segment
                        }
                    }
                }
                i -= 1
            }
        }
    }
    if inst.sae {
        if has_rc(inst.op) {
            when inst.rounding is {
                0 => {
                    args = args.appending("{rn-sae}")
                }
                1 => {
                    args = args.appending("{rd-sae}")
                }
                2 => {
                    args = args.appending("{ru-sae}")
                }
                3 => {
                    args = args.appending("{rz-sae}")
                }
            }
        } else {
            args = args.appending("{sae}")
        }
    }
    if op == "" {
        op = intel_op[inst.op]
    }
    if op == "" {
        op = strings::to_lower(inst.op.string())
    }
    if args != nil {
        op += " " + strings::join(args, ", ")
    }
    return prefix + op
}

function intel_arg(inst: &Inst, pc: uint64, symname: SymLookup, arg: Arg) -> string {
    when arg is {
        Imm as a => {
            if (inst.op == MOV or inst.op == PUSH) and inst.data_size == 32 {
                {
                    let (s, base) = symname(a as uint64)
                    if s != "" {
                        let mutable suffix = ""
                        if a as uint64 != base {
                            suffix = fmt::sprintf("%+d", (a as uint64) - base)
                        }
                        return fmt::sprintf("$%s%s", s, suffix)
                    }
                }
            }
            if inst.mode == 32 {
                return fmt::sprintf("%#x", a as uint32)
            }
            if a as int32 as Imm == a {
                return fmt::sprintf("%#x", a as int64)
            }
            return fmt::sprintf("%#x", a as uint64)
        }
        Mem as a => {
            if a.base == EIP {
                a.base = RIP
            }
            let mutable prefix = ""
            when inst.mem_bytes is {
                1 => {
                    prefix = "byte "
                }
                2 => {
                    prefix = "word "
                }
                4 => {
                    prefix = "dword "
                }
                8 => {
                    prefix = "qword "
                }
                16 => {
                    prefix = "xmmword "
                }
                32 => {
                    prefix = "ymmword "
                }
                64 => {
                    prefix = "zmmword "
                }
            }
            if is_vsib(inst.op) {
                when inst.op is {
                    VPGATHERDD | VPSCATTERDD | VPGATHERQD | VPSCATTERQD | VGATHERDPS | VSCATTERDPS | VGATHERQPS | VSCATTERQPS | VGATHERPF0_DPS | VGATHERPF1_DPS | VSCATTERPF0_DPS | VSCATTERPF1_DPS | VGATHERPF0_QPS | VGATHERPF1_QPS | VSCATTERPF0_QPS | VSCATTERPF1_QPS => {
                        prefix = "dword "
                    }
                    VPGATHERDQ | VPSCATTERDQ | VPGATHERQQ | VPSCATTERQQ | VGATHERDPD | VSCATTERDPD | VGATHERQPD | VSCATTERQPD | VGATHERPF0_DPD | VGATHERPF1_DPD | VSCATTERPF0_DPD | VSCATTERPF1_DPD | VGATHERPF0_QPD | VGATHERPF1_QPD | VSCATTERPF0_QPD | VSCATTERPF1_QPD => {
                        prefix = "qword "
                    }
                }
            }
            when inst.op is {
                INVLPG => {
                    prefix = "byte "
                }
                STOSB | MOVSB | CMPSB | LODSB | SCASB => {
                    prefix = "byte "
                }
                STOSW | MOVSW | CMPSW | LODSW | SCASW => {
                    prefix = "word "
                }
                STOSD | MOVSD | CMPSD | LODSD | SCASD => {
                    prefix = "dword "
                }
                STOSQ | MOVSQ | CMPSQ | LODSQ | SCASQ => {
                    prefix = "qword "
                }
                LAR => {
                    prefix = "word "
                }
                BOUND => {
                    if inst.mode == 32 {
                        prefix = "qword "
                    } else {
                        prefix = "dword "
                    }
                }
                PREFETCHW | PREFETCHNTA | PREFETCHT0 | PREFETCHT1 | PREFETCHT2 | CLFLUSH => {
                    prefix = "zmmword "
                }
            }
            when inst.op is {
                MOVSB | MOVSW | MOVSD | MOVSQ | CMPSB | CMPSW | CMPSD | CMPSQ | STOSB | STOSW | STOSD | STOSQ | SCASB | SCASW | SCASD | SCASQ | LODSB | LODSW | LODSD | LODSQ => {
                    when a.base is {
                        DI | EDI | RDI => {
                            if a.segment == ES {
                                a.segment = 0
                            }
                        }
                        SI | ESI | RSI => {
                            if a.segment == DS {
                                a.segment = 0
                            }
                        }
                    }
                }
                LEA => {
                    a.segment = 0
                }
                _ => {
                    when a.base is {
                        SP | ESP | RSP | BP | EBP | RBP => {
                            if a.segment == SS {
                                a.segment = 0
                            }
                        }
                        _ => {
                            if a.segment == DS {
                                a.segment = 0
                            }
                        }
                    }
                }
            }
            if inst.mode == 64 and a.segment != FS and a.segment != GS {
                a.segment = 0
            }
            prefix += "ptr "
            {
                let (s, disp) = mem_arg_to_symbol(a, pc, inst.len, symname)
                if s != "" {
                    let mutable suffix = ""
                    if disp != 0 {
                        suffix = fmt::sprintf("%+d", disp)
                    }
                    return prefix + fmt::sprintf("[%s%s]", s, suffix)
                }
            }
            if a.segment != 0 {
                prefix += strings::to_lower(a.segment.string()) + ":"
            }
            prefix += "["
            if a.base != 0 {
                prefix += intel_arg(inst, pc, symname, a.base)
            }
            if a.scale != 0 and a.index != 0 {
                if a.base != 0 {
                    prefix += "+"
                }
                if a.scale == 1 {
                    if inst.addr_size == 16 or inst.op.string() == "VMOVNTDQA" {
                        prefix += fmt::sprintf("%s*1", intel_arg(inst, pc, symname, a.index))
                    } else if a.base == 0 and ((X0 <= a.index and a.index <= Z31) or (M0 <= a.index and a.index <= M7)) {
                        prefix += fmt::sprintf("1*%s", intel_arg(inst, pc, symname, a.index))
                    } else {
                        prefix += fmt::sprintf("%s", intel_arg(inst, pc, symname, a.index))
                    }
                } else {
                    prefix += fmt::sprintf("%d*%s", a.scale, intel_arg(inst, pc, symname, a.index))
                }
            }
            if a.disp != 0 {
                if prefix[prefix.length() - 1] == '[' and (a.disp >= 0 or a.disp as int32 as int64 != a.disp) {
                    prefix += fmt::sprintf("%#x", a.disp as uint64)
                } else {
                    prefix += fmt::sprintf("%+#x", a.disp)
                }
            }
            prefix += "]"
            return prefix
        }
        Rel as a => {
            if pc == 0 {
                return fmt::sprintf(".%+#x", a as int64)
            } else {
                let addr = pc + (inst.len as uint64) + (a as uint64)
                {
                    let (s, base) = symname(addr)
                    if s != "" and addr == base {
                        return fmt::sprintf("%s", s)
                    } else {
                        let addr = pc + (inst.len as uint64) + (a as uint64)
                        return fmt::sprintf("%#x", addr)
                    }
                }
            }
        }
        Reg as a => {
            if a as integer < intel_reg.length() and intel_reg[a] != "" {
                return intel_reg[a]
            }
        }
    }
    return strings::to_lower(arg.string())
}

let intel_op = {
    JAE: "jnb",
    JA: "jnbe",
    JGE: "jnl",
    JNE: "jnz",
    JG: "jnle",
    JE: "jz",
    SETAE: "setnb",
    SETA: "setnbe",
    SETGE: "setnl",
    SETNE: "setnz",
    SETG: "setnle",
    SETE: "setz",
    CMOVAE: "cmovnb",
    CMOVA: "cmovnbe",
    CMOVGE: "cmovnl",
    CMOVNE: "cmovnz",
    CMOVG: "cmovnle",
    CMOVE: "cmovz",
    LCALL: "call far",
    LJMP: "jmp far",
    LRET: "ret far",
    ICEBP: "int1",
    MOVSD_XMM: "movsd",
    XLATB: "xlat",
}

let intel_reg: [string; 192] = [
    "", "", "", "", "", "", "", "", "", "spl", "bpl", "sil", "dil", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "r8d", "r9d", "r10d", "r11d", "r12d", "r13d", "r14d", "r15d", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "st0", "st1", "st2", "st3", "st4",
    "st5", "st6", "st7", "mmx0", "mmx1", "mmx2", "mmx3", "mmx4", "mmx5", "mmx6", "mmx7",
    "xmm0", "xmm1", "xmm2", "xmm3", "xmm4", "xmm5", "xmm6", "xmm7", "xmm8", "xmm9", "xmm10",
    "xmm11", "xmm12", "xmm13", "xmm14", "xmm15", "xmm16", "xmm17", "xmm18", "xmm19", "xmm20",
    "xmm21", "xmm22", "xmm23", "xmm24", "xmm25", "xmm26", "xmm27", "xmm28", "xmm29", "xmm30",
    "xmm31", "ymm0", "ymm1", "ymm2", "ymm3", "ymm4", "ymm5", "ymm6", "ymm7", "ymm8", "ymm9",
    "ymm10", "ymm11", "ymm12", "ymm13", "ymm14", "ymm15", "ymm16", "ymm17", "ymm18", "ymm19",
    "ymm20", "ymm21", "ymm22", "ymm23", "ymm24", "ymm25", "ymm26", "ymm27", "ymm28", "ymm29",
    "ymm30", "ymm31", "zmm0", "zmm1", "zmm2", "zmm3", "zmm4", "zmm5", "zmm6", "zmm7", "zmm8",
    "zmm9", "zmm10", "zmm11", "zmm12", "zmm13", "zmm14", "zmm15", "zmm16", "zmm17", "zmm18",
    "zmm19", "zmm20", "zmm21", "zmm22", "zmm23", "zmm24", "zmm25", "zmm26", "zmm27", "zmm28",
    "zmm29", "zmm30", "zmm31", "k0", "k1", "k2", "k3", "k4", "k5", "k6", "k7"
]
