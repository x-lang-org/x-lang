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

// Translated from go1.27.5 src/cmd/internal/obj/riscv/cpu.go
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
export let riscv64_dwarf_registers = {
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
export const AADDI = 16399

export const ASLTI = 16400

export const ASLTIU = 16401

export const AANDI = 16402

export const AORI = 16403

export const AXORI = 16404

export const ASLLI = 16405

export const ASRLI = 16406

export const ASRAI = 16407

export const ALUI = 16408

export const AAUIPC = 16409

export const AADD = 16410

export const ASLT = 16411

export const ASLTU = 16412

export const AAND = 16413

export const AOR = 16414

export const AXOR = 16415

export const ASLL = 16416

export const ASRL = 16417

export const ASUB = 16418

export const ASRA = 16419

// 2.5: Control Transfer Instructions
export const AJAL = 16420

export const AJALR = 16421

export const ABEQ = 16422

export const ABNE = 16423

export const ABLT = 16424

export const ABLTU = 16425

export const ABGE = 16426

export const ABGEU = 16427

// 2.6: Load and Store Instructions
export const ALW = 16428

export const ALWU = 16429

export const ALH = 16430

export const ALHU = 16431

export const ALB = 16432

export const ALBU = 16433

export const ASW = 16434

export const ASH = 16435

export const ASB = 16436

// 2.7: Memory Ordering Instructions
export const AFENCE = 16437

// 4.2: Integer Computational Instructions (RV64I)
export const AADDIW = 16438

export const ASLLIW = 16439

export const ASRLIW = 16440

export const ASRAIW = 16441

export const AADDW = 16442

export const ASLLW = 16443

export const ASRLW = 16444

export const ASUBW = 16445

export const ASRAW = 16446

// 4.3: Load and Store Instructions (RV64I)
export const ALD = 16447

export const ASD = 16448

// 6.1: CSR Instructions (Zicsr)
export const ACSRRW = 16449

export const ACSRRS = 16450

export const ACSRRC = 16451

export const ACSRRWI = 16452

export const ACSRRSI = 16453

export const ACSRRCI = 16454

// 11.1: Integer Conditional Operations (Zicond)
export const ACZEROEQZ = 16455

export const ACZERONEZ = 16456

// 12.1: Multiplication Operations
export const AMUL = 16457

export const AMULH = 16458

export const AMULHU = 16459

export const AMULHSU = 16460

export const AMULW = 16461

// 12.2: Division Operations
export const ADIV = 16462

export const ADIVU = 16463

export const AREM = 16464

export const AREMU = 16465

export const ADIVW = 16466

export const ADIVUW = 16467

export const AREMW = 16468

export const AREMUW = 16469

// 13.2: Load-Reserved/Store-Conditional Instructions (Zalrsc)
export const ALRD = 16470

export const ASCD = 16471

export const ALRW = 16472

export const ASCW = 16473

// 13.4: Atomic Memory Operations (Zaamo)
export const AAMOSWAPD = 16474

export const AAMOADDD = 16475

export const AAMOANDD = 16476

export const AAMOORD = 16477

export const AAMOXORD = 16478

export const AAMOMAXD = 16479

export const AAMOMAXUD = 16480

export const AAMOMIND = 16481

export const AAMOMINUD = 16482

export const AAMOSWAPW = 16483

export const AAMOADDW = 16484

export const AAMOANDW = 16485

export const AAMOORW = 16486

export const AAMOXORW = 16487

export const AAMOMAXW = 16488

export const AAMOMAXUW = 16489

export const AAMOMINW = 16490

export const AAMOMINUW = 16491

// 21.5: Single-Precision Load and Store Instructions
export const AFLW = 16492

export const AFSW = 16493

// 21.6: Single-Precision Floating-Point Computational Instructions
export const AFADDS = 16494

export const AFSUBS = 16495

export const AFMULS = 16496

export const AFDIVS = 16497

export const AFMINS = 16498

export const AFMAXS = 16499

export const AFSQRTS = 16500

export const AFMADDS = 16501

export const AFMSUBS = 16502

export const AFNMADDS = 16503

export const AFNMSUBS = 16504

// 21.7: Single-Precision Floating-Point Conversion and Move Instructions
export const AFCVTWS = 16505

export const AFCVTLS = 16506

export const AFCVTSW = 16507

export const AFCVTSL = 16508

export const AFCVTWUS = 16509

export const AFCVTLUS = 16510

export const AFCVTSWU = 16511

export const AFCVTSLU = 16512

export const AFSGNJS = 16513

export const AFSGNJNS = 16514

export const AFSGNJXS = 16515

export const AFMVXS = 16516

export const AFMVSX = 16517

export const AFMVXW = 16518

export const AFMVWX = 16519

// 21.8: Single-Precision Floating-Point Compare Instructions
export const AFEQS = 16520

export const AFLTS = 16521

export const AFLES = 16522

// 21.9: Single-Precision Floating-Point Classify Instruction
export const AFCLASSS = 16523

// 22.3: Double-Precision Load and Store Instructions
export const AFLD = 16524

export const AFSD = 16525

// 22.4: Double-Precision Floating-Point Computational Instructions
export const AFADDD = 16526

export const AFSUBD = 16527

export const AFMULD = 16528

export const AFDIVD = 16529

export const AFMIND = 16530

export const AFMAXD = 16531

export const AFSQRTD = 16532

export const AFMADDD = 16533

export const AFMSUBD = 16534

export const AFNMADDD = 16535

export const AFNMSUBD = 16536

// 22.5: Double-Precision Floating-Point Conversion and Move Instructions
export const AFCVTWD = 16537

export const AFCVTLD = 16538

export const AFCVTDW = 16539

export const AFCVTDL = 16540

export const AFCVTWUD = 16541

export const AFCVTLUD = 16542

export const AFCVTDWU = 16543

export const AFCVTDLU = 16544

export const AFCVTSD = 16545

export const AFCVTDS = 16546

export const AFSGNJD = 16547

export const AFSGNJND = 16548

export const AFSGNJXD = 16549

export const AFMVXD = 16550

export const AFMVDX = 16551

// 22.6: Double-Precision Floating-Point Compare Instructions
export const AFEQD = 16552

export const AFLTD = 16553

export const AFLED = 16554

// 22.7: Double-Precision Floating-Point Classify Instruction
export const AFCLASSD = 16555

// 23.1: Quad-Precision Load and Store Instructions
export const AFLQ = 16556

export const AFSQ = 16557

// 23.2: Quad-Precision Computational Instructions
export const AFADDQ = 16558

export const AFSUBQ = 16559

export const AFMULQ = 16560

export const AFDIVQ = 16561

export const AFMINQ = 16562

export const AFMAXQ = 16563

export const AFSQRTQ = 16564

export const AFMADDQ = 16565

export const AFMSUBQ = 16566

export const AFNMADDQ = 16567

export const AFNMSUBQ = 16568

// 23.3: Quad-Precision Convert and Move Instructions
export const AFCVTWQ = 16569

export const AFCVTLQ = 16570

export const AFCVTSQ = 16571

export const AFCVTDQ = 16572

export const AFCVTQW = 16573

export const AFCVTQL = 16574

export const AFCVTQS = 16575

export const AFCVTQD = 16576

export const AFCVTWUQ = 16577

export const AFCVTLUQ = 16578

export const AFCVTQWU = 16579

export const AFCVTQLU = 16580

export const AFSGNJQ = 16581

export const AFSGNJNQ = 16582

export const AFSGNJXQ = 16583

// 23.4: Quad-Precision Floating-Point Compare Instructions
export const AFEQQ = 16584

export const AFLEQ = 16585

export const AFLTQ = 16586

// 23.5: Quad-Precision Floating-Point Classify Instruction
export const AFCLASSQ = 16587

// 28.3.1: Compressed Stack-Pointer-Based Loads and Stores
export const ACLWSP = 16588

export const ACLDSP = 16589

export const ACFLDSP = 16590

export const ACSWSP = 16591

export const ACSDSP = 16592

export const ACFSDSP = 16593

// 28.3.2: Compressed Register-Based Loads and Stores
export const ACLW = 16594

export const ACLD = 16595

export const ACFLD = 16596

export const ACSW = 16597

export const ACSD = 16598

export const ACFSD = 16599

// 28.4: Compressed Control Transfer Instructions
export const ACJ = 16600

export const ACJR = 16601

export const ACJALR = 16602

export const ACBEQZ = 16603

export const ACBNEZ = 16604

// 28.5.1: Compressed Integer Constant-Generation Instructions
export const ACLI = 16605

export const ACLUI = 16606

// 28.5.2: Compressed Integer Register-Immediate Operations
export const ACADDI = 16607

export const ACADDIW = 16608

export const ACADDI16_SP = 16609

export const ACADDI4_SPN = 16610

export const ACSLLI = 16611

export const ACSRLI = 16612

export const ACSRAI = 16613

export const ACANDI = 16614

// 28.5.3: Compressed Integer Register-Register Operations
export const ACMV = 16615

export const ACADD = 16616

export const ACAND = 16617

export const ACOR = 16618

export const ACXOR = 16619

export const ACSUB = 16620

export const ACADDW = 16621

export const ACSUBW = 16622

// 28.5.5: Compressed NOP Instruction
export const ACNOP = 16623

// 28.5.6: Compressed Breakpoint Instruction
export const ACEBREAK = 16624

// 30.2: Address Generation Instructions (Zba)
export const AADDUW = 16625

export const ASH1_ADD = 16626

export const ASH1_ADDUW = 16627

export const ASH2_ADD = 16628

export const ASH2_ADDUW = 16629

export const ASH3_ADD = 16630

export const ASH3_ADDUW = 16631

export const ASLLIUW = 16632

// 30.3: Basic Bit Manipulation (Zbb)
export const AANDN = 16633

export const AORN = 16634

export const AXNOR = 16635

export const ACLZ = 16636

export const ACLZW = 16637

export const ACTZ = 16638

export const ACTZW = 16639

export const ACPOP = 16640

export const ACPOPW = 16641

export const AMAX = 16642

export const AMAXU = 16643

export const AMIN = 16644

export const AMINU = 16645

export const ASEXTB = 16646

export const ASEXTH = 16647

export const AZEXTH = 16648

export const AROL = 16649

export const AROLW = 16650

export const AROR = 16651

export const ARORI = 16652

export const ARORIW = 16653

export const ARORW = 16654

export const AORCB = 16655

export const AREV8 = 16656

// 30.4: Carry-less multiplication (Zbc)
export const ACLMUL = 16657

export const ACLMULH = 16658

export const ACLMULR = 16659

// 30.5: Single-bit Instructions (Zbs)
export const ABCLR = 16660

export const ABCLRI = 16661

export const ABEXT = 16662

export const ABEXTI = 16663

export const ABINV = 16664

export const ABINVI = 16665

export const ABSET = 16666

export const ABSETI = 16667

// 31.6: Configuration-Setting Instructions
export const AVSETVLI = 16668

export const AVSETIVLI = 16669

export const AVSETVL = 16670

// 31.7.4: Vector Unit-Stride Instructions
export const AVLE8_V = 16671

export const AVLE16_V = 16672

export const AVLE32_V = 16673

export const AVLE64_V = 16674

export const AVSE8_V = 16675

export const AVSE16_V = 16676

export const AVSE32_V = 16677

export const AVSE64_V = 16678

export const AVLMV = 16679

export const AVSMV = 16680

// 31.7.5: Vector Constant-Stride Instructions
export const AVLSE8_V = 16681

export const AVLSE16_V = 16682

export const AVLSE32_V = 16683

export const AVLSE64_V = 16684

export const AVSSE8_V = 16685

export const AVSSE16_V = 16686

export const AVSSE32_V = 16687

export const AVSSE64_V = 16688

// 31.7.6: Vector Indexed Instructions
export const AVLUXEI8_V = 16689

export const AVLUXEI16_V = 16690

export const AVLUXEI32_V = 16691

export const AVLUXEI64_V = 16692

export const AVLOXEI8_V = 16693

export const AVLOXEI16_V = 16694

export const AVLOXEI32_V = 16695

export const AVLOXEI64_V = 16696

export const AVSUXEI8_V = 16697

export const AVSUXEI16_V = 16698

export const AVSUXEI32_V = 16699

export const AVSUXEI64_V = 16700

export const AVSOXEI8_V = 16701

export const AVSOXEI16_V = 16702

export const AVSOXEI32_V = 16703

export const AVSOXEI64_V = 16704

// 31.7.7: Vector Unit-Stride Fault-Only-First Loads
export const AVLE8_FFV = 16705

export const AVLE16_FFV = 16706

export const AVLE32_FFV = 16707

export const AVLE64_FFV = 16708

// 31.7.8.1: Vector Unit-Stride Segment Loads and Stores
export const AVLSEG2_E8_V = 16709

export const AVLSEG3_E8_V = 16710

export const AVLSEG4_E8_V = 16711

export const AVLSEG5_E8_V = 16712

export const AVLSEG6_E8_V = 16713

export const AVLSEG7_E8_V = 16714

export const AVLSEG8_E8_V = 16715

export const AVLSEG2_E16_V = 16716

export const AVLSEG3_E16_V = 16717

export const AVLSEG4_E16_V = 16718

export const AVLSEG5_E16_V = 16719

export const AVLSEG6_E16_V = 16720

export const AVLSEG7_E16_V = 16721

export const AVLSEG8_E16_V = 16722

export const AVLSEG2_E32_V = 16723

export const AVLSEG3_E32_V = 16724

export const AVLSEG4_E32_V = 16725

export const AVLSEG5_E32_V = 16726

export const AVLSEG6_E32_V = 16727

export const AVLSEG7_E32_V = 16728

export const AVLSEG8_E32_V = 16729

export const AVLSEG2_E64_V = 16730

export const AVLSEG3_E64_V = 16731

export const AVLSEG4_E64_V = 16732

export const AVLSEG5_E64_V = 16733

export const AVLSEG6_E64_V = 16734

export const AVLSEG7_E64_V = 16735

export const AVLSEG8_E64_V = 16736

export const AVSSEG2_E8_V = 16737

export const AVSSEG3_E8_V = 16738

export const AVSSEG4_E8_V = 16739

export const AVSSEG5_E8_V = 16740

export const AVSSEG6_E8_V = 16741

export const AVSSEG7_E8_V = 16742

export const AVSSEG8_E8_V = 16743

export const AVSSEG2_E16_V = 16744

export const AVSSEG3_E16_V = 16745

export const AVSSEG4_E16_V = 16746

export const AVSSEG5_E16_V = 16747

export const AVSSEG6_E16_V = 16748

export const AVSSEG7_E16_V = 16749

export const AVSSEG8_E16_V = 16750

export const AVSSEG2_E32_V = 16751

export const AVSSEG3_E32_V = 16752

export const AVSSEG4_E32_V = 16753

export const AVSSEG5_E32_V = 16754

export const AVSSEG6_E32_V = 16755

export const AVSSEG7_E32_V = 16756

export const AVSSEG8_E32_V = 16757

export const AVSSEG2_E64_V = 16758

export const AVSSEG3_E64_V = 16759

export const AVSSEG4_E64_V = 16760

export const AVSSEG5_E64_V = 16761

export const AVSSEG6_E64_V = 16762

export const AVSSEG7_E64_V = 16763

export const AVSSEG8_E64_V = 16764

export const AVLSEG2_E8_FFV = 16765

export const AVLSEG3_E8_FFV = 16766

export const AVLSEG4_E8_FFV = 16767

export const AVLSEG5_E8_FFV = 16768

export const AVLSEG6_E8_FFV = 16769

export const AVLSEG7_E8_FFV = 16770

export const AVLSEG8_E8_FFV = 16771

export const AVLSEG2_E16_FFV = 16772

export const AVLSEG3_E16_FFV = 16773

export const AVLSEG4_E16_FFV = 16774

export const AVLSEG5_E16_FFV = 16775

export const AVLSEG6_E16_FFV = 16776

export const AVLSEG7_E16_FFV = 16777

export const AVLSEG8_E16_FFV = 16778

export const AVLSEG2_E32_FFV = 16779

export const AVLSEG3_E32_FFV = 16780

export const AVLSEG4_E32_FFV = 16781

export const AVLSEG5_E32_FFV = 16782

export const AVLSEG6_E32_FFV = 16783

export const AVLSEG7_E32_FFV = 16784

export const AVLSEG8_E32_FFV = 16785

export const AVLSEG2_E64_FFV = 16786

export const AVLSEG3_E64_FFV = 16787

export const AVLSEG4_E64_FFV = 16788

export const AVLSEG5_E64_FFV = 16789

export const AVLSEG6_E64_FFV = 16790

export const AVLSEG7_E64_FFV = 16791

export const AVLSEG8_E64_FFV = 16792

// 31.7.8.2: Vector Constant-Stride Segment Loads and Stores
export const AVLSSEG2_E8_V = 16793

export const AVLSSEG3_E8_V = 16794

export const AVLSSEG4_E8_V = 16795

export const AVLSSEG5_E8_V = 16796

export const AVLSSEG6_E8_V = 16797

export const AVLSSEG7_E8_V = 16798

export const AVLSSEG8_E8_V = 16799

export const AVLSSEG2_E16_V = 16800

export const AVLSSEG3_E16_V = 16801

export const AVLSSEG4_E16_V = 16802

export const AVLSSEG5_E16_V = 16803

export const AVLSSEG6_E16_V = 16804

export const AVLSSEG7_E16_V = 16805

export const AVLSSEG8_E16_V = 16806

export const AVLSSEG2_E32_V = 16807

export const AVLSSEG3_E32_V = 16808

export const AVLSSEG4_E32_V = 16809

export const AVLSSEG5_E32_V = 16810

export const AVLSSEG6_E32_V = 16811

export const AVLSSEG7_E32_V = 16812

export const AVLSSEG8_E32_V = 16813

export const AVLSSEG2_E64_V = 16814

export const AVLSSEG3_E64_V = 16815

export const AVLSSEG4_E64_V = 16816

export const AVLSSEG5_E64_V = 16817

export const AVLSSEG6_E64_V = 16818

export const AVLSSEG7_E64_V = 16819

export const AVLSSEG8_E64_V = 16820

export const AVSSSEG2_E8_V = 16821

export const AVSSSEG3_E8_V = 16822

export const AVSSSEG4_E8_V = 16823

export const AVSSSEG5_E8_V = 16824

export const AVSSSEG6_E8_V = 16825

export const AVSSSEG7_E8_V = 16826

export const AVSSSEG8_E8_V = 16827

export const AVSSSEG2_E16_V = 16828

export const AVSSSEG3_E16_V = 16829

export const AVSSSEG4_E16_V = 16830

export const AVSSSEG5_E16_V = 16831

export const AVSSSEG6_E16_V = 16832

export const AVSSSEG7_E16_V = 16833

export const AVSSSEG8_E16_V = 16834

export const AVSSSEG2_E32_V = 16835

export const AVSSSEG3_E32_V = 16836

export const AVSSSEG4_E32_V = 16837

export const AVSSSEG5_E32_V = 16838

export const AVSSSEG6_E32_V = 16839

export const AVSSSEG7_E32_V = 16840

export const AVSSSEG8_E32_V = 16841

export const AVSSSEG2_E64_V = 16842

export const AVSSSEG3_E64_V = 16843

export const AVSSSEG4_E64_V = 16844

export const AVSSSEG5_E64_V = 16845

export const AVSSSEG6_E64_V = 16846

export const AVSSSEG7_E64_V = 16847

export const AVSSSEG8_E64_V = 16848

// 31.7.8.3: Vector Indexed Segment Loads and Stores
export const AVLOXSEG2_EI8_V = 16849

export const AVLOXSEG3_EI8_V = 16850

export const AVLOXSEG4_EI8_V = 16851

export const AVLOXSEG5_EI8_V = 16852

export const AVLOXSEG6_EI8_V = 16853

export const AVLOXSEG7_EI8_V = 16854

export const AVLOXSEG8_EI8_V = 16855

export const AVLOXSEG2_EI16_V = 16856

export const AVLOXSEG3_EI16_V = 16857

export const AVLOXSEG4_EI16_V = 16858

export const AVLOXSEG5_EI16_V = 16859

export const AVLOXSEG6_EI16_V = 16860

export const AVLOXSEG7_EI16_V = 16861

export const AVLOXSEG8_EI16_V = 16862

export const AVLOXSEG2_EI32_V = 16863

export const AVLOXSEG3_EI32_V = 16864

export const AVLOXSEG4_EI32_V = 16865

export const AVLOXSEG5_EI32_V = 16866

export const AVLOXSEG6_EI32_V = 16867

export const AVLOXSEG7_EI32_V = 16868

export const AVLOXSEG8_EI32_V = 16869

export const AVLOXSEG2_EI64_V = 16870

export const AVLOXSEG3_EI64_V = 16871

export const AVLOXSEG4_EI64_V = 16872

export const AVLOXSEG5_EI64_V = 16873

export const AVLOXSEG6_EI64_V = 16874

export const AVLOXSEG7_EI64_V = 16875

export const AVLOXSEG8_EI64_V = 16876

export const AVSOXSEG2_EI8_V = 16877

export const AVSOXSEG3_EI8_V = 16878

export const AVSOXSEG4_EI8_V = 16879

export const AVSOXSEG5_EI8_V = 16880

export const AVSOXSEG6_EI8_V = 16881

export const AVSOXSEG7_EI8_V = 16882

export const AVSOXSEG8_EI8_V = 16883

export const AVSOXSEG2_EI16_V = 16884

export const AVSOXSEG3_EI16_V = 16885

export const AVSOXSEG4_EI16_V = 16886

export const AVSOXSEG5_EI16_V = 16887

export const AVSOXSEG6_EI16_V = 16888

export const AVSOXSEG7_EI16_V = 16889

export const AVSOXSEG8_EI16_V = 16890

export const AVSOXSEG2_EI32_V = 16891

export const AVSOXSEG3_EI32_V = 16892

export const AVSOXSEG4_EI32_V = 16893

export const AVSOXSEG5_EI32_V = 16894

export const AVSOXSEG6_EI32_V = 16895

export const AVSOXSEG7_EI32_V = 16896

export const AVSOXSEG8_EI32_V = 16897

export const AVSOXSEG2_EI64_V = 16898

export const AVSOXSEG3_EI64_V = 16899

export const AVSOXSEG4_EI64_V = 16900

export const AVSOXSEG5_EI64_V = 16901

export const AVSOXSEG6_EI64_V = 16902

export const AVSOXSEG7_EI64_V = 16903

export const AVSOXSEG8_EI64_V = 16904

export const AVLUXSEG2_EI8_V = 16905

export const AVLUXSEG3_EI8_V = 16906

export const AVLUXSEG4_EI8_V = 16907

export const AVLUXSEG5_EI8_V = 16908

export const AVLUXSEG6_EI8_V = 16909

export const AVLUXSEG7_EI8_V = 16910

export const AVLUXSEG8_EI8_V = 16911

export const AVLUXSEG2_EI16_V = 16912

export const AVLUXSEG3_EI16_V = 16913

export const AVLUXSEG4_EI16_V = 16914

export const AVLUXSEG5_EI16_V = 16915

export const AVLUXSEG6_EI16_V = 16916

export const AVLUXSEG7_EI16_V = 16917

export const AVLUXSEG8_EI16_V = 16918

export const AVLUXSEG2_EI32_V = 16919

export const AVLUXSEG3_EI32_V = 16920

export const AVLUXSEG4_EI32_V = 16921

export const AVLUXSEG5_EI32_V = 16922

export const AVLUXSEG6_EI32_V = 16923

export const AVLUXSEG7_EI32_V = 16924

export const AVLUXSEG8_EI32_V = 16925

export const AVLUXSEG2_EI64_V = 16926

export const AVLUXSEG3_EI64_V = 16927

export const AVLUXSEG4_EI64_V = 16928

export const AVLUXSEG5_EI64_V = 16929

export const AVLUXSEG6_EI64_V = 16930

export const AVLUXSEG7_EI64_V = 16931

export const AVLUXSEG8_EI64_V = 16932

export const AVSUXSEG2_EI8_V = 16933

export const AVSUXSEG3_EI8_V = 16934

export const AVSUXSEG4_EI8_V = 16935

export const AVSUXSEG5_EI8_V = 16936

export const AVSUXSEG6_EI8_V = 16937

export const AVSUXSEG7_EI8_V = 16938

export const AVSUXSEG8_EI8_V = 16939

export const AVSUXSEG2_EI16_V = 16940

export const AVSUXSEG3_EI16_V = 16941

export const AVSUXSEG4_EI16_V = 16942

export const AVSUXSEG5_EI16_V = 16943

export const AVSUXSEG6_EI16_V = 16944

export const AVSUXSEG7_EI16_V = 16945

export const AVSUXSEG8_EI16_V = 16946

export const AVSUXSEG2_EI32_V = 16947

export const AVSUXSEG3_EI32_V = 16948

export const AVSUXSEG4_EI32_V = 16949

export const AVSUXSEG5_EI32_V = 16950

export const AVSUXSEG6_EI32_V = 16951

export const AVSUXSEG7_EI32_V = 16952

export const AVSUXSEG8_EI32_V = 16953

export const AVSUXSEG2_EI64_V = 16954

export const AVSUXSEG3_EI64_V = 16955

export const AVSUXSEG4_EI64_V = 16956

export const AVSUXSEG5_EI64_V = 16957

export const AVSUXSEG6_EI64_V = 16958

export const AVSUXSEG7_EI64_V = 16959

export const AVSUXSEG8_EI64_V = 16960

// 31.7.9: Vector Load/Store Whole Register Instructions
export const AVL1_RE8_V = 16961

export const AVL1_RE16_V = 16962

export const AVL1_RE32_V = 16963

export const AVL1_RE64_V = 16964

export const AVL2_RE8_V = 16965

export const AVL2_RE16_V = 16966

export const AVL2_RE32_V = 16967

export const AVL2_RE64_V = 16968

export const AVL4_RE8_V = 16969

export const AVL4_RE16_V = 16970

export const AVL4_RE32_V = 16971

export const AVL4_RE64_V = 16972

export const AVL8_RE8_V = 16973

export const AVL8_RE16_V = 16974

export const AVL8_RE32_V = 16975

export const AVL8_RE64_V = 16976

export const AVS1_RV = 16977

export const AVS2_RV = 16978

export const AVS4_RV = 16979

export const AVS8_RV = 16980

// 31.11.1: Vector Single-Width Integer Add and Subtract
export const AVADDVV = 16981

export const AVADDVX = 16982

export const AVADDVI = 16983

export const AVSUBVV = 16984

export const AVSUBVX = 16985

export const AVRSUBVX = 16986

export const AVRSUBVI = 16987

// 31.11.2: Vector Widening Integer Add/Subtract
export const AVWADDUVV = 16988

export const AVWADDUVX = 16989

export const AVWSUBUVV = 16990

export const AVWSUBUVX = 16991

export const AVWADDVV = 16992

export const AVWADDVX = 16993

export const AVWSUBVV = 16994

export const AVWSUBVX = 16995

export const AVWADDUWV = 16996

export const AVWADDUWX = 16997

export const AVWSUBUWV = 16998

export const AVWSUBUWX = 16999

export const AVWADDWV = 17000

export const AVWADDWX = 17001

export const AVWSUBWV = 17002

export const AVWSUBWX = 17003

// 31.11.3: Vector Integer Extension
export const AVZEXTVF2 = 17004

export const AVSEXTVF2 = 17005

export const AVZEXTVF4 = 17006

export const AVSEXTVF4 = 17007

export const AVZEXTVF8 = 17008

export const AVSEXTVF8 = 17009

// 31.11.4: Vector Integer Add-with-Carry / Subtract-with-Borrow Instructions
export const AVADCVVM = 17010

export const AVADCVXM = 17011

export const AVADCVIM = 17012

export const AVMADCVVM = 17013

export const AVMADCVXM = 17014

export const AVMADCVIM = 17015

export const AVMADCVV = 17016

export const AVMADCVX = 17017

export const AVMADCVI = 17018

export const AVSBCVVM = 17019

export const AVSBCVXM = 17020

export const AVMSBCVVM = 17021

export const AVMSBCVXM = 17022

export const AVMSBCVV = 17023

export const AVMSBCVX = 17024

// 31.11.5: Vector Bitwise Logical Instructions
export const AVANDVV = 17025

export const AVANDVX = 17026

export const AVANDVI = 17027

export const AVORVV = 17028

export const AVORVX = 17029

export const AVORVI = 17030

export const AVXORVV = 17031

export const AVXORVX = 17032

export const AVXORVI = 17033

// 31.11.6: Vector Single-Width Shift Instructions
export const AVSLLVV = 17034

export const AVSLLVX = 17035

export const AVSLLVI = 17036

export const AVSRLVV = 17037

export const AVSRLVX = 17038

export const AVSRLVI = 17039

export const AVSRAVV = 17040

export const AVSRAVX = 17041

export const AVSRAVI = 17042

// 31.11.7: Vector Narrowing Integer Right Shift Instructions
export const AVNSRLWV = 17043

export const AVNSRLWX = 17044

export const AVNSRLWI = 17045

export const AVNSRAWV = 17046

export const AVNSRAWX = 17047

export const AVNSRAWI = 17048

// 31.11.8: Vector Integer Compare Instructions
export const AVMSEQVV = 17049

export const AVMSEQVX = 17050

export const AVMSEQVI = 17051

export const AVMSNEVV = 17052

export const AVMSNEVX = 17053

export const AVMSNEVI = 17054

export const AVMSLTUVV = 17055

export const AVMSLTUVX = 17056

export const AVMSLTVV = 17057

export const AVMSLTVX = 17058

export const AVMSLEUVV = 17059

export const AVMSLEUVX = 17060

export const AVMSLEUVI = 17061

export const AVMSLEVV = 17062

export const AVMSLEVX = 17063

export const AVMSLEVI = 17064

export const AVMSGTUVX = 17065

export const AVMSGTUVI = 17066

export const AVMSGTVX = 17067

export const AVMSGTVI = 17068

// 31.11.9: Vector Integer Min/Max Instructions
export const AVMINUVV = 17069

export const AVMINUVX = 17070

export const AVMINVV = 17071

export const AVMINVX = 17072

export const AVMAXUVV = 17073

export const AVMAXUVX = 17074

export const AVMAXVV = 17075

export const AVMAXVX = 17076

// 31.11.10: Vector Single-Width Integer Multiply Instructions
export const AVMULVV = 17077

export const AVMULVX = 17078

export const AVMULHVV = 17079

export const AVMULHVX = 17080

export const AVMULHUVV = 17081

export const AVMULHUVX = 17082

export const AVMULHSUVV = 17083

export const AVMULHSUVX = 17084

// 31.11.11: Vector Integer Divide Instructions
export const AVDIVUVV = 17085

export const AVDIVUVX = 17086

export const AVDIVVV = 17087

export const AVDIVVX = 17088

export const AVREMUVV = 17089

export const AVREMUVX = 17090

export const AVREMVV = 17091

export const AVREMVX = 17092

// 31.11.12: Vector Widening Integer Multiply Instructions
export const AVWMULVV = 17093

export const AVWMULVX = 17094

export const AVWMULUVV = 17095

export const AVWMULUVX = 17096

export const AVWMULSUVV = 17097

export const AVWMULSUVX = 17098

// 31.11.13: Vector Single-Width Integer Multiply-Add Instructions
export const AVMACCVV = 17099

export const AVMACCVX = 17100

export const AVNMSACVV = 17101

export const AVNMSACVX = 17102

export const AVMADDVV = 17103

export const AVMADDVX = 17104

export const AVNMSUBVV = 17105

export const AVNMSUBVX = 17106

// 31.11.14: Vector Widening Integer Multiply-Add Instructions
export const AVWMACCUVV = 17107

export const AVWMACCUVX = 17108

export const AVWMACCVV = 17109

export const AVWMACCVX = 17110

export const AVWMACCSUVV = 17111

export const AVWMACCSUVX = 17112

export const AVWMACCUSVX = 17113

// 31.11.15: Vector Integer Merge Instructions
export const AVMERGEVVM = 17114

export const AVMERGEVXM = 17115

export const AVMERGEVIM = 17116

// 31.11.16: Vector Integer Move Instructions
export const AVMVVV = 17117

export const AVMVVX = 17118

export const AVMVVI = 17119

// 31.12.1: Vector Single-Width Saturating Add and Subtract
export const AVSADDUVV = 17120

export const AVSADDUVX = 17121

export const AVSADDUVI = 17122

export const AVSADDVV = 17123

export const AVSADDVX = 17124

export const AVSADDVI = 17125

export const AVSSUBUVV = 17126

export const AVSSUBUVX = 17127

export const AVSSUBVV = 17128

export const AVSSUBVX = 17129

// 31.12.2: Vector Single-Width Averaging Add and Subtract
export const AVAADDUVV = 17130

export const AVAADDUVX = 17131

export const AVAADDVV = 17132

export const AVAADDVX = 17133

export const AVASUBUVV = 17134

export const AVASUBUVX = 17135

export const AVASUBVV = 17136

export const AVASUBVX = 17137

// 31.12.3: Vector Single-Width Fractional Multiply with Rounding and Saturation
export const AVSMULVV = 17138

export const AVSMULVX = 17139

// 31.12.4: Vector Single-Width Scaling Shift Instructions
export const AVSSRLVV = 17140

export const AVSSRLVX = 17141

export const AVSSRLVI = 17142

export const AVSSRAVV = 17143

export const AVSSRAVX = 17144

export const AVSSRAVI = 17145

// 31.12.5: Vector Narrowing Fixed-Point Clip Instructions
export const AVNCLIPUWV = 17146

export const AVNCLIPUWX = 17147

export const AVNCLIPUWI = 17148

export const AVNCLIPWV = 17149

export const AVNCLIPWX = 17150

export const AVNCLIPWI = 17151

// 31.13.2: Vector Single-Width Floating-Point Add/Subtract Instructions
export const AVFADDVV = 17152

export const AVFADDVF = 17153

export const AVFSUBVV = 17154

export const AVFSUBVF = 17155

export const AVFRSUBVF = 17156

// 31.13.3: Vector Widening Floating-Point Add/Subtract Instructions
export const AVFWADDVV = 17157

export const AVFWADDVF = 17158

export const AVFWSUBVV = 17159

export const AVFWSUBVF = 17160

export const AVFWADDWV = 17161

export const AVFWADDWF = 17162

export const AVFWSUBWV = 17163

export const AVFWSUBWF = 17164

// 31.13.4: Vector Single-Width Floating-Point Multiply/Divide Instructions
export const AVFMULVV = 17165

export const AVFMULVF = 17166

export const AVFDIVVV = 17167

export const AVFDIVVF = 17168

export const AVFRDIVVF = 17169

// 31.13.5: Vector Widening Floating-Point Multiply
export const AVFWMULVV = 17170

export const AVFWMULVF = 17171

// 31.13.6: Vector Single-Width Floating-Point Fused Multiply-Add Instructions
export const AVFMACCVV = 17172

export const AVFMACCVF = 17173

export const AVFNMACCVV = 17174

export const AVFNMACCVF = 17175

export const AVFMSACVV = 17176

export const AVFMSACVF = 17177

export const AVFNMSACVV = 17178

export const AVFNMSACVF = 17179

export const AVFMADDVV = 17180

export const AVFMADDVF = 17181

export const AVFNMADDVV = 17182

export const AVFNMADDVF = 17183

export const AVFMSUBVV = 17184

export const AVFMSUBVF = 17185

export const AVFNMSUBVV = 17186

export const AVFNMSUBVF = 17187

// 31.13.7: Vector Widening Floating-Point Fused Multiply-Add Instructions
export const AVFWMACCVV = 17188

export const AVFWMACCVF = 17189

export const AVFWNMACCVV = 17190

export const AVFWNMACCVF = 17191

export const AVFWMSACVV = 17192

export const AVFWMSACVF = 17193

export const AVFWNMSACVV = 17194

export const AVFWNMSACVF = 17195

// 31.13.8: Vector Floating-Point Square-Root Instruction
export const AVFSQRTV = 17196

// 31.13.9: Vector Floating-Point Reciprocal Square-Root Estimate Instruction
export const AVFRSQRT7_V = 17197

// 31.13.10: Vector Floating-Point Reciprocal Estimate Instruction
export const AVFREC7_V = 17198

// 31.13.11: Vector Floating-Point MIN/MAX Instructions
export const AVFMINVV = 17199

export const AVFMINVF = 17200

export const AVFMAXVV = 17201

export const AVFMAXVF = 17202

// 31.13.12: Vector Floating-Point Sign-Injection Instructions
export const AVFSGNJVV = 17203

export const AVFSGNJVF = 17204

export const AVFSGNJNVV = 17205

export const AVFSGNJNVF = 17206

export const AVFSGNJXVV = 17207

export const AVFSGNJXVF = 17208

// 31.13.13: Vector Floating-Point Compare Instructions
export const AVMFEQVV = 17209

export const AVMFEQVF = 17210

export const AVMFNEVV = 17211

export const AVMFNEVF = 17212

export const AVMFLTVV = 17213

export const AVMFLTVF = 17214

export const AVMFLEVV = 17215

export const AVMFLEVF = 17216

export const AVMFGTVF = 17217

export const AVMFGEVF = 17218

// 31.13.14: Vector Floating-Point Classify Instruction
export const AVFCLASSV = 17219

// 31.13.15: Vector Floating-Point Merge Instruction
export const AVFMERGEVFM = 17220

// 31.13.16: Vector Floating-Point Move Instruction
export const AVFMVVF = 17221

// 31.13.17: Single-Width Floating-Point/Integer Type-Convert Instructions
export const AVFCVTXUFV = 17222

export const AVFCVTXFV = 17223

export const AVFCVTRTZXUFV = 17224

export const AVFCVTRTZXFV = 17225

export const AVFCVTFXUV = 17226

export const AVFCVTFXV = 17227

// 31.13.18: Widening Floating-Point/Integer Type-Convert Instructions
export const AVFWCVTXUFV = 17228

export const AVFWCVTXFV = 17229

export const AVFWCVTRTZXUFV = 17230

export const AVFWCVTRTZXFV = 17231

export const AVFWCVTFXUV = 17232

export const AVFWCVTFXV = 17233

export const AVFWCVTFFV = 17234

// 31.13.19: Narrowing Floating-Point/Integer Type-Convert Instructions
export const AVFNCVTXUFW = 17235

export const AVFNCVTXFW = 17236

export const AVFNCVTRTZXUFW = 17237

export const AVFNCVTRTZXFW = 17238

export const AVFNCVTFXUW = 17239

export const AVFNCVTFXW = 17240

export const AVFNCVTFFW = 17241

export const AVFNCVTRODFFW = 17242

// 31.14.1: Vector Single-Width Integer Reduction Instructions
export const AVREDSUMVS = 17243

export const AVREDMAXUVS = 17244

export const AVREDMAXVS = 17245

export const AVREDMINUVS = 17246

export const AVREDMINVS = 17247

export const AVREDANDVS = 17248

export const AVREDORVS = 17249

export const AVREDXORVS = 17250

// 31.14.2: Vector Widening Integer Reduction Instructions
export const AVWREDSUMUVS = 17251

export const AVWREDSUMVS = 17252

// 31.14.3: Vector Single-Width Floating-Point Reduction Instructions
export const AVFREDOSUMVS = 17253

export const AVFREDUSUMVS = 17254

export const AVFREDMAXVS = 17255

export const AVFREDMINVS = 17256

// 31.14.4: Vector Widening Floating-Point Reduction Instructions
export const AVFWREDOSUMVS = 17257

export const AVFWREDUSUMVS = 17258

// 31.15: Vector Mask Instructions
export const AVMANDMM = 17259

export const AVMNANDMM = 17260

export const AVMANDNMM = 17261

export const AVMXORMM = 17262

export const AVMORMM = 17263

export const AVMNORMM = 17264

export const AVMORNMM = 17265

export const AVMXNORMM = 17266

export const AVCPOPM = 17267

export const AVFIRSTM = 17268

export const AVMSBFM = 17269

export const AVMSIFM = 17270

export const AVMSOFM = 17271

export const AVIOTAM = 17272

export const AVIDV = 17273

// 31.16.1: Integer Scalar Move Instructions
export const AVMVXS = 17274

export const AVMVSX = 17275

// 31.16.2: Floating-Point Scalar Move Instructions
export const AVFMVFS = 17276

export const AVFMVSF = 17277

// 31.16.3: Vector Slide Instructions
export const AVSLIDEUPVX = 17278

export const AVSLIDEUPVI = 17279

export const AVSLIDEDOWNVX = 17280

export const AVSLIDEDOWNVI = 17281

export const AVSLIDE1_UPVX = 17282

export const AVFSLIDE1_UPVF = 17283

export const AVSLIDE1_DOWNVX = 17284

export const AVFSLIDE1_DOWNVF = 17285

// 31.16.4: Vector Register Gather Instructions
export const AVRGATHERVV = 17286

export const AVRGATHEREI16_VV = 17287

export const AVRGATHERVX = 17288

export const AVRGATHERVI = 17289

// 31.16.5: Vector Compress Instruction
export const AVCOMPRESSVM = 17290

// 31.16.6: Whole Vector Register Move
export const AVMV1_RV = 17291

export const AVMV2_RV = 17292

export const AVMV4_RV = 17293

export const AVMV8_RV = 17294

// 33.2.1: Vector Basic Bit-manipulation (Zvbb)
export const AVANDNVV = 17295

export const AVANDNVX = 17296

export const AVBREVV = 17297

export const AVBREV8_V = 17298

export const AVREV8_V = 17299

export const AVCLZV = 17300

export const AVCTZV = 17301

export const AVCPOPV = 17302

export const AVROLVV = 17303

export const AVROLVX = 17304

export const AVRORVV = 17305

export const AVRORVX = 17306

export const AVRORVI = 17307

export const AVWSLLVV = 17308

export const AVWSLLVX = 17309

export const AVWSLLVI = 17310

// 33.2.2: Vector Carryless Multiplication (Zvbc)
export const AVCLMULVV = 17311

export const AVCLMULVX = 17312

export const AVCLMULHVV = 17313

export const AVCLMULHVX = 17314

// 3.3.1: Environment Call and Breakpoint
export const AECALL = 17315

export const ASCALL = 17316

export const AEBREAK = 17317

export const ASBREAK = 17318

// 3.3.2: Trap-Return Instructions
export const AMRET = 17319

export const ASRET = 17320

export const ADRET = 17321

// 3.3.3: Wait for Interrupt
export const AWFI = 17322

// 12.2.1: Supervisor Memory-Management Fence Instruction
export const ASFENCEVMA = 17323

// The escape hatch. Inserts a single 32-bit word.
export const AWORD = 17324

// Pseudo-instructions.  These get translated by the assembler into other
// instructions, based on their operands.
export const ABEQZ = 17325

export const ABGEZ = 17326

export const ABGT = 17327

export const ABGTU = 17328

export const ABGTZ = 17329

export const ABLE = 17330

export const ABLEU = 17331

export const ABLEZ = 17332

export const ABLTZ = 17333

export const ABNEZ = 17334

export const ACSRC = 17335

export const ACSRCI = 17336

export const ACSRR = 17337

export const ACSRS = 17338

export const ACSRSI = 17339

export const ACSRW = 17340

export const ACSRWI = 17341

export const AFABSD = 17342

export const AFABSS = 17343

export const AFNED = 17344

export const AFNEGD = 17345

export const AFNEGS = 17346

export const AFNES = 17347

export const AMOV = 17348

export const AMOVB = 17349

export const AMOVBU = 17350

export const AMOVD = 17351

export const AMOVF = 17352

export const AMOVH = 17353

export const AMOVHU = 17354

export const AMOVW = 17355

export const AMOVWU = 17356

export const ANEG = 17357

export const ANEGW = 17358

export const ANOT = 17359

export const APAUSE = 17360

export const ARDCYCLE = 17361

export const ARDINSTRET = 17362

export const ARDTIME = 17363

export const ASEQZ = 17364

export const ASNEZ = 17365

export const AVFABSV = 17366

export const AVFNEGV = 17367

export const AVL1_RV = 17368

export const AVL2_RV = 17369

export const AVL4_RV = 17370

export const AVL8_RV = 17371

export const AVMCLRM = 17372

export const AVMFGEVV = 17373

export const AVMFGTVV = 17374

export const AVMMVM = 17375

export const AVMNOTM = 17376

export const AVMSETM = 17377

export const AVMSGEUVI = 17378

export const AVMSGEUVV = 17379

export const AVMSGEVI = 17380

export const AVMSGEVV = 17381

export const AVMSGTUVV = 17382

export const AVMSGTVV = 17383

export const AVMSLTUVI = 17384

export const AVMSLTVI = 17385

export const AVNCVTXXW = 17386

export const AVNEGV = 17387

export const AVNOTV = 17388

export const AVWCVTUXXV = 17389

export const AVWCVTXXV = 17390

// End marker
export const ALAST = 17391

// opSuffix encoding to uint8 which fit into p.Scond
let rm_suffix_set = { "RNE": RM_RNE, "RTZ": RM_RTZ, "RDN": RM_RDN, "RUP": RM_RUP, "RMM": RM_RMM }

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

let special_operands = {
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
let unary_dst = { ARDCYCLE: true, ARDTIME: true, ARDINSTRET: true }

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
