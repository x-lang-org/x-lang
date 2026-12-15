// Based on cmd/internal/obj/ppc64/a.out.go.
//
//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2008 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2008 Lucent Technologies Inc. and others
//	Portions Copyright © 2009 The Go Authors. All rights reserved.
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

// X 0.0.1 — src/cmd/internal/obj/s390x/a.out.x
module s390x

import cmd.internal.obj

export const NSNAME = 8

export const NSYM = 50

export const NREG = 16

export const NFREG = 16

// General purpose registers (GPRs).
export const REG_R0 = 19456

export const REG_R1 = 19457

export const REG_R2 = 19458

export const REG_R3 = 19459

export const REG_R4 = 19460

export const REG_R5 = 19461

export const REG_R6 = 19462

export const REG_R7 = 19463

export const REG_R8 = 19464

export const REG_R9 = 19465

export const REG_R10 = 19466

export const REG_R11 = 19467

export const REG_R12 = 19468

export const REG_R13 = 19469

export const REG_R14 = 19470

export const REG_R15 = 19471

// Floating point registers (FPRs).
export const REG_F0 = 19472

export const REG_F1 = 19473

export const REG_F2 = 19474

export const REG_F3 = 19475

export const REG_F4 = 19476

export const REG_F5 = 19477

export const REG_F6 = 19478

export const REG_F7 = 19479

export const REG_F8 = 19480

export const REG_F9 = 19481

export const REG_F10 = 19482

export const REG_F11 = 19483

export const REG_F12 = 19484

export const REG_F13 = 19485

export const REG_F14 = 19486

export const REG_F15 = 19487

// Vector registers (VRs) - only available when the vector
// facility is installed.
// V0-V15 are aliases for F0-F15.
// We keep them in a separate space to make printing etc. easier
// If the code generator ever emits vector instructions it will
// need to take into account the aliasing.
export const REG_V0 = 19488

export const REG_V1 = 19489

export const REG_V2 = 19490

export const REG_V3 = 19491

export const REG_V4 = 19492

export const REG_V5 = 19493

export const REG_V6 = 19494

export const REG_V7 = 19495

export const REG_V8 = 19496

export const REG_V9 = 19497

export const REG_V10 = 19498

export const REG_V11 = 19499

export const REG_V12 = 19500

export const REG_V13 = 19501

export const REG_V14 = 19502

export const REG_V15 = 19503

export const REG_V16 = 19504

export const REG_V17 = 19505

export const REG_V18 = 19506

export const REG_V19 = 19507

export const REG_V20 = 19508

export const REG_V21 = 19509

export const REG_V22 = 19510

export const REG_V23 = 19511

export const REG_V24 = 19512

export const REG_V25 = 19513

export const REG_V26 = 19514

export const REG_V27 = 19515

export const REG_V28 = 19516

export const REG_V29 = 19517

export const REG_V30 = 19518

export const REG_V31 = 19519

// Access registers (ARs).
// The thread pointer is typically stored in the register pair
// AR0 and AR1.
export const REG_AR0 = 19520

export const REG_AR1 = 19521

export const REG_AR2 = 19522

export const REG_AR3 = 19523

export const REG_AR4 = 19524

export const REG_AR5 = 19525

export const REG_AR6 = 19526

export const REG_AR7 = 19527

export const REG_AR8 = 19528

export const REG_AR9 = 19529

export const REG_AR10 = 19530

export const REG_AR11 = 19531

export const REG_AR12 = 19532

export const REG_AR13 = 19533

export const REG_AR14 = 19534

export const REG_AR15 = 19535

export const REG_RESERVED = 19536

export const REGARG = -1

export const REGRT1 = REG_R1

export const REGRT2 = REG_R10

export const REGTMP = REG_R10

export const REGTMP2 = REG_R11

export const REGCTXT = REG_R12

export const REGG = REG_R13

export const REG_LR = REG_R14

export const REGSP = REG_R15

// LINUX for zSeries ELF Application Binary Interface Supplement
// https://refspecs.linuxfoundation.org/ELF/zSeries/lzsabi0_zSeries/x1472.html
export let mutable s390_xdwarf_registers = ({int16: int16})::new()

function init() {
    let f = function(from: int16, step: int16, to: int16, base: int16) {
        {
            let mutable r = from
            while r <= to {
                s390_xdwarf_registers[r] = (r - from) / step + base
                r += step
            }
        }
    }
    f(REG_R0, 1, REG_R15, 0)
    f(REG_F0, 2, REG_F6, 16)
    f(REG_F1, 2, REG_F7, 20)
    f(REG_F8, 2, REG_F14, 24)
    f(REG_F9, 2, REG_F15, 28)
    f(REG_V0, 2, REG_V6, 16)
    f(REG_V1, 2, REG_V7, 20)
    f(REG_V8, 2, REG_V14, 24)
    f(REG_V9, 2, REG_V15, 28)
    f(REG_AR0, 1, REG_AR15, 48)
}

