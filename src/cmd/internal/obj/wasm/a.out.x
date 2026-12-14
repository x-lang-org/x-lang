// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/wasm/a.out.go
module wasm

import cmd.internal.obj

// mark flags
export const DONE = 1

export const PRESERVEFLAGS = 2

export const A_GET = 20495

export const A_SET = 20496

export const A_TEE = 20497

export const A_NOT = 20498

export const A_UNREACHABLE = 20499

export const A_NOP = 20500

export const A_BLOCK = 20501

export const A_LOOP = 20502

export const A_IF = 20503

export const A_ELSE = 20504

export const A_END = 20505

export const A_BR = 20506

export const A_BR_IF = 20507

export const A_BR_TABLE = 20508

// ACall and AReturn are WebAssembly instructions. obj.ACALL and obj.ARET are higher level instructions
// with Go semantics, e.g. they manipulate the Go stack on the linear memory.
export const A_RETURN = 20509

export const A_CALL = 20510

export const A_CALL_INDIRECT = 20511

export const A_DROP = 20512

export const A_SELECT = 20513

export const A_LOCAL_GET = 20514

export const A_LOCAL_SET = 20515

export const A_LOCAL_TEE = 20516

export const A_GLOBAL_GET = 20517

export const A_GLOBAL_SET = 20518

export const AI32_LOAD = 20519

export const AI64_LOAD = 20520

export const AF32_LOAD = 20521

export const AF64_LOAD = 20522

export const AI32_LOAD8_S = 20523

export const AI32_LOAD8_U = 20524

export const AI32_LOAD16_S = 20525

export const AI32_LOAD16_U = 20526

export const AI64_LOAD8_S = 20527

export const AI64_LOAD8_U = 20528

export const AI64_LOAD16_S = 20529

export const AI64_LOAD16_U = 20530

export const AI64_LOAD32_S = 20531

export const AI64_LOAD32_U = 20532

export const AI32_STORE = 20533

export const AI64_STORE = 20534

export const AF32_STORE = 20535

export const AF64_STORE = 20536

export const AI32_STORE8 = 20537

export const AI32_STORE16 = 20538

export const AI64_STORE8 = 20539

export const AI64_STORE16 = 20540

export const AI64_STORE32 = 20541

export const A_CURRENT_MEMORY = 20542

export const A_GROW_MEMORY = 20543

export const AI32_CONST = 20544

export const AI64_CONST = 20545

export const AF32_CONST = 20546

export const AF64_CONST = 20547

export const AI32_EQZ = 20548

export const AI32_EQ = 20549

export const AI32_NE = 20550

export const AI32_LT_S = 20551

export const AI32_LT_U = 20552

export const AI32_GT_S = 20553

export const AI32_GT_U = 20554

export const AI32_LE_S = 20555

export const AI32_LE_U = 20556

export const AI32_GE_S = 20557

export const AI32_GE_U = 20558

export const AI64_EQZ = 20559

export const AI64_EQ = 20560

export const AI64_NE = 20561

export const AI64_LT_S = 20562

export const AI64_LT_U = 20563

export const AI64_GT_S = 20564

export const AI64_GT_U = 20565

export const AI64_LE_S = 20566

export const AI64_LE_U = 20567

export const AI64_GE_S = 20568

export const AI64_GE_U = 20569

export const AF32_EQ = 20570

export const AF32_NE = 20571

export const AF32_LT = 20572

export const AF32_GT = 20573

export const AF32_LE = 20574

export const AF32_GE = 20575

export const AF64_EQ = 20576

export const AF64_NE = 20577

export const AF64_LT = 20578

export const AF64_GT = 20579

export const AF64_LE = 20580

export const AF64_GE = 20581

export const AI32_CLZ = 20582

export const AI32_CTZ = 20583

export const AI32_POPCNT = 20584

export const AI32_ADD = 20585

export const AI32_SUB = 20586

export const AI32_MUL = 20587

export const AI32_DIV_S = 20588

export const AI32_DIV_U = 20589

export const AI32_REM_S = 20590

export const AI32_REM_U = 20591

export const AI32_AND = 20592

export const AI32_OR = 20593

export const AI32_XOR = 20594

export const AI32_SHL = 20595

export const AI32_SHR_S = 20596

export const AI32_SHR_U = 20597

export const AI32_ROTL = 20598

export const AI32_ROTR = 20599

export const AI64_CLZ = 20600

export const AI64_CTZ = 20601

