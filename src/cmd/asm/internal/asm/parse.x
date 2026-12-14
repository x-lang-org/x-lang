// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package asm implements the parser and instruction generator for the assembler.
// TODO: Split apart?

// Translated from go1.27.5 src/cmd/asm/internal/asm/parse.go
module asm

import fmt
import io
import log
import os
import strconv
import strings
import text.scanner
import unicode.utf8
import cmd.asm.internal.arch
import cmd.asm.internal.flags
import cmd.asm.internal.lex
import cmd.internal.obj
import cmd.internal.obj.arm64
import cmd.internal.obj.riscv
import cmd.internal.obj.x86
import cmd.internal.objabi
import cmd.internal.src
import cmd.internal.sys

export struct Parser {
    lex: lex::TokenReader,
    line_num: integer,
    error_line: integer,
    error_count: integer,
    saw_code: boolean,
    pc: int64,
    input: [lex::Token],
    input_pos: integer,
    pending_labels: [string],
    labels: {string: &obj::Prog},
    to_patch: [Patch],
    addr: [obj::Addr],
    arch: &arch::Arch,
    ctxt: &obj::Link,
    first_prog: &obj::Prog,
    last_prog: &obj::Prog,
    data_addr: {string: int64},
    is_jump: boolean,
    allow_abi: boolean,
    pkg_prefix: string,
    error_writer: io::Writer,
}

export struct Patch {
    addr: &obj::Addr,
    label: string,
}

export function new_parser(ctxt: &obj::Link, ar: &arch::Arch, lexer: lex::TokenReader) -> &Parser {
    let mutable pkg_prefix = obj::UNLINKABLE_PKG
    if ctxt != nil {
        pkg_prefix = objabi::path_to_prefix(ctxt.pkgpath)
    }
    return &Parser {
        ctxt: ctxt,
        arch: ar,
        lex: lexer,
        labels: ({string: &obj::Prog})::new(),
        data_addr: ({string: int64})::new(),
        error_writer: os::stderr,
        allow_abi: ctxt != nil and objabi::lookup_pkg_special(ctxt.pkgpath).allow_asm_abi,
        pkg_prefix: pkg_prefix,
    }
}

// panic_on_error is enabled when testing to abort execution on the first error
// and turn it into a recoverable panic.
let mutable panic_on_error: boolean = false

function (mutable p: &Parser).errorf(mutable format: string, mutable args: [any]...) {
    if panic_on_error {
        panic(fmt::errorf(format, args...))
    }
    if p.line_num == p.error_line {
        return
    }
    p.error_line = p.line_num
    if p.lex != nil {
        format = "%s:%d: " + format + "\n"
        args = [p.lex.file(), p.line_num].extend(args)
    }
    fmt::fprintf(p.error_writer, format, args...)
    p.error_count += 1
    if p.error_count > 10 and not (*flags::all_errors) {
        log::fatal("too many errors")
    }
}

function (mutable p: &Parser).pos() -> src::XPos {
    return p.ctxt.pos_table.x_pos(src::make_pos(p.lex.base(), p.line_num as uint, 0))
}

export function (mutable p: &Parser).parse() -> (&obj::Prog, boolean) {
    let mutable scratch = ([[lex::Token]])::with_capacity(3)
    loop {
        let (word, cond, operands, ok) = p.line(scratch)
        if not ok {
            break
        }
        scratch = operands
        if p.pseudo(word, operands) {
            continue
        }
        let (i, present) = p.arch.instructions[word]
        if present {
            p.instruction(i, word, cond, operands)
            continue
        }
        p.errorf("unrecognized instruction %q", word)
    }
    if p.error_count > 0 {
        return (nil, false)
    }
    p.patch()
    return (p.first_prog, true)
}

// Parser.parse_sym_ab_is parses p's assembly code to find text symbol
// definitions and references and writes a symabis file to w.
export function (mutable p: &Parser).parse_sym_ab_is(w: io::Writer) -> boolean {
    let mutable operands = ([[lex::Token]])::with_capacity(3)
    loop {
        let (word, _, operands1, ok) = p.line(operands)
        if not ok {
            break
        }
        operands = operands1
        p.sym_def_ref(w, word, operands)
    }
    return p.error_count == 0
}

// Parser.next_token returns the next non-build-comment token from the lexer.
// It reports misplaced //go:build comments but otherwise discards them.
function (mutable p: &Parser).next_token() -> lex::ScanToken {
    loop {
        let tok = p.lex.next()
        if tok == lex::BUILD_COMMENT {
            if p.saw_code {
                p.errorf("misplaced //go:build comment")
            }
            continue
        }
        if tok != '\n' {
            p.saw_code = true
        }
        if tok == '#' {
            continue
        }
        return tok
    }
}

// Parser.line consumes a single assembly line from p.lex of the form
// {label:} WORD[.cond] [ arg {, arg} ] (';' | '\n')
// It adds any labels to p.pendingLabels and returns the word, cond,
// operand list, and true. If there is an error or EOF, it returns
// ok=false.
//line may reuse the memory from scratch.
function (mutable p: &Parser).line(scratch: [[lex::Token]]) -> (string, string, [[lex::Token]], boolean) {
    let mutable word: string = ""
    let mutable cond: string = ""
    let mutable operands: [[lex::Token]] = nil
    label 'next:
    let mutable tok: lex::ScanToken = 0
    loop {
        tok = p.next_token()
        p.line_num = p.lex.line()
        when tok is {
            '\n' | ';' => {
                continue
            }
            scanner::EOF => {
                return ("", "", nil, false)
            }
        }
        break
    }
    if tok != scanner::IDENT {
        p.errorf("expected identifier, found %q", p.lex.text())
        return ("", "", nil, false)
    }
    (word, cond) = (p.lex.text(), "")
    operands = scratch[..<0]
    let mutable nesting = 0
    let mutable colon = -1
    while tok != '\n' and tok != ';' {
        let mutable items: [lex::Token] = nil
        if operands.capacity() > operands.length() {
            items = operands[..<operands.capacity()][operands.length()][..<0]
        } else {
            items = ([lex::Token])::with_capacity(3)
        }
        loop {
            tok = p.next_token()
            if operands.length() == 0 and items.length() == 0 {
                if p.arch.link_arch.arch.in_family(sys::ARM, sys::ARM64, sys::AMD64, sys::I386, sys::LOONG64, sys::RISCV64) and tok == '.' {
                    tok = p.next_token()
                    let str = p.lex.text()
                    if tok != scanner::IDENT {
                        p.errorf("instruction suffix expected identifier, found %s", str)
                    }
                    cond = cond + "." + str
                    continue
                }
                if tok == ':' {
                    p.pending_labels = p.pending_labels.appending(word)
                    jump 'next
                }
            }
            if tok == scanner::EOF {
                p.errorf("unexpected EOF")
                return ("", "", nil, false)
            }
            if tok == '\n' or tok == ';' or (nesting == 0 and (tok == ',' or tok == ':')) {
                if tok == ':' {
                    if colon >= 0 {
                        p.errorf("invalid ':' in operand")
                        return (word, cond, operands, true)
                    }
                    colon = operands.length()
                }
                break
            }
            if tok == '(' or tok == '[' {
                nesting += 1
            }
            if tok == ')' or tok == ']' {
                nesting -= 1
            }
            items = items.appending(lex::make(tok, p.lex.text()))
        }
        if items.length() > 0 {
            operands = operands.appending(items)
            if colon >= 0 and operands.length() == colon + 2 {
                (operands[colon], operands[colon + 1]) = (operands[colon + 1], operands[colon])
                colon = -1
            }
        } else if operands.length() > 0 or tok == ',' or colon >= 0 {
            p.errorf("missing operand")
        }
    }
    return (word, cond, operands, true)
}

