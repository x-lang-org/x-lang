// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/internal/obj/wasm/a.out.x
module wasm

import cmd.internal.obj

// mark flags
export const DONE = 1

export const PRESERVEFLAGS = 2

export const A_GET: obj::As = 20495

export const A_SET: obj::As = 20496

export const A_TEE: obj::As = 20497

export const A_NOT: obj::As = 20498

export const A_UNREACHABLE: obj::As = 20499

export const A_NOP: obj::As = 20500

export const A_BLOCK: obj::As = 20501

export const A_LOOP: obj::As = 20502

export const A_IF: obj::As = 20503

export const A_ELSE: obj::As = 20504

export const A_END: obj::As = 20505

export const A_BR: obj::As = 20506

export const A_BR_IF: obj::As = 20507

export const A_BR_TABLE: obj::As = 20508

// ACall and AReturn are WebAssembly instructions. obj.ACALL and obj.ARET are higher level instructions
// with Go semantics, e.g. they manipulate the Go stack on the linear memory.
export const A_RETURN: obj::As = 20509

export const A_CALL: obj::As = 20510

export const A_CALL_INDIRECT: obj::As = 20511

export const A_DROP: obj::As = 20512

export const A_SELECT: obj::As = 20513

export const A_LOCAL_GET: obj::As = 20514

export const A_LOCAL_SET: obj::As = 20515

export const A_LOCAL_TEE: obj::As = 20516

export const A_GLOBAL_GET: obj::As = 20517

export const A_GLOBAL_SET: obj::As = 20518

export const AI32_LOAD: obj::As = 20519

export const AI64_LOAD: obj::As = 20520

export const AF32_LOAD: obj::As = 20521

export const AF64_LOAD: obj::As = 20522

export const AI32_LOAD8_S: obj::As = 20523

export const AI32_LOAD8_U: obj::As = 20524

export const AI32_LOAD16_S: obj::As = 20525

export const AI32_LOAD16_U: obj::As = 20526

export const AI64_LOAD8_S: obj::As = 20527

export const AI64_LOAD8_U: obj::As = 20528

export const AI64_LOAD16_S: obj::As = 20529

export const AI64_LOAD16_U: obj::As = 20530

export const AI64_LOAD32_S: obj::As = 20531

export const AI64_LOAD32_U: obj::As = 20532

export const AI32_STORE: obj::As = 20533

export const AI64_STORE: obj::As = 20534

export const AF32_STORE: obj::As = 20535

export const AF64_STORE: obj::As = 20536

export const AI32_STORE8: obj::As = 20537

export const AI32_STORE16: obj::As = 20538

export const AI64_STORE8: obj::As = 20539

export const AI64_STORE16: obj::As = 20540

export const AI64_STORE32: obj::As = 20541

export const A_CURRENT_MEMORY: obj::As = 20542

export const A_GROW_MEMORY: obj::As = 20543

export const AI32_CONST: obj::As = 20544

export const AI64_CONST: obj::As = 20545

export const AF32_CONST: obj::As = 20546

export const AF64_CONST: obj::As = 20547

export const AI32_EQZ: obj::As = 20548

export const AI32_EQ: obj::As = 20549

export const AI32_NE: obj::As = 20550

export const AI32_LT_S: obj::As = 20551

export const AI32_LT_U: obj::As = 20552

export const AI32_GT_S: obj::As = 20553

export const AI32_GT_U: obj::As = 20554

export const AI32_LE_S: obj::As = 20555

export const AI32_LE_U: obj::As = 20556

export const AI32_GE_S: obj::As = 20557

export const AI32_GE_U: obj::As = 20558

export const AI64_EQZ: obj::As = 20559

export const AI64_EQ: obj::As = 20560

export const AI64_NE: obj::As = 20561

export const AI64_LT_S: obj::As = 20562

export const AI64_LT_U: obj::As = 20563

export const AI64_GT_S: obj::As = 20564

export const AI64_GT_U: obj::As = 20565

export const AI64_LE_S: obj::As = 20566

export const AI64_LE_U: obj::As = 20567

export const AI64_GE_S: obj::As = 20568

export const AI64_GE_U: obj::As = 20569

export const AF32_EQ: obj::As = 20570

export const AF32_NE: obj::As = 20571

