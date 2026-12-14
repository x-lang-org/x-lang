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

// Translated from go1.27.5 src/cmd/internal/obj/s390x/a.out.go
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
export const AADD = 18447

export const AADDC = 18448

export const AADDE = 18449

export const AADDW = 18450

export const ADIVW = 18451

export const ADIVWU = 18452

export const ADIVD = 18453

export const ADIVDU = 18454

export const AMODW = 18455

export const AMODWU = 18456

export const AMODD = 18457

export const AMODDU = 18458

export const AMULLW = 18459

export const AMULLD = 18460

export const AMULHD = 18461

export const AMULHDU = 18462

export const AMLGR = 18463

export const ASUB = 18464

export const ASUBC = 18465

export const ASUBV = 18466

export const ASUBE = 18467

export const ASUBW = 18468

export const ANEG = 18469

export const ANEGW = 18470

// integer moves
export const AMOVWBR = 18471

export const AMOVB = 18472

export const AMOVBZ = 18473

export const AMOVH = 18474

export const AMOVHBR = 18475

export const AMOVHZ = 18476

export const AMOVW = 18477

export const AMOVWZ = 18478

export const AMOVD = 18479

export const AMOVDBR = 18480

// conditional moves
export const AMOVDEQ = 18481

export const AMOVDGE = 18482

export const AMOVDGT = 18483

export const AMOVDLE = 18484

export const AMOVDLT = 18485

export const AMOVDNE = 18486

export const ALOCR = 18487

export const ALOCGR = 18488

// find leftmost one
export const AFLOGR = 18489

// population count
export const APOPCNT = 18490

// integer bitwise
export const AAND = 18491

export const AANDW = 18492

export const AOR = 18493

export const AORW = 18494

export const AXOR = 18495

export const AXORW = 18496

export const ASLW = 18497

export const ASLD = 18498

export const ASRW = 18499

export const ASRAW = 18500

export const ASRD = 18501

export const ASRAD = 18502

export const ARLL = 18503

export const ARLLG = 18504

export const ARNSBG = 18505

export const ARXSBG = 18506

export const AROSBG = 18507

export const ARNSBGT = 18508

export const ARXSBGT = 18509

export const AROSBGT = 18510

export const ARISBG = 18511

export const ARISBGN = 18512

export const ARISBGZ = 18513

export const ARISBGNZ = 18514

export const ARISBHG = 18515

export const ARISBLG = 18516

export const ARISBHGZ = 18517

export const ARISBLGZ = 18518

// floating point
export const AFABS = 18519

export const AFADD = 18520

export const AFADDS = 18521

export const AFCMPO = 18522

export const AFCMPU = 18523

export const ACEBR = 18524

export const AFDIV = 18525

export const AFDIVS = 18526

export const AFMADD = 18527

export const AFMADDS = 18528

export const AFMOVD = 18529

export const AFMOVS = 18530

export const AFMSUB = 18531

export const AFMSUBS = 18532

export const AFMUL = 18533

export const AFMULS = 18534

export const AFNABS = 18535

export const AFNEG = 18536

export const AFNEGS = 18537

export const ALCDBR = 18538

export const ALEDBR = 18539

export const ALDEBR = 18540

export const ALPDFR = 18541

export const ALNDFR = 18542

export const AFSUB = 18543

export const AFSUBS = 18544

export const AFSQRT = 18545

export const AFSQRTS = 18546

export const AFIEBR = 18547

export const AFIDBR = 18548

export const ACPSDR = 18549

export const ALTEBR = 18550

export const ALTDBR = 18551

export const ATCEB = 18552

export const ATCDB = 18553

// move from GPR to FPR and vice versa
export const ALDGR = 18554

export const ALGDR = 18555

// convert from int32/int64 to float/float64
export const ACEFBRA = 18556

export const ACDFBRA = 18557

export const ACEGBRA = 18558

export const ACDGBRA = 18559

// convert from float/float64 to int32/int64
export const ACFEBRA = 18560

export const ACFDBRA = 18561

export const ACGEBRA = 18562

