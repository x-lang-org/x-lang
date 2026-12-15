// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/internal/obj/loong64/instOp.x
module loong64

import cmd.internal.obj

let oprrrr: {obj::As: uint32} = {
    AFMADDF: 0x81 << 20,
    AFMADDD: 0x82 << 20,
    AFMSUBF: 0x85 << 20,
    AFMSUBD: 0x86 << 20,
    AFNMADDF: 0x89 << 20,
    AFNMADDD: 0x8a << 20,
    AFNMSUBF: 0x8d << 20,
    AFNMSUBD: 0x8e << 20,
    AVSHUFB: 0x0d5 << 20,
    AXVSHUFB: 0x0d6 << 20,
}

let oprrr: {obj::As: uint32} = {
    AADD: 0x20 << 15,
    AADDW: 0x20 << 15,
    AADDV: 0x21 << 15,
    AADDVU: 0x21 << 15,
    ASUB: 0x22 << 15,
    ASUBW: 0x22 << 15,
    ANEGW: 0x22 << 15,
    ASUBV: 0x23 << 15,
    ASUBVU: 0x23 << 15,
    ANEGV: 0x23 << 15,
    ASGT: 0x24 << 15,
    ASGTU: 0x25 << 15,
    AMASKEQZ: 0x26 << 15,
    AMASKNEZ: 0x27 << 15,
    ASCQ: 0x070AE << 15,
    ANOR: 0x28 << 15,
    AAND: 0x29 << 15,
    AOR: 0x2a << 15,
    AXOR: 0x2b << 15,
    AORN: 0x2c << 15,
    AANDN: 0x2d << 15,
    ASLL: 0x2e << 15,
    ASRL: 0x2f << 15,
    ASRA: 0x30 << 15,
    ASLLV: 0x31 << 15,
    ASRLV: 0x32 << 15,
    ASRAV: 0x33 << 15,
    AROTR: 0x36 << 15,
    AROTRV: 0x37 << 15,
    AMUL: 0x38 << 15,
    AMULW: 0x38 << 15,
    AMULH: 0x39 << 15,
    AMULHU: 0x3a << 15,
    AMULV: 0x3b << 15,
    AMULVU: 0x3b << 15,
    AMULHV: 0x3c << 15,
    AMULHVU: 0x3d << 15,
    AMULWVW: 0x3e << 15,
    AMULWVWU: 0x3f << 15,
    ADIV: 0x40 << 15,
    ADIVW: 0x40 << 15,
    AREM: 0x41 << 15,
    AREMW: 0x41 << 15,
    ADIVU: 0x42 << 15,
    ADIVWU: 0x42 << 15,
    AREMU: 0x43 << 15,
    AREMWU: 0x43 << 15,
    ADIVV: 0x44 << 15,
    AREMV: 0x45 << 15,
    ADIVVU: 0x46 << 15,
    AREMVU: 0x47 << 15,
    ACRCWBW: 0x48 << 15,
    ACRCWHW: 0x49 << 15,
    ACRCWWW: 0x4a << 15,
    ACRCWVW: 0x4b << 15,
    ACRCCWBW: 0x4c << 15,
    ACRCCWHW: 0x4d << 15,
    ACRCCWWW: 0x4e << 15,
    ACRCCWVW: 0x4f << 15,
    AJMP: 0x13 << 26,
    AJAL: (0x13 << 26) | (1 << 0),
    AMULF: 0x209 << 15,
    AMULD: 0x20a << 15,
    ADIVF: 0x20d << 15,
    ADIVD: 0x20e << 15,
    ASUBF: 0x205 << 15,
    ASUBD: 0x206 << 15,
    AADDF: 0x201 << 15,
    AADDD: 0x202 << 15,
    ACMPEQF: (0x0c1 << 20) | (0x4 << 15),
    ACMPEQD: (0x0c2 << 20) | (0x4 << 15),
    ACMPGED: (0x0c2 << 20) | (0x7 << 15),
    ACMPGEF: (0x0c1 << 20) | (0x7 << 15),
    ACMPGTD: (0x0c2 << 20) | (0x3 << 15),
    ACMPGTF: (0x0c1 << 20) | (0x3 << 15),
    AFMINF: 0x215 << 15,
    AFMIND: 0x216 << 15,
    AFMAXF: 0x211 << 15,
    AFMAXD: 0x212 << 15,
    AFMAXAF: 0x219 << 15,
    AFMAXAD: 0x21a << 15,
    AFMINAF: 0x21d << 15,
    AFMINAD: 0x21e << 15,
    AFSCALEBF: 0x221 << 15,
    AFSCALEBD: 0x222 << 15,
    AFCOPYSGF: 0x225 << 15,
    AFCOPYSGD: 0x226 << 15,
    -AMOVB: 0x07000 << 15,
    -AMOVH: 0x07008 << 15,
    -AMOVW: 0x07010 << 15,
    -AMOVV: 0x07018 << 15,
    -AMOVBU: 0x07040 << 15,
    -AMOVHU: 0x07048 << 15,
    -AMOVWU: 0x07050 << 15,
    AMOVB: 0x07020 << 15,
    AMOVH: 0x07028 << 15,
    AMOVW: 0x07030 << 15,
    AMOVV: 0x07038 << 15,
    -AMOVF: 0x07060 << 15,
    -AMOVD: 0x07068 << 15,
    AMOVF: 0x07070 << 15,
    AMOVD: 0x07078 << 15,
    -AVMOVQ: 0x07080 << 15,
    -AXVMOVQ: 0x07090 << 15,
    AVMOVQ: 0x07088 << 15,
    AXVMOVQ: 0x07098 << 15,
    AVSEQB: 0x0e000 << 15,
    AXVSEQB: 0x0e800 << 15,
    AVSEQH: 0x0e001 << 15,
    AXVSEQH: 0x0e801 << 15,
    AVSEQW: 0x0e002 << 15,
    AXVSEQW: 0x0e802 << 15,
    AVSEQV: 0x0e003 << 15,
    AXVSEQV: 0x0e803 << 15,
    AVSLTB: 0x0e00c << 15,
    AVSLTH: 0x0e00d << 15,
    AVSLTW: 0x0e00e << 15,
    AVSLTV: 0x0e00f << 15,
    AVSLTBU: 0x0e010 << 15,
    AVSLTHU: 0x0e011 << 15,
    AVSLTWU: 0x0e012 << 15,
    AVSLTVU: 0x0e013 << 15,
    AXVSLTB: 0x0e80c << 15,
    AXVSLTH: 0x0e80d << 15,
    AXVSLTW: 0x0e80e << 15,
    AXVSLTV: 0x0e80f << 15,
    AXVSLTBU: 0x0e810 << 15,
    AXVSLTHU: 0x0e811 << 15,
    AXVSLTWU: 0x0e812 << 15,
    AXVSLTVU: 0x0e813 << 15,
    AVANDV: 0x0e24c << 15,
    AVORV: 0x0e24d << 15,
    AVXORV: 0x0e24e << 15,
    AVNORV: 0x0e24f << 15,
    AVANDNV: 0x0e250 << 15,
    AVORNV: 0x0e251 << 15,
    AXVANDV: 0x0ea4c << 15,
    AXVORV: 0x0ea4d << 15,
    AXVXORV: 0x0ea4e << 15,
    AXVNORV: 0x0ea4f << 15,
    AXVANDNV: 0x0ea50 << 15,
    AXVORNV: 0x0ea51 << 15,
    AVDIVB: 0xe1c0 << 15,
    AVDIVH: 0xe1c1 << 15,
    AVDIVW: 0xe1c2 << 15,
    AVDIVV: 0xe1c3 << 15,
    AVMODB: 0xe1c4 << 15,
    AVMODH: 0xe1c5 << 15,
    AVMODW: 0xe1c6 << 15,
    AVMODV: 0xe1c7 << 15,
    AVDIVBU: 0xe1c8 << 15,
    AVDIVHU: 0xe1c9 << 15,
    AVDIVWU: 0xe1ca << 15,
    AVDIVVU: 0xe1cb << 15,
    AVMODBU: 0xe1cc << 15,
    AVMODHU: 0xe1cd << 15,
    AVMODWU: 0xe1ce << 15,
    AVMODVU: 0xe1cf << 15,
    AXVDIVB: 0xe9c0 << 15,
    AXVDIVH: 0xe9c1 << 15,
    AXVDIVW: 0xe9c2 << 15,
    AXVDIVV: 0xe9c3 << 15,
    AXVMODB: 0xe9c4 << 15,
    AXVMODH: 0xe9c5 << 15,
    AXVMODW: 0xe9c6 << 15,
    AXVMODV: 0xe9c7 << 15,
    AXVDIVBU: 0xe9c8 << 15,
    AXVDIVHU: 0xe9c9 << 15,
    AXVDIVWU: 0xe9ca << 15,
    AXVDIVVU: 0xe9cb << 15,
    AXVMODBU: 0xe9cc << 15,
    AXVMODHU: 0xe9cd << 15,
    AXVMODWU: 0xe9ce << 15,
    AXVMODVU: 0xe9cf << 15,
    AVMULWEVHB: 0xe120 << 15,
    AVMULWEVWH: 0xe121 << 15,
    AVMULWEVVW: 0xe122 << 15,
    AVMULWEVQV: 0xe123 << 15,
    AVMULWODHB: 0xe124 << 15,
    AVMULWODWH: 0xe125 << 15,
    AVMULWODVW: 0xe126 << 15,
    AVMULWODQV: 0xe127 << 15,
    AVMULWEVHBU: 0xe130 << 15,
    AVMULWEVWHU: 0xe131 << 15,
    AVMULWEVVWU: 0xe132 << 15,
    AVMULWEVQVU: 0xe133 << 15,
    AVMULWODHBU: 0xe134 << 15,
    AVMULWODWHU: 0xe135 << 15,
    AVMULWODVWU: 0xe136 << 15,
    AVMULWODQVU: 0xe137 << 15,
    AVMULWEVHBUB: 0xe140 << 15,
    AVMULWEVWHUH: 0xe141 << 15,
    AVMULWEVVWUW: 0xe142 << 15,
    AVMULWEVQVUV: 0xe143 << 15,
    AVMULWODHBUB: 0xe144 << 15,
    AVMULWODWHUH: 0xe145 << 15,
    AVMULWODVWUW: 0xe146 << 15,
    AVMULWODQVUV: 0xe147 << 15,
    AXVMULWEVHB: 0xe920 << 15,
    AXVMULWEVWH: 0xe921 << 15,
    AXVMULWEVVW: 0xe922 << 15,
    AXVMULWEVQV: 0xe923 << 15,
    AXVMULWODHB: 0xe924 << 15,
    AXVMULWODWH: 0xe925 << 15,
    AXVMULWODVW: 0xe926 << 15,
    AXVMULWODQV: 0xe927 << 15,
    AXVMULWEVHBU: 0xe930 << 15,
    AXVMULWEVWHU: 0xe931 << 15,
    AXVMULWEVVWU: 0xe932 << 15,
    AXVMULWEVQVU: 0xe933 << 15,
    AXVMULWODHBU: 0xe934 << 15,
    AXVMULWODWHU: 0xe935 << 15,
    AXVMULWODVWU: 0xe936 << 15,
    AXVMULWODQVU: 0xe937 << 15,
    AXVMULWEVHBUB: 0xe940 << 15,
    AXVMULWEVWHUH: 0xe941 << 15,
    AXVMULWEVVWUW: 0xe942 << 15,
    AXVMULWEVQVUV: 0xe943 << 15,
    AXVMULWODHBUB: 0xe944 << 15,
    AXVMULWODWHUH: 0xe945 << 15,
    AXVMULWODVWUW: 0xe946 << 15,
    AXVMULWODQVUV: 0xe947 << 15,
    AVADDWEVHB: 0x0e03c << 15,
    AVADDWEVWH: 0x0e03d << 15,
    AVADDWEVVW: 0x0e03e << 15,
    AVADDWEVQV: 0x0e03f << 15,
    AVSUBWEVHB: 0x0e040 << 15,
    AVSUBWEVWH: 0x0e041 << 15,
    AVSUBWEVVW: 0x0e042 << 15,
    AVSUBWEVQV: 0x0e043 << 15,
    AVADDWODHB: 0x0e044 << 15,
    AVADDWODWH: 0x0e045 << 15,
    AVADDWODVW: 0x0e046 << 15,
    AVADDWODQV: 0x0e047 << 15,
    AVSUBWODHB: 0x0e048 << 15,
    AVSUBWODWH: 0x0e049 << 15,
    AVSUBWODVW: 0x0e04a << 15,
    AVSUBWODQV: 0x0e04b << 15,
    AXVADDWEVHB: 0x0e83c << 15,
    AXVADDWEVWH: 0x0e83d << 15,
    AXVADDWEVVW: 0x0e83e << 15,
    AXVADDWEVQV: 0x0e83f << 15,
    AXVSUBWEVHB: 0x0e840 << 15,
    AXVSUBWEVWH: 0x0e841 << 15,
    AXVSUBWEVVW: 0x0e842 << 15,
    AXVSUBWEVQV: 0x0e843 << 15,
    AXVADDWODHB: 0x0e844 << 15,
    AXVADDWODWH: 0x0e845 << 15,
    AXVADDWODVW: 0x0e846 << 15,
    AXVADDWODQV: 0x0e847 << 15,
    AXVSUBWODHB: 0x0e848 << 15,
    AXVSUBWODWH: 0x0e849 << 15,
    AXVSUBWODVW: 0x0e84a << 15,
    AXVSUBWODQV: 0x0e84b << 15,
    AVADDWEVHBU: 0x0e05c << 15,
    AVADDWEVWHU: 0x0e05d << 15,
    AVADDWEVVWU: 0x0e05e << 15,
    AVADDWEVQVU: 0x0e05f << 15,
    AVSUBWEVHBU: 0x0e060 << 15,
    AVSUBWEVWHU: 0x0e061 << 15,
    AVSUBWEVVWU: 0x0e062 << 15,
    AVSUBWEVQVU: 0x0e063 << 15,
    AVADDWODHBU: 0x0e064 << 15,
    AVADDWODWHU: 0x0e065 << 15,
    AVADDWODVWU: 0x0e066 << 15,
    AVADDWODQVU: 0x0e067 << 15,
    AVSUBWODHBU: 0x0e068 << 15,
    AVSUBWODWHU: 0x0e069 << 15,
    AVSUBWODVWU: 0x0e06a << 15,
    AVSUBWODQVU: 0x0e06b << 15,
    AXVADDWEVHBU: 0x0e85c << 15,
    AXVADDWEVWHU: 0x0e85d << 15,
    AXVADDWEVVWU: 0x0e85e << 15,
    AXVADDWEVQVU: 0x0e85f << 15,
    AXVSUBWEVHBU: 0x0e860 << 15,
    AXVSUBWEVWHU: 0x0e861 << 15,
    AXVSUBWEVVWU: 0x0e862 << 15,
    AXVSUBWEVQVU: 0x0e863 << 15,
    AXVADDWODHBU: 0x0e864 << 15,
    AXVADDWODWHU: 0x0e865 << 15,
    AXVADDWODVWU: 0x0e866 << 15,
    AXVADDWODQVU: 0x0e867 << 15,
    AXVSUBWODHBU: 0x0e868 << 15,
    AXVSUBWODWHU: 0x0e869 << 15,
    AXVSUBWODVWU: 0x0e86a << 15,
    AXVSUBWODQVU: 0x0e86b << 15,
    AVMADDB: 0x0e150 << 15,
    AVMADDH: 0x0e151 << 15,
    AVMADDW: 0x0e152 << 15,
    AVMADDV: 0x0e153 << 15,
    AVMSUBB: 0x0e154 << 15,
    AVMSUBH: 0x0e155 << 15,
    AVMSUBW: 0x0e156 << 15,
    AVMSUBV: 0x0e157 << 15,
    AXVMADDB: 0x0e950 << 15,
    AXVMADDH: 0x0e951 << 15,
    AXVMADDW: 0x0e952 << 15,
    AXVMADDV: 0x0e953 << 15,
    AXVMSUBB: 0x0e954 << 15,
    AXVMSUBH: 0x0e955 << 15,
    AXVMSUBW: 0x0e956 << 15,
    AXVMSUBV: 0x0e957 << 15,
    AVMADDWEVHB: 0x0e158 << 15,
    AVMADDWEVWH: 0x0e159 << 15,
    AVMADDWEVVW: 0x0e15a << 15,
    AVMADDWEVQV: 0x0e15b << 15,
    AVMADDWODHB: 0x0e15c << 15,
    AVMADDWODWH: 0x0e15d << 15,
    AVMADDWODVW: 0x0e15e << 15,
    AVMADDWODQV: 0x0e15f << 15,
    AVMADDWEVHBU: 0x0e168 << 15,
    AVMADDWEVWHU: 0x0e169 << 15,
    AVMADDWEVVWU: 0x0e16a << 15,
    AVMADDWEVQVU: 0x0e16b << 15,
    AVMADDWODHBU: 0x0e16c << 15,
    AVMADDWODWHU: 0x0e16d << 15,
    AVMADDWODVWU: 0x0e16e << 15,
    AVMADDWODQVU: 0x0e16f << 15,
    AVMADDWEVHBUB: 0x0e178 << 15,
    AVMADDWEVWHUH: 0x0e179 << 15,
    AVMADDWEVVWUW: 0x0e17a << 15,
    AVMADDWEVQVUV: 0x0e17b << 15,
    AVMADDWODHBUB: 0x0e17c << 15,
    AVMADDWODWHUH: 0x0e17d << 15,
    AVMADDWODVWUW: 0x0e17e << 15,
    AVMADDWODQVUV: 0x0e17f << 15,
    AXVMADDWEVHB: 0x0e958 << 15,
    AXVMADDWEVWH: 0x0e959 << 15,
    AXVMADDWEVVW: 0x0e95a << 15,
    AXVMADDWEVQV: 0x0e95b << 15,
    AXVMADDWODHB: 0x0e95c << 15,
    AXVMADDWODWH: 0x0e95d << 15,
    AXVMADDWODVW: 0x0e95e << 15,
    AXVMADDWODQV: 0x0e95f << 15,
    AXVMADDWEVHBU: 0x0e968 << 15,
    AXVMADDWEVWHU: 0x0e969 << 15,
    AXVMADDWEVVWU: 0x0e96a << 15,
    AXVMADDWEVQVU: 0x0e96b << 15,
    AXVMADDWODHBU: 0x0e96c << 15,
    AXVMADDWODWHU: 0x0e96d << 15,
    AXVMADDWODVWU: 0x0e96e << 15,
    AXVMADDWODQVU: 0x0e96f << 15,
    AXVMADDWEVHBUB: 0x0e978 << 15,
    AXVMADDWEVWHUH: 0x0e979 << 15,
    AXVMADDWEVVWUW: 0x0e97a << 15,
    AXVMADDWEVQVUV: 0x0e97b << 15,
    AXVMADDWODHBUB: 0x0e97c << 15,
    AXVMADDWODWHUH: 0x0e97d << 15,
    AXVMADDWODVWUW: 0x0e97e << 15,
    AXVMADDWODQVUV: 0x0e97f << 15,
    AVSLLB: 0xe1d0 << 15,
    AVSLLH: 0xe1d1 << 15,
    AVSLLW: 0xe1d2 << 15,
    AVSLLV: 0xe1d3 << 15,
    AVSRLB: 0xe1d4 << 15,
    AVSRLH: 0xe1d5 << 15,
    AVSRLW: 0xe1d6 << 15,
    AVSRLV: 0xe1d7 << 15,
    AVSRAB: 0xe1d8 << 15,
    AVSRAH: 0xe1d9 << 15,
    AVSRAW: 0xe1da << 15,
    AVSRAV: 0xe1db << 15,
    AVROTRB: 0xe1dc << 15,
    AVROTRH: 0xe1dd << 15,
    AVROTRW: 0xe1de << 15,
    AVROTRV: 0xe1df << 15,
    AXVSLLB: 0xe9d0 << 15,
    AXVSLLH: 0xe9d1 << 15,
    AXVSLLW: 0xe9d2 << 15,
    AXVSLLV: 0xe9d3 << 15,
    AXVSRLB: 0xe9d4 << 15,
    AXVSRLH: 0xe9d5 << 15,
    AXVSRLW: 0xe9d6 << 15,
    AXVSRLV: 0xe9d7 << 15,
    AXVSRAB: 0xe9d8 << 15,
    AXVSRAH: 0xe9d9 << 15,
    AXVSRAW: 0xe9da << 15,
    AXVSRAV: 0xe9db << 15,
    AXVROTRB: 0xe9dc << 15,
    AXVROTRH: 0xe9dd << 15,
    AXVROTRW: 0xe9de << 15,
    AXVROTRV: 0xe9df << 15,
    AVADDB: 0xe014 << 15,
    AVADDH: 0xe015 << 15,
    AVADDW: 0xe016 << 15,
    AVADDV: 0xe017 << 15,
    AVADDQ: 0xe25a << 15,
    AVSUBB: 0xe018 << 15,
    AVSUBH: 0xe019 << 15,
    AVSUBW: 0xe01a << 15,
    AVSUBV: 0xe01b << 15,
    AVSUBQ: 0xe25b << 15,
    AXVADDB: 0xe814 << 15,
    AXVADDH: 0xe815 << 15,
    AXVADDW: 0xe816 << 15,
    AXVADDV: 0xe817 << 15,
    AXVADDQ: 0xea5a << 15,
    AXVSUBB: 0xe818 << 15,
    AXVSUBH: 0xe819 << 15,
    AXVSUBW: 0xe81a << 15,
    AXVSUBV: 0xe81b << 15,
    AXVSUBQ: 0xea5b << 15,
    AVSADDB: 0x0e08c << 15,
    AVSADDH: 0x0e08d << 15,
    AVSADDW: 0x0e08e << 15,
    AVSADDV: 0x0e08f << 15,
    AVSSUBB: 0x0e090 << 15,
    AVSSUBH: 0x0e091 << 15,
    AVSSUBW: 0x0e092 << 15,
    AVSSUBV: 0x0e093 << 15,
    AVSADDBU: 0x0e094 << 15,
    AVSADDHU: 0x0e095 << 15,
    AVSADDWU: 0x0e096 << 15,
    AVSADDVU: 0x0e097 << 15,
    AVSSUBBU: 0x0e098 << 15,
    AVSSUBHU: 0x0e099 << 15,
    AVSSUBWU: 0x0e09a << 15,
    AVSSUBVU: 0x0e09b << 15,
    AXVSADDB: 0x0e88c << 15,
    AXVSADDH: 0x0e88d << 15,
    AXVSADDW: 0x0e88e << 15,
    AXVSADDV: 0x0e88f << 15,
    AXVSSUBB: 0x0e890 << 15,
    AXVSSUBH: 0x0e891 << 15,
    AXVSSUBW: 0x0e892 << 15,
    AXVSSUBV: 0x0e893 << 15,
    AXVSADDBU: 0x0e894 << 15,
    AXVSADDHU: 0x0e895 << 15,
    AXVSADDWU: 0x0e896 << 15,
    AXVSADDVU: 0x0e897 << 15,
    AXVSSUBBU: 0x0e898 << 15,
    AXVSSUBHU: 0x0e899 << 15,
    AXVSSUBWU: 0x0e89a << 15,
    AXVSSUBVU: 0x0e89b << 15,
    AVILVLB: 0xe234 << 15,
    AVILVLH: 0xe235 << 15,
    AVILVLW: 0xe236 << 15,
    AVILVLV: 0xe237 << 15,
    AVILVHB: 0xe238 << 15,
    AVILVHH: 0xe239 << 15,
    AVILVHW: 0xe23a << 15,
    AVILVHV: 0xe23b << 15,
    AXVILVLB: 0xea34 << 15,
    AXVILVLH: 0xea35 << 15,
    AXVILVLW: 0xea36 << 15,
    AXVILVLV: 0xea37 << 15,
    AXVILVHB: 0xea38 << 15,
    AXVILVHH: 0xea39 << 15,
    AXVILVHW: 0xea3a << 15,
    AXVILVHV: 0xea3b << 15,
    AVMULB: 0xe108 << 15,
    AVMULH: 0xe109 << 15,
    AVMULW: 0xe10a << 15,
    AVMULV: 0xe10b << 15,
    AVMUHB: 0xe10c << 15,
    AVMUHH: 0xe10d << 15,
    AVMUHW: 0xe10e << 15,
    AVMUHV: 0xe10f << 15,
    AVMUHBU: 0xe110 << 15,
    AVMUHHU: 0xe111 << 15,
    AVMUHWU: 0xe112 << 15,
    AVMUHVU: 0xe113 << 15,
    AXVMULB: 0xe908 << 15,
    AXVMULH: 0xe909 << 15,
    AXVMULW: 0xe90a << 15,
    AXVMULV: 0xe90b << 15,
    AXVMUHB: 0xe90c << 15,
    AXVMUHH: 0xe90d << 15,
    AXVMUHW: 0xe90e << 15,
    AXVMUHV: 0xe90f << 15,
    AXVMUHBU: 0xe910 << 15,
    AXVMUHHU: 0xe911 << 15,
    AXVMUHWU: 0xe912 << 15,
    AXVMUHVU: 0xe913 << 15,
    AVADDF: 0xe261 << 15,
    AVADDD: 0xe262 << 15,
    AVSUBF: 0xe265 << 15,
    AVSUBD: 0xe266 << 15,
    AVMULF: 0xe271 << 15,
    AVMULD: 0xe272 << 15,
    AVDIVF: 0xe275 << 15,
    AVDIVD: 0xe276 << 15,
    AXVADDF: 0xea61 << 15,
    AXVADDD: 0xea62 << 15,
    AXVSUBF: 0xea65 << 15,
    AXVSUBD: 0xea66 << 15,
    AXVMULF: 0xea71 << 15,
    AXVMULD: 0xea72 << 15,
    AXVDIVF: 0xea75 << 15,
    AXVDIVD: 0xea76 << 15,
    AVBITCLRB: 0xe218 << 15,
    AVBITCLRH: 0xe219 << 15,
    AVBITCLRW: 0xe21a << 15,
    AVBITCLRV: 0xe21b << 15,
    AVBITSETB: 0xe21c << 15,
    AVBITSETH: 0xe21d << 15,
    AVBITSETW: 0xe21e << 15,
    AVBITSETV: 0xe21f << 15,
    AVBITREVB: 0xe220 << 15,
    AVBITREVH: 0xe221 << 15,
    AVBITREVW: 0xe222 << 15,
    AVBITREVV: 0xe223 << 15,
    AXVBITCLRB: 0xea18 << 15,
    AXVBITCLRH: 0xea19 << 15,
    AXVBITCLRW: 0xea1a << 15,
    AXVBITCLRV: 0xea1b << 15,
    AXVBITSETB: 0xea1c << 15,
    AXVBITSETH: 0xea1d << 15,
    AXVBITSETW: 0xea1e << 15,
    AXVBITSETV: 0xea1f << 15,
    AXVBITREVB: 0xea20 << 15,
    AXVBITREVH: 0xea21 << 15,
    AXVBITREVW: 0xea22 << 15,
    AXVBITREVV: 0xea23 << 15,
    AVSHUFH: 0x0e2f5 << 15,
    AVSHUFW: 0x0e2f6 << 15,
    AVSHUFV: 0x0e2f7 << 15,
    AXVSHUFH: 0x0eaf5 << 15,
    AXVSHUFW: 0x0eaf6 << 15,
    AXVSHUFV: 0x0eaf7 << 15,
}