function (mutable p: &Parser).instruction(op: obj::As, word: string, cond: string, operands: [[lex::Token]]) {
    p.addr = p.addr[0..<0]
    p.is_jump = p.arch.is_jump(word)
    for op in operands {
        let addr = p.address(op)
        if not p.is_jump and addr.reg < 0 {
            p.errorf("illegal use of pseudo-register in %s", word)
        }
        p.addr = p.addr.appending(addr)
    }
    if p.is_jump {
        p.asm_jump(op, cond, p.addr)
        return
    }
    p.asm_instruction(op, cond, p.addr)
}

function (mutable p: &Parser).pseudo(word: string, operands: [[lex::Token]]) -> boolean {
    when word is {
        "DATA" => {
            p.asm_data(operands)
        }
        "FUNCDATA" => {
            p.asm_func_data(operands)
        }
        "GLOBL" => {
            p.asm_globl(operands)
        }
        "PCDATA" => {
            p.asm_pc_data(operands)
        }
        "PCALIGN" => {
            p.asm_pc_align(operands)
        }
        "TEXT" => {
            p.asm_text(operands)
        }
        _ => {
            return false
        }
    }
    return true
}

// Parser.sym_def_ref scans a line for potential text symbol definitions and
// references and writes symabis information to w.
// The symabis format is documented at
// cmd/compile/internal/ssagen.ReadSymABIs.
function (mutable p: &Parser).sym_def_ref(w: io::Writer, word: string, mutable operands: [[lex::Token]]) {
    when word is {
        "TEXT" => {
            if operands.length() > 0 {
                p.start(operands[0])
                {
                    let (name, abi, ok) = p.func_address()
                    if ok {
                        fmt::fprintf(w, "def %s %s\n", name, abi)
                    }
                }
            }
            return
        }
        "GLOBL" | "PCDATA" => {
        }
        "DATA" | "FUNCDATA" => {
            if operands.length() < 2 {
                return
            }
            operands = operands[1..]
        }
    }
    for op in operands {
        p.start(op)
        {
            let (name, abi, ok) = p.func_address()
            if ok {
                fmt::fprintf(w, "ref %s %s\n", name, abi)
            }
        }
    }
}

function (mutable p: &Parser).start(operand: [lex::Token]) {
    p.input = operand
    p.input_pos = 0
}

// Parser.address parses the operand into a link address structure.
function (mutable p: &Parser).address(operand: [lex::Token]) -> obj::Addr {
    p.start(operand)
    let mutable addr = obj::Addr {}
    p.operand(&addr)
    return addr
}

// Parser.parse_scale converts a decimal string into a valid scale factor.
function (mutable p: &Parser).parse_scale(s: string) -> int8 {
    when s is {
        "1" | "2" | "4" | "8" => {
            return (s[0] - '0') as int8
        }
    }
    p.errorf("bad scale: %s", s)
    return 0
}

