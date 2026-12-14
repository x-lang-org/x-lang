// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/loong64/cpu.go
module loong64

import cmd.internal.obj

export const NSNAME = 8

export const NSYM = 50

export const NREG = 32

export const NFREG = 32

export const NVREG = 32

export const NXREG = 32

export const REG_R0 = 22528

export const REG_R1 = 22529

export const REG_R2 = 22530

export const REG_R3 = 22531

export const REG_R4 = 22532

export const REG_R5 = 22533

export const REG_R6 = 22534

export const REG_R7 = 22535

export const REG_R8 = 22536

export const REG_R9 = 22537

export const REG_R10 = 22538

export const REG_R11 = 22539

export const REG_R12 = 22540

export const REG_R13 = 22541

export const REG_R14 = 22542

export const REG_R15 = 22543

export const REG_R16 = 22544

export const REG_R17 = 22545

export const REG_R18 = 22546

export const REG_R19 = 22547

export const REG_R20 = 22548

export const REG_R21 = 22549

export const REG_R22 = 22550

export const REG_R23 = 22551

export const REG_R24 = 22552

export const REG_R25 = 22553

export const REG_R26 = 22554

export const REG_R27 = 22555

export const REG_R28 = 22556

export const REG_R29 = 22557

export const REG_R30 = 22558

export const REG_R31 = 22559

export const REG_F0 = 22560

export const REG_F1 = 22561

export const REG_F2 = 22562

export const REG_F3 = 22563

export const REG_F4 = 22564

export const REG_F5 = 22565

export const REG_F6 = 22566

export const REG_F7 = 22567

export const REG_F8 = 22568

export const REG_F9 = 22569

export const REG_F10 = 22570

export const REG_F11 = 22571

export const REG_F12 = 22572

export const REG_F13 = 22573

export const REG_F14 = 22574

export const REG_F15 = 22575

export const REG_F16 = 22576

export const REG_F17 = 22577

export const REG_F18 = 22578

export const REG_F19 = 22579

export const REG_F20 = 22580

export const REG_F21 = 22581

export const REG_F22 = 22582

export const REG_F23 = 22583

export const REG_F24 = 22584

export const REG_F25 = 22585

export const REG_F26 = 22586

export const REG_F27 = 22587

export const REG_F28 = 22588

export const REG_F29 = 22589

export const REG_F30 = 22590

export const REG_F31 = 22591

export const REG_FCSR0 = 22592

export const REG_FCSR1 = 22593

export const REG_FCSR2 = 22594

export const REG_FCSR3 = 22595

export const REG_FCSR4 = 22596

export const REG_FCSR5 = 22597

export const REG_FCSR6 = 22598

export const REG_FCSR7 = 22599

export const REG_FCSR8 = 22600

export const REG_FCSR9 = 22601

export const REG_FCSR10 = 22602

export const REG_FCSR11 = 22603

export const REG_FCSR12 = 22604

export const REG_FCSR13 = 22605

export const REG_FCSR14 = 22606

export const REG_FCSR15 = 22607

export const REG_FCSR16 = 22608

export const REG_FCSR17 = 22609

export const REG_FCSR18 = 22610

export const REG_FCSR19 = 22611

export const REG_FCSR20 = 22612

export const REG_FCSR21 = 22613

export const REG_FCSR22 = 22614

export const REG_FCSR23 = 22615

export const REG_FCSR24 = 22616

export const REG_FCSR25 = 22617

export const REG_FCSR26 = 22618

export const REG_FCSR27 = 22619

export const REG_FCSR28 = 22620

export const REG_FCSR29 = 22621

export const REG_FCSR30 = 22622

export const REG_FCSR31 = 22623

export const REG_FCC0 = 22624

export const REG_FCC1 = 22625

export const REG_FCC2 = 22626

export const REG_FCC3 = 22627

export const REG_FCC4 = 22628

export const REG_FCC5 = 22629

export const REG_FCC6 = 22630

export const REG_FCC7 = 22631

export const REG_FCC8 = 22632

export const REG_FCC9 = 22633

export const REG_FCC10 = 22634

export const REG_FCC11 = 22635

export const REG_FCC12 = 22636

export const REG_FCC13 = 22637

export const REG_FCC14 = 22638

export const REG_FCC15 = 22639

export const REG_FCC16 = 22640

export const REG_FCC17 = 22641

export const REG_FCC18 = 22642

export const REG_FCC19 = 22643

export const REG_FCC20 = 22644

export const REG_FCC21 = 22645

export const REG_FCC22 = 22646

export const REG_FCC23 = 22647

export const REG_FCC24 = 22648

export const REG_FCC25 = 22649

export const REG_FCC26 = 22650

export const REG_FCC27 = 22651

export const REG_FCC28 = 22652

export const REG_FCC29 = 22653

export const REG_FCC30 = 22654