let oprr: {obj::As: uint32} = {
    ACLOW: 0x4 << 10,
    ACLZW: 0x5 << 10,
    ACTOW: 0x6 << 10,
    ACTZW: 0x7 << 10,
    ACLOV: 0x8 << 10,
    ACLZV: 0x9 << 10,
    ACTOV: 0xa << 10,
    ACTZV: 0xb << 10,
    AREVB2_H: 0xc << 10,
    AREVB4_H: 0xd << 10,
    AREVB2_W: 0xe << 10,
    AREVBV: 0xf << 10,
    AREVH2_W: 0x10 << 10,
    AREVHV: 0x11 << 10,
    ABITREV4_B: 0x12 << 10,
    ABITREV8_B: 0x13 << 10,
    ABITREVW: 0x14 << 10,
    ABITREVV: 0x15 << 10,
    AEXTWH: 0x16 << 10,
    AEXTWB: 0x17 << 10,
    ACPUCFG: 0x1b << 10,
    ARDTIMELW: 0x18 << 10,
    ARDTIMEHW: 0x19 << 10,
    ARDTIMED: 0x1a << 10,
    ALLACQW: 0x0E15E0 << 10,
    ASCRELW: 0x0E15E1 << 10,
    ALLACQV: 0x0E15E2 << 10,
    ASCRELV: 0x0E15E3 << 10,
    ATRUNCFV: 0x46a9 << 10,
    ATRUNCDV: 0x46aa << 10,
    ATRUNCFW: 0x46a1 << 10,
    ATRUNCDW: 0x46a2 << 10,
    AMOVWF: 0x4744 << 10,
    AFFINTFW: 0x4744 << 10,
    AMOVVF: 0x4746 << 10,
    AFFINTFV: 0x4746 << 10,
    AMOVWD: 0x4748 << 10,
    AFFINTDW: 0x4748 << 10,
    AMOVVD: 0x474a << 10,
    AFFINTDV: 0x474a << 10,
    AMOVFW: 0x46c1 << 10,
    AFTINTWF: 0x46c1 << 10,
    AMOVDW: 0x46c2 << 10,
    AFTINTWD: 0x46c2 << 10,
    AMOVFV: 0x46c9 << 10,
    AFTINTVF: 0x46c9 << 10,
    AMOVDV: 0x46ca << 10,
    AFTINTVD: 0x46ca << 10,
    AFRINTF: 0x4791 << 10,
    AFRINTD: 0x4792 << 10,
    AMOVDF: 0x4646 << 10,
    AMOVFD: 0x4649 << 10,
    AABSF: 0x4501 << 10,
    AABSD: 0x4502 << 10,
    AMOVF: 0x4525 << 10,
    AMOVD: 0x4526 << 10,
    ANEGF: 0x4505 << 10,
    ANEGD: 0x4506 << 10,
    ASQRTF: 0x4511 << 10,
    ASQRTD: 0x4512 << 10,
    AFLOGBF: 0x4509 << 10,
    AFLOGBD: 0x450a << 10,
    AFCLASSF: 0x450d << 10,
    AFCLASSD: 0x450e << 10,
    AFTINTRMWF: 0x4681 << 10,
    AFTINTRMWD: 0x4682 << 10,
    AFTINTRMVF: 0x4689 << 10,
    AFTINTRMVD: 0x468a << 10,
    AFTINTRPWF: 0x4691 << 10,
    AFTINTRPWD: 0x4692 << 10,
    AFTINTRPVF: 0x4699 << 10,
    AFTINTRPVD: 0x469a << 10,
    AFTINTRZWF: 0x46a1 << 10,
    AFTINTRZWD: 0x46a2 << 10,
    AFTINTRZVF: 0x46a9 << 10,
    AFTINTRZVD: 0x46aa << 10,
    AFTINTRNEWF: 0x46b1 << 10,
    AFTINTRNEWD: 0x46b2 << 10,
    AFTINTRNEVF: 0x46b9 << 10,
    AFTINTRNEVD: 0x46ba << 10,
    AVPCNTB: 0x1ca708 << 10,
    AVPCNTH: 0x1ca709 << 10,
    AVPCNTW: 0x1ca70a << 10,
    AVPCNTV: 0x1ca70b << 10,
    AXVPCNTB: 0x1da708 << 10,
    AXVPCNTH: 0x1da709 << 10,
    AXVPCNTW: 0x1da70a << 10,
    AXVPCNTV: 0x1da70b << 10,
    AVFSQRTF: 0x1ca739 << 10,
    AVFSQRTD: 0x1ca73a << 10,
    AVFRECIPF: 0x1ca73d << 10,
    AVFRECIPD: 0x1ca73e << 10,
    AVFRSQRTF: 0x1ca741 << 10,
    AVFRSQRTD: 0x1ca742 << 10,
    AXVFSQRTF: 0x1da739 << 10,
    AXVFSQRTD: 0x1da73a << 10,
    AXVFRECIPF: 0x1da73d << 10,
    AXVFRECIPD: 0x1da73e << 10,
    AXVFRSQRTF: 0x1da741 << 10,
    AXVFRSQRTD: 0x1da742 << 10,
    AVNEGB: 0x1ca70c << 10,
    AVNEGH: 0x1ca70d << 10,
    AVNEGW: 0x1ca70e << 10,
    AVNEGV: 0x1ca70f << 10,
    AXVNEGB: 0x1da70c << 10,
    AXVNEGH: 0x1da70d << 10,
    AXVNEGW: 0x1da70e << 10,
    AXVNEGV: 0x1da70f << 10,
    AVFRINTRNEF: 0x1ca75d << 10,
    AVFRINTRNED: 0x1ca75e << 10,
    AVFRINTRZF: 0x1ca759 << 10,
    AVFRINTRZD: 0x1ca75a << 10,
    AVFRINTRPF: 0x1ca755 << 10,
    AVFRINTRPD: 0x1ca756 << 10,
    AVFRINTRMF: 0x1ca751 << 10,
    AVFRINTRMD: 0x1ca752 << 10,
    AVFRINTF: 0x1ca74d << 10,
    AVFRINTD: 0x1ca74e << 10,
    AXVFRINTRNEF: 0x1da75d << 10,
    AXVFRINTRNED: 0x1da75e << 10,
    AXVFRINTRZF: 0x1da759 << 10,
    AXVFRINTRZD: 0x1da75a << 10,
    AXVFRINTRPF: 0x1da755 << 10,
    AXVFRINTRPD: 0x1da756 << 10,
    AXVFRINTRMF: 0x1da751 << 10,
    AXVFRINTRMD: 0x1da752 << 10,
    AXVFRINTF: 0x1da74d << 10,
    AXVFRINTD: 0x1da74e << 10,
    AVFCLASSF: 0x1ca735 << 10,
    AVFCLASSD: 0x1ca736 << 10,
    AXVFCLASSF: 0x1da735 << 10,
    AXVFCLASSD: 0x1da736 << 10,
    AVSETEQV: (0x1ca726 << 10) | (0x0 << 3),
    AVSETNEV: (0x1ca727 << 10) | (0x0 << 3),
    AVSETANYEQB: (0x1ca728 << 10) | (0x0 << 3),
    AVSETANYEQH: (0x1ca729 << 10) | (0x0 << 3),
    AVSETANYEQW: (0x1ca72a << 10) | (0x0 << 3),
    AVSETANYEQV: (0x1ca72b << 10) | (0x0 << 3),
    AVSETALLNEB: (0x1ca72c << 10) | (0x0 << 3),
    AVSETALLNEH: (0x1ca72d << 10) | (0x0 << 3),
    AVSETALLNEW: (0x1ca72e << 10) | (0x0 << 3),
    AVSETALLNEV: (0x1ca72f << 10) | (0x0 << 3),
    AXVSETEQV: (0x1da726 << 10) | (0x0 << 3),
    AXVSETNEV: (0x1da727 << 10) | (0x0 << 3),
    AXVSETANYEQB: (0x1da728 << 10) | (0x0 << 3),
    AXVSETANYEQH: (0x1da729 << 10) | (0x0 << 3),
    AXVSETANYEQW: (0x1da72a << 10) | (0x0 << 3),
    AXVSETANYEQV: (0x1da72b << 10) | (0x0 << 3),
    AXVSETALLNEB: (0x1da72c << 10) | (0x0 << 3),
    AXVSETALLNEH: (0x1da72d << 10) | (0x0 << 3),
    AXVSETALLNEW: (0x1da72e << 10) | (0x0 << 3),
    AXVSETALLNEV: (0x1da72f << 10) | (0x0 << 3),
}

