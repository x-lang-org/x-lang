// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/arch/loong64/loong64asm/arg.go
module loong64asm

type InstArg = uint16

// 1-5
const ARG_FD: InstArg = 1

const ARG_FJ: InstArg = 2

const ARG_FK: InstArg = 3

const ARG_FA: InstArg = 4

const ARG_RD: InstArg = 5

// 6-10
const ARG_RJ: InstArg = 6

const ARG_RK: InstArg = 7

const ARG_OP_4_0: InstArg = 8

const ARG_FCSR_4_0: InstArg = 9

const ARG_FCSR_9_5: InstArg = 10

// 11-15
const ARG_CSR_23_10: InstArg = 11

const ARG_CD: InstArg = 12

const ARG_CJ: InstArg = 13

const ARG_CA: InstArg = 14

const ARG_SA2_16_15: InstArg = 15

// 16-20
const ARG_SA3_17_15: InstArg = 16

const ARG_CODE_4_0: InstArg = 17

const ARG_CODE_14_0: InstArg = 18

const ARG_UI5_14_10: InstArg = 19

const ARG_UI6_15_10: InstArg = 20

// 21-25
const ARG_UI12_21_10: InstArg = 21

const ARG_LSBW: InstArg = 22

const ARG_MSBW: InstArg = 23

const ARG_LSBD: InstArg = 24

const ARG_MSBD: InstArg = 25

// 26-30
const ARG_HINT_4_0: InstArg = 26

const ARG_HINT_14_0: InstArg = 27

const ARG_LEVEL_14_0: InstArg = 28

const ARG_LEVEL_17_10: InstArg = 29

const ARG_SEQ_17_10: InstArg = 30

// 31-35
const ARG_SI12_21_10: InstArg = 31

const ARG_SI14_23_10: InstArg = 32

const ARG_SI16_25_10: InstArg = 33

const ARG_SI20_24_5: InstArg = 34

const ARG_OFFSET_20_0: InstArg = 35

// 36~
const ARG_OFFSET_25_0: InstArg = 36

const ARG_OFFSET_15_0: InstArg = 37