// Parser.operand parses a general operand and stores the result in *a.
function (mutable p: &Parser).operand(mutable a: &obj::Addr) {
    if p.input.length() == 0 {
        p.errorf("empty operand: cannot happen")
        return
    }
    let mutable prefix: character = '\0'
    {
        let tok = p.peek()
        when tok is {
            '$' | '*' => {
                prefix = tok as character
                p.next()
            }
        }
    }
    let tok = p.next()
    let name = tok.string()
    if tok.scan_token == scanner::IDENT and not p.at_start_of_register(name) {
        when p.arch.link_arch.arch.family is {
            sys::ARM64 => {
                {
                    let opd = arch::arm64_special_operand(name)
                    if opd != arm64::SPOP_END {
                        a.type = obj::TYPE_SPECIAL
                        a.offset = opd as int64
                    }
                }
            }
            sys::RISCV64 => {
                {
                    let opd = arch::riscv64_special_operand(name)
                    if opd != riscv::SPOP_END {
                        a.type = obj::TYPE_SPECIAL
                        a.offset = opd as int64
                    }
                }
            }
        }
        if a.type != obj::TYPE_SPECIAL {
            p.symbol_reference(a, p.qualify_symbol(name), prefix)
        }
        if p.peek() == scanner::EOF {
            return
        }
    }
    if tok.scan_token == '[' and p.arch.link_arch.arch.family == sys::ARM64 {
        let mutable pos = p.input_pos
        if pos + 5 < p.input.length() and p.input[pos].scan_token == scanner::IDENT and p.input[pos + 1].scan_token == ',' and p.input[pos + 2].scan_token == '$' and p.input[pos + 3].scan_token == scanner::INT and p.input[pos + 4].scan_token == ']' and p.input[pos + 5].scan_token == '(' {
            let selreg_str = p.input[pos].string()
            let imm_str = p.input[pos + 3].string()
            pos += 6
            if pos < p.input.length() and p.input[pos].scan_token == scanner::IDENT {
                let preg_str = p.input[pos].string()
                pos += 1
                let mutable ext = ""
                if pos < p.input.length() and p.input[pos].scan_token == '.' {
                    pos += 1
                    if pos < p.input.length() and p.input[pos].scan_token == scanner::IDENT {
                        ext = p.input[pos].string()
                        pos += 1
                    }
                }
                if pos < p.input.length() and p.input[pos].scan_token == ')' {
                    p.input_pos = pos + 1
                    let (selreg, ok1) = p.register_reference(selreg_str)
                    let (preg, ok2) = p.register_reference(preg_str)
                    let idximm = p.atoi(imm_str) as int64
                    if not ok1 or not ok2 {
                        p.errorf("invalid registers in pregsel operand")
                        return
                    }
                    let mutable arng2: integer = 0
                    when ext is {
                        "B" => {
                            arng2 = arm64::ARNG_B
                        }
                        "H" => {
                            arng2 = arm64::ARNG_H
                        }
                        "S" => {
                            arng2 = arm64::ARNG_S
                        }
                        "D" => {
                            arng2 = arm64::ARNG_D
                        }
                        "Q" => {
                            arng2 = arm64::ARNG_Q
                        }
                        _ => {
                            p.errorf("invalid P register arrangement: %s", ext)
                            return
                        }
                    }
                    a.type = obj::TYPE_REG
                    a.offset = ((preg & 31) as int64) | (((arng2 & 15) << 5) as int64) | (((selreg & 31) << 9) as int64) | (idximm << 14) | ((1 as int64) << 62)
                    p.expect_operand_end()
                    return
                }
            }
        }
    }
    if tok.scan_token == '[' {
        if prefix != 0 {
            p.errorf("illegal use of register list")
        }
        p.register_list(a)
        p.expect_operand_end()
        return
    }
    if tok.scan_token == scanner::IDENT and p.at_start_of_register(name) {
        if p.at_register_shift() {
            a.type = obj::TYPE_SHIFT
            a.offset = p.register_shift(tok.string(), prefix)
            if p.peek() == '(' {
                p.next()
                let tok = p.next()
                let name = tok.string()
                if not p.at_start_of_register(name) {
                    p.errorf("expected register; found %s", name)
                }
                (a.reg, _) = p.register_reference(name)
                p.get(')')
            }
        } else if p.at_register_extension() {
            a.type = obj::TYPE_REG
            p.register_extension(a, tok.string(), prefix)
            p.expect_operand_end()
            return
        } else {
            {
                let (r1, r2, scale, ok) = p.register(tok.string(), prefix)
                if ok {
                    if scale != 0 {
                        p.errorf("expected simple register reference")
                    }
                    a.type = obj::TYPE_REG
                    a.reg = r1
                    if r2 != 0 {
                        panic("cannot happen (Addr.Reg2)")
                    }
                }
            }
        }
        p.expect_operand_end()
        return
    }
    if p.arch.link_arch.arch.family == sys::ARM64 and p.input.length() >= 5 and p.input[0].scan_token == '(' {
        let mutable pos = 1
        let mutable sign = 1 as int64
        if p.input[pos].scan_token == '-' {
            sign = -1
            pos += 1
        } else if p.input[pos].scan_token == '+' {
            pos += 1
        }
        if pos + 3 < p.input.length() and p.input[pos].string() == "VL" and p.input[pos + 1].scan_token == '*' and p.input[pos + 2].scan_token == scanner::INT and p.input[pos + 3].scan_token == ')' {
            let mutable imm = p.atoi(p.input[pos + 2].string()) as int64
            imm *= sign
            a.offset = imm
            a.scale = -32768
            p.input = p.input[pos + 4..]
            p.input_pos = 0
            p.operand(a)
            return
        }
    }
    let mutable have_constant = false
    when tok.scan_token is {
        scanner::INT | scanner::FLOAT | scanner::STRING | scanner::CHAR | '+' | '-' | '~' => {
            have_constant = true
        }
        '(' => {
            let tok = p.next()
            if tok.scan_token == scanner::EOF {
                p.errorf("missing right parenthesis")
                return
            }
            let rname = tok.string()
            p.back()
            have_constant = not p.at_start_of_register(rname)
            if not have_constant {
                p.back()
            }
        }
    }
    if have_constant {
        p.back()
        if p.have(scanner::FLOAT) {
            if prefix != '$' {
                p.errorf("floating-point constant must be an immediate")
            }
            a.type = obj::TYPE_FCONST
            a.val = p.float_expr()
            p.expect_operand_end()
            return
        }
        if p.have(scanner::STRING) {
            if prefix != '$' {
                p.errorf("string constant must be an immediate")
                return
            }
            let (str, err) = strconv::unquote(p.get(scanner::STRING).string())
            if err != nil {
                p.errorf("string parse error: %s", err)
            }
            a.type = obj::TYPE_SCONST
            a.val = str
            p.expect_operand_end()
            return
        }
        a.offset = p.expr() as int64
        if p.peek() != '(' {
            when prefix is {
                '$' => {
                    a.type = obj::TYPE_CONST
                }
                '*' => {
                    a.type = obj::TYPE_INDIR
                }
                _ => {
                    a.type = obj::TYPE_MEM
                }
            }
            p.expect_operand_end()
            return
        }
    }
    p.register_indirect(a, prefix)
    p.expect_operand_end()
    return
}

// Parser.at_start_of_register reports whether the parser is at the start of a register definition.
function (mutable p: &Parser).at_start_of_register(name: string) -> boolean {
    let (_, present) = p.arch.register[name]
    if present {
        return true
    }
    return p.arch.register_prefix[name] and p.peek() == '('
}

// Parser.at_register_shift reports whether we are at the start of an ARM shifted register.
// We have consumed the register or R prefix.
function (mutable p: &Parser).at_register_shift() -> boolean {
    if not p.arch.link_arch.arch.in_family(sys::ARM, sys::ARM64) {
        return false
    }
    if lex::is_register_shift(p.peek()) {
        return true
    }
    if p.peek() != '(' or p.input.length() - p.input_pos < 4 {
        return false
    }
    return p.at('(', scanner::INT, ')') and lex::is_register_shift(p.input[p.input_pos + 3].scan_token)
}

// Parser.at_register_extension reports whether we are at the start of an ARM64 extended register.
// We have consumed the register or R prefix.
function (mutable p: &Parser).at_register_extension() -> boolean {
    when p.arch.link_arch.arch.family is {
        sys::ARM64 | sys::LOONG64 => {
            return p.peek() == '.' or p.peek() == '['
        }
        _ => {
            return false
        }
    }
}