let opi: {obj::As: uint32} = { ASYSCALL: 0x56 << 15, ABREAK: 0x54 << 15, ADBAR: 0x70e4 << 15 }

let opir: {obj::As: uint32} = { ALU12_IW: 0x0a << 25, ALU32_ID: 0x0b << 25, APCALAU12_I: 0x0d << 25, APCADDU12_I: 0x0e << 25 }

let opirr: {obj::As: uint32} = {
    ASGT: 0x008 << 22,
    ASGTU: 0x009 << 22,
    AADD: 0x00a << 22,
    AADDW: 0x00a << 22,
    AADDV: 0x00b << 22,
    AADDVU: 0x00b << 22,
    ALU52_ID: 0x00c << 22,
    AAND: 0x00d << 22,
    AOR: 0x00e << 22,
    AXOR: 0x00f << 22,
    ASLL: 0x00081 << 15,
    ASRL: 0x00089 << 15,
    ASRA: 0x00091 << 15,
    AROTR: 0x00099 << 15,
    AADDV16: 0x4 << 26,
    -ABEQ: 0x10 << 26,
    -ABNE: 0x11 << 26,
    AJIRL: 0x13 << 26,
    AJMP: 0x14 << 26,
    AJAL: 0x15 << 26,
    ABEQ: 0x16 << 26,
    ABNE: 0x17 << 26,
    ABLT: 0x18 << 26,
    ABLTZ: 0x18 << 26,
    ABGTZ: 0x18 << 26,
    ABGE: 0x19 << 26,
    ABGEZ: 0x19 << 26,
    ABLEZ: 0x19 << 26,
    ABLTU: 0x1a << 26,
    ABGEU: 0x1b << 26,
    ABFPT: (0x12 << 26) | (0x1 << 8),
    ABFPF: (0x12 << 26) | (0x0 << 8),
    APRELDX: 0x07058 << 15,
    -AMOVB: 0x0a0 << 22,
    -AMOVH: 0x0a1 << 22,
    -AMOVW: 0x0a2 << 22,
    -AMOVV: 0x0a3 << 22,
    AMOVB: 0x0a4 << 22,
    AMOVBU: 0x0a4 << 22,
    AMOVH: 0x0a5 << 22,
    AMOVHU: 0x0a5 << 22,
    AMOVW: 0x0a6 << 22,
    AMOVWU: 0x0a6 << 22,
    AMOVV: 0x0a7 << 22,
    -AMOVBU: 0x0a8 << 22,
    -AMOVHU: 0x0a9 << 22,
    -AMOVWU: 0x0aa << 22,
    -AMOVF: 0x0ac << 22,
    AMOVF: 0x0ad << 22,
    -AMOVD: 0x0ae << 22,
    AMOVD: 0x0af << 22,
    -ALL: 0x020 << 24,
    -ALLW: 0x020 << 24,
    ASC: 0x021 << 24,
    ASCW: 0x021 << 24,
    -ALLV: 0x022 << 24,
    ASCV: 0x023 << 24,
    -AMOVWP: 0x24 << 24,
    AMOVWP: 0x25 << 24,
    -AMOVVP: 0x26 << 24,
    AMOVVP: 0x27 << 24,
    -AVMOVQ: 0x0b0 << 22,
    AVMOVQ: 0x0b1 << 22,
    -AXVMOVQ: 0x0b2 << 22,
    AXVMOVQ: 0x0b3 << 22,
    ASLLV: 0x0041 << 16,
    ASRLV: 0x0045 << 16,
    ASRAV: 0x0049 << 16,
    AROTRV: 0x004d << 16,
    AVANDB: 0x1cf4 << 18,
    AVORB: 0x1cf5 << 18,
    AVXORB: 0x1cf6 << 18,
    AVNORB: 0x1cf7 << 18,
    AXVANDB: 0x1df4 << 18,
    AXVORB: 0x1df5 << 18,
    AXVXORB: 0x1df6 << 18,
    AXVNORB: 0x1df7 << 18,
    AVSEQB: 0x0e500 << 15,
    AVSEQH: 0x0e501 << 15,
    AVSEQW: 0x0e502 << 15,
    AVSEQV: 0x0e503 << 15,
    AXVSEQB: 0x0ed00 << 15,
    AXVSEQH: 0x0ed01 << 15,
    AXVSEQW: 0x0ed02 << 15,
    AXVSEQV: 0x0ed03 << 15,
    AVSLTB: 0x0e50c << 15,
    AVSLTH: 0x0e50d << 15,
    AVSLTW: 0x0e50e << 15,
    AVSLTV: 0x0e50f << 15,
    AVSLTBU: 0x0e510 << 15,
    AVSLTHU: 0x0e511 << 15,
    AVSLTWU: 0x0e512 << 15,
    AVSLTVU: 0x0e513 << 15,
    AXVSLTB: 0x0ed0c << 15,
    AXVSLTH: 0x0ed0d << 15,
    AXVSLTW: 0x0ed0e << 15,
    AXVSLTV: 0x0ed0f << 15,
    AXVSLTBU: 0x0ed10 << 15,
    AXVSLTHU: 0x0ed11 << 15,
    AXVSLTWU: 0x0ed12 << 15,
    AXVSLTVU: 0x0ed13 << 15,
    AVROTRB: (0x1ca8 << 18) | (0x1 << 13),
    AVROTRH: (0x1ca8 << 18) | (0x1 << 14),
    AVROTRW: (0x1ca8 << 18) | (0x1 << 15),
    AVROTRV: (0x1ca8 << 18) | (0x1 << 16),
    AXVROTRB: (0x1da8 << 18) | (0x1 << 13),
    AXVROTRH: (0x1da8 << 18) | (0x1 << 14),
    AXVROTRW: (0x1da8 << 18) | (0x1 << 15),
    AXVROTRV: (0x1da8 << 18) | (0x1 << 16),
    AVSLLB: (0x1ccb << 18) | (0x1 << 13),
    AVSLLH: (0x1ccb << 18) | (0x1 << 14),
    AVSLLW: (0x1ccb << 18) | (0x1 << 15),
    AVSLLV: (0x1ccb << 18) | (0x1 << 16),
    AVSRLB: (0x1ccc << 18) | (0x1 << 13),
    AVSRLH: (0x1ccc << 18) | (0x1 << 14),
    AVSRLW: (0x1ccc << 18) | (0x1 << 15),
    AVSRLV: (0x1ccc << 18) | (0x1 << 16),
    AVSRAB: (0x1ccd << 18) | (0x1 << 13),
    AVSRAH: (0x1ccd << 18) | (0x1 << 14),
    AVSRAW: (0x1ccd << 18) | (0x1 << 15),
    AVSRAV: (0x1ccd << 18) | (0x1 << 16),
    AXVSLLB: (0x1dcb << 18) | (0x1 << 13),
    AXVSLLH: (0x1dcb << 18) | (0x1 << 14),
    AXVSLLW: (0x1dcb << 18) | (0x1 << 15),
    AXVSLLV: (0x1dcb << 18) | (0x1 << 16),
    AXVSRLB: (0x1dcc << 18) | (0x1 << 13),
    AXVSRLH: (0x1dcc << 18) | (0x1 << 14),
    AXVSRLW: (0x1dcc << 18) | (0x1 << 15),
    AXVSRLV: (0x1dcc << 18) | (0x1 << 16),
    AXVSRAB: (0x1dcd << 18) | (0x1 << 13),
    AXVSRAH: (0x1dcd << 18) | (0x1 << 14),
    AXVSRAW: (0x1dcd << 18) | (0x1 << 15),
    AXVSRAV: (0x1dcd << 18) | (0x1 << 16),
    AVADDBU: 0xe514 << 15,
    AVADDHU: 0xe515 << 15,
    AVADDWU: 0xe516 << 15,
    AVADDVU: 0xe517 << 15,
    AVSUBBU: 0xe518 << 15,
    AVSUBHU: 0xe519 << 15,
    AVSUBWU: 0xe51a << 15,
    AVSUBVU: 0xe51b << 15,
    AXVADDBU: 0xed14 << 15,
    AXVADDHU: 0xed15 << 15,
    AXVADDWU: 0xed16 << 15,
    AXVADDVU: 0xed17 << 15,
    AXVSUBBU: 0xed18 << 15,
    AXVSUBHU: 0xed19 << 15,
    AXVSUBWU: 0xed1a << 15,
    AXVSUBVU: 0xed1b << 15,
    AVSHUF4_IB: 0x1ce4 << 18,
    AVSHUF4_IH: 0x1ce5 << 18,
    AVSHUF4_IW: 0x1ce6 << 18,
    AVSHUF4_IV: 0x1ce7 << 18,
    AXVSHUF4_IB: 0x1de4 << 18,
    AXVSHUF4_IH: 0x1de5 << 18,
    AXVSHUF4_IW: 0x1de6 << 18,
    AXVSHUF4_IV: 0x1de7 << 18,
    AVPERMIW: 0x1cf9 << 18,
    AXVPERMIW: 0x1df9 << 18,
    AXVPERMIV: 0x1dfa << 18,
    AXVPERMIQ: 0x1dfb << 18,
    AVEXTRINSB: 0x1ce3 << 18,
    AVEXTRINSH: 0x1ce2 << 18,
    AVEXTRINSW: 0x1ce1 << 18,
    AVEXTRINSV: 0x1ce0 << 18,
    AXVEXTRINSB: 0x1de3 << 18,
    AXVEXTRINSH: 0x1de2 << 18,
    AXVEXTRINSW: 0x1de1 << 18,
    AXVEXTRINSV: 0x1de0 << 18,
    AVBITCLRB: (0x1cc4 << 18) | (0x1 << 13),
    AVBITCLRH: (0x1cc4 << 18) | (0x1 << 14),
    AVBITCLRW: (0x1cc4 << 18) | (0x1 << 15),
    AVBITCLRV: (0x1cc4 << 18) | (0x1 << 16),
    AVBITSETB: (0x1cc5 << 18) | (0x1 << 13),
    AVBITSETH: (0x1cc5 << 18) | (0x1 << 14),
    AVBITSETW: (0x1cc5 << 18) | (0x1 << 15),
    AVBITSETV: (0x1cc5 << 18) | (0x1 << 16),
    AVBITREVB: (0x1cc6 << 18) | (0x1 << 13),
    AVBITREVH: (0x1cc6 << 18) | (0x1 << 14),
    AVBITREVW: (0x1cc6 << 18) | (0x1 << 15),
    AVBITREVV: (0x1cc6 << 18) | (0x1 << 16),
    AXVBITCLRB: (0x1dc4 << 18) | (0x1 << 13),
    AXVBITCLRH: (0x1dc4 << 18) | (0x1 << 14),
    AXVBITCLRW: (0x1dc4 << 18) | (0x1 << 15),
    AXVBITCLRV: (0x1dc4 << 18) | (0x1 << 16),
    AXVBITSETB: (0x1dc5 << 18) | (0x1 << 13),
    AXVBITSETH: (0x1dc5 << 18) | (0x1 << 14),
    AXVBITSETW: (0x1dc5 << 18) | (0x1 << 15),
    AXVBITSETV: (0x1dc5 << 18) | (0x1 << 16),
    AXVBITREVB: (0x1dc6 << 18) | (0x1 << 13),
    AXVBITREVH: (0x1dc6 << 18) | (0x1 << 14),
    AXVBITREVW: (0x1dc6 << 18) | (0x1 << 15),
    AXVBITREVV: (0x1dc6 << 18) | (0x1 << 16),
}