export const AF32_LT: obj::As = 20572

export const AF32_GT: obj::As = 20573

export const AF32_LE: obj::As = 20574

export const AF32_GE: obj::As = 20575

export const AF64_EQ: obj::As = 20576

export const AF64_NE: obj::As = 20577

export const AF64_LT: obj::As = 20578

export const AF64_GT: obj::As = 20579

export const AF64_LE: obj::As = 20580

export const AF64_GE: obj::As = 20581

export const AI32_CLZ: obj::As = 20582

export const AI32_CTZ: obj::As = 20583

export const AI32_POPCNT: obj::As = 20584

export const AI32_ADD: obj::As = 20585

export const AI32_SUB: obj::As = 20586

export const AI32_MUL: obj::As = 20587

export const AI32_DIV_S: obj::As = 20588

export const AI32_DIV_U: obj::As = 20589

export const AI32_REM_S: obj::As = 20590

export const AI32_REM_U: obj::As = 20591

export const AI32_AND: obj::As = 20592

export const AI32_OR: obj::As = 20593

export const AI32_XOR: obj::As = 20594

export const AI32_SHL: obj::As = 20595

export const AI32_SHR_S: obj::As = 20596

export const AI32_SHR_U: obj::As = 20597

export const AI32_ROTL: obj::As = 20598

export const AI32_ROTR: obj::As = 20599

export const AI64_CLZ: obj::As = 20600

export const AI64_CTZ: obj::As = 20601

export const AI64_POPCNT: obj::As = 20602

export const AI64_ADD: obj::As = 20603

export const AI64_SUB: obj::As = 20604

export const AI64_MUL: obj::As = 20605

export const AI64_DIV_S: obj::As = 20606

export const AI64_DIV_U: obj::As = 20607

export const AI64_REM_S: obj::As = 20608

export const AI64_REM_U: obj::As = 20609

export const AI64_AND: obj::As = 20610

export const AI64_OR: obj::As = 20611

export const AI64_XOR: obj::As = 20612

export const AI64_SHL: obj::As = 20613

export const AI64_SHR_S: obj::As = 20614

export const AI64_SHR_U: obj::As = 20615

export const AI64_ROTL: obj::As = 20616

export const AI64_ROTR: obj::As = 20617

export const AF32_ABS: obj::As = 20618

export const AF32_NEG: obj::As = 20619

export const AF32_CEIL: obj::As = 20620

export const AF32_FLOOR: obj::As = 20621

export const AF32_TRUNC: obj::As = 20622

export const AF32_NEAREST: obj::As = 20623

export const AF32_SQRT: obj::As = 20624

export const AF32_ADD: obj::As = 20625

export const AF32_SUB: obj::As = 20626

export const AF32_MUL: obj::As = 20627

export const AF32_DIV: obj::As = 20628

export const AF32_MIN: obj::As = 20629

export const AF32_MAX: obj::As = 20630

export const AF32_COPYSIGN: obj::As = 20631

export const AF64_ABS: obj::As = 20632

export const AF64_NEG: obj::As = 20633

export const AF64_CEIL: obj::As = 20634

export const AF64_FLOOR: obj::As = 20635

export const AF64_TRUNC: obj::As = 20636

export const AF64_NEAREST: obj::As = 20637

export const AF64_SQRT: obj::As = 20638

export const AF64_ADD: obj::As = 20639

export const AF64_SUB: obj::As = 20640

export const AF64_MUL: obj::As = 20641

export const AF64_DIV: obj::As = 20642

export const AF64_MIN: obj::As = 20643

export const AF64_MAX: obj::As = 20644

export const AF64_COPYSIGN: obj::As = 20645

export const AI32_WRAP_I64: obj::As = 20646

export const AI32_TRUNC_F32_S: obj::As = 20647

export const AI32_TRUNC_F32_U: obj::As = 20648

export const AI32_TRUNC_F64_S: obj::As = 20649

export const AI32_TRUNC_F64_U: obj::As = 20650

export const AI64_EXTEND_I32_S: obj::As = 20651

export const AI64_EXTEND_I32_U: obj::As = 20652

export const AI64_TRUNC_F32_S: obj::As = 20653

export const AI64_TRUNC_F32_U: obj::As = 20654