// Parser.register_reference parses a register given either the name, R10, or a parenthesized form, SPR(10).
function (mutable p: &Parser).register_reference(name: string) -> (int16, boolean) {
    let (mutable r, present) = p.arch.register[name]
    if present {
        return (r, true)
    }
    if not p.arch.register_prefix[name] {
        p.errorf("expected register; found %s", name)
        return (0, false)
    }
    p.get('(')
    let tok = p.get(scanner::INT)
    let (num, err) = strconv::parse_int(tok.string(), 10, 16)
    p.get(')')
    if err != nil {
        p.errorf("parsing register list: %s", err)
        return (0, false)
    }
    let mutable ok: boolean = false
    (r, ok) = p.arch.register_number(name, num as int16)
    if not ok {
        p.errorf("illegal register %s(%d)", name, r)
        return (0, false)
    }
    return (r, true)
}

// Parser.register parses a full register reference where there is no symbol present (as in 4(R0) or R(10) but not sym(SB))
// including forms involving multiple registers such as R1:R2.
function (mutable p: &Parser).register(name: string, prefix: character) -> (int16, int16, int8, boolean) {
    let mutable r1: int16 = 0
    let mutable r2: int16 = 0
    let mutable scale: int8 = 0
    let mutable ok: boolean = false
    (r1, ok) = p.register_reference(name)
    if not ok {
        return (r1, r2, scale, ok)
    }
    if prefix != 0 and prefix != '*' {
        p.errorf("prefix %c not allowed for register: %c%s", prefix, prefix, name)
    }
    let c = p.peek()
    if c == ':' or c == ',' or c == '+' {
        when p.next().scan_token is {
            ',' => {
                if not p.arch.link_arch.arch.in_family(sys::ARM, sys::ARM64) {
                    p.errorf("(register,register) not supported on this architecture")
                    return (r1, r2, scale, ok)
                }
            }
            '+' => {
                if p.arch.link_arch.arch.family != sys::PPC64 {
                    p.errorf("(register+register) not supported on this architecture")
                    return (r1, r2, scale, ok)
                }
            }
        }
        let name = p.next().string()
        (r2, ok) = p.register_reference(name)
        if not ok {
            return (r1, r2, scale, ok)
        }
    }
    if p.peek() == '*' {
        p.next()
        scale = p.parse_scale(p.next().string())
    }
    return (r1, r2, scale, true)
}

// Parser.register_shift parses an ARM/ARM64 shifted register reference and returns the encoded representation.
// There is known to be a register (current token) and a shift operator (peeked token).
function (mutable p: &Parser).register_shift(name: string, prefix: character) -> int64 {
    if prefix != 0 {
        p.errorf("prefix %c not allowed for shifted register: $%s", prefix, name)
    }
    let (r1, ok) = p.register_reference(name)
    if not ok {
        return 0
    }
    let mutable op: int16 = 0
    when p.next().scan_token is {
        lex::LSH => {
            op = 0
        }
        lex::RSH => {
            op = 1
        }
        lex::ARR => {
            op = 2
        }
        lex::ROT => {
            op = 3
        }
    }
    let tok = p.next()
    let str = tok.string()
    let mutable count: int16 = 0
    when tok.scan_token is {
        scanner::IDENT => {
            if p.arch.link_arch.arch.family == sys::ARM64 {
                p.errorf("rhs of shift must be integer: %s", str)
            } else {
                let (r2, ok) = p.register_reference(str)
                if not ok {
                    p.errorf("rhs of shift must be register or integer: %s", str)
                }
                count = ((r2 & 15) << 8) | (1 << 4)
            }
        }
        scanner::INT | '(' => {
            p.back()
            let x = p.expr() as int64
            if p.arch.link_arch.arch.family == sys::ARM64 {
                if x >= 64 {
                    p.errorf("register shift count too large: %s", str)
                }
                count = ((x & 63) << 10) as int16
            } else {
                if x >= 32 {
                    p.errorf("register shift count too large: %s", str)
                }
                count = ((x & 31) << 7) as int16
            }
        }
        _ => {
            p.errorf("unexpected %s in register shift", tok.string())
        }
    }
    if p.arch.link_arch.arch.family == sys::ARM64 {
        let (off, err) = arch::arm64_register_shift(r1, op, count)
        if err != nil {
            p.errorf("%v", err)
        }
        return off
    } else {
        return ((r1 & 15) | (op << 5) | count) as int64
    }
}

// Parser.register_extension parses a register with extension or arrangement.
// There is known to be a register (current token) and an extension operator (peeked token).
function (mutable p: &Parser).register_extension(a: &obj::Addr, name: string, prefix: character) {
    if prefix != 0 {
        p.errorf("prefix %c not allowed for shifted register: $%s", prefix, name)
    }
    let (reg, ok) = p.register_reference(name)
    if not ok {
        p.errorf("unexpected %s in register extension", name)
        return
    }
    let mutable is_index = false
    let mutable num = 0 as int16
    let mutable is_amount = true
    let mutable ext = ""
    if p.peek() == lex::LSH {
        ext = "LSL"
    } else if p.peek() == '.' {
        p.get('.')
        let tok = p.next()
        ext = tok.string()
    }
    if p.peek() == lex::LSH {
        p.get(lex::LSH)
        let tok = p.get(scanner::INT)
        let (amount, err) = strconv::parse_int(tok.string(), 10, 16)
        if err != nil {
            p.errorf("parsing left shift amount: %s", err)
        }
        num = amount as int16
    } else if p.peek() == '[' {
        p.get('[')
        let tok = p.get(scanner::INT)
        let (index, err) = strconv::parse_int(tok.string(), 10, 16)
        p.get(']')
        if err != nil {
            p.errorf("parsing element index: %s", err)
        }
        is_index = true
        is_amount = false
        num = index as int16
    }
    when p.arch.link_arch.arch.family is {
        sys::ARM64 => {
            let err = arm64::encode_register_extension(a, ext, reg, num, is_amount, is_index)
            if err != nil {
                p.errorf("%v", err)
            }
        }
        sys::LOONG64 => {
            let err = arch::loong64_register_extension(a, ext, reg, num, is_amount, is_index)
            if err != nil {
                p.errorf("%v", err)
            }
        }
        _ => {
            p.errorf("register extension not supported on this architecture")
        }
    }
}