let opirrr: {obj::As: uint32} = { AALSLW: 0x2 << 17, AALSLWU: 0x3 << 17, AALSLV: 0x16 << 17 }

let opirir: {obj::As: uint32} = {
    ABSTRINSW: (0x3 << 21) | (0x0 << 15),
    ABSTRINSV: 0x2 << 22,
    ABSTRPICKW: (0x3 << 21) | (0x1 << 15),
    ABSTRPICKV: 0x3 << 22,
}

let opiir: {obj::As: uint32} = { APRELD: 0x0ab << 22 }

let atomic_inst: {obj::As: uint32} = {
    AAMSWAPB: 0x070B8 << 15,
    AAMSWAPH: 0x070B9 << 15,
    AAMSWAPW: 0x070C0 << 15,
    AAMSWAPV: 0x070C1 << 15,
    AAMCASB: 0x070B0 << 15,
    AAMCASH: 0x070B1 << 15,
    AAMCASW: 0x070B2 << 15,
    AAMCASV: 0x070B3 << 15,
    AAMADDW: 0x070C2 << 15,
    AAMADDV: 0x070C3 << 15,
    AAMANDW: 0x070C4 << 15,
    AAMANDV: 0x070C5 << 15,
    AAMORW: 0x070C6 << 15,
    AAMORV: 0x070C7 << 15,
    AAMXORW: 0x070C8 << 15,
    AAMXORV: 0x070C9 << 15,
    AAMMAXW: 0x070CA << 15,
    AAMMAXV: 0x070CB << 15,
    AAMMINW: 0x070CC << 15,
    AAMMINV: 0x070CD << 15,
    AAMMAXWU: 0x070CE << 15,
    AAMMAXVU: 0x070CF << 15,
    AAMMINWU: 0x070D0 << 15,
    AAMMINVU: 0x070D1 << 15,
    AAMSWAPDBB: 0x070BC << 15,
    AAMSWAPDBH: 0x070BD << 15,
    AAMSWAPDBW: 0x070D2 << 15,
    AAMSWAPDBV: 0x070D3 << 15,
    AAMCASDBB: 0x070B4 << 15,
    AAMCASDBH: 0x070B5 << 15,
    AAMCASDBW: 0x070B6 << 15,
    AAMCASDBV: 0x070B7 << 15,
    AAMADDDBW: 0x070D4 << 15,
    AAMADDDBV: 0x070D5 << 15,
    AAMANDDBW: 0x070D6 << 15,
    AAMANDDBV: 0x070D7 << 15,
    AAMORDBW: 0x070D8 << 15,
    AAMORDBV: 0x070D9 << 15,
    AAMXORDBW: 0x070DA << 15,
    AAMXORDBV: 0x070DB << 15,
    AAMMAXDBW: 0x070DC << 15,
    AAMMAXDBV: 0x070DD << 15,
    AAMMINDBW: 0x070DE << 15,
    AAMMINDBV: 0x070DF << 15,
    AAMMAXDBWU: 0x070E0 << 15,
    AAMMAXDBVU: 0x070E1 << 15,
    AAMMINDBWU: 0x070E2 << 15,
    AAMMINDBVU: 0x070E3 << 15,
}