export const BIG = 32768 - 8

export const DISP12 = 4096

export const DISP16 = 65536

export const DISP20 = 1048576

// mark flags
export const LEAF = 1

export const BRANCH = 2

export const USETMP = 4

export const C_NONE = 0

export const C_REG = 1

export const C_FREG = 2

export const C_VREG = 3

export const C_AREG = 4

export const C_ZCON = 5

export const C_SCON = 6

export const C_UCON = 7

export const C_ADDCON = 8

export const C_ANDCON = 9

export const C_LCON = 10

export const C_DCON = 11

export const C_SACON = 12

export const C_LACON = 13

export const C_DACON = 14

export const C_SBRA = 15

export const C_LBRA = 16

export const C_SAUTO = 17

export const C_LAUTO = 18

export const C_ZOREG = 19

export const C_SOREG = 20

export const C_LOREG = 21

export const C_TLS_LE = 22

export const C_TLS_IE = 23

export const C_GOK = 24

export const C_ADDR = 25

export const C_SYMADDR = 26

export const C_GOTADDR = 27

export const C_TEXTSIZE = 28

export const C_ANY = 29

export const C_NCLASS = 30

// integer arithmetic
export const AADD: obj::As = 18447

export const AADDC: obj::As = 18448

export const AADDE: obj::As = 18449

export const AADDW: obj::As = 18450

export const ADIVW: obj::As = 18451

export const ADIVWU: obj::As = 18452

export const ADIVD: obj::As = 18453

export const ADIVDU: obj::As = 18454

export const AMODW: obj::As = 18455

export const AMODWU: obj::As = 18456

export const AMODD: obj::As = 18457

export const AMODDU: obj::As = 18458

export const AMULLW: obj::As = 18459

export const AMULLD: obj::As = 18460

export const AMULHD: obj::As = 18461

export const AMULHDU: obj::As = 18462

export const AMLGR: obj::As = 18463

export const ASUB: obj::As = 18464

export const ASUBC: obj::As = 18465

export const ASUBV: obj::As = 18466

export const ASUBE: obj::As = 18467

export const ASUBW: obj::As = 18468

export const ANEG: obj::As = 18469

export const ANEGW: obj::As = 18470

// integer moves
export const AMOVWBR: obj::As = 18471

export const AMOVB: obj::As = 18472

export const AMOVBZ: obj::As = 18473

export const AMOVH: obj::As = 18474

export const AMOVHBR: obj::As = 18475

export const AMOVHZ: obj::As = 18476

export const AMOVW: obj::As = 18477

export const AMOVWZ: obj::As = 18478

export const AMOVD: obj::As = 18479

export const AMOVDBR: obj::As = 18480

// conditional moves
export const AMOVDEQ: obj::As = 18481

export const AMOVDGE: obj::As = 18482

export const AMOVDGT: obj::As = 18483

export const AMOVDLE: obj::As = 18484

export const AMOVDLT: obj::As = 18485

export const AMOVDNE: obj::As = 18486

export const ALOCR: obj::As = 18487

export const ALOCGR: obj::As = 18488

// find leftmost one
export const AFLOGR: obj::As = 18489

// population count
export const APOPCNT: obj::As = 18490

// integer bitwise
export const AAND: obj::As = 18491

export const AANDW: obj::As = 18492

export const AOR: obj::As = 18493

export const AORW: obj::As = 18494

export const AXOR: obj::As = 18495

export const AXORW: obj::As = 18496

export const ASLW: obj::As = 18497

export const ASLD: obj::As = 18498

export const ASRW: obj::As = 18499

export const ASRAW: obj::As = 18500

export const ASRD: obj::As = 18501

export const ASRAD: obj::As = 18502

export const ARLL: obj::As = 18503

export const ARLLG: obj::As = 18504

export const ARNSBG: obj::As = 18505

export const ARXSBG: obj::As = 18506

export const AROSBG: obj::As = 18507

export const ARNSBGT: obj::As = 18508

export const ARXSBGT: obj::As = 18509

export const AROSBGT: obj::As = 18510

export const ARISBG: obj::As = 18511

export const ARISBGN: obj::As = 18512

export const ARISBGZ: obj::As = 18513

export const ARISBGNZ: obj::As = 18514

export const ARISBHG: obj::As = 18515

export const ARISBLG: obj::As = 18516

export const ARISBHGZ: obj::As = 18517

export const ARISBLGZ: obj::As = 18518

// floating point
export const AFABS: obj::As = 18519

export const AFADD: obj::As = 18520

export const AFADDS: obj::As = 18521

export const AFCMPO: obj::As = 18522

export const AFCMPU: obj::As = 18523

export const ACEBR: obj::As = 18524

export const AFDIV: obj::As = 18525

export const AFDIVS: obj::As = 18526

export const AFMADD: obj::As = 18527

export const AFMADDS: obj::As = 18528

export const AFMOVD: obj::As = 18529

