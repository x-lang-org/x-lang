// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/arch/x86/x86asm/gnu.go
module x86asm

import fmt
import strings

// gnu_syntax returns the GNU assembler syntax for the instruction, as defined by GNU binutils.
// This general form is often called “AT&T syntax” as a reference to AT&T System V Unix.
export function gnu_syntax(mutable inst: Inst, pc: uint64, mutable symname: SymLookup) -> string {
    if symname == nil {
        symname = function(_: uint64) -> (string, uint64) {
            return ("", 0)
        }
    }
    when inst.op is {
        FDIV | FDIVR | FSUB | FSUBR | FDIVP | FDIVRP | FSUBP | FSUBRP => {
            let (_, reg1) = try_as<Reg>(inst.args[0])
            let (_, reg2) = try_as<Reg>(inst.args[1])
            if reg1 and reg2 and (inst.opcode >> 24 == 0xDC or inst.opcode >> 24 == 0xDE) {
                when inst.op is {
                    FDIV => {
                        inst.op = FDIVR
                    }
                    FDIVR => {
                        inst.op = FDIV
                    }
                    FSUB => {
                        inst.op = FSUBR
                    }
                    FSUBR => {
                        inst.op = FSUB
                    }
                    FDIVP => {
                        inst.op = FDIVRP
                    }
                    FDIVRP => {
                        inst.op = FDIVP
                    }
                    FSUBP => {
                        inst.op = FSUBRP
                    }
                    FSUBRP => {
                        inst.op = FSUBP
                    }
                }
            }
        }
        MOVNTSD => {
            if count_prefix(&inst, 0xF3) > 0 {
                let mutable found = false
                {
                    let mutable i = inst.prefix.length() - 1
                    while i >= 0 {
                        when inst.prefix[i] & 0xFF is {
                            0xF3 => {
                                if not found {
                                    found = true
                                    inst.prefix[i] |= PREFIX_IMPLICIT
                                }
                            }
                            0xF2 => {
                                inst.prefix[i] &= ~(PREFIX_IMPLICIT as Prefix)
                            }
                        }
                        i -= 1
                    }
                }
                inst.op = MOVNTSS
            }
        }
    }
    when inst.op is {
        MONITOR => {
            inst.args[0] = EDX
            inst.args[1] = ECX
            inst.args[2] = EAX
            if inst.addr_size == 16 {
                inst.args[2] = AX
            }
        }
        MWAIT => {
            if inst.mode == 64 {
                inst.args[0] = RCX
                inst.args[1] = RAX
            } else {
                inst.args[0] = ECX
                inst.args[1] = EAX
            }
        }
    }
    when inst.op is {
        CRC32 => {
            if count_prefix(&inst, 0xF2) > 1 {
                unmark_implicit(&inst, 0xF2)
                mark_last_implicit(&inst, 0xF2)
            }
            unmark_implicit(&inst, PREFIX_DATA_SIZE)
            mark_last_implicit(&inst, PREFIX_DATA_SIZE)
        }
        CVTSI2_SD | CVTSI2_SS => {
            if not is_mem(inst.args[1]) {
                mark_last_implicit(&inst, PREFIX_DATA_SIZE)
            }
        }
        CVTSD2_SI | CVTSS2_SI | CVTTSD2_SI | CVTTSS2_SI | ENTER | FLDENV | FNSAVE | FNSTENV | FRSTOR | LGDT | LIDT | LRET | POP | PUSH | RET | SGDT | SIDT | SYSRET | XBEGIN => {
            mark_last_implicit(&inst, PREFIX_DATA_SIZE)
        }
        LOOP | LOOPE | LOOPNE | MONITOR => {
            mark_last_implicit(&inst, PREFIX_ADDR_SIZE)
        }
        MOV => {
            let (dst, _) = try_as<Reg>(inst.args[0])
            let (src, _) = try_as<Reg>(inst.args[1])
            if (ES <= src and src <= GS and is_mem(inst.args[0])) or (ES <= dst and dst <= GS and is_mem(inst.args[1])) {
                unmark_implicit(&inst, PREFIX_DATA_SIZE)
            }
        }
        MOVDQU => {
            if count_prefix(&inst, 0xF3) > 1 {
                unmark_implicit(&inst, 0xF3)
                mark_last_implicit(&inst, 0xF3)
            }
        }
        MOVQ2_DQ => {
            mark_last_implicit(&inst, PREFIX_DATA_SIZE)
        }
        SLDT | SMSW | STR | FXRSTOR | XRSTOR | XSAVE | XSAVEOPT | CMPXCHG8_B => {
            if is_mem(inst.args[0]) {
                unmark_implicit(&inst, PREFIX_DATA_SIZE)
            }
        }
        SYSEXIT => {
            unmark_implicit(&inst, PREFIX_DATA_SIZE)
        }
    }
    if is_cond_jmp[inst.op] or is_loop[inst.op] or inst.op == JCXZ or inst.op == JECXZ or inst.op == JRCXZ {
        if count_prefix(&inst, PREFIX_CS) > 0 and count_prefix(&inst, PREFIX_DS) > 0 {
            for (i, p) in inst.prefix {
                when p & 0xFFF is {
                    PREFIX_PN | PREFIX_PT => {
                        inst.prefix[i] &= 0xF0FF
                    }
                }
            }
        }
    }
    if inst.op == MOV {
        let mutable have_repn = false
        {
            let mutable i = inst.prefix.length() - 1
            while i >= 0 {
                when inst.prefix[i] & ~(PREFIX_IGNORED as Prefix) is {
                    PREFIX_REPN => {
                        have_repn = true
                    }
                    PREFIX_XRELEASE => {
                        if have_repn {
                            inst.prefix[i] = PREFIX_REP
                        }
                    }
                }
                i -= 1
            }
        }
    }
    let mutable have_xa = false
    let mutable have_xr = false
    {
        let mutable i = inst.prefix.length() - 1
        while i >= 0 {
            when inst.prefix[i] & ~(PREFIX_IGNORED as Prefix) is {
                PREFIX_XRELEASE => {
                    if not have_xr {
                        have_xr = true
                    } else {
                        inst.prefix[i] = PREFIX_REP
                    }
                }
                PREFIX_XACQUIRE => {
                    if not have_xa {
                        have_xa = true
                    } else {
                        inst.prefix[i] = PREFIX_REPN
                    }
                }
            }
            i -= 1
        }
    }
    let mutable op = strings::to_lower(inst.op.string())
    {
        let alt = gnu_op[inst.op]
        if alt != "" {
            op = alt
        }
    }
    let mutable need_suffix = true
    label 'suffix_loop:
    for (i, a) in inst.args {
        if a == nil {
            break
        }
        when a is {
            Reg as a => {
                when inst.op is {
                    MOVSX | MOVZX => {
                        continue
                    }
                    SHL | SHR | RCL | RCR | ROL | ROR | SAR => {
                        if i == 1 {
                            continue
                        }
                    }
                    CRC32 => {
                        continue
                    }
                    PUSH | POP => {
                        if ES <= a and a <= GS {
                            continue
                        }
                    }
                    CVTSI2_SD | CVTSI2_SS => {
                        if X0 <= a and a <= X15 {
                            continue
                        }
                    }
                }
                if (AL <= a and a <= R15) or (ES <= a and a <= GS) or (X0 <= a and a <= Z31) or (M0 <= a and a <= M7) or (K0 <= a and a <= K7) {
                    need_suffix = false
                    break 'suffix_loop
                }
            }
        }
    }
    if need_suffix {
        when inst.op is {
            CMPXCHG8_B | FLDCW | FNSTCW | FNSTSW | LDMXCSR | LLDT | LMSW | LTR | PCLMULQDQ | SETA | SETAE | SETB | SETBE | SETE | SETG | SETGE | SETL | SETLE | SETNE | SETNO | SETNP | SETNS | SETO | SETP | SETS | SLDT | SMSW | STMXCSR | STR | VERR | VERW | VLDMXCSR | VSTMXCSR => {
            }
            CRC32 => {
                op += byte_size_suffix(arg_bytes(&inst, inst.args[1]))
            }
            LGDT | LIDT | SGDT | SIDT => {
                op += byte_size_suffix(inst.data_size / 8)
            }
            MOVZX | MOVSX => {
                op = op[..<4] + byte_size_suffix(arg_bytes(&inst, inst.args[1])) + byte_size_suffix(arg_bytes(&inst, inst.args[0]))
            }
            LOOP | LOOPE | LOOPNE => {
                if inst.addr_size == 16 {
                    op += "w"
                }
            }
            CALL | ENTER | JMP | LCALL | LEAVE | LJMP | LRET | RET | SYSRET | XBEGIN => {
                if inst.opcode >> 24 == 0xEB {
                    break
                }
                if inst.data_size == 16 and inst.mode != 16 {
                    mark_last_implicit(&inst, PREFIX_DATA_SIZE)
                    op += "w"
                } else if inst.mode == 64 {
                    op += "q"
                }
            }
            FRSTOR | FNSAVE | FNSTENV | FLDENV => {
                if inst.data_size == 16 {
                    op += "s"
                }
            }
            PUSH | POP => {
                if mark_last_implicit(&inst, PREFIX_DATA_SIZE) {
                    op += byte_size_suffix(inst.data_size / 8)
                } else if inst.mode == 64 {
                    op += "q"
                } else {
                    op += byte_size_suffix(inst.mem_bytes)
                }
            }
            _ => {
                if is_float(inst.op) {
                    when inst.mem_bytes is {
                        4 => {
                            if is_float_int(inst.op) {
                                op += "l"
                            } else {
                                op += "s"
                            }
                        }
                        8 => {
                            if is_float_int(inst.op) {
                                op += "ll"
                            } else {
                                op += "l"
                            }
                        }
                        _ => {
                            if (inst.op == FLD or inst.op == FSTP) and is_mem(inst.args[0]) {
                                op += "t"
                            }
                        }
                    }
                    break
                }
                op += byte_size_suffix(inst.mem_bytes)
            }
        }
    }
    let mutable is_vex_or_evex = false
    for p in inst.prefix {
        if p.is_vex() or p & 0xFF == 0x62 {
            is_vex_or_evex = true
            break
        }
    }
    if is_vex_or_evex {
        let mutable has_mem = false
        for a in inst.args {
            {
                let (_, ok) = try_as<Mem>(a)
                if ok {
                    has_mem = true
                    break
                }
            }
        }
        if has_mem {
            if inst.op == VFPCLASSPD or inst.op == VFPCLASSPS or inst.op == VCVTTPD2_DQ or inst.op == VCVTTPD2_UDQ or inst.op == VCVTTPD2_QQ or inst.op == VCVTTPD2_UQQ or inst.op == VCVTPD2_DQ or inst.op == VCVTPD2_UDQ or inst.op == VCVTPD2_QQ or inst.op == VCVTPD2_UQQ or inst.op == VCVTPD2_PS {
                let mutable vex_l = 0
                let mutable is_evex = false
                for (i, p) in inst.prefix {
                    if p.is_evex() and i + 3 < inst.prefix.length() and inst.prefix[i + 3] != 0 {
                        vex_l = (((inst.prefix[i + 3] & 0xFF) >> 5) as integer) & 3
                        is_evex = true
                        break
                    } else if p.is_vex() and i + 2 < inst.prefix.length() {
                        if p & 0xFF == 0xC4 {
                            vex_l = (((inst.prefix[i + 2] & 0xFF) >> 2) as integer) & 1
                        } else if p & 0xFF == 0xC5 {
                            vex_l = (((inst.prefix[i + 1] & 0xFF) >> 2) as integer) & 1
                        }
                        break
                    }
                }
                if not is_evex or inst.op == VFPCLASSPD or inst.op == VFPCLASSPS or inst.op == VCVTPD2_DQ {
                    when vex_l is {
                        0 => {
                            op += "x"
                        }
                        1 => {
                            if inst.op != VCMPPD and inst.op != VCMPPS and inst.op != VCMPPH and inst.op != VCMPBF16 {
                                op += "y"
                            }
                        }
                        2 => {
                            if inst.op != VCMPPD and inst.op != VCMPPS and inst.op != VCMPPH and inst.op != VCMPBF16 {
                                op += "z"
                            }
                        }
                    }
                }
            } else if inst.op == VCVTSI2_SD or inst.op == VCVTSI2_SS {
                let mutable is64 = false
                if (inst.op == VCVTSI2_SD or inst.op == VCVTSI2_SS) and inst.mem_bytes == 8 {
                    is64 = true
                } else {
                    for a in inst.args {
                        {
                            let (r, ok) = try_as<Reg>(a)
                            if ok and RAX <= r and r <= R15 {
                                is64 = true
                                break
                            }
                        }
                    }
                }
                if is64 {
                    op += "q"
                } else {
                    op += "l"
                }
            }
        }
    }
    when inst.op is {
        0 => {
            if inst.prefix[0] != 0 {
                return strings::to_lower(inst.prefix[0].string())
            }
        }
        INT => {
            if inst.opcode >> 24 == 0xCC {
                inst.args[0] = nil
                op = "int3"
            }
        }
        CMPPS | CMPPD | CMPSD_XMM | CMPSS => {
            let (imm, ok) = try_as<Imm>(inst.args[2])
            if ok and 0 <= imm and imm < 8 {
                inst.args[2] = nil
                op = cmpps_ops[imm] + op[3..]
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
                                inst.args[i] = nil
                                op = "v" + cmpps_ops[imm] + op[4..]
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
        PCLMULQDQ => {
            let (imm, ok) = try_as<Imm>(inst.args[2])
            if ok and imm & ~0x11 == 0 {
                inst.args[2] = nil
                op = pclmulq_ops[((imm & 0x10) >> 3) | (imm & 1)]
            }
        }
        XLATB => {
            if mark_last_implicit(&inst, PREFIX_ADDR_SIZE) {
                op = "xlat"
            }
        }
    }
    let mutable used_prefixes: boolean = false
    let mutable args: [string] = nil
    for (i, a) in inst.args {
        if a == nil {
            break
        }
        when inst.op is {
            MOVSB | MOVSW | MOVSD | MOVSQ | OUTSB | OUTSW | OUTSD => {
                if i == 0 {
                    used_prefixes = true
                } else {
                    used_prefixes = false
                }
            }
        }
        if a == 1 as Imm and (inst.opcode >> 24) & ~(1 as uint32) == 0xD0 {
            continue
        }
        let mutable arg_str = gnu_arg(&inst, pc, symname, a, &used_prefixes)
        if i == 1 {
            let (r, ok) = try_as<Reg>(a)
            if ok and K1 <= r and r <= K7 {
                if not strings::has_prefix(inst.op.string(), "K") {
                    if args.length() > 0 {
                        args[0] += fmt::sprintf(" {%s}", arg_str)
                        if inst.zeroing {
                            args[0] += " {z}"
                        }
                    }
                    continue
                }
            } else if ok and r == K0 {
                if not strings::has_prefix(inst.op.string(), "K") {
                    if inst.zeroing and args.length() > 0 {
                        args[0] += "{z}"
                    }
                    continue
                }
            }
        }
        {
            let (_, ok) = try_as<Mem>(a)
            if ok and inst.broadcast and args.length() > 0 {
                {
                    let (dst_reg, ok) = try_as<Reg>(inst.args[0])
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
    if inst.sae {
        let mutable sae: string = ""
        if has_rc(inst.op) {
            when inst.rounding is {
                0 => {
                    sae = "{rn-sae}"
                }
                1 => {
                    sae = "{rd-sae}"
                }
                2 => {
                    sae = "{ru-sae}"
                }
                3 => {
                    sae = "{rz-sae}"
                }
            }
        } else {
            sae = "{sae}"
        }
        args = args.appending(sae)
    }
    when inst.op is {
        BOUND | LCALL | ENTER | LJMP => {
        }
        _ => {
            {
                let mutable i = 0
                let mutable j = args.length() - 1
                while i < j {
                    (args[i], args[j]) = (args[j], args[i])
                    (i, j) = (i + 1, j - 1)
                }
            }
        }
    }
    let mutable prefix = ""
    let mutable num_addr = 0
    let mutable num_data = 0
    let mutable implicit_data = false
    for p in inst.prefix {
        if p & 0xFF == PREFIX_DATA_SIZE and p & PREFIX_IMPLICIT != 0 {
            implicit_data = true
        }
    }
    for p in inst.prefix {
        if p == 0 or p.is_vex() or p.is_evex() {
            break
        }
        if p & PREFIX_IMPLICIT != 0 {
            continue
        }
        when p & ~((PREFIX_IGNORED | PREFIX_INVALID) as Prefix) is {
            PREFIX_PN => {
                op += ",pn"
                continue
            }
            PREFIX_PT => {
                op += ",pt"
                continue
            }
            PREFIX_ADDR_SIZE | PREFIX_ADDR16 | PREFIX_ADDR32 => {
                let mutable n = 32
                if inst.mode == 32 {
                    n = 16
                }
                num_addr += 1
                if count_prefix(&inst, PREFIX_ADDR_SIZE) > num_addr {
                    n = inst.mode
                }
                prefix += fmt::sprintf("addr%d ", n)
                continue
            }
            PREFIX_DATA16 | PREFIX_DATA32 => {
                if implicit_data and count_prefix(&inst, PREFIX_DATA_SIZE) > 1 {
                    let mutable n = 16
                    if inst.mode == 16 {
                        n = 32
                    }
                    num_data += 1
                    if count_prefix(&inst, PREFIX_DATA_SIZE) > num_data {
                        if inst.mode == 16 {
                            n = 16
                        } else {
                            n = 32
                        }
                    }
                    prefix += fmt::sprintf("data%d ", n)
                    continue
                }
                prefix += strings::to_lower(p.string()) + " "
            }
            _ => {
                if p.is_rex() {
                    if p & 0xFF == PREFIX_REX {
                        prefix += "rex "
                    } else {
                        prefix += "rex." + p.string()[4..] + " "
                    }
                    break
                }
                prefix += strings::to_lower(p.string()) + " "
            }
        }
    }
    let mutable text = prefix + op
    if args != nil {
        text += " "
        if (inst.op == CALL or inst.op == JMP or inst.op == LJMP or inst.op == LCALL) and (is_mem(inst.args[0]) or is_reg(inst.args[0])) {
            text += "*"
        }
        text += strings::join(args, ",")
    }
    return text
}

// gnu_arg returns the GNU syntax for the argument x from the instruction inst.
// If *usedPrefixes is false and x is a Mem, then the formatting
// includes any segment prefixes and sets *usedPrefixes to true.
function gnu_arg(mutable inst: &Inst, pc: uint64, symname: SymLookup, x: Arg, mutable used_prefixes: &boolean) -> string {
    if x == nil {
        return "<nil>"
    }
    when x is {
        Reg as x => {
            when inst.op is {
                CVTSI2_SS | CVTSI2_SD | CVTSS2_SI | CVTSD2_SI | CVTTSD2_SI | CVTTSS2_SI => {
                    if inst.data_size == 16 and EAX <= x and x <= R15_L {
                        x -= EAX - AX
                    }
                }
                IN | INSB | INSW | INSD | OUT | OUTSB | OUTSW | OUTSD => {
                    if x == DX {
                        return "(%dx)"
                    }
                }
            }
            return gcc_reg_name[x]
        }
        Mem as x => {
            {
                let (s, disp) = mem_arg_to_symbol(x, pc, inst.len, symname)
                if s != "" {
                    let mutable suffix = ""
                    if disp != 0 {
                        suffix = fmt::sprintf("%+d", disp)
                    }
                    return fmt::sprintf("%s%s", s, suffix)
                }
            }
            let mutable seg = ""
            let mutable have_cs: boolean = false
            let mutable have_ds: boolean = false
            let mutable have_es: boolean = false
            let mutable have_fs: boolean = false
            let mutable have_gs: boolean = false
            let mutable have_ss: boolean = false
            when x.segment is {
                CS => {
                    have_cs = true
                }
                DS => {
                    have_ds = true
                }
                ES => {
                    have_es = true
                }
                FS => {
                    have_fs = true
                }
                GS => {
                    have_gs = true
                }
                SS => {
                    have_ss = true
                }
            }
            when inst.op is {
                INSB | INSW | INSD | STOSB | STOSW | STOSD | STOSQ | SCASB | SCASW | SCASD | SCASQ => {
                }
                _ => {
                    if is_vsib(inst.op) {
                        (have_cs, have_ds, have_es, have_ss) = (false, false, false, false)
                        break
                    }
                    if *used_prefixes {
                        break
                    }
                    {
                        let mutable i = inst.prefix.length() - 1
                        while i >= 0 {
                            let p = inst.prefix[i] & ~(PREFIX_IGNORED as Prefix)
                            if p == 0 {
                                i -= 1
                                continue
                            }
                            when p is {
                                PREFIX_CS => {
                                    if not have_cs {
                                        have_cs = true
                                        inst.prefix[i] |= PREFIX_IMPLICIT
                                    }
                                }
                                PREFIX_DS => {
                                    if not have_ds {
                                        have_ds = true
                                        inst.prefix[i] |= PREFIX_IMPLICIT
                                    }
                                }
                                PREFIX_ES => {
                                    if not have_es {
                                        have_es = true
                                        inst.prefix[i] |= PREFIX_IMPLICIT
                                    }
                                }
                                PREFIX_FS => {
                                    if not have_fs {
                                        have_fs = true
                                        inst.prefix[i] |= PREFIX_IMPLICIT
                                    }
                                }
                                PREFIX_GS => {
                                    if not have_gs {
                                        have_gs = true
                                        inst.prefix[i] |= PREFIX_IMPLICIT
                                    }
                                }
                                PREFIX_SS => {
                                    if not have_ss {
                                        have_ss = true
                                        inst.prefix[i] |= PREFIX_IMPLICIT
                                    }
                                }
                            }
                            i -= 1
                        }
                    }
                    *used_prefixes = true
                }
            }
            if have_cs {
                seg += "%cs:"
            }
            if have_ds {
                seg += "%ds:"
            }
            if have_ss {
                seg += "%ss:"
            }
            if have_es {
                seg += "%es:"
            }
            if have_fs {
                seg += "%fs:"
            }
            if have_gs {
                seg += "%gs:"
            }
            let mutable disp = ""
            if x.disp != 0 {
                disp = fmt::sprintf("%#x", x.disp)
            }
            if x.scale == 0 or (x.index == 0 and x.scale == 1 and (x.base == ESP or x.base == RSP or (x.base == 0 and inst.mode == 64))) {
                if x.base == 0 {
                    return seg + disp
                }
                return fmt::sprintf("%s%s(%s)", seg, disp, gcc_reg_name[x.base])
            }
            let mutable base = gcc_reg_name[x.base]
            if x.base == 0 {
                base = ""
            }
            let mutable index = gcc_reg_name[x.index]
            if x.index == 0 {
                if inst.addr_size == 64 {
                    index = "%riz"
                } else {
                    index = "%eiz"
                }
            }
            if AX <= x.base and x.base <= DI {
                return fmt::sprintf("%s%s(%s,%s)", seg, disp, base, index)
            }
            if x.scale == 1 {
                if inst.op.string() == "VMOVNTDQA" {
                    return fmt::sprintf("%s%s(%s,%s,1)", seg, disp, base, index)
                }
                return fmt::sprintf("%s%s(%s,%s)", seg, disp, base, index)
            }
            return fmt::sprintf("%s%s(%s,%s,%d)", seg, disp, base, index, x.scale)
        }
        Rel as x => {
            if pc == 0 {
                return fmt::sprintf(".%+#x", x as int64)
            } else {
                let addr = pc + (inst.len as uint64) + (x as uint64)
                {
                    let (s, base) = symname(addr)
                    if s != "" and addr == base {
                        return fmt::sprintf("%s", s)
                    } else {
                        let addr = pc + (inst.len as uint64) + (x as uint64)
                        return fmt::sprintf("%#x", addr)
                    }
                }
            }
        }
        Imm as x => {
            if (inst.op == MOV or inst.op == PUSH) and inst.data_size == 32 {
                {
                    let (s, base) = symname(x as uint64)
                    if s != "" {
                        let mutable suffix = ""
                        if x as uint64 != base {
                            suffix = fmt::sprintf("%+d", (x as uint64) - base)
                        }
                        return fmt::sprintf("$%s%s", s, suffix)
                    }
                }
            }
            if inst.mode == 32 {
                return fmt::sprintf("$%#x", x as uint32)
            }
            return fmt::sprintf("$%#x", x as int64)
        }
    }
    return x.string()
}

let gcc_reg_name: [string; 243] = [
    "REG0", "%al", "%cl", "%dl", "%bl", "%ah", "%ch", "%dh", "%bh", "%spl", "%bpl", "%sil",
    "%dil", "%r8b", "%r9b", "%r10b", "%r11b", "%r12b", "%r13b", "%r14b", "%r15b", "%ax", "%cx",
    "%dx", "%bx", "%sp", "%bp", "%si", "%di", "%r8w", "%r9w", "%r10w", "%r11w", "%r12w",
    "%r13w", "%r14w", "%r15w", "%eax", "%ecx", "%edx", "%ebx", "%esp", "%ebp", "%esi", "%edi",
    "%r8d", "%r9d", "%r10d", "%r11d", "%r12d", "%r13d", "%r14d", "%r15d", "%rax", "%rcx",
    "%rdx", "%rbx", "%rsp", "%rbp", "%rsi", "%rdi", "%r8", "%r9", "%r10", "%r11", "%r12",
    "%r13", "%r14", "%r15", "%ip", "%eip", "%rip", "%st", "%st(1)", "%st(2)", "%st(3)",
    "%st(4)", "%st(5)", "%st(6)", "%st(7)", "%mm0", "%mm1", "%mm2", "%mm3", "%mm4", "%mm5",
    "%mm6", "%mm7", "%xmm0", "%xmm1", "%xmm2", "%xmm3", "%xmm4", "%xmm5", "%xmm6", "%xmm7",
    "%xmm8", "%xmm9", "%xmm10", "%xmm11", "%xmm12", "%xmm13", "%xmm14", "%xmm15", "%xmm16",
    "%xmm17", "%xmm18", "%xmm19", "%xmm20", "%xmm21", "%xmm22", "%xmm23", "%xmm24", "%xmm25",
    "%xmm26", "%xmm27", "%xmm28", "%xmm29", "%xmm30", "%xmm31", "%ymm0", "%ymm1", "%ymm2",
    "%ymm3", "%ymm4", "%ymm5", "%ymm6", "%ymm7", "%ymm8", "%ymm9", "%ymm10", "%ymm11",
    "%ymm12", "%ymm13", "%ymm14", "%ymm15", "%ymm16", "%ymm17", "%ymm18", "%ymm19", "%ymm20",
    "%ymm21", "%ymm22", "%ymm23", "%ymm24", "%ymm25", "%ymm26", "%ymm27", "%ymm28", "%ymm29",
    "%ymm30", "%ymm31", "%zmm0", "%zmm1", "%zmm2", "%zmm3", "%zmm4", "%zmm5", "%zmm6", "%zmm7",
    "%zmm8", "%zmm9", "%zmm10", "%zmm11", "%zmm12", "%zmm13", "%zmm14", "%zmm15", "%zmm16",
    "%zmm17", "%zmm18", "%zmm19", "%zmm20", "%zmm21", "%zmm22", "%zmm23", "%zmm24", "%zmm25",
    "%zmm26", "%zmm27", "%zmm28", "%zmm29", "%zmm30", "%zmm31", "%k0", "%k1", "%k2", "%k3",
    "%k4", "%k5", "%k6", "%k7", "%es", "%cs", "%ss", "%ds", "%fs", "%gs", "%gdtr", "%idtr",
    "%ldtr", "%msw", "%task", "%cr0", "%cr1", "%cr2", "%cr3", "%cr4", "%cr5", "%cr6", "%cr7",
    "%cr8", "%cr9", "%cr10", "%cr11", "%cr12", "%cr13", "%cr14", "%cr15", "%db0", "%db1",
    "%db2", "%db3", "%db4", "%db5", "%db6", "%db7", "", "", "", "", "", "", "", "", "%tr0",
    "%tr1", "%tr2", "%tr3", "%tr4", "%tr5", "%tr6", "%tr7"
]

let gnu_op = {
    CBW: "cbtw",
    CDQ: "cltd",
    CMPSD: "cmpsl",
    CMPSD_XMM: "cmpsd",
    CWD: "cwtd",
    CWDE: "cwtl",
    CQO: "cqto",
    INSD: "insl",
    IRET: "iretw",
    IRETD: "iret",
    IRETQ: "iretq",
    LODSB: "lods",
    LODSD: "lods",
    LODSQ: "lods",
    LODSW: "lods",
    MOVSD: "movsl",
    MOVSD_XMM: "movsd",
    OUTSD: "outsl",
    POPA: "popaw",
    POPAD: "popa",
    POPF: "popfw",
    POPFD: "popf",
    PUSHA: "pushaw",
    PUSHAD: "pusha",
    PUSHF: "pushfw",
    PUSHFD: "pushf",
    SCASB: "scas",
    SCASD: "scas",
    SCASQ: "scas",
    SCASW: "scas",
    STOSB: "stos",
    STOSD: "stos",
    STOSQ: "stos",
    STOSW: "stos",
    XLATB: "xlat",
}

let cmpps_ops = ["cmpeq", "cmplt", "cmple", "cmpunord", "cmpneq", "cmpnlt", "cmpnle", "cmpord"]

let pclmulq_ops = ["pclmullqlqdq", "pclmulhqlqdq", "pclmullqhqdq", "pclmulhqhqdq"]

function count_prefix(inst: &Inst, target: Prefix) -> integer {
    let mutable n = 0
    for p in inst.prefix {
        if p & 0xFF == target & 0xFF {
            n += 1
        }
    }
    return n
}

function mark_last_implicit(mutable inst: &Inst, prefix: Prefix) -> boolean {
    {
        let mutable i = inst.prefix.length() - 1
        while i >= 0 {
            let p = inst.prefix[i]
            if p & 0xFF == prefix {
                inst.prefix[i] |= PREFIX_IMPLICIT
                return true
            }
            i -= 1
        }
    }
    return false
}

function unmark_implicit(mutable inst: &Inst, prefix: Prefix) {
    {
        let mutable i = inst.prefix.length() - 1
        while i >= 0 {
            let p = inst.prefix[i]
            if p & 0xFF == prefix {
                inst.prefix[i] &= ~(PREFIX_IMPLICIT as Prefix)
            }
            i -= 1
        }
    }
}

function byte_size_suffix(b: integer) -> string {
    when b is {
        1 => {
            return "b"
        }
        2 => {
            return "w"
        }
        4 => {
            return "l"
        }
        8 => {
            return "q"
        }
    }
    return ""
}

function arg_bytes(inst: &Inst, arg: Arg) -> integer {
    if is_mem(arg) {
        return inst.mem_bytes
    }
    return reg_bytes(arg)
}

function is_float(op: Op) -> boolean {
    when op is {
        FADD | FCOM | FCOMP | FDIV | FDIVR | FIADD | FICOM | FICOMP | FIDIV | FIDIVR | FILD | FIMUL | FIST | FISTP | FISTTP | FISUB | FISUBR | FLD | FMUL | FST | FSTP | FSUB | FSUBR => {
            return true
        }
    }
    return false
}

function is_float_int(op: Op) -> boolean {
    when op is {
        FIADD | FICOM | FICOMP | FIDIV | FIDIVR | FILD | FIMUL | FIST | FISTP | FISTTP | FISUB | FISUBR => {
            return true
        }
    }
    return false
}