function (mutable c: &Ctxt0).special_fp_mov_inst(a: obj::As, fclass: integer, tclass: integer) -> uint32 {
    when a is {
        AMOVV => {
            when fclass is {
                C_REG => {
                    when tclass is {
                        C_FREG => {
                            return 0x452a << 10
                        }
                        C_FCCREG => {
                            return 0x4536 << 10
                        }
                        C_FCSRREG => {
                            return 0x4530 << 10
                        }
                    }
                }
                C_FREG => {
                    when tclass is {
                        C_REG => {
                            return 0x452e << 10
                        }
                        C_FCCREG => {
                            return 0x4534 << 10
                        }
                    }
                }
                C_FCCREG => {
                    when tclass is {
                        C_REG => {
                            return 0x4537 << 10
                        }
                        C_FREG => {
                            return 0x4535 << 10
                        }
                    }
                }
                C_FCSRREG => {
                    when tclass is {
                        C_REG => {
                            return 0x4532 << 10
                        }
                    }
                }
            }
        }
        AMOVW => {
            when fclass is {
                C_REG => {
                    when tclass is {
                        C_FREG => {
                            return 0x4529 << 10
                        }
                    }
                }
                C_FREG => {
                    when tclass is {
                        C_REG => {
                            return 0x452d << 10
                        }
                    }
                }
            }
        }
    }
    c.ctxt.diag("bad class combination: %s %d,%d\n", a, fclass, tclass)
    return 0
}