export const REG_FCC31 = 22655

// LSX: 128-bit vector register
export const REG_V0 = 22656

export const REG_V1 = 22657

export const REG_V2 = 22658

export const REG_V3 = 22659

export const REG_V4 = 22660

export const REG_V5 = 22661

export const REG_V6 = 22662

export const REG_V7 = 22663

export const REG_V8 = 22664

export const REG_V9 = 22665

export const REG_V10 = 22666

export const REG_V11 = 22667

export const REG_V12 = 22668

export const REG_V13 = 22669

export const REG_V14 = 22670

export const REG_V15 = 22671

export const REG_V16 = 22672

export const REG_V17 = 22673

export const REG_V18 = 22674

export const REG_V19 = 22675

export const REG_V20 = 22676

export const REG_V21 = 22677

export const REG_V22 = 22678

export const REG_V23 = 22679

export const REG_V24 = 22680

export const REG_V25 = 22681

export const REG_V26 = 22682

export const REG_V27 = 22683

export const REG_V28 = 22684

export const REG_V29 = 22685

export const REG_V30 = 22686

export const REG_V31 = 22687

// LASX: 256-bit vector register
export const REG_X0 = 22688

export const REG_X1 = 22689

export const REG_X2 = 22690

export const REG_X3 = 22691

export const REG_X4 = 22692

export const REG_X5 = 22693

export const REG_X6 = 22694

export const REG_X7 = 22695

export const REG_X8 = 22696

export const REG_X9 = 22697

export const REG_X10 = 22698

export const REG_X11 = 22699

export const REG_X12 = 22700

export const REG_X13 = 22701

export const REG_X14 = 22702

export const REG_X15 = 22703

export const REG_X16 = 22704

export const REG_X17 = 22705

export const REG_X18 = 22706

export const REG_X19 = 22707

export const REG_X20 = 22708

export const REG_X21 = 22709

export const REG_X22 = 22710

export const REG_X23 = 22711

export const REG_X24 = 22712

export const REG_X25 = 22713

export const REG_X26 = 22714

export const REG_X27 = 22715

export const REG_X28 = 22716

export const REG_X29 = 22717

export const REG_X30 = 22718

export const REG_X31 = 22719

export const REG_SPECIAL = REG_FCSR0

export const REGZERO = REG_R0

export const REGLINK = REG_R1

export const REGSP = REG_R3

export const REGCTXT = REG_R29

export const REGG = REG_R22

export const REGTMP = REG_R30

export const FREGRET = REG_F0

export let mutable loong64_dwarf_registers = ({int16: int16})::new()

function init() {
    let f = function(from: int16, to: int16, base: int16) {
        {
            let mutable r = from
            while r <= to {
                loong64_dwarf_registers[r] = r - from + base
                r += 1
            }
        }
    }
    f(REG_R0, REG_R31, 0)
    f(REG_F0, REG_F31, 32)
    f(REG_V0, REG_V31, 32)
    f(REG_X0, REG_X31, 32)
}

export const BIG_8 = 128 - 2

export const BIG_9 = 256 - 2

export const BIG_10 = 512 - 2

export const BIG_11 = 1024 - 2

export const BIG_12 = 2046

export const BIG_16 = 32768 - 2

export const BIG_32 = 2147483648 - 2

// mark flags
export const LABEL = 1 << 0

export const LEAF = 1 << 1

export const SYNC = 1 << 2

export const BRANCH = 1 << 3

// arrangement types
export const ARNG_32_B: int16 = 0

export const ARNG_16_H: int16 = 1

export const ARNG_8_W: int16 = 2

export const ARNG_4_V: int16 = 3

export const ARNG_2_Q: int16 = 4

export const ARNG_16_B: int16 = 5

export const ARNG_8_H: int16 = 6

export const ARNG_4_W: int16 = 7

export const ARNG_2_V: int16 = 8

export const ARNG_B: int16 = 9

export const ARNG_H: int16 = 10

export const ARNG_W: int16 = 11

export const ARNG_V: int16 = 12

export const ARNG_BU: int16 = 13

export const ARNG_HU: int16 = 14

export const ARNG_WU: int16 = 15

export const ARNG_VU: int16 = 16

export const LSX: int16 = 0

export const LASX: int16 = 1

export const REG_ARNG = 23552

export const REG_ELEM = 25600

export const REG_ELEM_END = 27648

export const EXT_REG_SHIFT = 0

export const EXT_REG_MASK = 0x1f

export const EXT_TYPE_SHIFT = 5

export const EXT_TYPE_MASK = 0x1f

export const EXT_SIMDTYPE_SHIFT = 10

export const EXT_SIMDTYPE_MASK = 0x1

export const REG_LAST = REG_ELEM_END

export const C_NONE = 0

export const C_REG = 1

export const C_FREG = 2

export const C_FCSRREG = 3