export const AI64_POPCNT = 20602

export const AI64_ADD = 20603

export const AI64_SUB = 20604

export const AI64_MUL = 20605

export const AI64_DIV_S = 20606

export const AI64_DIV_U = 20607

export const AI64_REM_S = 20608

export const AI64_REM_U = 20609

export const AI64_AND = 20610

export const AI64_OR = 20611

export const AI64_XOR = 20612

export const AI64_SHL = 20613

export const AI64_SHR_S = 20614

export const AI64_SHR_U = 20615

export const AI64_ROTL = 20616

export const AI64_ROTR = 20617

export const AF32_ABS = 20618

export const AF32_NEG = 20619

export const AF32_CEIL = 20620

export const AF32_FLOOR = 20621

export const AF32_TRUNC = 20622

export const AF32_NEAREST = 20623

export const AF32_SQRT = 20624

export const AF32_ADD = 20625

export const AF32_SUB = 20626

export const AF32_MUL = 20627

export const AF32_DIV = 20628

export const AF32_MIN = 20629

export const AF32_MAX = 20630

export const AF32_COPYSIGN = 20631

export const AF64_ABS = 20632

export const AF64_NEG = 20633

export const AF64_CEIL = 20634

export const AF64_FLOOR = 20635

export const AF64_TRUNC = 20636

export const AF64_NEAREST = 20637

export const AF64_SQRT = 20638

export const AF64_ADD = 20639

export const AF64_SUB = 20640

export const AF64_MUL = 20641

export const AF64_DIV = 20642

export const AF64_MIN = 20643

export const AF64_MAX = 20644

export const AF64_COPYSIGN = 20645

export const AI32_WRAP_I64 = 20646

export const AI32_TRUNC_F32_S = 20647

export const AI32_TRUNC_F32_U = 20648

export const AI32_TRUNC_F64_S = 20649

export const AI32_TRUNC_F64_U = 20650

export const AI64_EXTEND_I32_S = 20651

export const AI64_EXTEND_I32_U = 20652

export const AI64_TRUNC_F32_S = 20653

export const AI64_TRUNC_F32_U = 20654

export const AI64_TRUNC_F64_S = 20655

export const AI64_TRUNC_F64_U = 20656

export const AF32_CONVERT_I32_S = 20657

export const AF32_CONVERT_I32_U = 20658

export const AF32_CONVERT_I64_S = 20659

export const AF32_CONVERT_I64_U = 20660

export const AF32_DEMOTE_F64 = 20661

export const AF64_CONVERT_I32_S = 20662

export const AF64_CONVERT_I32_U = 20663

export const AF64_CONVERT_I64_S = 20664

export const AF64_CONVERT_I64_U = 20665

export const AF64_PROMOTE_F32 = 20666

export const AI32_REINTERPRET_F32 = 20667

export const AI64_REINTERPRET_F64 = 20668

export const AF32_REINTERPRET_I32 = 20669

export const AF64_REINTERPRET_I64 = 20670

export const AI32_EXTEND8_S = 20671

export const AI32_EXTEND16_S = 20672

export const AI64_EXTEND8_S = 20673

export const AI64_EXTEND16_S = 20674

export const AI64_EXTEND32_S = 20675

export const AI32_TRUNC_SAT_F32_S = 20676

export const AI32_TRUNC_SAT_F32_U = 20677

export const AI32_TRUNC_SAT_F64_S = 20678

export const AI32_TRUNC_SAT_F64_U = 20679

export const AI64_TRUNC_SAT_F32_S = 20680

export const AI64_TRUNC_SAT_F32_U = 20681

export const AI64_TRUNC_SAT_F64_S = 20682

export const AI64_TRUNC_SAT_F64_U = 20683

export const A_MEMORY_INIT = 20684

export const A_DATA_DROP = 20685

export const A_MEMORY_COPY = 20686

export const A_MEMORY_FILL = 20687

export const A_TABLE_INIT = 20688

export const A_ELEM_DROP = 20689

export const A_TABLE_COPY = 20690

export const A_TABLE_GROW = 20691

export const A_TABLE_SIZE = 20692

export const A_TABLE_FILL = 20693

// WASM Vector instructions 0xFD 0x00 and following
export const AV128_LOAD = 20694

export const AV128_LOAD8X8_S = 20695

export const AV128_LOAD8X8_U = 20696

export const AV128_LOAD16X4_S = 20697