export const AFMOVS: obj::As = 18530

export const AFMSUB: obj::As = 18531

export const AFMSUBS: obj::As = 18532

export const AFMUL: obj::As = 18533

export const AFMULS: obj::As = 18534

export const AFNABS: obj::As = 18535

export const AFNEG: obj::As = 18536

export const AFNEGS: obj::As = 18537

export const ALCDBR: obj::As = 18538

export const ALEDBR: obj::As = 18539

export const ALDEBR: obj::As = 18540

export const ALPDFR: obj::As = 18541

export const ALNDFR: obj::As = 18542

export const AFSUB: obj::As = 18543

export const AFSUBS: obj::As = 18544

export const AFSQRT: obj::As = 18545

export const AFSQRTS: obj::As = 18546

export const AFIEBR: obj::As = 18547

export const AFIDBR: obj::As = 18548

export const ACPSDR: obj::As = 18549

export const ALTEBR: obj::As = 18550

export const ALTDBR: obj::As = 18551

export const ATCEB: obj::As = 18552

export const ATCDB: obj::As = 18553

// move from GPR to FPR and vice versa
export const ALDGR: obj::As = 18554

export const ALGDR: obj::As = 18555

// convert from int32/int64 to float/float64
export const ACEFBRA: obj::As = 18556

export const ACDFBRA: obj::As = 18557

export const ACEGBRA: obj::As = 18558

export const ACDGBRA: obj::As = 18559

// convert from float/float64 to int32/int64
export const ACFEBRA: obj::As = 18560

export const ACFDBRA: obj::As = 18561

export const ACGEBRA: obj::As = 18562

export const ACGDBRA: obj::As = 18563

// convert from uint32/uint64 to float/float64
export const ACELFBR: obj::As = 18564

export const ACDLFBR: obj::As = 18565

export const ACELGBR: obj::As = 18566

export const ACDLGBR: obj::As = 18567

// convert from float/float64 to uint32/uint64
export const ACLFEBR: obj::As = 18568

export const ACLFDBR: obj::As = 18569

export const ACLGEBR: obj::As = 18570

export const ACLGDBR: obj::As = 18571

// compare
export const ACMP: obj::As = 18572

export const ACMPU: obj::As = 18573

export const ACMPW: obj::As = 18574

export const ACMPWU: obj::As = 18575

// test under mask
export const ATMHH: obj::As = 18576

export const ATMHL: obj::As = 18577

export const ATMLH: obj::As = 18578

export const ATMLL: obj::As = 18579

// insert program mask
export const AIPM: obj::As = 18580

// set program mask
export const ASPM: obj::As = 18581

// compare and swap
export const ACS: obj::As = 18582

export const ACSG: obj::As = 18583

// serialize
export const ASYNC: obj::As = 18584

// branch
export const ABC: obj::As = 18585

export const ABCL: obj::As = 18586

export const ABRC: obj::As = 18587

export const ABEQ: obj::As = 18588

export const ABGE: obj::As = 18589

export const ABGT: obj::As = 18590

export const ABLE: obj::As = 18591

export const ABLT: obj::As = 18592

export const ABLEU: obj::As = 18593

export const ABLTU: obj::As = 18594

export const ABNE: obj::As = 18595

export const ABVC: obj::As = 18596

export const ABVS: obj::As = 18597

export const ASYSCALL: obj::As = 18598

// branch on count
export const ABRCT: obj::As = 18599

export const ABRCTG: obj::As = 18600

// compare and branch
export const ACRJ: obj::As = 18601

export const ACGRJ: obj::As = 18602

export const ACLRJ: obj::As = 18603

export const ACLGRJ: obj::As = 18604

export const ACIJ: obj::As = 18605

export const ACGIJ: obj::As = 18606

export const ACLIJ: obj::As = 18607

export const ACLGIJ: obj::As = 18608

export const ACMPBEQ: obj::As = 18609

export const ACMPBGE: obj::As = 18610

export const ACMPBGT: obj::As = 18611

export const ACMPBLE: obj::As = 18612

export const ACMPBLT: obj::As = 18613

export const ACMPBNE: obj::As = 18614

export const ACMPUBEQ: obj::As = 18615

export const ACMPUBGE: obj::As = 18616

export const ACMPUBGT: obj::As = 18617

export const ACMPUBLE: obj::As = 18618

export const ACMPUBLT: obj::As = 18619

export const ACMPUBNE: obj::As = 18620

// storage-and-storage
export const AMVC: obj::As = 18621

export const AMVCIN: obj::As = 18622

export const AMVCLE: obj::As = 18623

export const ACLC: obj::As = 18624

export const AXC: obj::As = 18625

export const AOC: obj::As = 18626

export const ANC: obj::As = 18627

// load
export const AEXRL: obj::As = 18628

export const ALARL: obj::As = 18629

export const ALA: obj::As = 18630

export const ALAY: obj::As = 18631

// interlocked load and op
export const ALAA: obj::As = 18632

