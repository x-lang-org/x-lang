//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2008 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2008 Lucent Technologies Inc. and others
//	Portions Copyright © 2009 The Go Authors.  All rights reserved.
//	Portions Copyright © 2019 The Go Authors.  All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

// X 0.0.3 — src/cmd/internal/obj/riscv/cpu.x
module riscv

import errors
import fmt
import cmd.internal.obj

export let cs_rs: {uint16: string} = csrs

// Base register numberings.
export const REG_X0 = 20480

export const REG_X1 = 20481

export const REG_X2 = 20482

export const REG_X3 = 20483

export const REG_X4 = 20484

export const REG_X5 = 20485

export const REG_X6 = 20486

export const REG_X7 = 20487

export const REG_X8 = 20488

export const REG_X9 = 20489

export const REG_X10 = 20490

export const REG_X11 = 20491

export const REG_X12 = 20492

export const REG_X13 = 20493

export const REG_X14 = 20494

export const REG_X15 = 20495

export const REG_X16 = 20496

export const REG_X17 = 20497

export const REG_X18 = 20498

export const REG_X19 = 20499

export const REG_X20 = 20500

export const REG_X21 = 20501

export const REG_X22 = 20502

export const REG_X23 = 20503

export const REG_X24 = 20504

export const REG_X25 = 20505

export const REG_X26 = 20506

export const REG_X27 = 20507

export const REG_X28 = 20508

export const REG_X29 = 20509

export const REG_X30 = 20510

export const REG_X31 = 20511

// Floating Point register numberings.
export const REG_F0 = 20512

export const REG_F1 = 20513

export const REG_F2 = 20514

export const REG_F3 = 20515

export const REG_F4 = 20516

export const REG_F5 = 20517

export const REG_F6 = 20518

export const REG_F7 = 20519

export const REG_F8 = 20520

export const REG_F9 = 20521

export const REG_F10 = 20522

export const REG_F11 = 20523

export const REG_F12 = 20524

export const REG_F13 = 20525

export const REG_F14 = 20526

export const REG_F15 = 20527

export const REG_F16 = 20528

export const REG_F17 = 20529

export const REG_F18 = 20530

export const REG_F19 = 20531

export const REG_F20 = 20532

export const REG_F21 = 20533

export const REG_F22 = 20534

export const REG_F23 = 20535

export const REG_F24 = 20536

export const REG_F25 = 20537

export const REG_F26 = 20538

export const REG_F27 = 20539

export const REG_F28 = 20540

export const REG_F29 = 20541

export const REG_F30 = 20542

export const REG_F31 = 20543

// Vector register numberings.
export const REG_V0 = 20544

export const REG_V1 = 20545

export const REG_V2 = 20546

export const REG_V3 = 20547

export const REG_V4 = 20548

export const REG_V5 = 20549

export const REG_V6 = 20550

export const REG_V7 = 20551

export const REG_V8 = 20552

export const REG_V9 = 20553

export const REG_V10 = 20554

export const REG_V11 = 20555

export const REG_V12 = 20556

export const REG_V13 = 20557

export const REG_V14 = 20558

export const REG_V15 = 20559

export const REG_V16 = 20560

export const REG_V17 = 20561

export const REG_V18 = 20562

export const REG_V19 = 20563

export const REG_V20 = 20564

export const REG_V21 = 20565

export const REG_V22 = 20566

export const REG_V23 = 20567

export const REG_V24 = 20568

export const REG_V25 = 20569

export const REG_V26 = 20570

export const REG_V27 = 20571

export const REG_V28 = 20572

export const REG_V29 = 20573

export const REG_V30 = 20574

export const REG_V31 = 20575

// This marks the end of the register numbering.
export const REG_END = 20576

// General registers reassigned to ABI names.
export const REG_ZERO = REG_X0

export const REG_RA = REG_X1

export const REG_SP = REG_X2

export const REG_GP = REG_X3

export const REG_TP = REG_X4

export const REG_T0 = REG_X5

export const REG_T1 = REG_X6

export const REG_T2 = REG_X7

export const REG_S0 = REG_X8

export const REG_S1 = REG_X9

export const REG_A0 = REG_X10

export const REG_A1 = REG_X11

export const REG_A2 = REG_X12

export const REG_A3 = REG_X13

export const REG_A4 = REG_X14

export const REG_A5 = REG_X15

export const REG_A6 = REG_X16

export const REG_A7 = REG_X17

export const REG_S2 = REG_X18

export const REG_S3 = REG_X19

export const REG_S4 = REG_X20

export const REG_S5 = REG_X21

export const REG_S6 = REG_X22

export const REG_S7 = REG_X23

export const REG_S8 = REG_X24

export const REG_S9 = REG_X25

export const REG_S10 = REG_X26

export const REG_S11 = REG_X27

export const REG_T3 = REG_X28

export const REG_T4 = REG_X29

export const REG_T5 = REG_X30

export const REG_T6 = REG_X31

// Go runtime register names.
export const REG_CTXT = REG_S10

export const REG_G = REG_S11

export const REG_LR = REG_RA

export const REG_TMP = REG_T6

// ABI names for floating point registers.
export const REG_FT0 = REG_F0

export const REG_FT1 = REG_F1

export const REG_FT2 = REG_F2

export const REG_FT3 = REG_F3

export const REG_FT4 = REG_F4

export const REG_FT5 = REG_F5

export const REG_FT6 = REG_F6

export const REG_FT7 = REG_F7

export const REG_FS0 = REG_F8

export const REG_FS1 = REG_F9

export const REG_FA0 = REG_F10

export const REG_FA1 = REG_F11

export const REG_FA2 = REG_F12

export const REG_FA3 = REG_F13

export const REG_FA4 = REG_F14

export const REG_FA5 = REG_F15

export const REG_FA6 = REG_F16

export const REG_FA7 = REG_F17

export const REG_FS2 = REG_F18

export const REG_FS3 = REG_F19

export const REG_FS4 = REG_F20

export const REG_FS5 = REG_F21

export const REG_FS6 = REG_F22

export const REG_FS7 = REG_F23

export const REG_FS8 = REG_F24

export const REG_FS9 = REG_F25

export const REG_FS10 = REG_F26

export const REG_FS11 = REG_F27

export const REG_FT8 = REG_F28

export const REG_FT9 = REG_F29

export const REG_FT10 = REG_F30

export const REG_FT11 = REG_F31

// Names generated by the SSA compiler.
export const REGSP = REG_SP

export const REGG = REG_G

// https://github.com/riscv-non-isa/riscv-elf-psabi-doc/blob/master/riscv-dwarf.adoc#dwarf-register-numbers
export let riscv64_dwarf_registers: {int16: int16} = {
    REG_X0: 0,
    REG_X1: 1,
    REG_X2: 2,
    REG_X3: 3,
    REG_X4: 4,
    REG_X5: 5,
    REG_X6: 6,
    REG_X7: 7,
    REG_X8: 8,
    REG_X9: 9,
    REG_X10: 10,
    REG_X11: 11,
    REG_X12: 12,
    REG_X13: 13,
    REG_X14: 14,
    REG_X15: 15,
    REG_X16: 16,
    REG_X17: 17,
    REG_X18: 18,
    REG_X19: 19,
    REG_X20: 20,
    REG_X21: 21,
    REG_X22: 22,
    REG_X23: 23,
    REG_X24: 24,
    REG_X25: 25,
    REG_X26: 26,
    REG_X27: 27,
    REG_X28: 28,
    REG_X29: 29,
    REG_X30: 30,
    REG_X31: 31,
    REG_F0: 32,
    REG_F1: 33,
    REG_F2: 34,
    REG_F3: 35,
    REG_F4: 36,
    REG_F5: 37,
    REG_F6: 38,
    REG_F7: 39,
    REG_F8: 40,
    REG_F9: 41,
    REG_F10: 42,
    REG_F11: 43,
    REG_F12: 44,
    REG_F13: 45,
    REG_F14: 46,
    REG_F15: 47,
    REG_F16: 48,
    REG_F17: 49,
    REG_F18: 50,
    REG_F19: 51,
    REG_F20: 52,
    REG_F21: 53,
    REG_F22: 54,
    REG_F23: 55,
    REG_F24: 56,
    REG_F25: 57,
    REG_F26: 58,
    REG_F27: 59,
    REG_F28: 60,
    REG_F29: 61,
    REG_F30: 62,
    REG_F31: 63,
}

// USES_REG_TMP indicates that a machine instruction generated from the
// corresponding *obj.Prog uses the temporary register.
export const USES_REG_TMP = 1

// NEED_JAL_RELOC is set on JAL instructions to indicate that a
// R_RISCV_JAL relocation is needed.
export const NEED_JAL_RELOC = 2

// NEED_CALL_RELOC is set on an AUIPC instruction to indicate that it
// is the first instruction in an AUIPC + JAL pair that needs a
// R_RISCV_CALL relocation.
export const NEED_CALL_RELOC = 4

// NEED_PCREL_ITYPE_RELOC is set on AUIPC instructions to indicate that
// it is the first instruction in an AUIPC + I-type pair that needs a
// R_RISCV_PCREL_ITYPE relocation.
export const NEED_PCREL_ITYPE_RELOC = 8

// NEED_PCREL_STYPE_RELOC is set on AUIPC instructions to indicate that
// it is the first instruction in an AUIPC + S-type pair that needs a
// R_RISCV_PCREL_STYPE relocation.
export const NEED_PCREL_STYPE_RELOC = 16

// NEED_GOT_PCREL_ITYPE_RELOC is set on AUIPC instructions to indicate that
// it is the first instruction in an AUIPC + I-type pair that needs a
// R_RISCV_GOT_PCREL_ITYPE relocation.
export const NEED_GOT_PCREL_ITYPE_RELOC = 32

