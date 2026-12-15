// cmd/9c/9.out.h from Vita Nuova.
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

// X 0.0.2 — src/cmd/internal/obj/mips/a.out.x
module mips

import cmd.internal.obj

export const NSNAME = 8

export const NSYM = 50

export const NREG = 32

export const NFREG = 32

export const NWREG = 32

export const REG_R0 = 18432

export const REG_R1 = 18433

export const REG_R2 = 18434

export const REG_R3 = 18435

export const REG_R4 = 18436

export const REG_R5 = 18437

export const REG_R6 = 18438

export const REG_R7 = 18439

export const REG_R8 = 18440

export const REG_R9 = 18441

export const REG_R10 = 18442

export const REG_R11 = 18443

export const REG_R12 = 18444

export const REG_R13 = 18445

export const REG_R14 = 18446

export const REG_R15 = 18447

export const REG_R16 = 18448

export const REG_R17 = 18449

export const REG_R18 = 18450

export const REG_R19 = 18451

export const REG_R20 = 18452

export const REG_R21 = 18453

export const REG_R22 = 18454

export const REG_R23 = 18455

export const REG_R24 = 18456

export const REG_R25 = 18457

export const REG_R26 = 18458

export const REG_R27 = 18459

export const REG_R28 = 18460

export const REG_R29 = 18461

export const REG_R30 = 18462

export const REG_R31 = 18463

export const REG_F0 = 18464

export const REG_F1 = 18465

export const REG_F2 = 18466

export const REG_F3 = 18467

export const REG_F4 = 18468

export const REG_F5 = 18469

export const REG_F6 = 18470

export const REG_F7 = 18471

export const REG_F8 = 18472

export const REG_F9 = 18473

export const REG_F10 = 18474

export const REG_F11 = 18475

export const REG_F12 = 18476

export const REG_F13 = 18477

export const REG_F14 = 18478

export const REG_F15 = 18479

export const REG_F16 = 18480

export const REG_F17 = 18481

export const REG_F18 = 18482

export const REG_F19 = 18483

export const REG_F20 = 18484

export const REG_F21 = 18485

export const REG_F22 = 18486

export const REG_F23 = 18487

export const REG_F24 = 18488

export const REG_F25 = 18489

export const REG_F26 = 18490

export const REG_F27 = 18491

export const REG_F28 = 18492

export const REG_F29 = 18493

export const REG_F30 = 18494

export const REG_F31 = 18495

// co-processor 0 control registers
export const REG_M0 = 18496

export const REG_M1 = 18497

export const REG_M2 = 18498

export const REG_M3 = 18499

export const REG_M4 = 18500

export const REG_M5 = 18501

export const REG_M6 = 18502

export const REG_M7 = 18503

export const REG_M8 = 18504

export const REG_M9 = 18505

export const REG_M10 = 18506

export const REG_M11 = 18507

export const REG_M12 = 18508

export const REG_M13 = 18509

export const REG_M14 = 18510

export const REG_M15 = 18511

export const REG_M16 = 18512

export const REG_M17 = 18513

export const REG_M18 = 18514

export const REG_M19 = 18515

export const REG_M20 = 18516

export const REG_M21 = 18517

export const REG_M22 = 18518

export const REG_M23 = 18519

export const REG_M24 = 18520

export const REG_M25 = 18521

export const REG_M26 = 18522

export const REG_M27 = 18523

export const REG_M28 = 18524

export const REG_M29 = 18525

export const REG_M30 = 18526

export const REG_M31 = 18527

// FPU control registers
export const REG_FCR0 = 18528

export const REG_FCR1 = 18529

export const REG_FCR2 = 18530

export const REG_FCR3 = 18531

export const REG_FCR4 = 18532

export const REG_FCR5 = 18533

export const REG_FCR6 = 18534

export const REG_FCR7 = 18535

export const REG_FCR8 = 18536

export const REG_FCR9 = 18537

export const REG_FCR10 = 18538

export const REG_FCR11 = 18539

export const REG_FCR12 = 18540

export const REG_FCR13 = 18541

export const REG_FCR14 = 18542

export const REG_FCR15 = 18543

export const REG_FCR16 = 18544

export const REG_FCR17 = 18545

export const REG_FCR18 = 18546

export const REG_FCR19 = 18547

export const REG_FCR20 = 18548

export const REG_FCR21 = 18549

export const REG_FCR22 = 18550

export const REG_FCR23 = 18551

export const REG_FCR24 = 18552

export const REG_FCR25 = 18553

export const REG_FCR26 = 18554

export const REG_FCR27 = 18555

export const REG_FCR28 = 18556

export const REG_FCR29 = 18557

export const REG_FCR30 = 18558

export const REG_FCR31 = 18559

// MSA registers
// The lower bits of W registers are alias to F registers
export const REG_W0 = 18560

export const REG_W1 = 18561

export const REG_W2 = 18562

export const REG_W3 = 18563

export const REG_W4 = 18564

export const REG_W5 = 18565

export const REG_W6 = 18566

export const REG_W7 = 18567

export const REG_W8 = 18568