export const C_FCCREG = 4

export const C_VREG = 5

export const C_XREG = 6

export const C_ARNG = 7

export const C_ELEM = 8

export const C_ZCON = 9

export const C_U1_CON = 10

export const C_U2_CON = 11

export const C_U3_CON = 12

export const C_U4_CON = 13

export const C_U5_CON = 14

export const C_U6_CON = 15

export const C_U7_CON = 16

export const C_U8_CON = 17

export const C_S5_CON = 18

export const C_US12_CON = 19

export const C_UU12_CON = 20

export const C_S12_CON = 21

export const C_U12_CON = 22

export const C_12_CON = 23

export const C_S13_CON20_0 = 24

export const C_S13_CON = 25

export const C_U13_CON20_0 = 26

export const C_U13_CON = 27

export const C_13_CON = 28

export const C_U15_CON = 29

export const C_U15_CON20_0 = 30

export const C_32_CON20_0 = 31

export const C_32_CON = 32

// 64 bit signed, lo32 bits 0, hi20 bits are not 0, hi12 bits can
// be obtained by sign extension of the hi20 bits.
export const C_DCON20_S_0 = 33

// 64 bit signed, lo52 bits 0, hi12 bits are not 0.
export const C_DCON12_0 = 34

// 64 bit signed, lo32 bits 0, hi32 bits are not 0.
export const C_DCON32_0 = 35

// 64 bit signed, lo12 bits 0, lo20 bits are not 0, hi20 bits can be
// obtained by sign extension of the lo20 bits, other bits are not 0.
export const C_DCON12_20_S = 36

// 64 bit signed, lo12 bits 0, hi20 bits are not 0, hi12 bits can be
// obtained by sign extension of the hi20 bits, other bits are not 0.
export const C_DCON20_S_20 = 37

// 64 bit signed, lo12 bits 0, other bits are not 0.
export const C_DCON32_20 = 38

// 64 bit signed, lo12 bits are not 0, 12~51 bits can be obtained
// by sign extension of the lo12 bits, other bits are not 0.
export const C_DCON12_12_S = 39

// 64 bit signed, hi20 bits and lo12 bits are not 0, hi12 bits can
// be obtained by sign extension of the hi20 bits, lo20 bits can
// be obtained by sign extension of the lo12 bits.
export const C_DCON20_S_12_S = 40

// 64 bit signed, lo12 bits are not 0, lo20 bits can be obtained by sign
// extension of the lo12 bits, other bits are not 0.
export const C_DCON32_12_S = 41

// 64 bit signed, lo20 and lo12 bits are not 0, hi20 bits can be obtained by sign
// extension of the lo20 bits. other bits are not 0.
export const C_DCON12_32_S = 42

// 64 bit signed, hi20 bits are not 0, hi12 bits can be obtained by sign
// extension of the hi20 bits, lo32 bits are not 0.
export const C_DCON20_S_32 = 43

// 64 bit signed, 12~51 bits 0, other bits are not 0.
export const C_DCON12_12_U = 44

// 64 bit signed, lo20 bits 0, hi20 bits are not 0, hi12 bits can be
// obtained by sign extension of the hi20 bits, lo12 bits are not 0.
export const C_DCON20_S_12_U = 45

// 64 bit signed, lo20 bits 0, other bits are not 0.
export const C_DCON32_12_U = 46

// other 64
export const C_DCON = 47

export const C_SACON = 48

export const C_LACON = 49

export const C_DACON = 50

export const C_EXTADDR = 51

export const C_BRAN = 52

export const C_SAUTO = 53

export const C_LAUTO = 54

export const C_ZOREG = 55

export const C_SOREG_8 = 56

export const C_SOREG_9 = 57

export const C_SOREG_10 = 58

export const C_SOREG_11 = 59

export const C_SOREG_12 = 60

export const C_SOREG_16 = 61

export const C_LOREG_32 = 62

export const C_LOREG_64 = 63

export const C_ROFF = 64

export const C_ADDR = 65

export const C_TLS_LE = 66

export const C_TLS_IE = 67

export const C_GOTADDR = 68

export const C_TEXTSIZE = 69

export const C_GOK = 70

export const C_NCLASS = 71

function init() {
    if REG_R0 % 32 != 0 {
        panic("REG_R0 is not a multiple of 32")
    }
    if REG_F0 % 32 != 0 {
        panic("REG_F0 is not a multiple of 32")
    }
    if REG_FCSR0 % 32 != 0 {
        panic("REG_FCSR0 is not a multiple of 32")
    }
    if REG_FCC0 % 32 != 0 {
        panic("REG_FCC0 is not a multiple of 32")
    }
    if REG_V0 % 32 != 0 {
        panic("REG_V0 is not a multiple of 32")
    }
    if REG_X0 % 32 != 0 {
        panic("REG_X0 is not a multiple of 32")
    }
}