export const ALAAG: obj::As = 18633

export const ALAAL: obj::As = 18634

export const ALAALG: obj::As = 18635

export const ALAN: obj::As = 18636

export const ALANG: obj::As = 18637

export const ALAX: obj::As = 18638

export const ALAXG: obj::As = 18639

export const ALAO: obj::As = 18640

export const ALAOG: obj::As = 18641

// load/store multiple
export const ALMY: obj::As = 18642

export const ALMG: obj::As = 18643

export const ASTMY: obj::As = 18644

export const ASTMG: obj::As = 18645

// store clock
export const ASTCK: obj::As = 18646

export const ASTCKC: obj::As = 18647

export const ASTCKE: obj::As = 18648

export const ASTCKF: obj::As = 18649

// macros
export const ACLEAR: obj::As = 18650

// crypto
export const AKM: obj::As = 18651

export const AKMC: obj::As = 18652

export const AKLMD: obj::As = 18653

export const AKIMD: obj::As = 18654

export const AKDSA: obj::As = 18655

export const AKMA: obj::As = 18656

export const AKMCTR: obj::As = 18657

// vector
export const AVA: obj::As = 18658

export const AVAB: obj::As = 18659

export const AVAH: obj::As = 18660

export const AVAF: obj::As = 18661

export const AVAG: obj::As = 18662

export const AVAQ: obj::As = 18663

export const AVACC: obj::As = 18664

export const AVACCB: obj::As = 18665

export const AVACCH: obj::As = 18666

export const AVACCF: obj::As = 18667

export const AVACCG: obj::As = 18668

export const AVACCQ: obj::As = 18669

export const AVAC: obj::As = 18670

export const AVACQ: obj::As = 18671

export const AVACCC: obj::As = 18672

export const AVACCCQ: obj::As = 18673

export const AVN: obj::As = 18674

export const AVNC: obj::As = 18675

export const AVAVG: obj::As = 18676

export const AVAVGB: obj::As = 18677

export const AVAVGH: obj::As = 18678

export const AVAVGF: obj::As = 18679

export const AVAVGG: obj::As = 18680

export const AVAVGL: obj::As = 18681

export const AVAVGLB: obj::As = 18682

export const AVAVGLH: obj::As = 18683

export const AVAVGLF: obj::As = 18684

export const AVAVGLG: obj::As = 18685

export const AVCKSM: obj::As = 18686

export const AVCEQ: obj::As = 18687

export const AVCEQB: obj::As = 18688

export const AVCEQH: obj::As = 18689

export const AVCEQF: obj::As = 18690

export const AVCEQG: obj::As = 18691

export const AVCEQBS: obj::As = 18692

export const AVCEQHS: obj::As = 18693

export const AVCEQFS: obj::As = 18694

export const AVCEQGS: obj::As = 18695

export const AVCH: obj::As = 18696

export const AVCHB: obj::As = 18697

export const AVCHH: obj::As = 18698

export const AVCHF: obj::As = 18699

export const AVCHG: obj::As = 18700

export const AVCHBS: obj::As = 18701

export const AVCHHS: obj::As = 18702

export const AVCHFS: obj::As = 18703

export const AVCHGS: obj::As = 18704

export const AVCHL: obj::As = 18705

export const AVCHLB: obj::As = 18706

export const AVCHLH: obj::As = 18707

export const AVCHLF: obj::As = 18708

export const AVCHLG: obj::As = 18709

export const AVCHLBS: obj::As = 18710

export const AVCHLHS: obj::As = 18711

export const AVCHLFS: obj::As = 18712

export const AVCHLGS: obj::As = 18713

export const AVCLZ: obj::As = 18714

export const AVCLZB: obj::As = 18715

export const AVCLZH: obj::As = 18716

export const AVCLZF: obj::As = 18717

export const AVCLZG: obj::As = 18718

export const AVCTZ: obj::As = 18719

export const AVCTZB: obj::As = 18720

export const AVCTZH: obj::As = 18721

export const AVCTZF: obj::As = 18722

export const AVCTZG: obj::As = 18723

export const AVEC: obj::As = 18724

export const AVECB: obj::As = 18725

export const AVECH: obj::As = 18726

export const AVECF: obj::As = 18727

export const AVECG: obj::As = 18728

export const AVECL: obj::As = 18729

export const AVECLB: obj::As = 18730

export const AVECLH: obj::As = 18731

export const AVECLF: obj::As = 18732

export const AVECLG: obj::As = 18733

export const AVERIM: obj::As = 18734

export const AVERIMB: obj::As = 18735

export const AVERIMH: obj::As = 18736

export const AVERIMF: obj::As = 18737

export const AVERIMG: obj::As = 18738

export const AVERLL: obj::As = 18739

export const AVERLLB: obj::As = 18740

export const AVERLLH: obj::As = 18741

export const AVERLLF: obj::As = 18742

export const AVERLLG: obj::As = 18743