export const ACGDBRA = 18563

// convert from uint32/uint64 to float/float64
export const ACELFBR = 18564

export const ACDLFBR = 18565

export const ACELGBR = 18566

export const ACDLGBR = 18567

// convert from float/float64 to uint32/uint64
export const ACLFEBR = 18568

export const ACLFDBR = 18569

export const ACLGEBR = 18570

export const ACLGDBR = 18571

// compare
export const ACMP = 18572

export const ACMPU = 18573

export const ACMPW = 18574

export const ACMPWU = 18575

// test under mask
export const ATMHH = 18576

export const ATMHL = 18577

export const ATMLH = 18578

export const ATMLL = 18579

// insert program mask
export const AIPM = 18580

// set program mask
export const ASPM = 18581

// compare and swap
export const ACS = 18582

export const ACSG = 18583

// serialize
export const ASYNC = 18584

// branch
export const ABC = 18585

export const ABCL = 18586

export const ABRC = 18587

export const ABEQ = 18588

export const ABGE = 18589

export const ABGT = 18590

export const ABLE = 18591

export const ABLT = 18592

export const ABLEU = 18593

export const ABLTU = 18594

export const ABNE = 18595

export const ABVC = 18596

export const ABVS = 18597

export const ASYSCALL = 18598

// branch on count
export const ABRCT = 18599

export const ABRCTG = 18600

// compare and branch
export const ACRJ = 18601

export const ACGRJ = 18602

export const ACLRJ = 18603

export const ACLGRJ = 18604

export const ACIJ = 18605

export const ACGIJ = 18606

export const ACLIJ = 18607

export const ACLGIJ = 18608

export const ACMPBEQ = 18609

export const ACMPBGE = 18610

export const ACMPBGT = 18611

export const ACMPBLE = 18612

export const ACMPBLT = 18613

export const ACMPBNE = 18614

export const ACMPUBEQ = 18615

export const ACMPUBGE = 18616

export const ACMPUBGT = 18617

export const ACMPUBLE = 18618

export const ACMPUBLT = 18619

export const ACMPUBNE = 18620

// storage-and-storage
export const AMVC = 18621

export const AMVCIN = 18622

export const AMVCLE = 18623

export const ACLC = 18624

export const AXC = 18625

export const AOC = 18626

export const ANC = 18627

// load
export const AEXRL = 18628

export const ALARL = 18629

export const ALA = 18630

export const ALAY = 18631

// interlocked load and op
export const ALAA = 18632

export const ALAAG = 18633

export const ALAAL = 18634

export const ALAALG = 18635

export const ALAN = 18636

export const ALANG = 18637

export const ALAX = 18638

export const ALAXG = 18639

export const ALAO = 18640

export const ALAOG = 18641

// load/store multiple
export const ALMY = 18642

export const ALMG = 18643

export const ASTMY = 18644

export const ASTMG = 18645

// store clock
export const ASTCK = 18646

export const ASTCKC = 18647

export const ASTCKE = 18648

export const ASTCKF = 18649

// macros
export const ACLEAR = 18650

// crypto
export const AKM = 18651

export const AKMC = 18652

export const AKLMD = 18653

export const AKIMD = 18654

export const AKDSA = 18655

export const AKMA = 18656

export const AKMCTR = 18657

// vector
export const AVA = 18658

export const AVAB = 18659

export const AVAH = 18660

export const AVAF = 18661

export const AVAG = 18662

export const AVAQ = 18663

export const AVACC = 18664

export const AVACCB = 18665

export const AVACCH = 18666

export const AVACCF = 18667

export const AVACCG = 18668

export const AVACCQ = 18669

export const AVAC = 18670

export const AVACQ = 18671

export const AVACCC = 18672

export const AVACCCQ = 18673

export const AVN = 18674

export const AVNC = 18675

export const AVAVG = 18676

export const AVAVGB = 18677

export const AVAVGH = 18678

export const AVAVGF = 18679

export const AVAVGG = 18680

export const AVAVGL = 18681

export const AVAVGLB = 18682

export const AVAVGLH = 18683