export const NEED_RELOC = NEED_JAL_RELOC | NEED_CALL_RELOC | NEED_PCREL_ITYPE_RELOC | NEED_PCREL_STYPE_RELOC | NEED_GOT_PCREL_ITYPE_RELOC

// 2.4: Integer Computational Instructions
export const AADDI: obj::As = 16399

export const ASLTI: obj::As = 16400

export const ASLTIU: obj::As = 16401

export const AANDI: obj::As = 16402

export const AORI: obj::As = 16403

export const AXORI: obj::As = 16404

export const ASLLI: obj::As = 16405

export const ASRLI: obj::As = 16406

export const ASRAI: obj::As = 16407

export const ALUI: obj::As = 16408

export const AAUIPC: obj::As = 16409

export const AADD: obj::As = 16410

export const ASLT: obj::As = 16411

export const ASLTU: obj::As = 16412

export const AAND: obj::As = 16413

export const AOR: obj::As = 16414

export const AXOR: obj::As = 16415

export const ASLL: obj::As = 16416

export const ASRL: obj::As = 16417

export const ASUB: obj::As = 16418

export const ASRA: obj::As = 16419

// 2.5: Control Transfer Instructions
export const AJAL: obj::As = 16420

export const AJALR: obj::As = 16421

export const ABEQ: obj::As = 16422

export const ABNE: obj::As = 16423

export const ABLT: obj::As = 16424

export const ABLTU: obj::As = 16425

export const ABGE: obj::As = 16426

export const ABGEU: obj::As = 16427

// 2.6: Load and Store Instructions
export const ALW: obj::As = 16428

export const ALWU: obj::As = 16429

export const ALH: obj::As = 16430

export const ALHU: obj::As = 16431

export const ALB: obj::As = 16432

export const ALBU: obj::As = 16433

export const ASW: obj::As = 16434

export const ASH: obj::As = 16435

export const ASB: obj::As = 16436

// 2.7: Memory Ordering Instructions
export const AFENCE: obj::As = 16437

// 4.2: Integer Computational Instructions (RV64I)
export const AADDIW: obj::As = 16438

export const ASLLIW: obj::As = 16439

export const ASRLIW: obj::As = 16440

export const ASRAIW: obj::As = 16441

export const AADDW: obj::As = 16442

export const ASLLW: obj::As = 16443

export const ASRLW: obj::As = 16444

export const ASUBW: obj::As = 16445

export const ASRAW: obj::As = 16446

// 4.3: Load and Store Instructions (RV64I)
export const ALD: obj::As = 16447

export const ASD: obj::As = 16448

// 6.1: CSR Instructions (Zicsr)
export const ACSRRW: obj::As = 16449

export const ACSRRS: obj::As = 16450

export const ACSRRC: obj::As = 16451

export const ACSRRWI: obj::As = 16452

export const ACSRRSI: obj::As = 16453

export const ACSRRCI: obj::As = 16454

// 11.1: Integer Conditional Operations (Zicond)
export const ACZEROEQZ: obj::As = 16455

export const ACZERONEZ: obj::As = 16456

// 12.1: Multiplication Operations
export const AMUL: obj::As = 16457

export const AMULH: obj::As = 16458

export const AMULHU: obj::As = 16459

export const AMULHSU: obj::As = 16460

export const AMULW: obj::As = 16461

// 12.2: Division Operations
export const ADIV: obj::As = 16462

export const ADIVU: obj::As = 16463

export const AREM: obj::As = 16464

export const AREMU: obj::As = 16465

export const ADIVW: obj::As = 16466

export const ADIVUW: obj::As = 16467

export const AREMW: obj::As = 16468

export const AREMUW: obj::As = 16469

// 13.2: Load-Reserved/Store-Conditional Instructions (Zalrsc)
export const ALRD: obj::As = 16470

export const ASCD: obj::As = 16471

export const ALRW: obj::As = 16472

export const ASCW: obj::As = 16473

// 13.4: Atomic Memory Operations (Zaamo)
export const AAMOSWAPD: obj::As = 16474

export const AAMOADDD: obj::As = 16475

export const AAMOANDD: obj::As = 16476

export const AAMOORD: obj::As = 16477

export const AAMOXORD: obj::As = 16478

export const AAMOMAXD: obj::As = 16479

export const AAMOMAXUD: obj::As = 16480

export const AAMOMIND: obj::As = 16481

export const AAMOMINUD: obj::As = 16482

export const AAMOSWAPW: obj::As = 16483

export const AAMOADDW: obj::As = 16484

export const AAMOANDW: obj::As = 16485

export const AAMOORW: obj::As = 16486

export const AAMOXORW: obj::As = 16487

export const AAMOMAXW: obj::As = 16488

export const AAMOMAXUW: obj::As = 16489

export const AAMOMINW: obj::As = 16490

export const AAMOMINUW: obj::As = 16491

// 21.5: Single-Precision Load and Store Instructions
export const AFLW: obj::As = 16492

export const AFSW: obj::As = 16493

// 21.6: Single-Precision Floating-Point Computational Instructions
export const AFADDS: obj::As = 16494

export const AFSUBS: obj::As = 16495

export const AFMULS: obj::As = 16496

export const AFDIVS: obj::As = 16497

export const AFMINS: obj::As = 16498

export const AFMAXS: obj::As = 16499

export const AFSQRTS: obj::As = 16500

export const AFMADDS: obj::As = 16501

export const AFMSUBS: obj::As = 16502

export const AFNMADDS: obj::As = 16503

export const AFNMSUBS: obj::As = 16504

// 21.7: Single-Precision Floating-Point Conversion and Move Instructions
export const AFCVTWS: obj::As = 16505

export const AFCVTLS: obj::As = 16506

export const AFCVTSW: obj::As = 16507

export const AFCVTSL: obj::As = 16508

export const AFCVTWUS: obj::As = 16509

export const AFCVTLUS: obj::As = 16510

export const AFCVTSWU: obj::As = 16511

export const AFCVTSLU: obj::As = 16512

export const AFSGNJS: obj::As = 16513

export const AFSGNJNS: obj::As = 16514

export const AFSGNJXS: obj::As = 16515

export const AFMVXS: obj::As = 16516

export const AFMVSX: obj::As = 16517

export const AFMVXW: obj::As = 16518

export const AFMVWX: obj::As = 16519

// 21.8: Single-Precision Floating-Point Compare Instructions
export const AFEQS: obj::As = 16520

export const AFLTS: obj::As = 16521

export const AFLES: obj::As = 16522

// 21.9: Single-Precision Floating-Point Classify Instruction
export const AFCLASSS: obj::As = 16523

// 22.3: Double-Precision Load and Store Instructions
export const AFLD: obj::As = 16524

export const AFSD: obj::As = 16525

// 22.4: Double-Precision Floating-Point Computational Instructions
export const AFADDD: obj::As = 16526

export const AFSUBD: obj::As = 16527

export const AFMULD: obj::As = 16528

export const AFDIVD: obj::As = 16529

export const AFMIND: obj::As = 16530

export const AFMAXD: obj::As = 16531

export const AFSQRTD: obj::As = 16532

export const AFMADDD: obj::As = 16533

export const AFMSUBD: obj::As = 16534

export const AFNMADDD: obj::As = 16535

export const AFNMSUBD: obj::As = 16536

// 22.5: Double-Precision Floating-Point Conversion and Move Instructions
export const AFCVTWD: obj::As = 16537

export const AFCVTLD: obj::As = 16538

export const AFCVTDW: obj::As = 16539

export const AFCVTDL: obj::As = 16540

export const AFCVTWUD: obj::As = 16541

export const AFCVTLUD: obj::As = 16542

export const AFCVTDWU: obj::As = 16543

export const AFCVTDLU: obj::As = 16544

export const AFCVTSD: obj::As = 16545

export const AFCVTDS: obj::As = 16546

export const AFSGNJD: obj::As = 16547

export const AFSGNJND: obj::As = 16548

export const AFSGNJXD: obj::As = 16549

export const AFMVXD: obj::As = 16550

export const AFMVDX: obj::As = 16551

// 22.6: Double-Precision Floating-Point Compare Instructions
export const AFEQD: obj::As = 16552

export const AFLTD: obj::As = 16553

export const AFLED: obj::As = 16554

// 22.7: Double-Precision Floating-Point Classify Instruction
export const AFCLASSD: obj::As = 16555

// 23.1: Quad-Precision Load and Store Instructions
export const AFLQ: obj::As = 16556

export const AFSQ: obj::As = 16557

// 23.2: Quad-Precision Computational Instructions
export const AFADDQ: obj::As = 16558

export const AFSUBQ: obj::As = 16559

export const AFMULQ: obj::As = 16560

export const AFDIVQ: obj::As = 16561

export const AFMINQ: obj::As = 16562

export const AFMAXQ: obj::As = 16563

export const AFSQRTQ: obj::As = 16564

export const AFMADDQ: obj::As = 16565

export const AFMSUBQ: obj::As = 16566

export const AFNMADDQ: obj::As = 16567

export const AFNMSUBQ: obj::As = 16568

// 23.3: Quad-Precision Convert and Move Instructions
export const AFCVTWQ: obj::As = 16569

export const AFCVTLQ: obj::As = 16570

export const AFCVTSQ: obj::As = 16571

export const AFCVTDQ: obj::As = 16572

export const AFCVTQW: obj::As = 16573

export const AFCVTQL: obj::As = 16574

export const AFCVTQS: obj::As = 16575

export const AFCVTQD: obj::As = 16576

export const AFCVTWUQ: obj::As = 16577

export const AFCVTLUQ: obj::As = 16578

export const AFCVTQWU: obj::As = 16579

export const AFCVTQLU: obj::As = 16580

export const AFSGNJQ: obj::As = 16581

export const AFSGNJNQ: obj::As = 16582

export const AFSGNJXQ: obj::As = 16583