// Parser.qualify_symbol returns name as a package-qualified symbol name. If
// name starts with a period, qualifySymbol prepends the package
// prefix. Otherwise it returns name unchanged.
function (p: &Parser).qualify_symbol(mutable name: string) -> string {
    if strings::has_prefix(name, ".") {
        name = p.pkg_prefix + name
    }
    return name
}

// Parser.symbol_reference parses a symbol that is known not to be a register.
function (mutable p: &Parser).symbol_reference(mutable a: &obj::Addr, name: string, prefix: character) {
    when prefix is {
        0 => {
            a.type = obj::TYPE_MEM
        }
        '$' => {
            a.type = obj::TYPE_ADDR
        }
        '*' => {
            a.type = obj::TYPE_INDIR
        }
    }
    let do_issue_error = true
    let (is_static, abi) = p.sym_ref_attrs(name, do_issue_error)
    if p.peek() == '+' or p.peek() == '-' {
        a.offset = p.expr() as int64
    }
    if is_static {
        a.sym = p.ctxt.lookup_static(name)
    } else {
        a.sym = p.ctxt.lookup_abi(name, abi)
    }
    if p.peek() == scanner::EOF {
        if prefix == 0 and p.is_jump {
            return
        }
        p.errorf("illegal or missing addressing mode for symbol %s", name)
        return
    }
    p.get('(')
    let reg = p.get(scanner::IDENT).string()
    p.get(')')
    p.set_pseudo_register(a, reg, is_static, prefix)
}

// Parser.set_pseudo_register sets the NAME field of addr for a pseudo-register reference such as (SB).
function (mutable p: &Parser).set_pseudo_register(mutable addr: &obj::Addr, reg: string, is_static: boolean, prefix: character) {
    if addr.reg != 0 {
        p.errorf("internal error: reg %s already set in pseudo", reg)
    }
    when reg is {
        "FP" => {
            addr.name = obj::NAME_PARAM
        }
        "PC" => {
            if prefix != 0 {
                p.errorf("illegal addressing mode for PC")
            }
            addr.type = obj::TYPE_BRANCH
        }
        "SB" => {
            addr.name = obj::NAME_EXTERN
            if is_static {
                addr.name = obj::NAME_STATIC
            }
        }
        "SP" => {
            addr.name = obj::NAME_AUTO
        }
        _ => {
            p.errorf("expected pseudo-register; found %s", reg)
        }
    }
    if prefix == '$' {
        addr.type = obj::TYPE_ADDR
    }
}

// Parser.sym_ref_attrs parses an optional function symbol attribute clause for
// the function symbol 'name', logging an error for a malformed
// attribute clause if 'issueError' is true. The return value is a
// (boolean, ABI) pair indicating that the named symbol is either
// static or a particular ABI specification.
// The expected form of the attribute clause is:
// empty,           yielding (false, obj.ABI0)
// "<>",            yielding (true,  obj.ABI0)
// "<ABI0>"         yielding (false, obj.ABI0)
// "<ABIInternal>"  yielding (false, obj.ABIInternal)
// Anything else beginning with "<" logs an error if issueError is
// true, otherwise returns (false, obj.ABI0).
function (mutable p: &Parser).sym_ref_attrs(name: string, issue_error: boolean) -> (boolean, obj::ABI) {
    let mutable abi = obj::ABI0
    let mutable is_static = false
    if p.peek() != '<' {
        return (is_static, abi)
    }
    p.next()
    let tok = p.peek()
    if tok == '>' {
        is_static = true
    } else if tok == scanner::IDENT {
        let abistr = p.get(scanner::IDENT).string()
        if not p.allow_abi {
            if issue_error {
                p.errorf("ABI selector only permitted when compiling runtime, reference was to %q", name)
            }
        } else {
            let (theabi, valid) = obj::parse_abi(abistr)
            if not valid {
                if issue_error {
                    p.errorf("malformed ABI selector %q in reference to %q", abistr, name)
                }
            } else {
                abi = theabi
            }
        }
    }
    p.get('>')
    return (is_static, abi)
}

// Parser.func_address parses an external function address. This is a
// constrained form of the operand syntax that's always SB-based,
// non-static, and has at most a simple integer offset:
// [$|*]sym[<abi>][+Int](SB)
function (mutable p: &Parser).func_address() -> (string, obj::ABI, boolean) {
    when p.peek() is {
        '$' | '*' => {
            p.next()
        }
    }
    let mutable tok = p.next()
    let mutable name = tok.string()
    if tok.scan_token != scanner::IDENT or p.at_start_of_register(name) {
        return ("", obj::ABI0, false)
    }
    name = p.qualify_symbol(name)
    let no_err_msg = false
    let (is_static, abi) = p.sym_ref_attrs(name, no_err_msg)
    if is_static {
        return ("", obj::ABI0, false)
    }
    tok = p.next()
    if tok.scan_token == '+' {
        if p.next().scan_token != scanner::INT {
            return ("", obj::ABI0, false)
        }
        tok = p.next()
    }
    if tok.scan_token != '(' {
        return ("", obj::ABI0, false)
    }
    {
        let reg = p.next()
        if reg.scan_token != scanner::IDENT or reg.string() != "SB" {
            return ("", obj::ABI0, false)
        }
    }
    if p.next().scan_token != ')' or p.peek() != scanner::EOF {
        return ("", obj::ABI0, false)
    }
    return (name, abi, true)
}