export const AVAVGLF = 18684

export const AVAVGLG = 18685

export const AVCKSM = 18686

export const AVCEQ = 18687

export const AVCEQB = 18688

export const AVCEQH = 18689

export const AVCEQF = 18690

export const AVCEQG = 18691

export const AVCEQBS = 18692

export const AVCEQHS = 18693

export const AVCEQFS = 18694

export const AVCEQGS = 18695

export const AVCH = 18696

export const AVCHB = 18697

export const AVCHH = 18698

export const AVCHF = 18699

export const AVCHG = 18700

export const AVCHBS = 18701

export const AVCHHS = 18702

export const AVCHFS = 18703

export const AVCHGS = 18704

export const AVCHL = 18705

export const AVCHLB = 18706

export const AVCHLH = 18707

export const AVCHLF = 18708

export const AVCHLG = 18709

export const AVCHLBS = 18710

export const AVCHLHS = 18711

export const AVCHLFS = 18712

export const AVCHLGS = 18713

export const AVCLZ = 18714

export const AVCLZB = 18715

export const AVCLZH = 18716

export const AVCLZF = 18717

export const AVCLZG = 18718

export const AVCTZ = 18719

export const AVCTZB = 18720

export const AVCTZH = 18721

export const AVCTZF = 18722

export const AVCTZG = 18723

export const AVEC = 18724

export const AVECB = 18725

export const AVECH = 18726

export const AVECF = 18727

export const AVECG = 18728

export const AVECL = 18729

export const AVECLB = 18730

export const AVECLH = 18731

export const AVECLF = 18732

export const AVECLG = 18733

export const AVERIM = 18734

export const AVERIMB = 18735

export const AVERIMH = 18736

export const AVERIMF = 18737

export const AVERIMG = 18738

export const AVERLL = 18739

export const AVERLLB = 18740

export const AVERLLH = 18741

export const AVERLLF = 18742

export const AVERLLG = 18743

export const AVERLLV = 18744

export const AVERLLVB = 18745

export const AVERLLVH = 18746

export const AVERLLVF = 18747

export const AVERLLVG = 18748

export const AVESLV = 18749

export const AVESLVB = 18750

export const AVESLVH = 18751

export const AVESLVF = 18752

export const AVESLVG = 18753

export const AVESL = 18754

export const AVESLB = 18755

export const AVESLH = 18756

export const AVESLF = 18757

export const AVESLG = 18758

export const AVESRA = 18759

export const AVESRAB = 18760

export const AVESRAH = 18761

export const AVESRAF = 18762

export const AVESRAG = 18763

export const AVESRAV = 18764

export const AVESRAVB = 18765

export const AVESRAVH = 18766

export const AVESRAVF = 18767

export const AVESRAVG = 18768

export const AVESRL = 18769

export const AVESRLB = 18770

export const AVESRLH = 18771

export const AVESRLF = 18772

export const AVESRLG = 18773

export const AVESRLV = 18774

export const AVESRLVB = 18775

export const AVESRLVH = 18776

export const AVESRLVF = 18777

export const AVESRLVG = 18778

export const AVX = 18779

export const AVFAE = 18780

export const AVFAEB = 18781

export const AVFAEH = 18782

export const AVFAEF = 18783

export const AVFAEBS = 18784

export const AVFAEHS = 18785

export const AVFAEFS = 18786

export const AVFAEZB = 18787

export const AVFAEZH = 18788

export const AVFAEZF = 18789

export const AVFAEZBS = 18790

export const AVFAEZHS = 18791

export const AVFAEZFS = 18792

export const AVFEE = 18793

export const AVFEEB = 18794

export const AVFEEH = 18795

export const AVFEEF = 18796

export const AVFEEBS = 18797

export const AVFEEHS = 18798

export const AVFEEFS = 18799

export const AVFEEZB = 18800

export const AVFEEZH = 18801

export const AVFEEZF = 18802

export const AVFEEZBS = 18803

export const AVFEEZHS = 18804

export const AVFEEZFS = 18805

export const AVFENE = 18806

export const AVFENEB = 18807