// 23.4: Quad-Precision Floating-Point Compare Instructions
export const AFEQQ: obj::As = 16584

export const AFLEQ: obj::As = 16585

export const AFLTQ: obj::As = 16586

// 23.5: Quad-Precision Floating-Point Classify Instruction
export const AFCLASSQ: obj::As = 16587

// 28.3.1: Compressed Stack-Pointer-Based Loads and Stores
export const ACLWSP: obj::As = 16588

export const ACLDSP: obj::As = 16589

export const ACFLDSP: obj::As = 16590

export const ACSWSP: obj::As = 16591

export const ACSDSP: obj::As = 16592

export const ACFSDSP: obj::As = 16593

// 28.3.2: Compressed Register-Based Loads and Stores
export const ACLW: obj::As = 16594

export const ACLD: obj::As = 16595

export const ACFLD: obj::As = 16596

export const ACSW: obj::As = 16597

export const ACSD: obj::As = 16598

export const ACFSD: obj::As = 16599

// 28.4: Compressed Control Transfer Instructions
export const ACJ: obj::As = 16600

export const ACJR: obj::As = 16601

export const ACJALR: obj::As = 16602

export const ACBEQZ: obj::As = 16603

export const ACBNEZ: obj::As = 16604

// 28.5.1: Compressed Integer Constant-Generation Instructions
export const ACLI: obj::As = 16605

export const ACLUI: obj::As = 16606

// 28.5.2: Compressed Integer Register-Immediate Operations
export const ACADDI: obj::As = 16607

export const ACADDIW: obj::As = 16608

export const ACADDI16_SP: obj::As = 16609

export const ACADDI4_SPN: obj::As = 16610

export const ACSLLI: obj::As = 16611

export const ACSRLI: obj::As = 16612

export const ACSRAI: obj::As = 16613

export const ACANDI: obj::As = 16614

// 28.5.3: Compressed Integer Register-Register Operations
export const ACMV: obj::As = 16615

export const ACADD: obj::As = 16616

export const ACAND: obj::As = 16617

export const ACOR: obj::As = 16618

export const ACXOR: obj::As = 16619

export const ACSUB: obj::As = 16620

export const ACADDW: obj::As = 16621

export const ACSUBW: obj::As = 16622

// 28.5.5: Compressed NOP Instruction
export const ACNOP: obj::As = 16623

// 28.5.6: Compressed Breakpoint Instruction
export const ACEBREAK: obj::As = 16624

// 30.2: Address Generation Instructions (Zba)
export const AADDUW: obj::As = 16625

export const ASH1_ADD: obj::As = 16626

export const ASH1_ADDUW: obj::As = 16627

export const ASH2_ADD: obj::As = 16628

export const ASH2_ADDUW: obj::As = 16629

export const ASH3_ADD: obj::As = 16630

export const ASH3_ADDUW: obj::As = 16631

export const ASLLIUW: obj::As = 16632

// 30.3: Basic Bit Manipulation (Zbb)
export const AANDN: obj::As = 16633

export const AORN: obj::As = 16634

export const AXNOR: obj::As = 16635

export const ACLZ: obj::As = 16636

export const ACLZW: obj::As = 16637

export const ACTZ: obj::As = 16638

export const ACTZW: obj::As = 16639

export const ACPOP: obj::As = 16640

export const ACPOPW: obj::As = 16641

export const AMAX: obj::As = 16642

export const AMAXU: obj::As = 16643

export const AMIN: obj::As = 16644

export const AMINU: obj::As = 16645

export const ASEXTB: obj::As = 16646

export const ASEXTH: obj::As = 16647

export const AZEXTH: obj::As = 16648

export const AROL: obj::As = 16649

export const AROLW: obj::As = 16650

export const AROR: obj::As = 16651

export const ARORI: obj::As = 16652

export const ARORIW: obj::As = 16653

export const ARORW: obj::As = 16654

export const AORCB: obj::As = 16655

export const AREV8: obj::As = 16656

// 30.4: Carry-less multiplication (Zbc)
export const ACLMUL: obj::As = 16657

export const ACLMULH: obj::As = 16658

export const ACLMULR: obj::As = 16659

// 30.5: Single-bit Instructions (Zbs)
export const ABCLR: obj::As = 16660

export const ABCLRI: obj::As = 16661

export const ABEXT: obj::As = 16662

export const ABEXTI: obj::As = 16663

export const ABINV: obj::As = 16664

export const ABINVI: obj::As = 16665

export const ABSET: obj::As = 16666

export const ABSETI: obj::As = 16667

// 31.6: Configuration-Setting Instructions
export const AVSETVLI: obj::As = 16668

export const AVSETIVLI: obj::As = 16669

export const AVSETVL: obj::As = 16670

// 31.7.4: Vector Unit-Stride Instructions
export const AVLE8_V: obj::As = 16671

export const AVLE16_V: obj::As = 16672

export const AVLE32_V: obj::As = 16673

export const AVLE64_V: obj::As = 16674

export const AVSE8_V: obj::As = 16675

export const AVSE16_V: obj::As = 16676

export const AVSE32_V: obj::As = 16677

export const AVSE64_V: obj::As = 16678

export const AVLMV: obj::As = 16679

export const AVSMV: obj::As = 16680

// 31.7.5: Vector Constant-Stride Instructions
export const AVLSE8_V: obj::As = 16681

export const AVLSE16_V: obj::As = 16682

export const AVLSE32_V: obj::As = 16683

export const AVLSE64_V: obj::As = 16684

export const AVSSE8_V: obj::As = 16685

export const AVSSE16_V: obj::As = 16686

export const AVSSE32_V: obj::As = 16687

export const AVSSE64_V: obj::As = 16688

// 31.7.6: Vector Indexed Instructions
export const AVLUXEI8_V: obj::As = 16689

export const AVLUXEI16_V: obj::As = 16690

export const AVLUXEI32_V: obj::As = 16691

export const AVLUXEI64_V: obj::As = 16692

export const AVLOXEI8_V: obj::As = 16693

export const AVLOXEI16_V: obj::As = 16694

export const AVLOXEI32_V: obj::As = 16695

export const AVLOXEI64_V: obj::As = 16696

export const AVSUXEI8_V: obj::As = 16697

export const AVSUXEI16_V: obj::As = 16698

export const AVSUXEI32_V: obj::As = 16699

export const AVSUXEI64_V: obj::As = 16700

export const AVSOXEI8_V: obj::As = 16701

export const AVSOXEI16_V: obj::As = 16702

export const AVSOXEI32_V: obj::As = 16703

export const AVSOXEI64_V: obj::As = 16704

// 31.7.7: Vector Unit-Stride Fault-Only-First Loads
export const AVLE8_FFV: obj::As = 16705

export const AVLE16_FFV: obj::As = 16706

export const AVLE32_FFV: obj::As = 16707

export const AVLE64_FFV: obj::As = 16708

// 31.7.8.1: Vector Unit-Stride Segment Loads and Stores
export const AVLSEG2_E8_V: obj::As = 16709

export const AVLSEG3_E8_V: obj::As = 16710

export const AVLSEG4_E8_V: obj::As = 16711

export const AVLSEG5_E8_V: obj::As = 16712

export const AVLSEG6_E8_V: obj::As = 16713

export const AVLSEG7_E8_V: obj::As = 16714

export const AVLSEG8_E8_V: obj::As = 16715

export const AVLSEG2_E16_V: obj::As = 16716

export const AVLSEG3_E16_V: obj::As = 16717

export const AVLSEG4_E16_V: obj::As = 16718

export const AVLSEG5_E16_V: obj::As = 16719

export const AVLSEG6_E16_V: obj::As = 16720

export const AVLSEG7_E16_V: obj::As = 16721

export const AVLSEG8_E16_V: obj::As = 16722

export const AVLSEG2_E32_V: obj::As = 16723

export const AVLSEG3_E32_V: obj::As = 16724

export const AVLSEG4_E32_V: obj::As = 16725

export const AVLSEG5_E32_V: obj::As = 16726

export const AVLSEG6_E32_V: obj::As = 16727

export const AVLSEG7_E32_V: obj::As = 16728

export const AVLSEG8_E32_V: obj::As = 16729

export const AVLSEG2_E64_V: obj::As = 16730

export const AVLSEG3_E64_V: obj::As = 16731

export const AVLSEG4_E64_V: obj::As = 16732

export const AVLSEG5_E64_V: obj::As = 16733

export const AVLSEG6_E64_V: obj::As = 16734

export const AVLSEG7_E64_V: obj::As = 16735

export const AVLSEG8_E64_V: obj::As = 16736

export const AVSSEG2_E8_V: obj::As = 16737

export const AVSSEG3_E8_V: obj::As = 16738

export const AVSSEG4_E8_V: obj::As = 16739

export const AVSSEG5_E8_V: obj::As = 16740

export const AVSSEG6_E8_V: obj::As = 16741

export const AVSSEG7_E8_V: obj::As = 16742

export const AVSSEG8_E8_V: obj::As = 16743

export const AVSSEG2_E16_V: obj::As = 16744

export const AVSSEG3_E16_V: obj::As = 16745

export const AVSSEG4_E16_V: obj::As = 16746

export const AVSSEG5_E16_V: obj::As = 16747

export const AVSSEG6_E16_V: obj::As = 16748

export const AVSSEG7_E16_V: obj::As = 16749

export const AVSSEG8_E16_V: obj::As = 16750

export const AVSSEG2_E32_V: obj::As = 16751

export const AVSSEG3_E32_V: obj::As = 16752

export const AVSSEG4_E32_V: obj::As = 16753

export const AVSSEG5_E32_V: obj::As = 16754

export const AVSSEG6_E32_V: obj::As = 16755

export const AVSSEG7_E32_V: obj::As = 16756