export const AVERLLV: obj::As = 18744

export const AVERLLVB: obj::As = 18745

export const AVERLLVH: obj::As = 18746

export const AVERLLVF: obj::As = 18747

export const AVERLLVG: obj::As = 18748

export const AVESLV: obj::As = 18749

export const AVESLVB: obj::As = 18750

export const AVESLVH: obj::As = 18751

export const AVESLVF: obj::As = 18752

export const AVESLVG: obj::As = 18753

export const AVESL: obj::As = 18754

export const AVESLB: obj::As = 18755

export const AVESLH: obj::As = 18756

export const AVESLF: obj::As = 18757

export const AVESLG: obj::As = 18758

export const AVESRA: obj::As = 18759

export const AVESRAB: obj::As = 18760

export const AVESRAH: obj::As = 18761

export const AVESRAF: obj::As = 18762

export const AVESRAG: obj::As = 18763

export const AVESRAV: obj::As = 18764

export const AVESRAVB: obj::As = 18765

export const AVESRAVH: obj::As = 18766

export const AVESRAVF: obj::As = 18767

export const AVESRAVG: obj::As = 18768

export const AVESRL: obj::As = 18769

export const AVESRLB: obj::As = 18770

export const AVESRLH: obj::As = 18771

export const AVESRLF: obj::As = 18772

export const AVESRLG: obj::As = 18773

export const AVESRLV: obj::As = 18774

export const AVESRLVB: obj::As = 18775

export const AVESRLVH: obj::As = 18776

export const AVESRLVF: obj::As = 18777

export const AVESRLVG: obj::As = 18778

export const AVX: obj::As = 18779

export const AVFAE: obj::As = 18780

export const AVFAEB: obj::As = 18781

export const AVFAEH: obj::As = 18782

export const AVFAEF: obj::As = 18783

export const AVFAEBS: obj::As = 18784

export const AVFAEHS: obj::As = 18785

export const AVFAEFS: obj::As = 18786

export const AVFAEZB: obj::As = 18787

export const AVFAEZH: obj::As = 18788

export const AVFAEZF: obj::As = 18789

export const AVFAEZBS: obj::As = 18790

export const AVFAEZHS: obj::As = 18791

export const AVFAEZFS: obj::As = 18792

export const AVFEE: obj::As = 18793

export const AVFEEB: obj::As = 18794

export const AVFEEH: obj::As = 18795

export const AVFEEF: obj::As = 18796

export const AVFEEBS: obj::As = 18797

export const AVFEEHS: obj::As = 18798

export const AVFEEFS: obj::As = 18799

export const AVFEEZB: obj::As = 18800

export const AVFEEZH: obj::As = 18801

export const AVFEEZF: obj::As = 18802

export const AVFEEZBS: obj::As = 18803

export const AVFEEZHS: obj::As = 18804

export const AVFEEZFS: obj::As = 18805

export const AVFENE: obj::As = 18806

export const AVFENEB: obj::As = 18807

export const AVFENEH: obj::As = 18808

export const AVFENEF: obj::As = 18809

export const AVFENEBS: obj::As = 18810

export const AVFENEHS: obj::As = 18811

export const AVFENEFS: obj::As = 18812

export const AVFENEZB: obj::As = 18813

export const AVFENEZH: obj::As = 18814

export const AVFENEZF: obj::As = 18815

export const AVFENEZBS: obj::As = 18816

export const AVFENEZHS: obj::As = 18817

export const AVFENEZFS: obj::As = 18818

export const AVFA: obj::As = 18819

export const AVFADB: obj::As = 18820

export const AWFADB: obj::As = 18821

export const AWFK: obj::As = 18822

export const AWFKDB: obj::As = 18823

export const AVFCE: obj::As = 18824

export const AVFCEDB: obj::As = 18825

export const AVFCEDBS: obj::As = 18826

export const AWFCEDB: obj::As = 18827

export const AWFCEDBS: obj::As = 18828

export const AVFCH: obj::As = 18829

export const AVFCHDB: obj::As = 18830

export const AVFCHDBS: obj::As = 18831

export const AWFCHDB: obj::As = 18832

export const AWFCHDBS: obj::As = 18833

export const AVFCHE: obj::As = 18834

export const AVFCHEDB: obj::As = 18835

export const AVFCHEDBS: obj::As = 18836

export const AWFCHEDB: obj::As = 18837

export const AWFCHEDBS: obj::As = 18838

export const AWFC: obj::As = 18839

export const AWFCDB: obj::As = 18840

export const AVCDG: obj::As = 18841

export const AVCDGB: obj::As = 18842

export const AWCDGB: obj::As = 18843

export const AVCDLG: obj::As = 18844

export const AVCDLGB: obj::As = 18845

export const AWCDLGB: obj::As = 18846

export const AVCGD: obj::As = 18847

export const AVCGDB: obj::As = 18848

export const AWCGDB: obj::As = 18849