export const AVFENEH = 18808

export const AVFENEF = 18809

export const AVFENEBS = 18810

export const AVFENEHS = 18811

export const AVFENEFS = 18812

export const AVFENEZB = 18813

export const AVFENEZH = 18814

export const AVFENEZF = 18815

export const AVFENEZBS = 18816

export const AVFENEZHS = 18817

export const AVFENEZFS = 18818

export const AVFA = 18819

export const AVFADB = 18820

export const AWFADB = 18821

export const AWFK = 18822

export const AWFKDB = 18823

export const AVFCE = 18824

export const AVFCEDB = 18825

export const AVFCEDBS = 18826

export const AWFCEDB = 18827

export const AWFCEDBS = 18828

export const AVFCH = 18829

export const AVFCHDB = 18830

export const AVFCHDBS = 18831

export const AWFCHDB = 18832

export const AWFCHDBS = 18833

export const AVFCHE = 18834

export const AVFCHEDB = 18835

export const AVFCHEDBS = 18836

export const AWFCHEDB = 18837

export const AWFCHEDBS = 18838

export const AWFC = 18839

export const AWFCDB = 18840

export const AVCDG = 18841

export const AVCDGB = 18842

export const AWCDGB = 18843

export const AVCDLG = 18844

export const AVCDLGB = 18845

export const AWCDLGB = 18846

export const AVCGD = 18847

export const AVCGDB = 18848

export const AWCGDB = 18849

export const AVCLGD = 18850

export const AVCLGDB = 18851

export const AWCLGDB = 18852

export const AVFD = 18853

export const AVFDDB = 18854

export const AWFDDB = 18855

export const AVLDE = 18856

export const AVLDEB = 18857

export const AWLDEB = 18858

export const AVLED = 18859

export const AVLEDB = 18860

export const AWLEDB = 18861

export const AVFM = 18862

export const AVFMDB = 18863

export const AWFMDB = 18864

export const AVFMA = 18865

export const AVFMADB = 18866

export const AWFMADB = 18867

export const AVFMS = 18868

export const AVFMSDB = 18869

export const AWFMSDB = 18870

export const AVFPSO = 18871

export const AVFPSODB = 18872

export const AWFPSODB = 18873

export const AVFLCDB = 18874

export const AWFLCDB = 18875

export const AVFLNDB = 18876

export const AWFLNDB = 18877

export const AVFLPDB = 18878

export const AWFLPDB = 18879

export const AVFMAXDB = 18880

export const AWFMAXDB = 18881

export const AVFMAXSB = 18882

export const AWFMAXSB = 18883

export const AVFMINDB = 18884

export const AWFMINDB = 18885

export const AVFMINSB = 18886

export const AWFMINSB = 18887

export const AVFSQ = 18888

export const AVFSQDB = 18889

export const AWFSQDB = 18890

export const AVFS = 18891

export const AVFSDB = 18892

export const AWFSDB = 18893

export const AVFTCI = 18894

export const AVFTCIDB = 18895

export const AWFTCIDB = 18896

export const AVGFM = 18897

export const AVGFMB = 18898

export const AVGFMH = 18899

export const AVGFMF = 18900

export const AVGFMG = 18901

export const AVGFMA = 18902

export const AVGFMAB = 18903

export const AVGFMAH = 18904

export const AVGFMAF = 18905

export const AVGFMAG = 18906

export const AVGEF = 18907

export const AVGEG = 18908

export const AVGBM = 18909

export const AVZERO = 18910

export const AVONE = 18911

export const AVGM = 18912

export const AVGMB = 18913

export const AVGMH = 18914

export const AVGMF = 18915

export const AVGMG = 18916

export const AVISTR = 18917

export const AVISTRB = 18918

export const AVISTRH = 18919

export const AVISTRF = 18920

export const AVISTRBS = 18921

export const AVISTRHS = 18922

export const AVISTRFS = 18923

export const AVL = 18924

export const AVLR = 18925

export const AVLREP = 18926

export const AVLREPB = 18927

export const AVLREPH = 18928