export const AV128_LOAD16X4_U = 20698

export const AV128_LOAD32X2_S = 20699

export const AV128_LOAD32X2_U = 20700

export const AV128_LOAD8_SPLAT = 20701

export const AV128_LOAD16_SPLAT = 20702

export const AV128_LOAD32_SPLAT = 20703

export const AV128_LOAD64_SPLAT = 20704

export const AV128_STORE = 20705

export const AV128_CONST = 20706

export const AI8X16_SHUFFLE16 = 20707

export const AI8X16_SWIZZLE = 20708

export const AI8X16_SPLAT = 20709

export const AI16X8_SPLAT = 20710

export const AI32X4_SPLAT = 20711

export const AI64X2_SPLAT = 20712

export const AF32X4_SPLAT = 20713

export const AF64X2_SPLAT = 20714

export const AI8X16_EXTRACT_LANE_S = 20715

export const AI8X16_EXTRACT_LANE_U = 20716

export const AI8X16_REPLACE_LANE = 20717

export const AI16X8_EXTRACT_LANE_S = 20718

export const AI16X8_EXTRACT_LANE_U = 20719

export const AI16X8_REPLACE_LANE = 20720

export const AI32X4_EXTRACT_LANE = 20721

export const AI32X4_REPLACE_LANE = 20722

export const AI64X2_EXTRACT_LANE = 20723

export const AI64X2_REPLACE_LANE = 20724

export const AF32X4_EXTRACT_LANE = 20725

export const AF32X4_REPLACE_LANE = 20726

export const AF64X2_EXTRACT_LANE = 20727

export const AF64X2_REPLACE_LANE = 20728

export const AI8X16_EQ = 20729

export const AI8X16_NE = 20730

export const AI8X16_LT_S = 20731

export const AI8X16_LT_U = 20732

export const AI8X16_GT_S = 20733

export const AI8X16_GT_U = 20734

export const AI8X16_LE_S = 20735

export const AI8X16_LE_U = 20736

export const AI8X16_GE_S = 20737

export const AI8X16_GE_U = 20738

export const AI16X8_EQ = 20739

export const AI16X8_NE = 20740

export const AI16X8_LT_S = 20741

export const AI16X8_LT_U = 20742

export const AI16X8_GT_S = 20743

export const AI16X8_GT_U = 20744

export const AI16X8_LE_S = 20745

export const AI16X8_LE_U = 20746

export const AI16X8_GE_S = 20747

export const AI16X8_GE_U = 20748

export const AI32X4_EQ = 20749

export const AI32X4_NE = 20750

export const AI32X4_LT_S = 20751

export const AI32X4_LT_U = 20752

export const AI32X4_GT_S = 20753

export const AI32X4_GT_U = 20754

export const AI32X4_LE_S = 20755

export const AI32X4_LE_U = 20756

export const AI32X4_GE_S = 20757

export const AI32X4_GE_U = 20758

export const AF32X4_EQ = 20759

export const AF32X4_NE = 20760

export const AF32X4_LT = 20761

export const AF32X4_GT = 20762

export const AF32X4_LE = 20763

export const AF32X4_GE = 20764

export const AF64X2_EQ = 20765

export const AF64X2_NE = 20766

export const AF64X2_LT = 20767

export const AF64X2_GT = 20768

export const AF64X2_LE = 20769

export const AF64X2_GE = 20770

export const AV128_NOT = 20771

export const AV128_AND = 20772

export const AV128_ANDNOT = 20773

export const AV128_OR = 20774

export const AV128_XOR = 20775

export const AV128_BITSELECT = 20776

export const AV128_ANY_TRUE = 20777

export const AV128_LOAD8_LANE = 20778

export const AV128_LOAD16_LANE = 20779

export const AV128_LOAD32_LANE = 20780

export const AV128_LOAD64_LANE = 20781

export const AV128_STORE8_LANE = 20782

export const AV128_STORE16_LANE = 20783

export const AV128_STORE32_LANE = 20784

export const AV128_STORE64_LANE = 20785

export const AV128_LOAD32_ZERO = 20786

export const AV128_LOAD64_ZERO = 20787

export const AF32X4_DEMOTE_F64X2_ZERO = 20788

export const AF64X2_PROMOTE_LOW_F32X4 = 20789

export const AI8X16_ABS = 20790

export const AI8X16_NEG = 20791

export const AI8X16_POPCNT = 20792

export const AI8X16_ALL_TRUE = 20793