// Parser.register_indirect parses the general form of a register indirection.
// It can be (R1), (R2*scale), (R1)(R2*scale), (R1)(R2.SXTX<<3) or (R1)(R2<<3)
// where R1 may be a simple register or register pair R:R or (R, R) or (R+R).
// Or it might be a pseudo-indirection like (FP).
// We are sitting on the opening parenthesis.
function (mutable p: &Parser).register_indirect(mutable a: &obj::Addr, prefix: character) {
    p.get('(')
    let tok = p.next()
    let name = tok.string()
    let (mutable r1, mutable r2, mutable scale, mutable ok) = p.register(name, 0)
    if not ok {
        p.errorf("indirect through non-register %s", tok)
    }
    let mutable ext: string = ""
    let mutable mod: int64 = 0
    let mutable amount: int64 = 0
    let mutable is_sve_mem_ext = false
    if p.arch.link_arch.arch.family == sys::ARM64 and (p.peek() == '.' or p.peek() == lex::LSH) {
        is_sve_mem_ext = true
        if p.peek() == '.' {
            p.get('.')
            let tok2 = p.next()
            let str = tok2.string()
            if str == "UXTW" or str == "SXTW" {
                when str is {
                    "UXTW" => {
                        mod = 1
                    }
                    "SXTW" => {
                        mod = 2
                    }
                }
            } else {
                ext = str
                if p.peek() == '.' {
                    p.get('.')
                    let tok3 = p.next()
                    let mod_str = tok3.string()
                    when mod_str is {
                        "UXTW" => {
                            mod = 1
                        }
                        "SXTW" => {
                            mod = 2
                        }
                        _ => {
                            p.errorf("unknown modifier %s", mod_str)
                        }
                    }
                }
            }
        }
        if p.peek() == lex::LSH {
            p.get(lex::LSH)
            let tok4 = p.get(scanner::INT)
            (amount, _) = strconv::parse_int(tok4.string(), 10, 16)
        }
    }
    p.get(')')
    a.type = obj::TYPE_MEM
    if is_sve_mem_ext {
        let mutable encoded_r1 = r1
        if ext != "" {
            if r1 >= arm64::REG_Z0 and r1 <= arm64::REG_Z31 {
                let mutable arng: integer = 0
                when ext is {
                    "B" => {
                        arng = arm64::ARNG_B
                    }
                    "H" => {
                        arng = arm64::ARNG_H
                    }
                    "S" => {
                        arng = arm64::ARNG_S
                    }
                    "D" => {
                        arng = arm64::ARNG_D
                    }
                    "Q" => {
                        arng = arm64::ARNG_Q
                    }
                    _ => {
                        p.errorf("unknown arrangement %s", ext)
                    }
                }
                if arng != 0 {
                    encoded_r1 = arm64::REG_ZARNG + (r1 & 31) + (((arng & 15) << 5) as int16)
                }
            } else {
                p.errorf("arrangement not allowed for this register")
            }
        }
        if p.peek() != '(' {
            a.reg = encoded_r1
            return
        }
        p.get('(')
        let tok5 = p.next()
        let (r2, ok) = p.register_reference(tok5.string())
        if not ok {
            p.errorf("expected register")
        }
        let mutable ext2: string = ""
        if p.peek() == '.' {
            p.get('.')
            let tok6 = p.next()
            ext2 = tok6.string()
        }
        p.get(')')
        let mutable encoded_r2 = r2
        if ext2 != "" {
            if r2 >= arm64::REG_Z0 and r2 <= arm64::REG_Z31 {
                let mutable arng: integer = 0
                when ext2 is {
                    "B" => {
                        arng = arm64::ARNG_B
                    }
                    "H" => {
                        arng = arm64::ARNG_H
                    }
                    "S" => {
                        arng = arm64::ARNG_S
                    }
                    "D" => {
                        arng = arm64::ARNG_D
                    }
                    "Q" => {
                        arng = arm64::ARNG_Q
                    }
                    _ => {
                        p.errorf("unknown arrangement %s", ext2)
                    }
                }
                if arng != 0 {
                    encoded_r2 = arm64::REG_ZARNG + (r2 & 31) + (((arng & 15) << 5) as int16)
                }
            } else {
                p.errorf("arrangement not allowed for this register")
            }
        }
        a.index = encoded_r2
        a.reg = encoded_r1
        a.offset = 0
        let mutable scale_value: int16 = -32768
        scale_value |= (amount << 12) as int16
        scale_value |= (mod << 9) as int16
        a.scale = scale_value
        return
    }
    if r1 < 0 {
        if r2 != 0 {
            p.errorf("cannot use pseudo-register in pair")
            return
        }
        if name != "PC" and a.name == obj::NAME_NONE {
            p.errorf("cannot reference %s without a symbol", name)
        }
        p.set_pseudo_register(a, name, false, prefix)
        return
    }
    a.reg = r1
    if r2 != 0 {
        if p.arch.link_arch.arch.in_family(sys::ARM, sys::ARM64) {
            if prefix != 0 or scale != 0 {
                p.errorf("illegal address mode for register pair")
                return
            }
            a.type = obj::TYPE_REGREG
            a.offset = r2 as int64
            return
        }
        if p.arch.link_arch.arch.family == sys::PPC64 {
            if prefix != 0 or scale != 0 {
                p.errorf("illegal address mode for register+register")
                return
            }
            a.type = obj::TYPE_MEM
            a.scale = 0
            a.index = r2
            return
        }
    }
    if r2 != 0 {
        p.errorf("indirect through register pair")
    }
    if prefix == '$' {
        a.type = obj::TYPE_ADDR
    }
    if r1 == arch::RPC and prefix != 0 {
        p.errorf("illegal addressing mode for PC")
    }
    if scale == 0 and p.peek() == '(' {
        p.next()
        let tok = p.next()
        if p.at_register_extension() {
            p.register_extension(a, tok.string(), prefix)
        } else if p.at_register_shift() {
            p.register_extension(a, tok.string(), prefix)
        } else {
            (r1, r2, scale, ok) = p.register(tok.string(), 0)
            if not ok {
                p.errorf("indirect through non-register %s", tok)
            }
            if r2 != 0 {
                p.errorf("unimplemented two-register form")
            }
            a.index = r1
            if scale != 0 and scale != 1 and (p.arch.link_arch.arch.family == sys::ARM64 or p.arch.link_arch.arch.family == sys::PPC64) {
                p.errorf("%s doesn't support scaled register format", p.arch.link_arch.arch.name)
            } else {
                a.scale = scale as int16
            }
        }
        p.get(')')
    } else if scale != 0 {
        if p.arch.link_arch.arch.family == sys::ARM64 {
            p.errorf("arm64 doesn't support scaled register format")
        }
        a.reg = 0
        a.index = r1
        a.scale = scale as int16
    }
}

// Parser.register_list parses an ARM or ARM64 register list expression, a list of
// registers in []. There may be comma-separated ranges or individual
// registers, as in [R1,R3-R5] or [V1.S4, V2.S4, V3.S4, V4.S4].
// For ARM, only R0 through R15 may appear.
// For ARM64, V0 through V31 with arrangement may appear.
// For 386/AMD64 register list specifies 4VNNIW-style multi-source operand.
// For range of 4 elements, Intel manual uses "+3" notation, for example:
// VP4DPWSSDS zmm1{k1}{z}, zmm2+3, m128
// Given asm line:
// VP4DPWSSDS Z5, [Z10-Z13], (AX)
// zmm2 is Z10, and Z13 is the only valid value for it (Z10+3).
// Only simple ranges are accepted, like [Z0-Z3].
// The opening bracket has been consumed.
function (mutable p: &Parser).register_list(a: &obj::Addr) {
    if p.arch.link_arch.arch.in_family(sys::I386, sys::AMD64) {
        p.register_list_x86(a)
    } else {
        p.register_list_arm(a)
    }
}