export const AVLREPF = 18929

export const AVLREPG = 18930

export const AVLC = 18931

export const AVLCB = 18932

export const AVLCH = 18933

export const AVLCF = 18934

export const AVLCG = 18935

export const AVLEH = 18936

export const AVLEF = 18937

export const AVLEG = 18938

export const AVLEB = 18939

export const AVLEIH = 18940

export const AVLEIF = 18941

export const AVLEIG = 18942

export const AVLEIB = 18943

export const AVFI = 18944

export const AVFIDB = 18945

export const AWFIDB = 18946

export const AVLGV = 18947

export const AVLGVB = 18948

export const AVLGVH = 18949

export const AVLGVF = 18950

export const AVLGVG = 18951

export const AVLLEZ = 18952

export const AVLLEZB = 18953

export const AVLLEZH = 18954

export const AVLLEZF = 18955

export const AVLLEZG = 18956

export const AVLM = 18957

export const AVLP = 18958

export const AVLPB = 18959

export const AVLPH = 18960

export const AVLPF = 18961

export const AVLPG = 18962

export const AVLBB = 18963

export const AVLVG = 18964

export const AVLVGB = 18965

export const AVLVGH = 18966

export const AVLVGF = 18967

export const AVLVGG = 18968

export const AVLVGP = 18969

export const AVLL = 18970

export const AVMX = 18971

export const AVMXB = 18972

export const AVMXH = 18973

export const AVMXF = 18974

export const AVMXG = 18975

export const AVMXL = 18976

export const AVMXLB = 18977

export const AVMXLH = 18978

export const AVMXLF = 18979

export const AVMXLG = 18980

export const AVMRH = 18981

export const AVMRHB = 18982

export const AVMRHH = 18983

export const AVMRHF = 18984

export const AVMRHG = 18985

export const AVMRL = 18986

export const AVMRLB = 18987

export const AVMRLH = 18988

export const AVMRLF = 18989

export const AVMRLG = 18990

export const AVMN = 18991

export const AVMNB = 18992

export const AVMNH = 18993

export const AVMNF = 18994

export const AVMNG = 18995

export const AVMNL = 18996

export const AVMNLB = 18997

export const AVMNLH = 18998

export const AVMNLF = 18999

export const AVMNLG = 19000

export const AVMAE = 19001

export const AVMAEB = 19002

export const AVMAEH = 19003

export const AVMAEF = 19004

export const AVMAH = 19005

export const AVMAHB = 19006

export const AVMAHH = 19007

export const AVMAHF = 19008

export const AVMALE = 19009

export const AVMALEB = 19010

export const AVMALEH = 19011

export const AVMALEF = 19012

export const AVMALH = 19013

export const AVMALHB = 19014

export const AVMALHH = 19015

export const AVMALHF = 19016

export const AVMALO = 19017

export const AVMALOB = 19018

export const AVMALOH = 19019

export const AVMALOF = 19020

export const AVMAL = 19021

export const AVMALB = 19022

export const AVMALHW = 19023

export const AVMALF = 19024

export const AVMAO = 19025

export const AVMAOB = 19026

export const AVMAOH = 19027

export const AVMAOF = 19028

export const AVME = 19029

export const AVMEB = 19030

export const AVMEH = 19031

export const AVMEF = 19032

export const AVMH = 19033

export const AVMHB = 19034

export const AVMHH = 19035

export const AVMHF = 19036

export const AVMLE = 19037

export const AVMLEB = 19038

export const AVMLEH = 19039

export const AVMLEF = 19040

export const AVMLH = 19041

export const AVMLHB = 19042

export const AVMLHH = 19043

export const AVMLHF = 19044

export const AVMLO = 19045

export const AVMLOB = 19046

export const AVMLOH = 19047

export const AVMLOF = 19048

export const AVML = 19049

export const AVMLB = 19050

export const AVMLHW = 19051

export const AVMLF = 19052

export const AVMO = 19053

export const AVMOB = 19054

export const AVMOH = 19055

export const AVMOF = 19056

export const AVNO = 19057

export const AVNOT = 19058