export const AVSSEG8_E32_V: obj::As = 16757

export const AVSSEG2_E64_V: obj::As = 16758

export const AVSSEG3_E64_V: obj::As = 16759

export const AVSSEG4_E64_V: obj::As = 16760

export const AVSSEG5_E64_V: obj::As = 16761

export const AVSSEG6_E64_V: obj::As = 16762

export const AVSSEG7_E64_V: obj::As = 16763

export const AVSSEG8_E64_V: obj::As = 16764

export const AVLSEG2_E8_FFV: obj::As = 16765

export const AVLSEG3_E8_FFV: obj::As = 16766

export const AVLSEG4_E8_FFV: obj::As = 16767

export const AVLSEG5_E8_FFV: obj::As = 16768

export const AVLSEG6_E8_FFV: obj::As = 16769

export const AVLSEG7_E8_FFV: obj::As = 16770

export const AVLSEG8_E8_FFV: obj::As = 16771

export const AVLSEG2_E16_FFV: obj::As = 16772

export const AVLSEG3_E16_FFV: obj::As = 16773

export const AVLSEG4_E16_FFV: obj::As = 16774

export const AVLSEG5_E16_FFV: obj::As = 16775

export const AVLSEG6_E16_FFV: obj::As = 16776

export const AVLSEG7_E16_FFV: obj::As = 16777

export const AVLSEG8_E16_FFV: obj::As = 16778

export const AVLSEG2_E32_FFV: obj::As = 16779

export const AVLSEG3_E32_FFV: obj::As = 16780

export const AVLSEG4_E32_FFV: obj::As = 16781

export const AVLSEG5_E32_FFV: obj::As = 16782

export const AVLSEG6_E32_FFV: obj::As = 16783

export const AVLSEG7_E32_FFV: obj::As = 16784

export const AVLSEG8_E32_FFV: obj::As = 16785

export const AVLSEG2_E64_FFV: obj::As = 16786

export const AVLSEG3_E64_FFV: obj::As = 16787

export const AVLSEG4_E64_FFV: obj::As = 16788

export const AVLSEG5_E64_FFV: obj::As = 16789

export const AVLSEG6_E64_FFV: obj::As = 16790

export const AVLSEG7_E64_FFV: obj::As = 16791

export const AVLSEG8_E64_FFV: obj::As = 16792

// 31.7.8.2: Vector Constant-Stride Segment Loads and Stores
export const AVLSSEG2_E8_V: obj::As = 16793

export const AVLSSEG3_E8_V: obj::As = 16794

export const AVLSSEG4_E8_V: obj::As = 16795

export const AVLSSEG5_E8_V: obj::As = 16796

export const AVLSSEG6_E8_V: obj::As = 16797

export const AVLSSEG7_E8_V: obj::As = 16798

export const AVLSSEG8_E8_V: obj::As = 16799

export const AVLSSEG2_E16_V: obj::As = 16800

export const AVLSSEG3_E16_V: obj::As = 16801

export const AVLSSEG4_E16_V: obj::As = 16802

export const AVLSSEG5_E16_V: obj::As = 16803

export const AVLSSEG6_E16_V: obj::As = 16804

export const AVLSSEG7_E16_V: obj::As = 16805

export const AVLSSEG8_E16_V: obj::As = 16806

export const AVLSSEG2_E32_V: obj::As = 16807

export const AVLSSEG3_E32_V: obj::As = 16808

export const AVLSSEG4_E32_V: obj::As = 16809

export const AVLSSEG5_E32_V: obj::As = 16810

export const AVLSSEG6_E32_V: obj::As = 16811

export const AVLSSEG7_E32_V: obj::As = 16812

export const AVLSSEG8_E32_V: obj::As = 16813

export const AVLSSEG2_E64_V: obj::As = 16814

export const AVLSSEG3_E64_V: obj::As = 16815

export const AVLSSEG4_E64_V: obj::As = 16816

export const AVLSSEG5_E64_V: obj::As = 16817

export const AVLSSEG6_E64_V: obj::As = 16818

export const AVLSSEG7_E64_V: obj::As = 16819

export const AVLSSEG8_E64_V: obj::As = 16820

export const AVSSSEG2_E8_V: obj::As = 16821

export const AVSSSEG3_E8_V: obj::As = 16822

export const AVSSSEG4_E8_V: obj::As = 16823

export const AVSSSEG5_E8_V: obj::As = 16824

export const AVSSSEG6_E8_V: obj::As = 16825

export const AVSSSEG7_E8_V: obj::As = 16826

export const AVSSSEG8_E8_V: obj::As = 16827

export const AVSSSEG2_E16_V: obj::As = 16828

export const AVSSSEG3_E16_V: obj::As = 16829

export const AVSSSEG4_E16_V: obj::As = 16830

export const AVSSSEG5_E16_V: obj::As = 16831

export const AVSSSEG6_E16_V: obj::As = 16832

export const AVSSSEG7_E16_V: obj::As = 16833

export const AVSSSEG8_E16_V: obj::As = 16834

export const AVSSSEG2_E32_V: obj::As = 16835

export const AVSSSEG3_E32_V: obj::As = 16836

export const AVSSSEG4_E32_V: obj::As = 16837

export const AVSSSEG5_E32_V: obj::As = 16838

export const AVSSSEG6_E32_V: obj::As = 16839

export const AVSSSEG7_E32_V: obj::As = 16840

export const AVSSSEG8_E32_V: obj::As = 16841

export const AVSSSEG2_E64_V: obj::As = 16842

export const AVSSSEG3_E64_V: obj::As = 16843

export const AVSSSEG4_E64_V: obj::As = 16844

export const AVSSSEG5_E64_V: obj::As = 16845

export const AVSSSEG6_E64_V: obj::As = 16846

export const AVSSSEG7_E64_V: obj::As = 16847

export const AVSSSEG8_E64_V: obj::As = 16848

// 31.7.8.3: Vector Indexed Segment Loads and Stores
export const AVLOXSEG2_EI8_V: obj::As = 16849

export const AVLOXSEG3_EI8_V: obj::As = 16850

export const AVLOXSEG4_EI8_V: obj::As = 16851

export const AVLOXSEG5_EI8_V: obj::As = 16852

export const AVLOXSEG6_EI8_V: obj::As = 16853

export const AVLOXSEG7_EI8_V: obj::As = 16854

export const AVLOXSEG8_EI8_V: obj::As = 16855

export const AVLOXSEG2_EI16_V: obj::As = 16856

export const AVLOXSEG3_EI16_V: obj::As = 16857

export const AVLOXSEG4_EI16_V: obj::As = 16858

export const AVLOXSEG5_EI16_V: obj::As = 16859

export const AVLOXSEG6_EI16_V: obj::As = 16860

export const AVLOXSEG7_EI16_V: obj::As = 16861

export const AVLOXSEG8_EI16_V: obj::As = 16862

export const AVLOXSEG2_EI32_V: obj::As = 16863

export const AVLOXSEG3_EI32_V: obj::As = 16864

export const AVLOXSEG4_EI32_V: obj::As = 16865

export const AVLOXSEG5_EI32_V: obj::As = 16866

export const AVLOXSEG6_EI32_V: obj::As = 16867

export const AVLOXSEG7_EI32_V: obj::As = 16868

export const AVLOXSEG8_EI32_V: obj::As = 16869

export const AVLOXSEG2_EI64_V: obj::As = 16870

export const AVLOXSEG3_EI64_V: obj::As = 16871

export const AVLOXSEG4_EI64_V: obj::As = 16872

export const AVLOXSEG5_EI64_V: obj::As = 16873

export const AVLOXSEG6_EI64_V: obj::As = 16874

export const AVLOXSEG7_EI64_V: obj::As = 16875

export const AVLOXSEG8_EI64_V: obj::As = 16876

export const AVSOXSEG2_EI8_V: obj::As = 16877

export const AVSOXSEG3_EI8_V: obj::As = 16878

export const AVSOXSEG4_EI8_V: obj::As = 16879

export const AVSOXSEG5_EI8_V: obj::As = 16880

export const AVSOXSEG6_EI8_V: obj::As = 16881

export const AVSOXSEG7_EI8_V: obj::As = 16882

export const AVSOXSEG8_EI8_V: obj::As = 16883

export const AVSOXSEG2_EI16_V: obj::As = 16884

export const AVSOXSEG3_EI16_V: obj::As = 16885

export const AVSOXSEG4_EI16_V: obj::As = 16886

export const AVSOXSEG5_EI16_V: obj::As = 16887

export const AVSOXSEG6_EI16_V: obj::As = 16888

export const AVSOXSEG7_EI16_V: obj::As = 16889

export const AVSOXSEG8_EI16_V: obj::As = 16890

export const AVSOXSEG2_EI32_V: obj::As = 16891

export const AVSOXSEG3_EI32_V: obj::As = 16892

export const AVSOXSEG4_EI32_V: obj::As = 16893

export const AVSOXSEG5_EI32_V: obj::As = 16894

export const AVSOXSEG6_EI32_V: obj::As = 16895

export const AVSOXSEG7_EI32_V: obj::As = 16896

export const AVSOXSEG8_EI32_V: obj::As = 16897

export const AVSOXSEG2_EI64_V: obj::As = 16898

export const AVSOXSEG3_EI64_V: obj::As = 16899

export const AVSOXSEG4_EI64_V: obj::As = 16900

export const AVSOXSEG5_EI64_V: obj::As = 16901

export const AVSOXSEG6_EI64_V: obj::As = 16902

export const AVSOXSEG7_EI64_V: obj::As = 16903

export const AVSOXSEG8_EI64_V: obj::As = 16904

export const AVLUXSEG2_EI8_V: obj::As = 16905

export const AVLUXSEG3_EI8_V: obj::As = 16906

export const AVLUXSEG4_EI8_V: obj::As = 16907