export const AVCLGD: obj::As = 18850

export const AVCLGDB: obj::As = 18851

export const AWCLGDB: obj::As = 18852

export const AVFD: obj::As = 18853

export const AVFDDB: obj::As = 18854

export const AWFDDB: obj::As = 18855

export const AVLDE: obj::As = 18856

export const AVLDEB: obj::As = 18857

export const AWLDEB: obj::As = 18858

export const AVLED: obj::As = 18859

export const AVLEDB: obj::As = 18860

export const AWLEDB: obj::As = 18861

export const AVFM: obj::As = 18862

export const AVFMDB: obj::As = 18863

export const AWFMDB: obj::As = 18864

export const AVFMA: obj::As = 18865

export const AVFMADB: obj::As = 18866

export const AWFMADB: obj::As = 18867

export const AVFMS: obj::As = 18868

export const AVFMSDB: obj::As = 18869

export const AWFMSDB: obj::As = 18870

export const AVFPSO: obj::As = 18871

export const AVFPSODB: obj::As = 18872

export const AWFPSODB: obj::As = 18873

export const AVFLCDB: obj::As = 18874

export const AWFLCDB: obj::As = 18875

export const AVFLNDB: obj::As = 18876

export const AWFLNDB: obj::As = 18877

export const AVFLPDB: obj::As = 18878

export const AWFLPDB: obj::As = 18879

export const AVFMAXDB: obj::As = 18880

export const AWFMAXDB: obj::As = 18881

export const AVFMAXSB: obj::As = 18882

export const AWFMAXSB: obj::As = 18883

export const AVFMINDB: obj::As = 18884

export const AWFMINDB: obj::As = 18885

export const AVFMINSB: obj::As = 18886

export const AWFMINSB: obj::As = 18887

export const AVFSQ: obj::As = 18888

export const AVFSQDB: obj::As = 18889

export const AWFSQDB: obj::As = 18890

export const AVFS: obj::As = 18891

export const AVFSDB: obj::As = 18892

export const AWFSDB: obj::As = 18893

export const AVFTCI: obj::As = 18894

export const AVFTCIDB: obj::As = 18895

export const AWFTCIDB: obj::As = 18896

export const AVGFM: obj::As = 18897

export const AVGFMB: obj::As = 18898

export const AVGFMH: obj::As = 18899

export const AVGFMF: obj::As = 18900

export const AVGFMG: obj::As = 18901

export const AVGFMA: obj::As = 18902

export const AVGFMAB: obj::As = 18903

export const AVGFMAH: obj::As = 18904

export const AVGFMAF: obj::As = 18905

export const AVGFMAG: obj::As = 18906

export const AVGEF: obj::As = 18907

export const AVGEG: obj::As = 18908

export const AVGBM: obj::As = 18909

export const AVZERO: obj::As = 18910

export const AVONE: obj::As = 18911

export const AVGM: obj::As = 18912

export const AVGMB: obj::As = 18913

export const AVGMH: obj::As = 18914

export const AVGMF: obj::As = 18915

export const AVGMG: obj::As = 18916

export const AVISTR: obj::As = 18917

export const AVISTRB: obj::As = 18918

export const AVISTRH: obj::As = 18919

export const AVISTRF: obj::As = 18920

export const AVISTRBS: obj::As = 18921

export const AVISTRHS: obj::As = 18922

export const AVISTRFS: obj::As = 18923

export const AVL: obj::As = 18924

export const AVLR: obj::As = 18925

export const AVLREP: obj::As = 18926

export const AVLREPB: obj::As = 18927

export const AVLREPH: obj::As = 18928

export const AVLREPF: obj::As = 18929

export const AVLREPG: obj::As = 18930

export const AVLC: obj::As = 18931

export const AVLCB: obj::As = 18932

export const AVLCH: obj::As = 18933

export const AVLCF: obj::As = 18934

export const AVLCG: obj::As = 18935

export const AVLEH: obj::As = 18936

export const AVLEF: obj::As = 18937

export const AVLEG: obj::As = 18938

export const AVLEB: obj::As = 18939

export const AVLEIH: obj::As = 18940

export const AVLEIF: obj::As = 18941

export const AVLEIG: obj::As = 18942

export const AVLEIB: obj::As = 18943

export const AVFI: obj::As = 18944

export const AVFIDB: obj::As = 18945

export const AWFIDB: obj::As = 18946

export const AVLGV: obj::As = 18947

export const AVLGVB: obj::As = 18948

export const AVLGVH: obj::As = 18949

export const AVLGVF: obj::As = 18950

export const AVLGVG: obj::As = 18951

export const AVLLEZ: obj::As = 18952

export const AVLLEZB: obj::As = 18953

export const AVLLEZH: obj::As = 18954

export const AVLLEZF: obj::As = 18955

export const AVLLEZG: obj::As = 18956

export const AVLM: obj::As = 18957

export const AVLP: obj::As = 18958

export const AVLPB: obj::As = 18959