export const AI64_TRUNC_F64_S: obj::As = 20655

export const AI64_TRUNC_F64_U: obj::As = 20656

export const AF32_CONVERT_I32_S: obj::As = 20657

export const AF32_CONVERT_I32_U: obj::As = 20658

export const AF32_CONVERT_I64_S: obj::As = 20659

export const AF32_CONVERT_I64_U: obj::As = 20660

export const AF32_DEMOTE_F64: obj::As = 20661

export const AF64_CONVERT_I32_S: obj::As = 20662

export const AF64_CONVERT_I32_U: obj::As = 20663

export const AF64_CONVERT_I64_S: obj::As = 20664

export const AF64_CONVERT_I64_U: obj::As = 20665

export const AF64_PROMOTE_F32: obj::As = 20666

export const AI32_REINTERPRET_F32: obj::As = 20667

export const AI64_REINTERPRET_F64: obj::As = 20668

export const AF32_REINTERPRET_I32: obj::As = 20669

export const AF64_REINTERPRET_I64: obj::As = 20670

export const AI32_EXTEND8_S: obj::As = 20671

export const AI32_EXTEND16_S: obj::As = 20672

export const AI64_EXTEND8_S: obj::As = 20673

export const AI64_EXTEND16_S: obj::As = 20674

export const AI64_EXTEND32_S: obj::As = 20675

export const AI32_TRUNC_SAT_F32_S: obj::As = 20676

export const AI32_TRUNC_SAT_F32_U: obj::As = 20677

export const AI32_TRUNC_SAT_F64_S: obj::As = 20678

export const AI32_TRUNC_SAT_F64_U: obj::As = 20679

export const AI64_TRUNC_SAT_F32_S: obj::As = 20680

export const AI64_TRUNC_SAT_F32_U: obj::As = 20681

export const AI64_TRUNC_SAT_F64_S: obj::As = 20682

export const AI64_TRUNC_SAT_F64_U: obj::As = 20683

export const A_MEMORY_INIT: obj::As = 20684

export const A_DATA_DROP: obj::As = 20685

export const A_MEMORY_COPY: obj::As = 20686

export const A_MEMORY_FILL: obj::As = 20687

export const A_TABLE_INIT: obj::As = 20688

export const A_ELEM_DROP: obj::As = 20689

export const A_TABLE_COPY: obj::As = 20690

export const A_TABLE_GROW: obj::As = 20691

export const A_TABLE_SIZE: obj::As = 20692

export const A_TABLE_FILL: obj::As = 20693

// WASM Vector instructions 0xFD 0x00 and following
export const AV128_LOAD: obj::As = 20694

export const AV128_LOAD8X8_S: obj::As = 20695

export const AV128_LOAD8X8_U: obj::As = 20696

export const AV128_LOAD16X4_S: obj::As = 20697

export const AV128_LOAD16X4_U: obj::As = 20698

export const AV128_LOAD32X2_S: obj::As = 20699

export const AV128_LOAD32X2_U: obj::As = 20700

export const AV128_LOAD8_SPLAT: obj::As = 20701

export const AV128_LOAD16_SPLAT: obj::As = 20702

export const AV128_LOAD32_SPLAT: obj::As = 20703

export const AV128_LOAD64_SPLAT: obj::As = 20704

export const AV128_STORE: obj::As = 20705

export const AV128_CONST: obj::As = 20706

export const AI8X16_SHUFFLE16: obj::As = 20707

export const AI8X16_SWIZZLE: obj::As = 20708

export const AI8X16_SPLAT: obj::As = 20709

export const AI16X8_SPLAT: obj::As = 20710

export const AI32X4_SPLAT: obj::As = 20711

export const AI64X2_SPLAT: obj::As = 20712

export const AF32X4_SPLAT: obj::As = 20713

export const AF64X2_SPLAT: obj::As = 20714

export const AI8X16_EXTRACT_LANE_S: obj::As = 20715

export const AI8X16_EXTRACT_LANE_U: obj::As = 20716

export const AI8X16_REPLACE_LANE: obj::As = 20717

export const AI16X8_EXTRACT_LANE_S: obj::As = 20718

export const AI16X8_EXTRACT_LANE_U: obj::As = 20719

export const AI16X8_REPLACE_LANE: obj::As = 20720