export const AVLUXSEG5_EI8_V: obj::As = 16908

export const AVLUXSEG6_EI8_V: obj::As = 16909

export const AVLUXSEG7_EI8_V: obj::As = 16910

export const AVLUXSEG8_EI8_V: obj::As = 16911

export const AVLUXSEG2_EI16_V: obj::As = 16912

export const AVLUXSEG3_EI16_V: obj::As = 16913

export const AVLUXSEG4_EI16_V: obj::As = 16914

export const AVLUXSEG5_EI16_V: obj::As = 16915

export const AVLUXSEG6_EI16_V: obj::As = 16916

export const AVLUXSEG7_EI16_V: obj::As = 16917

export const AVLUXSEG8_EI16_V: obj::As = 16918

export const AVLUXSEG2_EI32_V: obj::As = 16919

export const AVLUXSEG3_EI32_V: obj::As = 16920

export const AVLUXSEG4_EI32_V: obj::As = 16921

export const AVLUXSEG5_EI32_V: obj::As = 16922

export const AVLUXSEG6_EI32_V: obj::As = 16923

export const AVLUXSEG7_EI32_V: obj::As = 16924

export const AVLUXSEG8_EI32_V: obj::As = 16925

export const AVLUXSEG2_EI64_V: obj::As = 16926

export const AVLUXSEG3_EI64_V: obj::As = 16927

export const AVLUXSEG4_EI64_V: obj::As = 16928

export const AVLUXSEG5_EI64_V: obj::As = 16929

export const AVLUXSEG6_EI64_V: obj::As = 16930

export const AVLUXSEG7_EI64_V: obj::As = 16931

export const AVLUXSEG8_EI64_V: obj::As = 16932

export const AVSUXSEG2_EI8_V: obj::As = 16933

export const AVSUXSEG3_EI8_V: obj::As = 16934

export const AVSUXSEG4_EI8_V: obj::As = 16935

export const AVSUXSEG5_EI8_V: obj::As = 16936

export const AVSUXSEG6_EI8_V: obj::As = 16937

export const AVSUXSEG7_EI8_V: obj::As = 16938

export const AVSUXSEG8_EI8_V: obj::As = 16939

export const AVSUXSEG2_EI16_V: obj::As = 16940

export const AVSUXSEG3_EI16_V: obj::As = 16941

export const AVSUXSEG4_EI16_V: obj::As = 16942

export const AVSUXSEG5_EI16_V: obj::As = 16943

export const AVSUXSEG6_EI16_V: obj::As = 16944

export const AVSUXSEG7_EI16_V: obj::As = 16945

export const AVSUXSEG8_EI16_V: obj::As = 16946

export const AVSUXSEG2_EI32_V: obj::As = 16947

export const AVSUXSEG3_EI32_V: obj::As = 16948

export const AVSUXSEG4_EI32_V: obj::As = 16949

export const AVSUXSEG5_EI32_V: obj::As = 16950

export const AVSUXSEG6_EI32_V: obj::As = 16951

export const AVSUXSEG7_EI32_V: obj::As = 16952

export const AVSUXSEG8_EI32_V: obj::As = 16953

export const AVSUXSEG2_EI64_V: obj::As = 16954

export const AVSUXSEG3_EI64_V: obj::As = 16955

export const AVSUXSEG4_EI64_V: obj::As = 16956

export const AVSUXSEG5_EI64_V: obj::As = 16957

export const AVSUXSEG6_EI64_V: obj::As = 16958

export const AVSUXSEG7_EI64_V: obj::As = 16959

export const AVSUXSEG8_EI64_V: obj::As = 16960

// 31.7.9: Vector Load/Store Whole Register Instructions
export const AVL1_RE8_V: obj::As = 16961

export const AVL1_RE16_V: obj::As = 16962

export const AVL1_RE32_V: obj::As = 16963

export const AVL1_RE64_V: obj::As = 16964

export const AVL2_RE8_V: obj::As = 16965

export const AVL2_RE16_V: obj::As = 16966

export const AVL2_RE32_V: obj::As = 16967

export const AVL2_RE64_V: obj::As = 16968

export const AVL4_RE8_V: obj::As = 16969

export const AVL4_RE16_V: obj::As = 16970

export const AVL4_RE32_V: obj::As = 16971

export const AVL4_RE64_V: obj::As = 16972

export const AVL8_RE8_V: obj::As = 16973

export const AVL8_RE16_V: obj::As = 16974

export const AVL8_RE32_V: obj::As = 16975

export const AVL8_RE64_V: obj::As = 16976

export const AVS1_RV: obj::As = 16977

export const AVS2_RV: obj::As = 16978

export const AVS4_RV: obj::As = 16979

export const AVS8_RV: obj::As = 16980

// 31.11.1: Vector Single-Width Integer Add and Subtract
export const AVADDVV: obj::As = 16981

export const AVADDVX: obj::As = 16982

export const AVADDVI: obj::As = 16983

export const AVSUBVV: obj::As = 16984

export const AVSUBVX: obj::As = 16985

export const AVRSUBVX: obj::As = 16986

export const AVRSUBVI: obj::As = 16987

// 31.11.2: Vector Widening Integer Add/Subtract
export const AVWADDUVV: obj::As = 16988

export const AVWADDUVX: obj::As = 16989

export const AVWSUBUVV: obj::As = 16990

export const AVWSUBUVX: obj::As = 16991

export const AVWADDVV: obj::As = 16992

export const AVWADDVX: obj::As = 16993

export const AVWSUBVV: obj::As = 16994

export const AVWSUBVX: obj::As = 16995

export const AVWADDUWV: obj::As = 16996

export const AVWADDUWX: obj::As = 16997

export const AVWSUBUWV: obj::As = 16998

export const AVWSUBUWX: obj::As = 16999

export const AVWADDWV: obj::As = 17000

export const AVWADDWX: obj::As = 17001

export const AVWSUBWV: obj::As = 17002

export const AVWSUBWX: obj::As = 17003

// 31.11.3: Vector Integer Extension
export const AVZEXTVF2: obj::As = 17004

export const AVSEXTVF2: obj::As = 17005

export const AVZEXTVF4: obj::As = 17006

export const AVSEXTVF4: obj::As = 17007

export const AVZEXTVF8: obj::As = 17008

export const AVSEXTVF8: obj::As = 17009

// 31.11.4: Vector Integer Add-with-Carry / Subtract-with-Borrow Instructions
export const AVADCVVM: obj::As = 17010

export const AVADCVXM: obj::As = 17011

export const AVADCVIM: obj::As = 17012

export const AVMADCVVM: obj::As = 17013

export const AVMADCVXM: obj::As = 17014

export const AVMADCVIM: obj::As = 17015

export const AVMADCVV: obj::As = 17016

export const AVMADCVX: obj::As = 17017

export const AVMADCVI: obj::As = 17018

export const AVSBCVVM: obj::As = 17019

export const AVSBCVXM: obj::As = 17020

export const AVMSBCVVM: obj::As = 17021

export const AVMSBCVXM: obj::As = 17022

export const AVMSBCVV: obj::As = 17023

export const AVMSBCVX: obj::As = 17024

// 31.11.5: Vector Bitwise Logical Instructions
export const AVANDVV: obj::As = 17025

export const AVANDVX: obj::As = 17026

export const AVANDVI: obj::As = 17027

export const AVORVV: obj::As = 17028

export const AVORVX: obj::As = 17029

export const AVORVI: obj::As = 17030

export const AVXORVV: obj::As = 17031

export const AVXORVX: obj::As = 17032

export const AVXORVI: obj::As = 17033

// 31.11.6: Vector Single-Width Shift Instructions
export const AVSLLVV: obj::As = 17034

export const AVSLLVX: obj::As = 17035

export const AVSLLVI: obj::As = 17036

export const AVSRLVV: obj::As = 17037

export const AVSRLVX: obj::As = 17038

export const AVSRLVI: obj::As = 17039

export const AVSRAVV: obj::As = 17040

export const AVSRAVX: obj::As = 17041

export const AVSRAVI: obj::As = 17042

// 31.11.7: Vector Narrowing Integer Right Shift Instructions
export const AVNSRLWV: obj::As = 17043

export const AVNSRLWX: obj::As = 17044

export const AVNSRLWI: obj::As = 17045

export const AVNSRAWV: obj::As = 17046

export const AVNSRAWX: obj::As = 17047

export const AVNSRAWI: obj::As = 17048

// 31.11.8: Vector Integer Compare Instructions
export const AVMSEQVV: obj::As = 17049

export const AVMSEQVX: obj::As = 17050

export const AVMSEQVI: obj::As = 17051

export const AVMSNEVV: obj::As = 17052

export const AVMSNEVX: obj::As = 17053

export const AVMSNEVI: obj::As = 17054

export const AVMSLTUVV: obj::As = 17055

export const AVMSLTUVX: obj::As = 17056

export const AVMSLTVV: obj::As = 17057

export const AVMSLTVX: obj::As = 17058

export const AVMSLEUVV: obj::As = 17059

export const AVMSLEUVX: obj::As = 17060

export const AVMSLEUVI: obj::As = 17061

export const AVMSLEVV: obj::As = 17062

export const AVMSLEVX: obj::As = 17063

export const AVMSLEVI: obj::As = 17064

export const AVMSGTUVX: obj::As = 17065

export const AVMSGTUVI: obj::As = 17066

export const AVMSGTVX: obj::As = 17067

export const AVMSGTVI: obj::As = 17068

// 31.11.9: Vector Integer Min/Max Instructions
export const AVMINUVV: obj::As = 17069

export const AVMINUVX: obj::As = 17070

export const AVMINVV: obj::As = 17071

export const AVMINVX: obj::As = 17072

export const AVMAXUVV: obj::As = 17073

export const AVMAXUVX: obj::As = 17074