function (mutable c: &Ctxt0).special_lsx_mov_inst(a: obj::As, f_reg: int16, t_reg: int16, offset_flag: boolean) -> (uint32, uint32) {
    let farng = (f_reg >> EXT_TYPE_SHIFT) & EXT_TYPE_MASK
    let tarng = (t_reg >> EXT_TYPE_SHIFT) & EXT_TYPE_MASK
    let fclass = c.rclass(f_reg)
    let tclass = c.rclass(t_reg)
    when fclass | (tclass << 16) is {
        (C_REG | (C_ELEM << 16)) => {
            when a is {
                AVMOVQ => {
                    when tarng is {
                        ARNG_B => {
                            return (0x01CBAE << 14, 0xf)
                        }
                        ARNG_H => {
                            return (0x03975E << 13, 0x7)
                        }
                        ARNG_W => {
                            return (0x072EBE << 12, 0x3)
                        }
                        ARNG_V => {
                            return (0x0E5D7E << 11, 0x1)
                        }
                    }
                }
                AXVMOVQ => {
                    when tarng is {
                        ARNG_W => {
                            return (0x03B75E << 13, 0x7)
                        }
                        ARNG_V => {
                            return (0x076EBE << 12, 0x3)
                        }
                    }
                }
            }
        }
        (C_ELEM | (C_REG << 16)) => {
            when a is {
                AVMOVQ => {
                    when farng is {
                        ARNG_B => {
                            return (0x01CBBE << 14, 0xf)
                        }
                        ARNG_H => {
                            return (0x03977E << 13, 0x7)
                        }
                        ARNG_W => {
                            return (0x072EFE << 12, 0x3)
                        }
                        ARNG_V => {
                            return (0x0E5DFE << 11, 0x1)
                        }
                        ARNG_BU => {
                            return (0x01CBCE << 14, 0xf)
                        }
                        ARNG_HU => {
                            return (0x03979E << 13, 0x7)
                        }
                        ARNG_WU => {
                            return (0x072F3E << 12, 0x3)
                        }
                        ARNG_VU => {
                            return (0x0E5E7E << 11, 0x1)
                        }
                    }
                }
                AXVMOVQ => {
                    when farng is {
                        ARNG_W => {
                            return (0x03B77E << 13, 0x7)
                        }
                        ARNG_V => {
                            return (0x076EFE << 12, 0x3)
                        }
                        ARNG_WU => {
                            return (0x03B79E << 13, 0x7)
                        }
                        ARNG_VU => {
                            return (0x076F3E << 12, 0x3)
                        }
                    }
                }
            }
        }
        (C_REG | (C_ARNG << 16)) => {
            when {
                offset_flag => {
                    when a is {
                        AVMOVQ => {
                            when tarng is {
                                ARNG_16_B => {
                                    return (0xC2 << 22, 0x0)
                                }
                                ARNG_8_H => {
                                    return (0x182 << 21, 0x0)
                                }
                                ARNG_4_W => {
                                    return (0x302 << 20, 0x0)
                                }
                                ARNG_2_V => {
                                    return (0x602 << 19, 0x0)
                                }
                            }
                        }
                        AXVMOVQ => {
                            when tarng is {
                                ARNG_32_B => {
                                    return (0xCA << 22, 0x0)
                                }
                                ARNG_16_H => {
                                    return (0x192 << 21, 0x0)
                                }
                                ARNG_8_W => {
                                    return (0x322 << 20, 0x0)
                                }
                                ARNG_4_V => {
                                    return (0x642 << 19, 0x0)
                                }
                            }
                        }
                    }
                }
                _ => {
                    when a is {
                        AVMOVQ => {
                            when tarng is {
                                ARNG_16_B => {
                                    return (0x1CA7C0 << 10, 0x0)
                                }
                                ARNG_8_H => {
                                    return (0x1CA7C1 << 10, 0x0)
                                }
                                ARNG_4_W => {
                                    return (0x1CA7C2 << 10, 0x0)
                                }
                                ARNG_2_V => {
                                    return (0x1CA7C3 << 10, 0x0)
                                }
                            }
                        }
                        AXVMOVQ => {
                            when tarng is {
                                ARNG_32_B => {
                                    return (0x1DA7C0 << 10, 0x0)
                                }
                                ARNG_16_H => {
                                    return (0x1DA7C1 << 10, 0x0)
                                }
                                ARNG_8_W => {
                                    return (0x1DA7C2 << 10, 0x0)
                                }
                                ARNG_4_V => {
                                    return (0x1DA7C3 << 10, 0x0)
                                }
                            }
                        }
                    }
                }
            }
        }
        (C_XREG | (C_ARNG << 16)) => {
            when a is {
                AVMOVQ => {
                    return (0, 0)
                }
                AXVMOVQ => {
                    when tarng is {
                        ARNG_32_B => {
                            return (0x1DC1C0 << 10, 0x0)
                        }
                        ARNG_16_H => {
                            return (0x1DC1E0 << 10, 0x0)
                        }
                        ARNG_8_W => {
                            return (0x1DC1F0 << 10, 0x0)
                        }
                        ARNG_4_V => {
                            return (0x1DC1F8 << 10, 0x0)
                        }
                        ARNG_2_Q => {
                            return (0x1DC1FC << 10, 0x0)
                        }
                    }
                }
            }
        }
        (C_XREG | (C_ELEM << 16)) => {
            when a is {
                AVMOVQ => {
                    return (0, 0)
                }
                AXVMOVQ => {
                    when tarng is {
                        ARNG_W => {
                            return (0x03B7FE << 13, 0x7)
                        }
                        ARNG_V => {
                            return (0x076FFE << 12, 0x3)
                        }
                    }
                }
            }
        }
        (C_ELEM | (C_XREG << 16)) => {
            when a is {
                AVMOVQ => {
                    return (0, 0)
                }
                AXVMOVQ => {
                    when farng is {
                        ARNG_W => {
                            return (0x03B81E << 13, 0x7)
                        }
                        ARNG_V => {
                            return (0x07703E << 12, 0x3)
                        }
                    }
                }
            }
        }
        (C_ELEM | (C_ARNG << 16)) => {
            when a is {
                AVMOVQ => {
                    when (farng as int32) | ((tarng as int32) << 16) is {
                        ((ARNG_B as int32) | ((ARNG_16_B as int32) << 16)) => {
                            return (0x01CBDE << 14, 0xf)
                        }
                        ((ARNG_H as int32) | ((ARNG_8_H as int32) << 16)) => {
                            return (0x0397BE << 13, 0x7)
                        }
                        ((ARNG_W as int32) | ((ARNG_4_W as int32) << 16)) => {
                            return (0x072F7E << 12, 0x3)
                        }
                        ((ARNG_V as int32) | ((ARNG_2_V as int32) << 16)) => {
                            return (0x0E5EFE << 11, 0x1)
                        }
                    }
                }
                AXVMOVQ => {
                    return (0, 0)
                }
            }
        }
    }
    return (0, 0)
}