export const AI32X4_EXTRACT_LANE: obj::As = 20721

export const AI32X4_REPLACE_LANE: obj::As = 20722

export const AI64X2_EXTRACT_LANE: obj::As = 20723

export const AI64X2_REPLACE_LANE: obj::As = 20724

export const AF32X4_EXTRACT_LANE: obj::As = 20725

export const AF32X4_REPLACE_LANE: obj::As = 20726

export const AF64X2_EXTRACT_LANE: obj::As = 20727

export const AF64X2_REPLACE_LANE: obj::As = 20728

export const AI8X16_EQ: obj::As = 20729

export const AI8X16_NE: obj::As = 20730

export const AI8X16_LT_S: obj::As = 20731

export const AI8X16_LT_U: obj::As = 20732

export const AI8X16_GT_S: obj::As = 20733

export const AI8X16_GT_U: obj::As = 20734

export const AI8X16_LE_S: obj::As = 20735

export const AI8X16_LE_U: obj::As = 20736

export const AI8X16_GE_S: obj::As = 20737

export const AI8X16_GE_U: obj::As = 20738

export const AI16X8_EQ: obj::As = 20739

export const AI16X8_NE: obj::As = 20740

export const AI16X8_LT_S: obj::As = 20741

export const AI16X8_LT_U: obj::As = 20742

export const AI16X8_GT_S: obj::As = 20743

export const AI16X8_GT_U: obj::As = 20744

export const AI16X8_LE_S: obj::As = 20745

export const AI16X8_LE_U: obj::As = 20746

export const AI16X8_GE_S: obj::As = 20747

export const AI16X8_GE_U: obj::As = 20748

export const AI32X4_EQ: obj::As = 20749

export const AI32X4_NE: obj::As = 20750

export const AI32X4_LT_S: obj::As = 20751

export const AI32X4_LT_U: obj::As = 20752

export const AI32X4_GT_S: obj::As = 20753

export const AI32X4_GT_U: obj::As = 20754

export const AI32X4_LE_S: obj::As = 20755

export const AI32X4_LE_U: obj::As = 20756

export const AI32X4_GE_S: obj::As = 20757

export const AI32X4_GE_U: obj::As = 20758

export const AF32X4_EQ: obj::As = 20759

export const AF32X4_NE: obj::As = 20760

export const AF32X4_LT: obj::As = 20761

export const AF32X4_GT: obj::As = 20762

export const AF32X4_LE: obj::As = 20763

export const AF32X4_GE: obj::As = 20764

export const AF64X2_EQ: obj::As = 20765

export const AF64X2_NE: obj::As = 20766

export const AF64X2_LT: obj::As = 20767

export const AF64X2_GT: obj::As = 20768

export const AF64X2_LE: obj::As = 20769

export const AF64X2_GE: obj::As = 20770

export const AV128_NOT: obj::As = 20771

export const AV128_AND: obj::As = 20772

export const AV128_ANDNOT: obj::As = 20773

export const AV128_OR: obj::As = 20774

export const AV128_XOR: obj::As = 20775

export const AV128_BITSELECT: obj::As = 20776

export const AV128_ANY_TRUE: obj::As = 20777

export const AV128_LOAD8_LANE: obj::As = 20778

export const AV128_LOAD16_LANE: obj::As = 20779

export const AV128_LOAD32_LANE: obj::As = 20780

export const AV128_LOAD64_LANE: obj::As = 20781

export const AV128_STORE8_LANE: obj::As = 20782

export const AV128_STORE16_LANE: obj::As = 20783

export const AV128_STORE32_LANE: obj::As = 20784

export const AV128_STORE64_LANE: obj::As = 20785

export const AV128_LOAD32_ZERO: obj::As = 20786

export const AV128_LOAD64_ZERO: obj::As = 20787

export const AF32X4_DEMOTE_F64X2_ZERO: obj::As = 20788

export const AF64X2_PROMOTE_LOW_F32X4: obj::As = 20789

export const AI8X16_ABS: obj::As = 20790

export const AI8X16_NEG: obj::As = 20791

export const AI8X16_POPCNT: obj::As = 20792

export const AI8X16_ALL_TRUE: obj::As = 20793

export const AI8X16_BITMASK: obj::As = 20794