export const AVLPH: obj::As = 18960

export const AVLPF: obj::As = 18961

export const AVLPG: obj::As = 18962

export const AVLBB: obj::As = 18963

export const AVLVG: obj::As = 18964

export const AVLVGB: obj::As = 18965

export const AVLVGH: obj::As = 18966

export const AVLVGF: obj::As = 18967

export const AVLVGG: obj::As = 18968

export const AVLVGP: obj::As = 18969

export const AVLL: obj::As = 18970

export const AVMX: obj::As = 18971

export const AVMXB: obj::As = 18972

export const AVMXH: obj::As = 18973

export const AVMXF: obj::As = 18974

export const AVMXG: obj::As = 18975

export const AVMXL: obj::As = 18976

export const AVMXLB: obj::As = 18977

export const AVMXLH: obj::As = 18978

export const AVMXLF: obj::As = 18979

export const AVMXLG: obj::As = 18980

export const AVMRH: obj::As = 18981

export const AVMRHB: obj::As = 18982

export const AVMRHH: obj::As = 18983

export const AVMRHF: obj::As = 18984

export const AVMRHG: obj::As = 18985

export const AVMRL: obj::As = 18986

export const AVMRLB: obj::As = 18987

export const AVMRLH: obj::As = 18988

export const AVMRLF: obj::As = 18989

export const AVMRLG: obj::As = 18990

export const AVMN: obj::As = 18991

export const AVMNB: obj::As = 18992

export const AVMNH: obj::As = 18993

export const AVMNF: obj::As = 18994

export const AVMNG: obj::As = 18995

export const AVMNL: obj::As = 18996

export const AVMNLB: obj::As = 18997

export const AVMNLH: obj::As = 18998

export const AVMNLF: obj::As = 18999

export const AVMNLG: obj::As = 19000

export const AVMAE: obj::As = 19001

export const AVMAEB: obj::As = 19002

export const AVMAEH: obj::As = 19003

export const AVMAEF: obj::As = 19004

export const AVMAH: obj::As = 19005

export const AVMAHB: obj::As = 19006

export const AVMAHH: obj::As = 19007

export const AVMAHF: obj::As = 19008

export const AVMALE: obj::As = 19009

export const AVMALEB: obj::As = 19010

export const AVMALEH: obj::As = 19011

export const AVMALEF: obj::As = 19012

export const AVMALH: obj::As = 19013

export const AVMALHB: obj::As = 19014

export const AVMALHH: obj::As = 19015

export const AVMALHF: obj::As = 19016

export const AVMALO: obj::As = 19017

export const AVMALOB: obj::As = 19018

export const AVMALOH: obj::As = 19019

export const AVMALOF: obj::As = 19020

export const AVMAL: obj::As = 19021

export const AVMALB: obj::As = 19022

export const AVMALHW: obj::As = 19023

export const AVMALF: obj::As = 19024

export const AVMAO: obj::As = 19025

export const AVMAOB: obj::As = 19026

export const AVMAOH: obj::As = 19027

export const AVMAOF: obj::As = 19028

export const AVME: obj::As = 19029

export const AVMEB: obj::As = 19030

export const AVMEH: obj::As = 19031

export const AVMEF: obj::As = 19032

export const AVMH: obj::As = 19033

export const AVMHB: obj::As = 19034

export const AVMHH: obj::As = 19035

export const AVMHF: obj::As = 19036

export const AVMLE: obj::As = 19037

export const AVMLEB: obj::As = 19038

export const AVMLEH: obj::As = 19039

export const AVMLEF: obj::As = 19040

export const AVMLH: obj::As = 19041

export const AVMLHB: obj::As = 19042

export const AVMLHH: obj::As = 19043

export const AVMLHF: obj::As = 19044

export const AVMLO: obj::As = 19045

export const AVMLOB: obj::As = 19046

export const AVMLOH: obj::As = 19047

export const AVMLOF: obj::As = 19048

export const AVML: obj::As = 19049

export const AVMLB: obj::As = 19050

export const AVMLHW: obj::As = 19051

export const AVMLF: obj::As = 19052

export const AVMO: obj::As = 19053

export const AVMOB: obj::As = 19054

export const AVMOH: obj::As = 19055

export const AVMOF: obj::As = 19056

export const AVNO: obj::As = 19057

export const AVNOT: obj::As = 19058

export const AVO: obj::As = 19059

export const AVPK: obj::As = 19060

export const AVPKH: obj::As = 19061

export const AVPKF: obj::As = 19062

export const AVPKG: obj::As = 19063

export const AVPKLS: obj::As = 19064

export const AVPKLSH: obj::As = 19065

export const AVPKLSF: obj::As = 19066

export const AVPKLSG: obj::As = 19067

export const AVPKLSHS: obj::As = 19068

export const AVPKLSFS: obj::As = 19069

export const AVPKLSGS: obj::As = 19070

export const AVPKS: obj::As = 19071