export const AI8X16_BITMASK = 20794

export const AI8X16_NARROW_I16X8_S = 20795

export const AI8X16_NARROW_I16X8_U = 20796

export const AF32X4_CEIL = 20797

export const AF32X4_FLOOR = 20798

export const AF32X4_TRUNC = 20799

export const AF32X4_NEAREST = 20800

export const AI8X16_SHL = 20801

export const AI8X16_SHR_S = 20802

export const AI8X16_SHR_U = 20803

export const AI8X16_ADD = 20804

export const AI8X16_ADD_SAT_S = 20805

export const AI8X16_ADD_SAT_U = 20806

export const AI8X16_SUB = 20807

export const AI8X16_SUB_SAT_S = 20808

export const AI8X16_SUB_SAT_U = 20809

export const AF64X2_CEIL = 20810

export const AF64X2_FLOOR = 20811

export const AI8X16_MIN_S = 20812

export const AI8X16_MIN_U = 20813

export const AI8X16_MAX_S = 20814

export const AI8X16_MAX_U = 20815

export const AF64X2_TRUNC = 20816

export const AI8X16_AVGR_U = 20817

export const AI16X8_EXTADD_PAIRWISE_I8X16_S = 20818

export const AI16X8_EXTADD_PAIRWISE_I8X16_U = 20819

export const AI32X4_EXTADD_PAIRWISE_I16X8_S = 20820

export const AI32X4_EXTADD_PAIRWISE_I16X8_U = 20821

// WASM Vector instructions 0xFD 0x80 and following but followed by a 0x01
// e.g. 0xFD 0x80 0x01, 0xFD  0x81  0x01, etc.
export const AI16X8_ABS = 20822

export const AI16X8_NEG = 20823

export const AI16X8_Q15_MULR_SAT_S = 20824

export const AI16X8_ALL_TRUE = 20825

export const AI16X8_BITMASK = 20826

export const AI16X8_NARROW_I32X4_S = 20827

export const AI16X8_NARROW_I32X4_U = 20828

export const AI16X8_EXTEND_LOW_I8X16_S = 20829

export const AI16X8_EXTEND_HIGH_I8X16_S = 20830

export const AI16X8_EXTEND_LOW_I8X16_U = 20831

export const AI16X8_EXTEND_HIGH_I8X16_U = 20832

export const AI16X8_SHL = 20833

export const AI16X8_SHR_S = 20834

export const AI16X8_SHR_U = 20835

export const AI16X8_ADD = 20836

export const AI16X8_ADD_SAT_S = 20837

export const AI16X8_ADD_SAT_U = 20838

export const AI16X8_SUB = 20839

export const AI16X8_SUB_SAT_S = 20840

export const AI16X8_SUB_SAT_U = 20841

export const AF64X2_NEAREST = 20842

export const AI16X8_MUL = 20843

export const AI16X8_MIN_S = 20844

export const AI16X8_MIN_U = 20845

export const AI16X8_MAX_S = 20846

export const AI16X8_MAX_U = 20847

export const A_RESERVED_FD9_A01 = 20848

export const AI16X8_AVGR_U = 20849

export const AI16X8_EXTMUL_LOW_I8X16_S = 20850

export const AI16X8_EXTMUL_HIGH_I8X16_S = 20851

export const AI16X8_EXTMUL_LOW_I8X16_U = 20852

export const AI16X8_EXTMUL_HIGH_I8X16_U = 20853

export const AI32X4_ABS = 20854

export const AI32X4_NEG = 20855

export const A_RESERVED_FDA201 = 20856

export const AI32X4_ALL_TRUE = 20857

export const AI32X4_BITMASK = 20858

export const A_RESERVED_FDA501 = 20859

export const A_RESERVED_FDA601 = 20860

export const AI32X4_EXTEND_LOW_I16X8_S = 20861

export const AI32X4_EXTEND_HIGH_I16X8_S = 20862

export const AI32X4_EXTEND_LOW_I16X8_U = 20863

export const AI32X4_EXTEND_HIGH_I16X8_U = 20864

export const AI32X4_SHL = 20865

export const AI32X4_SHR_S = 20866

export const AI32X4_SHR_U = 20867

export const AI32X4_ADD = 20868

export const A_RESERVED_FDAF01 = 20869

export const A_RESERVED_FDB001 = 20870

export const AI32X4_SUB = 20871

export const A_RESERVED_FDB201 = 20872