export const AVMAXVV: obj::As = 17075

export const AVMAXVX: obj::As = 17076

// 31.11.10: Vector Single-Width Integer Multiply Instructions
export const AVMULVV: obj::As = 17077

export const AVMULVX: obj::As = 17078

export const AVMULHVV: obj::As = 17079

export const AVMULHVX: obj::As = 17080

export const AVMULHUVV: obj::As = 17081

export const AVMULHUVX: obj::As = 17082

export const AVMULHSUVV: obj::As = 17083

export const AVMULHSUVX: obj::As = 17084

// 31.11.11: Vector Integer Divide Instructions
export const AVDIVUVV: obj::As = 17085

export const AVDIVUVX: obj::As = 17086

export const AVDIVVV: obj::As = 17087

export const AVDIVVX: obj::As = 17088

export const AVREMUVV: obj::As = 17089

export const AVREMUVX: obj::As = 17090

export const AVREMVV: obj::As = 17091

export const AVREMVX: obj::As = 17092

// 31.11.12: Vector Widening Integer Multiply Instructions
export const AVWMULVV: obj::As = 17093

export const AVWMULVX: obj::As = 17094

export const AVWMULUVV: obj::As = 17095

export const AVWMULUVX: obj::As = 17096

export const AVWMULSUVV: obj::As = 17097

export const AVWMULSUVX: obj::As = 17098

// 31.11.13: Vector Single-Width Integer Multiply-Add Instructions
export const AVMACCVV: obj::As = 17099

export const AVMACCVX: obj::As = 17100

export const AVNMSACVV: obj::As = 17101

export const AVNMSACVX: obj::As = 17102

export const AVMADDVV: obj::As = 17103

export const AVMADDVX: obj::As = 17104

export const AVNMSUBVV: obj::As = 17105

export const AVNMSUBVX: obj::As = 17106

// 31.11.14: Vector Widening Integer Multiply-Add Instructions
export const AVWMACCUVV: obj::As = 17107

export const AVWMACCUVX: obj::As = 17108

export const AVWMACCVV: obj::As = 17109

export const AVWMACCVX: obj::As = 17110

export const AVWMACCSUVV: obj::As = 17111

export const AVWMACCSUVX: obj::As = 17112

export const AVWMACCUSVX: obj::As = 17113

// 31.11.15: Vector Integer Merge Instructions
export const AVMERGEVVM: obj::As = 17114

export const AVMERGEVXM: obj::As = 17115

export const AVMERGEVIM: obj::As = 17116

// 31.11.16: Vector Integer Move Instructions
export const AVMVVV: obj::As = 17117

export const AVMVVX: obj::As = 17118

export const AVMVVI: obj::As = 17119

// 31.12.1: Vector Single-Width Saturating Add and Subtract
export const AVSADDUVV: obj::As = 17120

export const AVSADDUVX: obj::As = 17121

export const AVSADDUVI: obj::As = 17122

export const AVSADDVV: obj::As = 17123

export const AVSADDVX: obj::As = 17124

export const AVSADDVI: obj::As = 17125

export const AVSSUBUVV: obj::As = 17126

export const AVSSUBUVX: obj::As = 17127

export const AVSSUBVV: obj::As = 17128

export const AVSSUBVX: obj::As = 17129

// 31.12.2: Vector Single-Width Averaging Add and Subtract
export const AVAADDUVV: obj::As = 17130

export const AVAADDUVX: obj::As = 17131

export const AVAADDVV: obj::As = 17132

export const AVAADDVX: obj::As = 17133

export const AVASUBUVV: obj::As = 17134

export const AVASUBUVX: obj::As = 17135

export const AVASUBVV: obj::As = 17136

export const AVASUBVX: obj::As = 17137

// 31.12.3: Vector Single-Width Fractional Multiply with Rounding and Saturation
export const AVSMULVV: obj::As = 17138

export const AVSMULVX: obj::As = 17139

// 31.12.4: Vector Single-Width Scaling Shift Instructions
export const AVSSRLVV: obj::As = 17140

export const AVSSRLVX: obj::As = 17141

export const AVSSRLVI: obj::As = 17142

export const AVSSRAVV: obj::As = 17143

export const AVSSRAVX: obj::As = 17144

export const AVSSRAVI: obj::As = 17145

// 31.12.5: Vector Narrowing Fixed-Point Clip Instructions
export const AVNCLIPUWV: obj::As = 17146

export const AVNCLIPUWX: obj::As = 17147

export const AVNCLIPUWI: obj::As = 17148

export const AVNCLIPWV: obj::As = 17149

export const AVNCLIPWX: obj::As = 17150

export const AVNCLIPWI: obj::As = 17151

// 31.13.2: Vector Single-Width Floating-Point Add/Subtract Instructions
export const AVFADDVV: obj::As = 17152

export const AVFADDVF: obj::As = 17153

export const AVFSUBVV: obj::As = 17154

export const AVFSUBVF: obj::As = 17155

export const AVFRSUBVF: obj::As = 17156

// 31.13.3: Vector Widening Floating-Point Add/Subtract Instructions
export const AVFWADDVV: obj::As = 17157

export const AVFWADDVF: obj::As = 17158

export const AVFWSUBVV: obj::As = 17159

export const AVFWSUBVF: obj::As = 17160

export const AVFWADDWV: obj::As = 17161

export const AVFWADDWF: obj::As = 17162

export const AVFWSUBWV: obj::As = 17163

export const AVFWSUBWF: obj::As = 17164

// 31.13.4: Vector Single-Width Floating-Point Multiply/Divide Instructions
export const AVFMULVV: obj::As = 17165

export const AVFMULVF: obj::As = 17166

export const AVFDIVVV: obj::As = 17167

export const AVFDIVVF: obj::As = 17168

export const AVFRDIVVF: obj::As = 17169

// 31.13.5: Vector Widening Floating-Point Multiply
export const AVFWMULVV: obj::As = 17170

export const AVFWMULVF: obj::As = 17171

// 31.13.6: Vector Single-Width Floating-Point Fused Multiply-Add Instructions
export const AVFMACCVV: obj::As = 17172

export const AVFMACCVF: obj::As = 17173

export const AVFNMACCVV: obj::As = 17174

export const AVFNMACCVF: obj::As = 17175

export const AVFMSACVV: obj::As = 17176

export const AVFMSACVF: obj::As = 17177

export const AVFNMSACVV: obj::As = 17178

export const AVFNMSACVF: obj::As = 17179

export const AVFMADDVV: obj::As = 17180

export const AVFMADDVF: obj::As = 17181

export const AVFNMADDVV: obj::As = 17182

export const AVFNMADDVF: obj::As = 17183

export const AVFMSUBVV: obj::As = 17184

export const AVFMSUBVF: obj::As = 17185

export const AVFNMSUBVV: obj::As = 17186

export const AVFNMSUBVF: obj::As = 17187

// 31.13.7: Vector Widening Floating-Point Fused Multiply-Add Instructions
export const AVFWMACCVV: obj::As = 17188

export const AVFWMACCVF: obj::As = 17189

export const AVFWNMACCVV: obj::As = 17190

export const AVFWNMACCVF: obj::As = 17191

export const AVFWMSACVV: obj::As = 17192

export const AVFWMSACVF: obj::As = 17193

export const AVFWNMSACVV: obj::As = 17194

export const AVFWNMSACVF: obj::As = 17195

// 31.13.8: Vector Floating-Point Square-Root Instruction
export const AVFSQRTV: obj::As = 17196

// 31.13.9: Vector Floating-Point Reciprocal Square-Root Estimate Instruction
export const AVFRSQRT7_V: obj::As = 17197

// 31.13.10: Vector Floating-Point Reciprocal Estimate Instruction
export const AVFREC7_V: obj::As = 17198

// 31.13.11: Vector Floating-Point MIN/MAX Instructions
export const AVFMINVV: obj::As = 17199

export const AVFMINVF: obj::As = 17200

export const AVFMAXVV: obj::As = 17201

export const AVFMAXVF: obj::As = 17202

// 31.13.12: Vector Floating-Point Sign-Injection Instructions
export const AVFSGNJVV: obj::As = 17203

export const AVFSGNJVF: obj::As = 17204

export const AVFSGNJNVV: obj::As = 17205

export const AVFSGNJNVF: obj::As = 17206

export const AVFSGNJXVV: obj::As = 17207

export const AVFSGNJXVF: obj::As = 17208

// 31.13.13: Vector Floating-Point Compare Instructions
export const AVMFEQVV: obj::As = 17209

export const AVMFEQVF: obj::As = 17210

export const AVMFNEVV: obj::As = 17211

export const AVMFNEVF: obj::As = 17212

export const AVMFLTVV: obj::As = 17213

export const AVMFLTVF: obj::As = 17214

export const AVMFLEVV: obj::As = 17215

export const AVMFLEVF: obj::As = 17216

export const AVMFGTVF: obj::As = 17217

export const AVMFGEVF: obj::As = 17218

// 31.13.14: Vector Floating-Point Classify Instruction
export const AVFCLASSV: obj::As = 17219

// 31.13.15: Vector Floating-Point Merge Instruction
export const AVFMERGEVFM: obj::As = 17220

// 31.13.16: Vector Floating-Point Move Instruction
export const AVFMVVF: obj::As = 17221

// 31.13.17: Single-Width Floating-Point/Integer Type-Convert Instructions
export const AVFCVTXUFV: obj::As = 17222

export const AVFCVTXFV: obj::As = 17223

export const AVFCVTRTZXUFV: obj::As = 17224

export const AVFCVTRTZXFV: obj::As = 17225

export const AVFCVTFXUV: obj::As = 17226

export const AVFCVTFXV: obj::As = 17227

// 31.13.18: Widening Floating-Point/Integer Type-Convert Instructions
export const AVFWCVTXUFV: obj::As = 17228