export const AI8X16_NARROW_I16X8_S: obj::As = 20795

export const AI8X16_NARROW_I16X8_U: obj::As = 20796

export const AF32X4_CEIL: obj::As = 20797

export const AF32X4_FLOOR: obj::As = 20798

export const AF32X4_TRUNC: obj::As = 20799

export const AF32X4_NEAREST: obj::As = 20800

export const AI8X16_SHL: obj::As = 20801

export const AI8X16_SHR_S: obj::As = 20802

export const AI8X16_SHR_U: obj::As = 20803

export const AI8X16_ADD: obj::As = 20804

export const AI8X16_ADD_SAT_S: obj::As = 20805

export const AI8X16_ADD_SAT_U: obj::As = 20806

export const AI8X16_SUB: obj::As = 20807

export const AI8X16_SUB_SAT_S: obj::As = 20808

export const AI8X16_SUB_SAT_U: obj::As = 20809

export const AF64X2_CEIL: obj::As = 20810

export const AF64X2_FLOOR: obj::As = 20811

export const AI8X16_MIN_S: obj::As = 20812

export const AI8X16_MIN_U: obj::As = 20813

export const AI8X16_MAX_S: obj::As = 20814

export const AI8X16_MAX_U: obj::As = 20815

export const AF64X2_TRUNC: obj::As = 20816

export const AI8X16_AVGR_U: obj::As = 20817

export const AI16X8_EXTADD_PAIRWISE_I8X16_S: obj::As = 20818

export const AI16X8_EXTADD_PAIRWISE_I8X16_U: obj::As = 20819

export const AI32X4_EXTADD_PAIRWISE_I16X8_S: obj::As = 20820

export const AI32X4_EXTADD_PAIRWISE_I16X8_U: obj::As = 20821

// WASM Vector instructions 0xFD 0x80 and following but followed by a 0x01
// e.g. 0xFD 0x80 0x01, 0xFD  0x81  0x01, etc.
export const AI16X8_ABS: obj::As = 20822

export const AI16X8_NEG: obj::As = 20823

export const AI16X8_Q15_MULR_SAT_S: obj::As = 20824

export const AI16X8_ALL_TRUE: obj::As = 20825

export const AI16X8_BITMASK: obj::As = 20826

export const AI16X8_NARROW_I32X4_S: obj::As = 20827

export const AI16X8_NARROW_I32X4_U: obj::As = 20828

export const AI16X8_EXTEND_LOW_I8X16_S: obj::As = 20829

export const AI16X8_EXTEND_HIGH_I8X16_S: obj::As = 20830

export const AI16X8_EXTEND_LOW_I8X16_U: obj::As = 20831

export const AI16X8_EXTEND_HIGH_I8X16_U: obj::As = 20832

export const AI16X8_SHL: obj::As = 20833

export const AI16X8_SHR_S: obj::As = 20834

export const AI16X8_SHR_U: obj::As = 20835

export const AI16X8_ADD: obj::As = 20836

export const AI16X8_ADD_SAT_S: obj::As = 20837

export const AI16X8_ADD_SAT_U: obj::As = 20838

export const AI16X8_SUB: obj::As = 20839

export const AI16X8_SUB_SAT_S: obj::As = 20840

export const AI16X8_SUB_SAT_U: obj::As = 20841

export const AF64X2_NEAREST: obj::As = 20842

export const AI16X8_MUL: obj::As = 20843

export const AI16X8_MIN_S: obj::As = 20844

export const AI16X8_MIN_U: obj::As = 20845

export const AI16X8_MAX_S: obj::As = 20846

export const AI16X8_MAX_U: obj::As = 20847

export const A_RESERVED_FD9_A01: obj::As = 20848

export const AI16X8_AVGR_U: obj::As = 20849

export const AI16X8_EXTMUL_LOW_I8X16_S: obj::As = 20850

export const AI16X8_EXTMUL_HIGH_I8X16_S: obj::As = 20851

export const AI16X8_EXTMUL_LOW_I8X16_U: obj::As = 20852

export const AI16X8_EXTMUL_HIGH_I8X16_U: obj::As = 20853

export const AI32X4_ABS: obj::As = 20854

export const AI32X4_NEG: obj::As = 20855