export const AVPKSH: obj::As = 19072

export const AVPKSF: obj::As = 19073

export const AVPKSG: obj::As = 19074

export const AVPKSHS: obj::As = 19075

export const AVPKSFS: obj::As = 19076

export const AVPKSGS: obj::As = 19077

export const AVPERM: obj::As = 19078

export const AVPDI: obj::As = 19079

export const AVPOPCT: obj::As = 19080

export const AVREP: obj::As = 19081

export const AVREPB: obj::As = 19082

export const AVREPH: obj::As = 19083

export const AVREPF: obj::As = 19084

export const AVREPG: obj::As = 19085

export const AVREPI: obj::As = 19086

export const AVREPIB: obj::As = 19087

export const AVREPIH: obj::As = 19088

export const AVREPIF: obj::As = 19089

export const AVREPIG: obj::As = 19090

export const AVSCEF: obj::As = 19091

export const AVSCEG: obj::As = 19092

export const AVSEL: obj::As = 19093

export const AVSL: obj::As = 19094

export const AVSLB: obj::As = 19095

export const AVSLDB: obj::As = 19096

export const AVSRA: obj::As = 19097

export const AVSRAB: obj::As = 19098

export const AVSRL: obj::As = 19099

export const AVSRLB: obj::As = 19100

export const AVSEG: obj::As = 19101

export const AVSEGB: obj::As = 19102

export const AVSEGH: obj::As = 19103

export const AVSEGF: obj::As = 19104

export const AVST: obj::As = 19105

export const AVSTEH: obj::As = 19106

export const AVSTEF: obj::As = 19107

export const AVSTEG: obj::As = 19108

export const AVSTEB: obj::As = 19109

export const AVSTM: obj::As = 19110

export const AVSTRL: obj::As = 19111

export const AVSTL: obj::As = 19112

export const AVSTRC: obj::As = 19113

export const AVSTRCB: obj::As = 19114

export const AVSTRCH: obj::As = 19115

export const AVSTRCF: obj::As = 19116

export const AVSTRCBS: obj::As = 19117

export const AVSTRCHS: obj::As = 19118

export const AVSTRCFS: obj::As = 19119

export const AVSTRCZB: obj::As = 19120

export const AVSTRCZH: obj::As = 19121

export const AVSTRCZF: obj::As = 19122

export const AVSTRCZBS: obj::As = 19123

export const AVSTRCZHS: obj::As = 19124

export const AVSTRCZFS: obj::As = 19125

export const AVS: obj::As = 19126

export const AVSB: obj::As = 19127

export const AVSH: obj::As = 19128

export const AVSF: obj::As = 19129

export const AVSG: obj::As = 19130

export const AVSQ: obj::As = 19131

export const AVSCBI: obj::As = 19132

export const AVSCBIB: obj::As = 19133

export const AVSCBIH: obj::As = 19134

export const AVSCBIF: obj::As = 19135

export const AVSCBIG: obj::As = 19136

export const AVSCBIQ: obj::As = 19137

export const AVSBCBI: obj::As = 19138

export const AVSBCBIQ: obj::As = 19139

export const AVSBI: obj::As = 19140

export const AVSBIQ: obj::As = 19141

export const AVSUMG: obj::As = 19142

export const AVSUMGH: obj::As = 19143

export const AVSUMGF: obj::As = 19144

export const AVSUMQ: obj::As = 19145

export const AVSUMQF: obj::As = 19146

export const AVSUMQG: obj::As = 19147

export const AVSUM: obj::As = 19148

export const AVSUMB: obj::As = 19149

export const AVSUMH: obj::As = 19150

export const AVTM: obj::As = 19151

export const AVUPH: obj::As = 19152

export const AVUPHB: obj::As = 19153

export const AVUPHH: obj::As = 19154

export const AVUPHF: obj::As = 19155

export const AVUPLH: obj::As = 19156

export const AVUPLHB: obj::As = 19157

export const AVUPLHH: obj::As = 19158

export const AVUPLHF: obj::As = 19159

export const AVUPLL: obj::As = 19160

export const AVUPLLB: obj::As = 19161

export const AVUPLLH: obj::As = 19162

export const AVUPLLF: obj::As = 19163

export const AVUPL: obj::As = 19164

export const AVUPLB: obj::As = 19165

export const AVUPLHW: obj::As = 19166

export const AVUPLF: obj::As = 19167

export const AVMSLG: obj::As = 19168

export const AVMSLEG: obj::As = 19169

export const AVMSLOG: obj::As = 19170

export const AVMSLEOG: obj::As = 19171

export const ANOPH: obj::As = 19172

// binary
export const ABYTE: obj::As = 19173

export const AWORD: obj::As = 19174

export const ADWORD: obj::As = 19175

// Breakpoint
export const ABRRK: obj::As = 19176

// end marker
export const ALAST: obj::As = 19177

// aliases
export const ABR = obj::AJMP

export const ABL = obj::ACALL