export const AVFWCVTXFV: obj::As = 17229

export const AVFWCVTRTZXUFV: obj::As = 17230

export const AVFWCVTRTZXFV: obj::As = 17231

export const AVFWCVTFXUV: obj::As = 17232

export const AVFWCVTFXV: obj::As = 17233

export const AVFWCVTFFV: obj::As = 17234

// 31.13.19: Narrowing Floating-Point/Integer Type-Convert Instructions
export const AVFNCVTXUFW: obj::As = 17235

export const AVFNCVTXFW: obj::As = 17236

export const AVFNCVTRTZXUFW: obj::As = 17237

export const AVFNCVTRTZXFW: obj::As = 17238

export const AVFNCVTFXUW: obj::As = 17239

export const AVFNCVTFXW: obj::As = 17240

export const AVFNCVTFFW: obj::As = 17241

export const AVFNCVTRODFFW: obj::As = 17242

// 31.14.1: Vector Single-Width Integer Reduction Instructions
export const AVREDSUMVS: obj::As = 17243

export const AVREDMAXUVS: obj::As = 17244

export const AVREDMAXVS: obj::As = 17245

export const AVREDMINUVS: obj::As = 17246

export const AVREDMINVS: obj::As = 17247

export const AVREDANDVS: obj::As = 17248

export const AVREDORVS: obj::As = 17249

export const AVREDXORVS: obj::As = 17250

// 31.14.2: Vector Widening Integer Reduction Instructions
export const AVWREDSUMUVS: obj::As = 17251

export const AVWREDSUMVS: obj::As = 17252

// 31.14.3: Vector Single-Width Floating-Point Reduction Instructions
export const AVFREDOSUMVS: obj::As = 17253

export const AVFREDUSUMVS: obj::As = 17254

export const AVFREDMAXVS: obj::As = 17255

export const AVFREDMINVS: obj::As = 17256

// 31.14.4: Vector Widening Floating-Point Reduction Instructions
export const AVFWREDOSUMVS: obj::As = 17257

export const AVFWREDUSUMVS: obj::As = 17258

// 31.15: Vector Mask Instructions
export const AVMANDMM: obj::As = 17259

export const AVMNANDMM: obj::As = 17260

export const AVMANDNMM: obj::As = 17261

export const AVMXORMM: obj::As = 17262

export const AVMORMM: obj::As = 17263

export const AVMNORMM: obj::As = 17264

export const AVMORNMM: obj::As = 17265

export const AVMXNORMM: obj::As = 17266

export const AVCPOPM: obj::As = 17267

export const AVFIRSTM: obj::As = 17268

export const AVMSBFM: obj::As = 17269

export const AVMSIFM: obj::As = 17270

export const AVMSOFM: obj::As = 17271

export const AVIOTAM: obj::As = 17272

export const AVIDV: obj::As = 17273

// 31.16.1: Integer Scalar Move Instructions
export const AVMVXS: obj::As = 17274

export const AVMVSX: obj::As = 17275

// 31.16.2: Floating-Point Scalar Move Instructions
export const AVFMVFS: obj::As = 17276

export const AVFMVSF: obj::As = 17277

// 31.16.3: Vector Slide Instructions
export const AVSLIDEUPVX: obj::As = 17278

export const AVSLIDEUPVI: obj::As = 17279

export const AVSLIDEDOWNVX: obj::As = 17280

export const AVSLIDEDOWNVI: obj::As = 17281

export const AVSLIDE1_UPVX: obj::As = 17282

export const AVFSLIDE1_UPVF: obj::As = 17283

export const AVSLIDE1_DOWNVX: obj::As = 17284

export const AVFSLIDE1_DOWNVF: obj::As = 17285

// 31.16.4: Vector Register Gather Instructions
export const AVRGATHERVV: obj::As = 17286

export const AVRGATHEREI16_VV: obj::As = 17287

export const AVRGATHERVX: obj::As = 17288

export const AVRGATHERVI: obj::As = 17289

// 31.16.5: Vector Compress Instruction
export const AVCOMPRESSVM: obj::As = 17290

// 31.16.6: Whole Vector Register Move
export const AVMV1_RV: obj::As = 17291

export const AVMV2_RV: obj::As = 17292

export const AVMV4_RV: obj::As = 17293

export const AVMV8_RV: obj::As = 17294

// 33.2.1: Vector Basic Bit-manipulation (Zvbb)
export const AVANDNVV: obj::As = 17295

export const AVANDNVX: obj::As = 17296

export const AVBREVV: obj::As = 17297

export const AVBREV8_V: obj::As = 17298

export const AVREV8_V: obj::As = 17299

export const AVCLZV: obj::As = 17300

export const AVCTZV: obj::As = 17301

export const AVCPOPV: obj::As = 17302

export const AVROLVV: obj::As = 17303

export const AVROLVX: obj::As = 17304

export const AVRORVV: obj::As = 17305

export const AVRORVX: obj::As = 17306

export const AVRORVI: obj::As = 17307

export const AVWSLLVV: obj::As = 17308

export const AVWSLLVX: obj::As = 17309

export const AVWSLLVI: obj::As = 17310

// 33.2.2: Vector Carryless Multiplication (Zvbc)
export const AVCLMULVV: obj::As = 17311

export const AVCLMULVX: obj::As = 17312

export const AVCLMULHVV: obj::As = 17313

export const AVCLMULHVX: obj::As = 17314

// 3.3.1: Environment Call and Breakpoint
export const AECALL: obj::As = 17315

export const ASCALL: obj::As = 17316

export const AEBREAK: obj::As = 17317

export const ASBREAK: obj::As = 17318

// 3.3.2: Trap-Return Instructions
export const AMRET: obj::As = 17319

export const ASRET: obj::As = 17320

export const ADRET: obj::As = 17321

// 3.3.3: Wait for Interrupt
export const AWFI: obj::As = 17322

// 12.2.1: Supervisor Memory-Management Fence Instruction
export const ASFENCEVMA: obj::As = 17323

// The escape hatch. Inserts a single 32-bit word.
export const AWORD: obj::As = 17324

// Pseudo-instructions.  These get translated by the assembler into other
// instructions, based on their operands.
export const ABEQZ: obj::As = 17325

export const ABGEZ: obj::As = 17326

export const ABGT: obj::As = 17327

export const ABGTU: obj::As = 17328

export const ABGTZ: obj::As = 17329

export const ABLE: obj::As = 17330

export const ABLEU: obj::As = 17331

export const ABLEZ: obj::As = 17332

export const ABLTZ: obj::As = 17333

export const ABNEZ: obj::As = 17334

export const ACSRC: obj::As = 17335

export const ACSRCI: obj::As = 17336

export const ACSRR: obj::As = 17337

export const ACSRS: obj::As = 17338

export const ACSRSI: obj::As = 17339

export const ACSRW: obj::As = 17340

export const ACSRWI: obj::As = 17341

export const AFABSD: obj::As = 17342

export const AFABSS: obj::As = 17343

export const AFNED: obj::As = 17344

export const AFNEGD: obj::As = 17345

export const AFNEGS: obj::As = 17346

export const AFNES: obj::As = 17347

export const AMOV: obj::As = 17348

export const AMOVB: obj::As = 17349

export const AMOVBU: obj::As = 17350

export const AMOVD: obj::As = 17351

export const AMOVF: obj::As = 17352

export const AMOVH: obj::As = 17353

export const AMOVHU: obj::As = 17354

export const AMOVW: obj::As = 17355

export const AMOVWU: obj::As = 17356

export const ANEG: obj::As = 17357

export const ANEGW: obj::As = 17358

export const ANOT: obj::As = 17359

export const APAUSE: obj::As = 17360

export const ARDCYCLE: obj::As = 17361

export const ARDINSTRET: obj::As = 17362

export const ARDTIME: obj::As = 17363

export const ASEQZ: obj::As = 17364

export const ASNEZ: obj::As = 17365

export const AVFABSV: obj::As = 17366

export const AVFNEGV: obj::As = 17367

export const AVL1_RV: obj::As = 17368

export const AVL2_RV: obj::As = 17369

export const AVL4_RV: obj::As = 17370

export const AVL8_RV: obj::As = 17371

export const AVMCLRM: obj::As = 17372

export const AVMFGEVV: obj::As = 17373

export const AVMFGTVV: obj::As = 17374

export const AVMMVM: obj::As = 17375

export const AVMNOTM: obj::As = 17376

export const AVMSETM: obj::As = 17377

export const AVMSGEUVI: obj::As = 17378

export const AVMSGEUVV: obj::As = 17379

export const AVMSGEVI: obj::As = 17380

export const AVMSGEVV: obj::As = 17381

export const AVMSGTUVV: obj::As = 17382

export const AVMSGTVV: obj::As = 17383

export const AVMSLTUVI: obj::As = 17384

export const AVMSLTVI: obj::As = 17385

export const AVNCVTXXW: obj::As = 17386

export const AVNEGV: obj::As = 17387

export const AVNOTV: obj::As = 17388

export const AVWCVTUXXV: obj::As = 17389

export const AVWCVTXXV: obj::As = 17390

// End marker
export const ALAST: obj::As = 17391

// opSuffix encoding to uint8 which fit into p.Scond
let rm_suffix_set: {string: uint8} = { "RNE": RM_RNE, "RTZ": RM_RTZ, "RDN": RM_RDN, "RUP": RM_RUP, "RMM": RM_RMM }

const FENCE_TSO_SUFFIX_BIT: uint8 = 1 << 0

const RM_SUFFIX_BIT: uint8 = 1 << 7

function rm_suffix_encode(s: string) -> (uint8, Error) {
    if s == "" {
        return (0, errors::new("empty suffix"))
    }
    let (enc, ok) = rm_suffix_set[s]
    if not ok {
        return (0, fmt::errorf("invalid encoding for unknown suffix:%q", s))
    }
    return (enc | RM_SUFFIX_BIT, nil)
}