export const REG_W9 = 18569

export const REG_W10 = 18570

export const REG_W11 = 18571

export const REG_W12 = 18572

export const REG_W13 = 18573

export const REG_W14 = 18574

export const REG_W15 = 18575

export const REG_W16 = 18576

export const REG_W17 = 18577

export const REG_W18 = 18578

export const REG_W19 = 18579

export const REG_W20 = 18580

export const REG_W21 = 18581

export const REG_W22 = 18582

export const REG_W23 = 18583

export const REG_W24 = 18584

export const REG_W25 = 18585

export const REG_W26 = 18586

export const REG_W27 = 18587

export const REG_W28 = 18588

export const REG_W29 = 18589

export const REG_W30 = 18590

export const REG_W31 = 18591

export const REG_HI = 18592

export const REG_LO = 18593

export const REG_LAST = REG_LO

export const REG_SPECIAL = REG_M0

export const REGZERO = REG_R0

export const REGSP = REG_R29

export const REGSB = REG_R28

export const REGLINK = REG_R31

export const REGRET = REG_R1

export const REGARG = -1

export const REGRT1 = REG_R1

export const REGRT2 = REG_R2

export const REGCTXT = REG_R22

export const REGG = REG_R30

export const REGTMP = REG_R23

export const FREGRET = REG_F0

// https://llvm.org/svn/llvm-project/llvm/trunk/lib/Target/Mips/MipsRegisterInfo.td search for DwarfRegNum
// https://gcc.gnu.org/viewcvs/gcc/trunk/gcc/config/mips/mips.c?view=co&revision=258099&content-type=text%2Fplain search for mips_dwarf_regno
// For now, this is adequate for both 32 and 64 bit.
export let mutable mipsdwarf_registers = ({int16: int16})::new()

function init() {
    let f = function(from: int16, to: int16, base: int16) {
        {
            let mutable r = from
            while r <= to {
                mipsdwarf_registers[r] = r - from + base
                r += 1
            }
        }
    }
    f(REG_R0, REG_R31, 0)
    f(REG_F0, REG_F31, 32)
    mipsdwarf_registers[REG_HI] = 64
    mipsdwarf_registers[REG_LO] = 65
    f(REG_W0, REG_W31, 32)
}

export const BIG = 32766

// mark flags
export const FOLL = 1 << 0

export const LABEL = 1 << 1

export const LEAF = 1 << 2

export const SYNC = 1 << 3

export const BRANCH = 1 << 4

export const LOAD = 1 << 5

export const FCMP = 1 << 6

export const NOSCHED = 1 << 7

export const NSCHED = 20

export const C_NONE = 0

export const C_REG = 1

export const C_FREG = 2

export const C_FCREG = 3

export const C_MREG = 4

export const C_WREG = 5

export const C_HI = 6

export const C_LO = 7

export const C_ZCON = 8

export const C_SCON = 9

export const C_UCON = 10

export const C_ADD0_CON = 11

export const C_AND0_CON = 12

export const C_ADDCON = 13

export const C_ANDCON = 14

export const C_LCON = 15

export const C_DCON = 16

export const C_SACON = 17

export const C_SECON = 18

export const C_LACON = 19

export const C_LECON = 20

export const C_DACON = 21

export const C_STCON = 22

export const C_SBRA = 23

export const C_LBRA = 24

export const C_SAUTO = 25

export const C_LAUTO = 26

export const C_SEXT = 27

export const C_LEXT = 28

export const C_ZOREG = 29

export const C_SOREG = 30

export const C_LOREG = 31

export const C_GOK = 32

export const C_ADDR = 33

export const C_TLS = 34

export const C_TEXTSIZE = 35

export const C_NCLASS = 36

export const AABSD: obj::As = 12303

export const AABSF: obj::As = 12304

export const AABSW: obj::As = 12305

export const AADD: obj::As = 12306

export const AADDD: obj::As = 12307

export const AADDF: obj::As = 12308

export const AADDU: obj::As = 12309

export const AADDW: obj::As = 12310

export const AAND: obj::As = 12311

export const ABEQ: obj::As = 12312

export const ABFPF: obj::As = 12313

export const ABFPT: obj::As = 12314

export const ABGEZ: obj::As = 12315

export const ABGEZAL: obj::As = 12316

export const ABGTZ: obj::As = 12317

export const ABLEZ: obj::As = 12318

export const ABLTZ: obj::As = 12319

export const ABLTZAL: obj::As = 12320

export const ABNE: obj::As = 12321

export const ABREAK: obj::As = 12322

export const ACLO: obj::As = 12323

export const ACLZ: obj::As = 12324

export const ACMOVF: obj::As = 12325

export const ACMOVN: obj::As = 12326

export const ACMOVT: obj::As = 12327

export const ACMOVZ: obj::As = 12328

export const ACMPEQD: obj::As = 12329

export const ACMPEQF: obj::As = 12330

export const ACMPGED: obj::As = 12331

export const ACMPGEF: obj::As = 12332

export const ACMPGTD: obj::As = 12333

export const ACMPGTF: obj::As = 12334