function (mutable p: &Parser).register_list_arm(mutable a: &obj::Addr) {
    let mutable max_reg: integer = 0
    let mutable bits: uint16 = 0
    let mutable arrangement: int64 = 0
    when p.arch.link_arch.arch.family is {
        sys::ARM => {
            max_reg = 16
        }
        sys::ARM64 => {
            max_reg = 32
        }
        _ => {
            p.errorf("unexpected register list")
        }
    }
    let mutable first_reg = -1
    let mutable next_reg = -1
    let mutable reg_cnt = 0
    label 'list_loop:
    loop {
        let tok = p.next()
        when tok.scan_token is {
            ']' => {
                break 'list_loop
            }
            scanner::EOF => {
                p.errorf("missing ']' in register list")
                return
            }
        }
        when p.arch.link_arch.arch.family is {
            sys::ARM64 => {
                let name = tok.string()
                let (r, ok) = p.register_reference(name)
                if not ok {
                    p.errorf("invalid register: %s", name)
                }
                let mutable register_base: int16 = 0
                let mutable register_cnt_mask = 31
                when name[0] is {
                    'V' => {
                        register_base = p.arch.register["V0"]
                    }
                    'Z' => {
                        register_base = p.arch.register["Z0"]
                    }
                    'P' => {
                        register_base = p.arch.register["P0"]
                        register_cnt_mask = 15
                    }
                    _ => {
                        p.errorf("invalid register in register list: %s", name)
                    }
                }
                let reg = r - register_base
                p.get('.')
                let tok = p.next()
                let ext = tok.string()
                let (cur_arrangement, err) = arch::arm64_register_arrangement(reg, name, ext)
                if err != nil {
                    p.errorf("%v", err)
                }
                if first_reg == -1 {
                    first_reg = reg as integer
                    next_reg = first_reg
                    arrangement = cur_arrangement
                } else if cur_arrangement != arrangement {
                    p.errorf("inconsistent arrangement in ARM64 register list")
                } else if next_reg != reg as integer {
                    p.errorf("incontiguous register in ARM64 register list: %s", name)
                }
                if p.peek() == '-' and name[0] == 'Z' {
                    p.next()
                    let name_hi = p.next().string()
                    if name_hi[0] != 'Z' {
                        p.errorf("invalid register in register range: %s", name_hi)
                    }
                    let (r_hi, ok2) = p.register_reference(name_hi)
                    if not ok2 {
                        p.errorf("invalid register: %s", name_hi)
                    }
                    let reg_hi = r_hi - register_base
                    p.get('.')
                    let ext_hi = p.next().string()
                    let (hi_arrangement, err) = arch::arm64_register_arrangement(reg_hi, name_hi, ext_hi)
                    if err != nil {
                        p.errorf("%v", err)
                    }
                    if hi_arrangement != arrangement {
                        p.errorf("inconsistent arrangement in ARM64 register list range")
                    }
                    a.scale = reg_hi - reg
                } else {
                    reg_cnt += 1
                    next_reg = (next_reg + 1) & register_cnt_mask
                }
            }
            sys::ARM => {
                let mutable lo = p.register_number(tok.string())
                let mutable hi = lo
                if p.peek() == '-' {
                    p.next()
                    hi = p.register_number(p.next().string())
                }
                if hi < lo {
                    (lo, hi) = (hi, lo)
                }
                {
                    let mutable i = 0
                    while lo <= hi and i < max_reg {
                        if bits & (1 << lo) != 0 {
                            p.errorf("register R%d already in list", lo)
                        }
                        bits |= 1 << lo
                        lo += 1
                        i += 1
                    }
                }
            }
            _ => {
                p.errorf("unexpected register list")
            }
        }
        if p.peek() != ']' {
            p.get(',')
        }
    }
    a.type = obj::TYPE_REGLIST
    when p.arch.link_arch.arch.family is {
        sys::ARM => {
            a.offset = bits as int64
        }
        sys::ARM64 => {
            let (offset, err) = arm64::register_list_offset(first_reg, reg_cnt, arrangement, a.scale)
            if err != nil {
                p.errorf("%v", err)
            }
            a.offset = offset
        }
        _ => {
            p.errorf("register list not supported on this architecture")
        }
    }
}

function (mutable p: &Parser).register_list_x86(mutable a: &obj::Addr) {
    let lo_name = p.next().string()
    let (lo, mutable ok) = p.arch.register[lo_name]
    if not ok {
        if lo_name == "EOF" {
            p.errorf("register list: expected ']', found EOF")
        } else {
            p.errorf("register list: bad low register in `[%s`", lo_name)
        }
        return
    }
    {
        let tok = p.next().scan_token
        if tok != '-' {
            p.errorf("register list: expected '-' after `[%s`, found %s", lo_name, tok)
            return
        }
    }
    let hi_name = p.next().string()
    let mutable hi: int16 = 0
    (hi, ok) = p.arch.register[hi_name]
    if not ok {
        p.errorf("register list: bad high register in `[%s-%s`", lo_name, hi_name)
        return
    }
    {
        let tok = p.next().scan_token
        if tok != ']' {
            p.errorf("register list: expected ']' after `[%s-%s`, found %s", lo_name, hi_name, tok)
        }
    }
    a.type = obj::TYPE_REGLIST
    a.reg = lo
    a.offset = x86::encode_register_range(lo, hi)
}

// Parser.register_number is ARM-specific. It returns the number of the specified register.
function (mutable p: &Parser).register_number(name: string) -> uint16 {
    if p.arch.link_arch.arch.family == sys::ARM and name == "g" {
        return 10
    }
    if name[0] != 'R' {
        p.errorf("expected g or R0 through R15; found %s", name)
        return 0
    }
    let (r, ok) = p.register_reference(name)
    if not ok {
        return 0
    }
    let reg = r - p.arch.register["R0"]
    if reg < 0 {
        p.errorf("expected g or R0 through R15; found %s", name)
        return 0
    }
    return reg as uint16
}