function rm_suffix_string(mutable u: uint8) -> (string, Error) {
    if u & RM_SUFFIX_BIT == 0 {
        return ("", fmt::errorf("invalid suffix, require round mode bit:%x", u))
    }
    u &= ~(RM_SUFFIX_BIT as byte)
    for (k, v) in rm_suffix_set {
        if v == u {
            return (k, nil)
        }
    }
    return ("", fmt::errorf("unknown suffix:%x", u))
}

export const RM_RNE: uint8 = 0

export const RM_RTZ: uint8 = 1

export const RM_RDN: uint8 = 2

export const RM_RUP: uint8 = 3

export const RM_RMM: uint8 = 4

export type SpecialOperand = integer

export const SPOP_BEGIN: SpecialOperand = obj::SPECIAL_OPERAND_RISCV_BASE

export const SPOP_RVV_BEGIN: SpecialOperand = obj::SPECIAL_OPERAND_RISCV_BASE

// Vector mask policy.
export const SPOP_MA: SpecialOperand = 65536

export const SPOP_MU: SpecialOperand = 65537

// Vector tail policy.
export const SPOP_TA: SpecialOperand = 65538

export const SPOP_TU: SpecialOperand = 65539

// Vector register group multiplier (VLMUL).
export const SPOP_M1: SpecialOperand = 65540

export const SPOP_M2: SpecialOperand = 65541

export const SPOP_M4: SpecialOperand = 65542

export const SPOP_M8: SpecialOperand = 65543

export const SPOP_MF2: SpecialOperand = 65544

export const SPOP_MF4: SpecialOperand = 65545

export const SPOP_MF8: SpecialOperand = 65546

// Vector selected element width (VSEW).
export const SPOP_E8: SpecialOperand = 65547

export const SPOP_E16: SpecialOperand = 65548

export const SPOP_E32: SpecialOperand = 65549

export const SPOP_E64: SpecialOperand = 65550

export const SPOP_RVV_END: SpecialOperand = 65551

// CSR names.  4096 special operands are reserved for RISC-V CSR names.
export const SPOP_CSR_BEGIN = SPOP_RVV_END

export const SPOP_CSR_END = SPOP_CSR_BEGIN + 4096

// FENCE operands. 16 special operands are reserved for FENCE flags (4 bits: IORW).
export const SPOP_FENCE_BEGIN = SPOP_CSR_END

export const SPOP_FENCE_W: SpecialOperand = 69648

export const SPOP_FENCE_R: SpecialOperand = 69649

export const SPOP_FENCE_RW: SpecialOperand = 69650

export const SPOP_FENCE_O: SpecialOperand = 69651

export const SPOP_FENCE_OW: SpecialOperand = 69652

export const SPOP_FENCE_OR: SpecialOperand = 69653

export const SPOP_FENCE_ORW: SpecialOperand = 69654

export const SPOP_FENCE_I: SpecialOperand = 69655

export const SPOP_FENCE_IW: SpecialOperand = 69656

export const SPOP_FENCE_IR: SpecialOperand = 69657

export const SPOP_FENCE_IRW: SpecialOperand = 69658

export const SPOP_FENCE_IO: SpecialOperand = 69659

export const SPOP_FENCE_IOW: SpecialOperand = 69660

export const SPOP_FENCE_IOR: SpecialOperand = 69661

export const SPOP_FENCE_IORW: SpecialOperand = 69662

export const SPOP_FENCE_END = SPOP_FENCE_BEGIN + 16

export const SPOP_END = SPOP_FENCE_END + 1

let special_operands: {SpecialOperand: struct { encoding: uint32, name: string }} = {
    SPOP_MA: struct { encoding: uint32, name: string } { encoding: 1, name: "MA" },
    SPOP_MU: struct { encoding: uint32, name: string } { encoding: 0, name: "MU" },
    SPOP_TA: struct { encoding: uint32, name: string } { encoding: 1, name: "TA" },
    SPOP_TU: struct { encoding: uint32, name: string } { encoding: 0, name: "TU" },
    SPOP_M1: struct { encoding: uint32, name: string } { encoding: 0, name: "M1" },
    SPOP_M2: struct { encoding: uint32, name: string } { encoding: 1, name: "M2" },
    SPOP_M4: struct { encoding: uint32, name: string } { encoding: 2, name: "M4" },
    SPOP_M8: struct { encoding: uint32, name: string } { encoding: 3, name: "M8" },
    SPOP_MF8: struct { encoding: uint32, name: string } { encoding: 5, name: "MF8" },
    SPOP_MF4: struct { encoding: uint32, name: string } { encoding: 6, name: "MF4" },
    SPOP_MF2: struct { encoding: uint32, name: string } { encoding: 7, name: "MF2" },
    SPOP_E8: struct { encoding: uint32, name: string } { encoding: 0, name: "E8" },
    SPOP_E16: struct { encoding: uint32, name: string } { encoding: 1, name: "E16" },
    SPOP_E32: struct { encoding: uint32, name: string } { encoding: 2, name: "E32" },
    SPOP_E64: struct { encoding: uint32, name: string } { encoding: 3, name: "E64" },
    SPOP_FENCE_W: struct { encoding: uint32, name: string } { encoding: 1, name: "W" },
    SPOP_FENCE_R: struct { encoding: uint32, name: string } { encoding: 2, name: "R" },
    SPOP_FENCE_RW: struct { encoding: uint32, name: string } { encoding: 3, name: "RW" },
    SPOP_FENCE_O: struct { encoding: uint32, name: string } { encoding: 4, name: "O" },
    SPOP_FENCE_OW: struct { encoding: uint32, name: string } { encoding: 5, name: "OW" },
    SPOP_FENCE_OR: struct { encoding: uint32, name: string } { encoding: 6, name: "OR" },
    SPOP_FENCE_ORW: struct { encoding: uint32, name: string } { encoding: 7, name: "ORW" },
    SPOP_FENCE_I: struct { encoding: uint32, name: string } { encoding: 8, name: "I" },
    SPOP_FENCE_IW: struct { encoding: uint32, name: string } { encoding: 9, name: "IW" },
    SPOP_FENCE_IR: struct { encoding: uint32, name: string } { encoding: 10, name: "IR" },
    SPOP_FENCE_IRW: struct { encoding: uint32, name: string } { encoding: 11, name: "IRW" },
    SPOP_FENCE_IO: struct { encoding: uint32, name: string } { encoding: 12, name: "IO" },
    SPOP_FENCE_IOW: struct { encoding: uint32, name: string } { encoding: 13, name: "IOW" },
    SPOP_FENCE_IOR: struct { encoding: uint32, name: string } { encoding: 14, name: "IOR" },
    SPOP_FENCE_IORW: struct { encoding: uint32, name: string } { encoding: 15, name: "IORW" },
}

function (so: SpecialOperand).encode() -> uint32 {
    when {
        so >= SPOP_RVV_BEGIN and so < SPOP_RVV_END => {
            let (op, ok) = special_operands[so]
            if ok {
                return op.encoding
            }
        }
        so >= SPOP_CSR_BEGIN and so < SPOP_CSR_END => {
            let csr_num = (so - SPOP_CSR_BEGIN) as uint16
            {
                let (_, ok) = csrs[csr_num]
                if ok {
                    return csr_num as uint32
                }
            }
        }
        so > SPOP_FENCE_BEGIN and so < SPOP_FENCE_END => {
            let (op, ok) = special_operands[so]
            if ok {
                return op.encoding
            }
        }
    }
    return 0
}

// SpecialOperand.string returns the textual representation of a SpecialOperand.
export function (so: SpecialOperand).string() -> string {
    when {
        so >= SPOP_RVV_BEGIN and so < SPOP_RVV_END => {
            let (op, ok) = special_operands[so]
            if ok {
                return op.name
            }
        }
        so >= SPOP_CSR_BEGIN and so < SPOP_CSR_END => {
            {
                let (csr_name, ok) = csrs[(so - SPOP_CSR_BEGIN) as uint16]
                if ok {
                    return csr_name
                }
            }
        }
        so > SPOP_FENCE_BEGIN and so < SPOP_FENCE_END => {
            let (op, ok) = special_operands[so]
            if ok {
                return op.name
            }
        }
    }
    return ""
}

// All unary instructions which write to their arguments (as opposed to reading
// from them) go here. The assembly parser uses this information to populate
// its AST in a semantically reasonable way.
// Any instructions not listed here are assumed to either be non-unary or to read
// from its argument.
let unary_dst: {obj::As: boolean} = { ARDCYCLE: true, ARDTIME: true, ARDINSTRET: true }

// B_TYPE_IMM_MASK is a mask including only the immediate portion of
// B-type instructions.
export const B_TYPE_IMM_MASK = 0xfe000f80

// CB_TYPE_IMM_MASK is a mask including only the immediate portion of
// CB-type instructions.
export const CB_TYPE_IMM_MASK = 0x1c7c

// CJ_TYPE_IMM_MASK is a mask including only the immediate portion of
// CJ-type instructions.
export const CJ_TYPE_IMM_MASK = 0x1f7c

// I_TYPE_IMM_MASK is a mask including only the immediate portion of
// I-type instructions.
export const I_TYPE_IMM_MASK = 0xfff00000

// J_TYPE_IMM_MASK is a mask including only the immediate portion of
// J-type instructions.
export const J_TYPE_IMM_MASK = 0xfffff000

// S_TYPE_IMM_MASK is a mask including only the immediate portion of
// S-type instructions.
export const S_TYPE_IMM_MASK = 0xfe000f80

// U_TYPE_IMM_MASK is a mask including only the immediate portion of
// U-type instructions.
export const U_TYPE_IMM_MASK = 0xfffff000