export const ADIV: obj::As = 12335

export const ADIVD: obj::As = 12336

export const ADIVF: obj::As = 12337

export const ADIVU: obj::As = 12338

export const ADIVW: obj::As = 12339

export const AGOK: obj::As = 12340

export const ALL: obj::As = 12341

export const ALLV: obj::As = 12342

export const ALUI: obj::As = 12343

export const AMADD: obj::As = 12344

export const AMOVB: obj::As = 12345

export const AMOVBU: obj::As = 12346

export const AMOVD: obj::As = 12347

export const AMOVDF: obj::As = 12348

export const AMOVDW: obj::As = 12349

export const AMOVF: obj::As = 12350

export const AMOVFD: obj::As = 12351

export const AMOVFW: obj::As = 12352

export const AMOVH: obj::As = 12353

export const AMOVHU: obj::As = 12354

export const AMOVW: obj::As = 12355

export const AMOVWD: obj::As = 12356

export const AMOVWF: obj::As = 12357

export const AMOVWL: obj::As = 12358

export const AMOVWR: obj::As = 12359

export const AMSUB: obj::As = 12360

export const AMUL: obj::As = 12361

export const AMULD: obj::As = 12362

export const AMULF: obj::As = 12363

export const AMULU: obj::As = 12364

export const AMULW: obj::As = 12365

export const ANEGD: obj::As = 12366

export const ANEGF: obj::As = 12367

export const ANEGW: obj::As = 12368

export const ANEGV: obj::As = 12369

export const ANOOP: obj::As = 12370

export const ANOR: obj::As = 12371

export const AOR: obj::As = 12372

export const AREM: obj::As = 12373

export const AREMU: obj::As = 12374

export const ARFE: obj::As = 12375

export const AROTR: obj::As = 12376

export const AROTRV: obj::As = 12377

export const ASC: obj::As = 12378

export const ASCV: obj::As = 12379

export const ASEB: obj::As = 12380

export const ASEH: obj::As = 12381

export const ASGT: obj::As = 12382

export const ASGTU: obj::As = 12383

export const ASLL: obj::As = 12384

export const ASQRTD: obj::As = 12385

export const ASQRTF: obj::As = 12386

export const ASRA: obj::As = 12387

export const ASRL: obj::As = 12388

export const ASUB: obj::As = 12389

export const ASUBD: obj::As = 12390

export const ASUBF: obj::As = 12391

export const ASUBU: obj::As = 12392

export const ASUBW: obj::As = 12393

export const ASYNC: obj::As = 12394

export const ASYSCALL: obj::As = 12395

export const ATEQ: obj::As = 12396

export const ATLBP: obj::As = 12397

export const ATLBR: obj::As = 12398

export const ATLBWI: obj::As = 12399

export const ATLBWR: obj::As = 12400

export const ATNE: obj::As = 12401

export const AWORD: obj::As = 12402

export const AWSBH: obj::As = 12403

export const AXOR: obj::As = 12404

// 64-bit
export const AMOVV: obj::As = 12405

export const AMOVVL: obj::As = 12406

export const AMOVVR: obj::As = 12407

export const ASLLV: obj::As = 12408

export const ASRAV: obj::As = 12409

export const ASRLV: obj::As = 12410

export const ADIVV: obj::As = 12411

export const ADIVVU: obj::As = 12412

export const AREMV: obj::As = 12413

export const AREMVU: obj::As = 12414

export const AMULV: obj::As = 12415

export const AMULVU: obj::As = 12416

export const AADDV: obj::As = 12417

export const AADDVU: obj::As = 12418

export const ASUBV: obj::As = 12419

export const ASUBVU: obj::As = 12420

export const ADSBH: obj::As = 12421

export const ADSHD: obj::As = 12422

// 64-bit FP
export const ATRUNCFV: obj::As = 12423

export const ATRUNCDV: obj::As = 12424

export const ATRUNCFW: obj::As = 12425

export const ATRUNCDW: obj::As = 12426

export const AMOVWU: obj::As = 12427

export const AMOVFV: obj::As = 12428

export const AMOVDV: obj::As = 12429

export const AMOVVF: obj::As = 12430

export const AMOVVD: obj::As = 12431

// MSA
export const AVMOVB: obj::As = 12432

export const AVMOVH: obj::As = 12433

export const AVMOVW: obj::As = 12434

export const AVMOVD: obj::As = 12435

export const ALAST: obj::As = 12436

// aliases
export const AJMP = obj::AJMP

export const AJAL = obj::ACALL

export const ARET = obj::ARET

function init() {
    if REG_R0 % 32 != 0 {
        panic("REG_R0 is not a multiple of 32")
    }
    if REG_F0 % 32 != 0 {
        panic("REG_F0 is not a multiple of 32")
    }
    if REG_M0 % 32 != 0 {
        panic("REG_M0 is not a multiple of 32")
    }
    if REG_FCR0 % 32 != 0 {
        panic("REG_FCR0 is not a multiple of 32")
    }
    if REG_W0 % 32 != 0 {
        panic("REG_W0 is not a multiple of 32")
    }
}