export const A_RESERVED_FDA201: obj::As = 20856

export const AI32X4_ALL_TRUE: obj::As = 20857

export const AI32X4_BITMASK: obj::As = 20858

export const A_RESERVED_FDA501: obj::As = 20859

export const A_RESERVED_FDA601: obj::As = 20860

export const AI32X4_EXTEND_LOW_I16X8_S: obj::As = 20861

export const AI32X4_EXTEND_HIGH_I16X8_S: obj::As = 20862

export const AI32X4_EXTEND_LOW_I16X8_U: obj::As = 20863

export const AI32X4_EXTEND_HIGH_I16X8_U: obj::As = 20864

export const AI32X4_SHL: obj::As = 20865

export const AI32X4_SHR_S: obj::As = 20866

export const AI32X4_SHR_U: obj::As = 20867

export const AI32X4_ADD: obj::As = 20868

export const A_RESERVED_FDAF01: obj::As = 20869

export const A_RESERVED_FDB001: obj::As = 20870

export const AI32X4_SUB: obj::As = 20871

export const A_RESERVED_FDB201: obj::As = 20872

export const A_RESERVED_FDB301: obj::As = 20873

export const A_RESERVED_FDB401: obj::As = 20874

export const AI32X4_MUL: obj::As = 20875

export const AI32X4_MIN_S: obj::As = 20876

export const AI32X4_MIN_U: obj::As = 20877

export const AI32X4_MAX_S: obj::As = 20878

export const AI32X4_MAX_U: obj::As = 20879

export const AI32X4_DOT_I16X8_S: obj::As = 20880

export const A_RESERVED_FDBB01: obj::As = 20881

export const AI32X4_EXTMUL_LOW_I16X8_S: obj::As = 20882

export const AI32X4_EXTMUL_HIGH_I16X8_S: obj::As = 20883

export const AI32X4_EXTMUL_LOW_I16X8_U: obj::As = 20884

export const AI32X4_EXTMUL_HIGH_I16X8_U: obj::As = 20885

export const AI64X2_ABS: obj::As = 20886

export const AI64X2_NEG: obj::As = 20887

export const A_RESERVED_FDC201: obj::As = 20888

export const AI64X2_ALL_TRUE: obj::As = 20889

export const AI64X2_BITMASK: obj::As = 20890

export const A_RESERVED_FDC501: obj::As = 20891

export const A_RESERVED_FDC601: obj::As = 20892

export const AI64X2_EXTEND_LOW_I32X4_S: obj::As = 20893

export const AI64X2_EXTEND_HIGH_I32X4_S: obj::As = 20894

export const AI64X2_EXTEND_LOW_I32X4_U: obj::As = 20895

export const AI64X2_EXTEND_HIGH_I32X4_U: obj::As = 20896

export const AI64X2_SHL: obj::As = 20897

export const AI64X2_SHR_S: obj::As = 20898

export const AI64X2_SHR_U: obj::As = 20899

export const AI64X2_ADD: obj::As = 20900

export const A_RESERVED_FDCF01: obj::As = 20901

export const A_RESERVED_FDD001: obj::As = 20902

export const AI64X2_SUB: obj::As = 20903

export const A_RESERVED_FDD201: obj::As = 20904

export const A_RESERVED_FDD301: obj::As = 20905

export const A_RESERVED_FDD401: obj::As = 20906

export const AI64X2_MUL: obj::As = 20907

export const AI64X2_EQ: obj::As = 20908

export const AI64X2_NE: obj::As = 20909

export const AI64X2_LT_S: obj::As = 20910

export const AI64X2_GT_S: obj::As = 20911

export const AI64X2_LE_S: obj::As = 20912

export const AI64X2_GE_S: obj::As = 20913

export const AI64X2_EXTMUL_LOW_I32X4_S: obj::As = 20914

export const AI64X2_EXTMUL_HIGH_I32X4_S: obj::As = 20915

export const AI64X2_EXTMUL_LOW_I32X4_U: obj::As = 20916

export const AI64X2_EXTMUL_HIGH_I32X4_U: obj::As = 20917

export const AF32X4_ABS: obj::As = 20918

export const AF32X4_NEG: obj::As = 20919

export const A_RESERVED_FDE201: obj::As = 20920