export const AVO = 19059

export const AVPK = 19060

export const AVPKH = 19061

export const AVPKF = 19062

export const AVPKG = 19063

export const AVPKLS = 19064

export const AVPKLSH = 19065

export const AVPKLSF = 19066

export const AVPKLSG = 19067

export const AVPKLSHS = 19068

export const AVPKLSFS = 19069

export const AVPKLSGS = 19070

export const AVPKS = 19071

export const AVPKSH = 19072

export const AVPKSF = 19073

export const AVPKSG = 19074

export const AVPKSHS = 19075

export const AVPKSFS = 19076

export const AVPKSGS = 19077

export const AVPERM = 19078

export const AVPDI = 19079

export const AVPOPCT = 19080

export const AVREP = 19081

export const AVREPB = 19082

export const AVREPH = 19083

export const AVREPF = 19084

export const AVREPG = 19085

export const AVREPI = 19086

export const AVREPIB = 19087

export const AVREPIH = 19088

export const AVREPIF = 19089

export const AVREPIG = 19090

export const AVSCEF = 19091

export const AVSCEG = 19092

export const AVSEL = 19093

export const AVSL = 19094

export const AVSLB = 19095

export const AVSLDB = 19096

export const AVSRA = 19097

export const AVSRAB = 19098

export const AVSRL = 19099

export const AVSRLB = 19100

export const AVSEG = 19101

export const AVSEGB = 19102

export const AVSEGH = 19103

export const AVSEGF = 19104

export const AVST = 19105

export const AVSTEH = 19106

export const AVSTEF = 19107

export const AVSTEG = 19108

export const AVSTEB = 19109

export const AVSTM = 19110

export const AVSTRL = 19111

export const AVSTL = 19112

export const AVSTRC = 19113

export const AVSTRCB = 19114

export const AVSTRCH = 19115

export const AVSTRCF = 19116

export const AVSTRCBS = 19117

export const AVSTRCHS = 19118

export const AVSTRCFS = 19119

export const AVSTRCZB = 19120

export const AVSTRCZH = 19121

export const AVSTRCZF = 19122

export const AVSTRCZBS = 19123

export const AVSTRCZHS = 19124

export const AVSTRCZFS = 19125

export const AVS = 19126

export const AVSB = 19127

export const AVSH = 19128

export const AVSF = 19129

export const AVSG = 19130

export const AVSQ = 19131

export const AVSCBI = 19132

export const AVSCBIB = 19133

export const AVSCBIH = 19134

export const AVSCBIF = 19135

export const AVSCBIG = 19136

export const AVSCBIQ = 19137

export const AVSBCBI = 19138

export const AVSBCBIQ = 19139

export const AVSBI = 19140

export const AVSBIQ = 19141

export const AVSUMG = 19142

export const AVSUMGH = 19143

export const AVSUMGF = 19144

export const AVSUMQ = 19145

export const AVSUMQF = 19146

export const AVSUMQG = 19147

export const AVSUM = 19148

export const AVSUMB = 19149

export const AVSUMH = 19150

export const AVTM = 19151

export const AVUPH = 19152

export const AVUPHB = 19153

export const AVUPHH = 19154

export const AVUPHF = 19155

export const AVUPLH = 19156

export const AVUPLHB = 19157

export const AVUPLHH = 19158

export const AVUPLHF = 19159

export const AVUPLL = 19160

export const AVUPLLB = 19161

export const AVUPLLH = 19162

export const AVUPLLF = 19163

export const AVUPL = 19164

export const AVUPLB = 19165

export const AVUPLHW = 19166

export const AVUPLF = 19167

export const AVMSLG = 19168

export const AVMSLEG = 19169

export const AVMSLOG = 19170

export const AVMSLEOG = 19171

export const ANOPH = 19172

// binary
export const ABYTE = 19173

export const AWORD = 19174

export const ADWORD = 19175

// Breakpoint
export const ABRRK = 19176

// end marker
export const ALAST = 19177

// aliases
export const ABR = obj::AJMP

export const ABL = obj::ACALL