// Parser.expr = term | term ('+' | '-' | '|' | '^') term.
function (mutable p: &Parser).expr() -> uint64 {
    let mutable value = p.term()
    loop {
        when p.peek() is {
            '+' => {
                p.next()
                value += p.term()
            }
            '-' => {
                p.next()
                value -= p.term()
            }
            '|' => {
                p.next()
                value |= p.term()
            }
            '^' => {
                p.next()
                value ^= p.term()
            }
            _ => {
                return value
            }
        }
    }
}

// Parser.float_expr = fconst | '-' floatExpr | '+' floatExpr | '(' floatExpr ')'
function (mutable p: &Parser).float_expr() -> float {
    let tok = p.next()
    when tok.scan_token is {
        '(' => {
            let v = p.float_expr()
            if p.next().scan_token != ')' {
                p.errorf("missing closing paren")
            }
            return v
        }
        '+' => {
            return +p.float_expr()
        }
        '-' => {
            return -p.float_expr()
        }
        scanner::FLOAT => {
            return p.atof(tok.string())
        }
    }
    p.errorf("unexpected %s evaluating float expression", tok)
    return 0
}

// Parser.term = factor | factor ('*' | '/' | '%' | '>>' | '<<' | '&') factor
function (mutable p: &Parser).term() -> uint64 {
    let mutable value = p.factor()
    loop {
        when p.peek() is {
            '*' => {
                p.next()
                value *= p.factor()
            }
            '/' => {
                p.next()
                if value as int64 < 0 {
                    p.errorf("divide of value with high bit set")
                }
                let divisor = p.factor()
                if divisor == 0 {
                    p.errorf("division by zero")
                } else {
                    value /= divisor
                }
            }
            '%' => {
                p.next()
                let divisor = p.factor()
                if value as int64 < 0 {
                    p.errorf("modulo of value with high bit set")
                }
                if divisor == 0 {
                    p.errorf("modulo by zero")
                } else {
                    value %= divisor
                }
            }
            lex::LSH => {
                p.next()
                let shift = p.factor()
                if shift as int64 < 0 {
                    p.errorf("negative left shift count")
                }
                return value << shift
            }
            lex::RSH => {
                p.next()
                let shift = p.term()
                if shift as int64 < 0 {
                    p.errorf("negative right shift count")
                }
                if value as int64 < 0 {
                    p.errorf("right shift of value with high bit set")
                }
                value >>= shift
            }
            '&' => {
                p.next()
                value &= p.factor()
            }
            _ => {
                return value
            }
        }
    }
}

// Parser.factor = const | '+' factor | '-' factor | '~' factor | '(' expr ')'
function (mutable p: &Parser).factor() -> uint64 {
    let tok = p.next()
    when tok.scan_token is {
        scanner::INT => {
            return p.atoi(tok.string())
        }
        scanner::CHAR => {
            let (str, err) = strconv::unquote(tok.string())
            if err != nil {
                p.errorf("%s", err)
            }
            let (r, w) = utf8::decode_rune_in_string(str)
            if w == 1 and r == utf8::RUNE_ERROR {
                p.errorf("illegal UTF-8 encoding for character constant")
            }
            return r as uint64
        }
        '+' => {
            return +p.factor()
        }
        '-' => {
            return -p.factor()
        }
        '~' => {
            return ~p.factor()
        }
        '(' => {
            let v = p.expr()
            if p.next().scan_token != ')' {
                p.errorf("missing closing paren")
            }
            return v
        }
    }
    p.errorf("unexpected %s evaluating expression", tok)
    return 0
}

// Parser.positive_atoi returns an int64 that must be >= 0.
function (mutable p: &Parser).positive_atoi(str: string) -> int64 {
    let (value, err) = strconv::parse_int(str, 0, 64)
    if err != nil {
        p.errorf("%s", err)
    }
    if value < 0 {
        p.errorf("%s overflows int64", str)
    }
    return value
}

function (mutable p: &Parser).atoi(str: string) -> uint64 {
    let (value, err) = strconv::parse_uint(str, 0, 64)
    if err != nil {
        p.errorf("%s", err)
    }
    return value
}

function (mutable p: &Parser).atof(str: string) -> float {
    let (value, err) = strconv::parse_float(str, 64)
    if err != nil {
        p.errorf("%s", err)
    }
    return value
}

// eof represents the end of input.
export let eof = lex::make(scanner::EOF, "EOF")

function (mutable p: &Parser).next() -> lex::Token {
    if not p.more() {
        return eof
    }
    let tok = p.input[p.input_pos]
    p.input_pos += 1
    return tok
}

function (mutable p: &Parser).back() {
    if p.input_pos == 0 {
        p.errorf("internal error: backing up before BOL")
    } else {
        p.input_pos -= 1
    }
}

function (mutable p: &Parser).peek() -> lex::ScanToken {
    if p.more() {
        return p.input[p.input_pos].scan_token
    }
    return scanner::EOF
}

function (p: &Parser).more() -> boolean {
    return p.input_pos < p.input.length()
}

// Parser.get verifies that the next item has the expected type and returns it.
function (mutable p: &Parser).get(expected: lex::ScanToken) -> lex::Token {
    p.expect(expected, expected.string())
    return p.next()
}

// Parser.expect_operand_end verifies that the parsing state is properly at the end of an operand.
function (mutable p: &Parser).expect_operand_end() {
    p.expect(scanner::EOF, "end of operand")
}

// Parser.expect verifies that the next item has the expected type. It does not consume it.
function (mutable p: &Parser).expect(expected_token: lex::ScanToken, expected_message: string) {
    if p.peek() != expected_token {
        p.errorf("expected %s, found %s", expected_message, p.next())
    }
}

// Parser.have reports whether the remaining tokens (including the current one) contain the specified token.
function (p: &Parser).have(token: lex::ScanToken) -> boolean {
    {
        let mutable i = p.input_pos
        while i < p.input.length() {
            if p.input[i].scan_token == token {
                return true
            }
            i += 1
        }
    }
    return false
}

// Parser.at reports whether the next tokens are as requested.
function (p: &Parser).at(next: [lex::ScanToken]...) -> boolean {
    if p.input.length() - p.input_pos < next.length() {
        return false
    }
    for (i, r) in next {
        if p.input[p.input_pos + i].scan_token != r {
            return false
        }
    }
    return true
}