export const A_RESERVED_FDB301 = 20873

export const A_RESERVED_FDB401 = 20874

export const AI32X4_MUL = 20875

export const AI32X4_MIN_S = 20876

export const AI32X4_MIN_U = 20877

export const AI32X4_MAX_S = 20878

export const AI32X4_MAX_U = 20879

export const AI32X4_DOT_I16X8_S = 20880

export const A_RESERVED_FDBB01 = 20881

export const AI32X4_EXTMUL_LOW_I16X8_S = 20882

export const AI32X4_EXTMUL_HIGH_I16X8_S = 20883

export const AI32X4_EXTMUL_LOW_I16X8_U = 20884

export const AI32X4_EXTMUL_HIGH_I16X8_U = 20885

export const AI64X2_ABS = 20886

export const AI64X2_NEG = 20887

export const A_RESERVED_FDC201 = 20888

export const AI64X2_ALL_TRUE = 20889

export const AI64X2_BITMASK = 20890

export const A_RESERVED_FDC501 = 20891

export const A_RESERVED_FDC601 = 20892

export const AI64X2_EXTEND_LOW_I32X4_S = 20893

export const AI64X2_EXTEND_HIGH_I32X4_S = 20894

export const AI64X2_EXTEND_LOW_I32X4_U = 20895

export const AI64X2_EXTEND_HIGH_I32X4_U = 20896

export const AI64X2_SHL = 20897

export const AI64X2_SHR_S = 20898

export const AI64X2_SHR_U = 20899

export const AI64X2_ADD = 20900

export const A_RESERVED_FDCF01 = 20901

export const A_RESERVED_FDD001 = 20902

export const AI64X2_SUB = 20903

export const A_RESERVED_FDD201 = 20904

export const A_RESERVED_FDD301 = 20905

export const A_RESERVED_FDD401 = 20906

export const AI64X2_MUL = 20907

export const AI64X2_EQ = 20908

export const AI64X2_NE = 20909

export const AI64X2_LT_S = 20910

export const AI64X2_GT_S = 20911

export const AI64X2_LE_S = 20912

export const AI64X2_GE_S = 20913

export const AI64X2_EXTMUL_LOW_I32X4_S = 20914

export const AI64X2_EXTMUL_HIGH_I32X4_S = 20915

export const AI64X2_EXTMUL_LOW_I32X4_U = 20916

export const AI64X2_EXTMUL_HIGH_I32X4_U = 20917

export const AF32X4_ABS = 20918

export const AF32X4_NEG = 20919

export const A_RESERVED_FDE201 = 20920

export const AF32X4_SQRT = 20921

export const AF32X4_ADD = 20922

export const AF32X4_SUB = 20923

export const AF32X4_MUL = 20924

export const AF32X4_DIV = 20925

export const AF32X4_MIN = 20926

export const AF32X4_MAX = 20927

export const AF32X4_PMIN = 20928

export const AF32X4_PMAX = 20929

export const AF64X2_ABS = 20930

export const AF64X2_NEG = 20931

export const A_RESERVED_FDEE01 = 20932

export const AF64X2_SQRT = 20933

export const AF64X2_ADD = 20934

export const AF64X2_SUB = 20935

export const AF64X2_MUL = 20936

export const AF64X2_DIV = 20937

export const AF64X2_MIN = 20938

export const AF64X2_MAX = 20939

export const AF64X2_PMIN = 20940

export const AF64X2_PMAX = 20941

export const AI32X4_TRUNC_SAT_F32X4_S = 20942

export const AI32X4_TRUNC_SAT_F32X4_U = 20943

export const AF32X4_CONVERT_I32X4_S = 20944

export const AF32X4_CONVERT_I32X4_U = 20945

export const AI32X4_TRUNC_SAT_F64X2_S_ZERO = 20946

export const AI32X4_TRUNC_SAT_F64X2_U_ZERO = 20947

export const AF64X2_CONVERT_LOW_I32X4_S = 20948

export const AF64X2_CONVERT_LOW_I32X4_U = 20949

// WASM Vector instructions 0xFD 0x80 and following but followed by a 0x02
// e.g. 0xFD 0x80 0x02, 0xFD 0x81 0x02, etc.
export const AI8X16_RELAXED_SWIZZLE = 20950

export const AI32X4_RELAXED_TRUNC_F32X4_S = 20951

export const AI32X4_RELAXED_TRUNC_F32X4_U = 20952