export const AF32X4_SQRT: obj::As = 20921

export const AF32X4_ADD: obj::As = 20922

export const AF32X4_SUB: obj::As = 20923

export const AF32X4_MUL: obj::As = 20924

export const AF32X4_DIV: obj::As = 20925

export const AF32X4_MIN: obj::As = 20926

export const AF32X4_MAX: obj::As = 20927

export const AF32X4_PMIN: obj::As = 20928

export const AF32X4_PMAX: obj::As = 20929

export const AF64X2_ABS: obj::As = 20930

export const AF64X2_NEG: obj::As = 20931

export const A_RESERVED_FDEE01: obj::As = 20932

export const AF64X2_SQRT: obj::As = 20933

export const AF64X2_ADD: obj::As = 20934

export const AF64X2_SUB: obj::As = 20935

export const AF64X2_MUL: obj::As = 20936

export const AF64X2_DIV: obj::As = 20937

export const AF64X2_MIN: obj::As = 20938

export const AF64X2_MAX: obj::As = 20939

export const AF64X2_PMIN: obj::As = 20940

export const AF64X2_PMAX: obj::As = 20941

export const AI32X4_TRUNC_SAT_F32X4_S: obj::As = 20942

export const AI32X4_TRUNC_SAT_F32X4_U: obj::As = 20943

export const AF32X4_CONVERT_I32X4_S: obj::As = 20944

export const AF32X4_CONVERT_I32X4_U: obj::As = 20945

export const AI32X4_TRUNC_SAT_F64X2_S_ZERO: obj::As = 20946

export const AI32X4_TRUNC_SAT_F64X2_U_ZERO: obj::As = 20947

export const AF64X2_CONVERT_LOW_I32X4_S: obj::As = 20948

export const AF64X2_CONVERT_LOW_I32X4_U: obj::As = 20949

// WASM Vector instructions 0xFD 0x80 and following but followed by a 0x02
// e.g. 0xFD 0x80 0x02, 0xFD 0x81 0x02, etc.
export const AI8X16_RELAXED_SWIZZLE: obj::As = 20950

export const AI32X4_RELAXED_TRUNC_F32X4_S: obj::As = 20951

export const AI32X4_RELAXED_TRUNC_F32X4_U: obj::As = 20952

export const AI32X4_RELAXED_TRUNC_F64X2_S: obj::As = 20953

export const AI32X4_RELAXED_TRUNC_F64X2_U: obj::As = 20954

export const AF32X4_RELAXED_MADD: obj::As = 20955

export const AF32X4_RELAXED_NMADD: obj::As = 20956

export const AF64X2_RELAXED_MADD: obj::As = 20957

export const AF64X2_RELAXED_NMADD: obj::As = 20958

export const AI8X16_RELAXED_LANESELECT: obj::As = 20959

export const AI16X8_RELAXED_LANESELECT: obj::As = 20960

export const AI32X4_RELAXED_LANESELECT: obj::As = 20961

export const AI64X2_RELAXED_LANESELECT: obj::As = 20962

export const AF32X4_RELAXED_MIN: obj::As = 20963

export const AF32X4_RELAXED_MAX: obj::As = 20964

export const AF64X2_RELAXED_MIN: obj::As = 20965

export const AF64X2_RELAXED_MAX: obj::As = 20966

export const AI16X8_RELAXED_Q15_MULR_S: obj::As = 20967

export const AI16X8_RELAXED_DOT_I8X16_I7X16_S: obj::As = 20968

export const AI32X4_RELAXED_DOT_I8X16_I7X16_ADD_S: obj::As = 20969

export const A_LAST: obj::As = 20970

export const ARESUMEPOINT: obj::As = 20971

// ACALLNORESUME is a call which is not followed by a resume point.
// It is allowed inside of WebAssembly blocks, whereas obj.ACALL is not.
// However, it is not allowed to switch tasks while inside of an ACALLNORESUME call.
export const ACALLNORESUME: obj::As = 20972

export const ARETUNWIND: obj::As = 20973

export const AMOVB: obj::As = 20974

export const AMOVH: obj::As = 20975

export const AMOVW: obj::As = 20976

export const AMOVD: obj::As = 20977

export const AWORD: obj::As = 20978

export const ALAST: obj::As = 20979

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