export const AI32X4_RELAXED_TRUNC_F64X2_S = 20953

export const AI32X4_RELAXED_TRUNC_F64X2_U = 20954

export const AF32X4_RELAXED_MADD = 20955

export const AF32X4_RELAXED_NMADD = 20956

export const AF64X2_RELAXED_MADD = 20957

export const AF64X2_RELAXED_NMADD = 20958

export const AI8X16_RELAXED_LANESELECT = 20959

export const AI16X8_RELAXED_LANESELECT = 20960

export const AI32X4_RELAXED_LANESELECT = 20961

export const AI64X2_RELAXED_LANESELECT = 20962

export const AF32X4_RELAXED_MIN = 20963

export const AF32X4_RELAXED_MAX = 20964

export const AF64X2_RELAXED_MIN = 20965

export const AF64X2_RELAXED_MAX = 20966

export const AI16X8_RELAXED_Q15_MULR_S = 20967

export const AI16X8_RELAXED_DOT_I8X16_I7X16_S = 20968

export const AI32X4_RELAXED_DOT_I8X16_I7X16_ADD_S = 20969

export const A_LAST = 20970

export const ARESUMEPOINT = 20971

// ACALLNORESUME is a call which is not followed by a resume point.
// It is allowed inside of WebAssembly blocks, whereas obj.ACALL is not.
// However, it is not allowed to switch tasks while inside of an ACALLNORESUME call.
export const ACALLNORESUME = 20972

export const ARETUNWIND = 20973

export const AMOVB = 20974

export const AMOVH = 20975

export const AMOVW = 20976

export const AMOVD = 20977

export const AWORD = 20978

export const ALAST = 20979

export const REG_NONE = 0

// globals
export const REG_SP = 21504

export const REG_CTXT = 21505

export const REG_G = 21506

// RET* are used by runtime.return0 and runtime.reflectcall. These functions pass return values in registers.
export const REG_RET0 = 21507

export const REG_RET1 = 21508

export const REG_RET2 = 21509

export const REG_RET3 = 21510

export const REG_PAUSE = 21511

// i32 locals
export const REG_R0 = 21512

export const REG_R1 = 21513

export const REG_R2 = 21514

export const REG_R3 = 21515

export const REG_R4 = 21516

export const REG_R5 = 21517

export const REG_R6 = 21518

export const REG_R7 = 21519

export const REG_R8 = 21520

export const REG_R9 = 21521

export const REG_R10 = 21522

export const REG_R11 = 21523

export const REG_R12 = 21524

export const REG_R13 = 21525

export const REG_R14 = 21526

export const REG_R15 = 21527

// f32 locals
export const REG_F0 = 21528

export const REG_F1 = 21529

export const REG_F2 = 21530

export const REG_F3 = 21531

export const REG_F4 = 21532

export const REG_F5 = 21533

export const REG_F6 = 21534

export const REG_F7 = 21535

export const REG_F8 = 21536

export const REG_F9 = 21537

export const REG_F10 = 21538

export const REG_F11 = 21539

export const REG_F12 = 21540

export const REG_F13 = 21541

export const REG_F14 = 21542

export const REG_F15 = 21543

// f64 locals
export const REG_F16 = 21544

export const REG_F17 = 21545

export const REG_F18 = 21546

export const REG_F19 = 21547

export const REG_F20 = 21548

export const REG_F21 = 21549

export const REG_F22 = 21550

export const REG_F23 = 21551

export const REG_F24 = 21552

export const REG_F25 = 21553

export const REG_F26 = 21554

export const REG_F27 = 21555

export const REG_F28 = 21556

export const REG_F29 = 21557

export const REG_F30 = 21558

export const REG_F31 = 21559

// v128 locals
export const REG_V0 = 21560

export const REG_V1 = 21561

export const REG_V2 = 21562

export const REG_V3 = 21563

export const REG_V4 = 21564

export const REG_V5 = 21565

export const REG_V6 = 21566

export const REG_V7 = 21567

export const REG_V8 = 21568

export const REG_V9 = 21569

export const REG_V10 = 21570

export const REG_V11 = 21571

export const REG_V12 = 21572

export const REG_V13 = 21573

export const REG_V14 = 21574

export const REG_V15 = 21575

export const REG_PC_B = 21576

export const MAXREG = 21577

export const MINREG = REG_SP

export const REGSP = REG_SP

export const REGCTXT = REG_CTXT

export const REGG = REG_G
