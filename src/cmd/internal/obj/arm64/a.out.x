// cmd/7c/7.out.h  from Vita Nuova.
// https://bitbucket.org/plan9-from-bell-labs/9-cc/src/master/src/cmd/7c/7.out.h
//
// 	Copyright © 1994-1999 Lucent Technologies Inc. All rights reserved.
// 	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
// 	Portions Copyright © 1997-1999 Vita Nuova Limited
// 	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
// 	Portions Copyright © 2004,2006 Bruce Ellis
// 	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
// 	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
// 	Portions Copyright © 2009 The Go Authors. All rights reserved.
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

// Translated from go1.27.5 src/cmd/internal/obj/arm64/a.out.go
module arm64

import cmd.internal.obj
import unsafe as _

export const NSNAME = 8

export const NSYM = 50

export const NREG = 32

export const NFREG = 32

// integer
export const REG_R0 = 8192

export const REG_R1 = 8193

export const REG_R2 = 8194

export const REG_R3 = 8195

export const REG_R4 = 8196

export const REG_R5 = 8197

export const REG_R6 = 8198

export const REG_R7 = 8199

export const REG_R8 = 8200

export const REG_R9 = 8201

export const REG_R10 = 8202

export const REG_R11 = 8203

export const REG_R12 = 8204

export const REG_R13 = 8205

export const REG_R14 = 8206

export const REG_R15 = 8207

export const REG_R16 = 8208

export const REG_R17 = 8209

export const REG_R18 = 8210

export const REG_R19 = 8211

export const REG_R20 = 8212

export const REG_R21 = 8213

export const REG_R22 = 8214

export const REG_R23 = 8215

export const REG_R24 = 8216

export const REG_R25 = 8217

export const REG_R26 = 8218

export const REG_R27 = 8219

export const REG_R28 = 8220

export const REG_R29 = 8221

export const REG_R30 = 8222

export const REG_R31 = 8223

// scalar floating point
export const REG_F0 = 8224

export const REG_F1 = 8225

export const REG_F2 = 8226

export const REG_F3 = 8227

export const REG_F4 = 8228

export const REG_F5 = 8229

export const REG_F6 = 8230

export const REG_F7 = 8231

export const REG_F8 = 8232

export const REG_F9 = 8233

export const REG_F10 = 8234

export const REG_F11 = 8235

export const REG_F12 = 8236

export const REG_F13 = 8237

export const REG_F14 = 8238

export const REG_F15 = 8239

export const REG_F16 = 8240

export const REG_F17 = 8241

export const REG_F18 = 8242

export const REG_F19 = 8243

export const REG_F20 = 8244

export const REG_F21 = 8245

export const REG_F22 = 8246

export const REG_F23 = 8247

export const REG_F24 = 8248

export const REG_F25 = 8249

export const REG_F26 = 8250

export const REG_F27 = 8251

export const REG_F28 = 8252

export const REG_F29 = 8253

export const REG_F30 = 8254

export const REG_F31 = 8255

// SIMD
export const REG_V0 = 8256

export const REG_V1 = 8257

export const REG_V2 = 8258

export const REG_V3 = 8259

export const REG_V4 = 8260

export const REG_V5 = 8261

export const REG_V6 = 8262

export const REG_V7 = 8263

export const REG_V8 = 8264

export const REG_V9 = 8265

export const REG_V10 = 8266

export const REG_V11 = 8267

export const REG_V12 = 8268

export const REG_V13 = 8269

export const REG_V14 = 8270

export const REG_V15 = 8271

export const REG_V16 = 8272

export const REG_V17 = 8273

export const REG_V18 = 8274

export const REG_V19 = 8275

export const REG_V20 = 8276

export const REG_V21 = 8277

export const REG_V22 = 8278

export const REG_V23 = 8279

export const REG_V24 = 8280

export const REG_V25 = 8281

export const REG_V26 = 8282

export const REG_V27 = 8283

export const REG_V28 = 8284

export const REG_V29 = 8285

export const REG_V30 = 8286

export const REG_V31 = 8287

// SVE (Scalable Vector Extension) scalable vector registers
// The order matters, make sure that each
// kind of register starts numbering from the lowest bit.
export const REG_Z0 = 8288

export const REG_Z1 = 8289

export const REG_Z2 = 8290

export const REG_Z3 = 8291

export const REG_Z4 = 8292

export const REG_Z5 = 8293

export const REG_Z6 = 8294

export const REG_Z7 = 8295

export const REG_Z8 = 8296

export const REG_Z9 = 8297

export const REG_Z10 = 8298

export const REG_Z11 = 8299

export const REG_Z12 = 8300

export const REG_Z13 = 8301

export const REG_Z14 = 8302

export const REG_Z15 = 8303

export const REG_Z16 = 8304

export const REG_Z17 = 8305

export const REG_Z18 = 8306

export const REG_Z19 = 8307

export const REG_Z20 = 8308

export const REG_Z21 = 8309

export const REG_Z22 = 8310

export const REG_Z23 = 8311

export const REG_Z24 = 8312

export const REG_Z25 = 8313

export const REG_Z26 = 8314

export const REG_Z27 = 8315

export const REG_Z28 = 8316

export const REG_Z29 = 8317

export const REG_Z30 = 8318

export const REG_Z31 = 8319

export const REG_P0 = 8320

export const REG_P1 = 8321

export const REG_P2 = 8322

export const REG_P3 = 8323

export const REG_P4 = 8324

export const REG_P5 = 8325

export const REG_P6 = 8326

export const REG_P7 = 8327

export const REG_P8 = 8328

export const REG_P9 = 8329

export const REG_P10 = 8330

export const REG_P11 = 8331

export const REG_P12 = 8332

export const REG_P13 = 8333

export const REG_P14 = 8334

export const REG_P15 = 8335

export const REG_PN0 = 8336

export const REG_PN1 = 8337

export const REG_PN2 = 8338

export const REG_PN3 = 8339

export const REG_PN4 = 8340

export const REG_PN5 = 8341

export const REG_PN6 = 8342

export const REG_PN7 = 8343

export const REG_PN8 = 8344

export const REG_PN9 = 8345

export const REG_PN10 = 8346

export const REG_PN11 = 8347

export const REG_PN12 = 8348

export const REG_PN13 = 8349

export const REG_PN14 = 8350

export const REG_PN15 = 8351

export const REG_RSP = (REG_PN15 + 1) | 0x1f

export const REG_ARNG = 9216

export const REG_ELEM = 9728

export const REG_ZARNG = 10240

export const REG_ZARNGELEM = 10752

// PZELEM is taking a portion of the P or Z register.
// Since it does not have an arrangement, it interpret bit 5 differently:
// bit 5 = 0: Z register
// bit 5 = 1: P register
export const REG_PZELEM = 11264

export const REG_PARNGZM = 11776

// This currently overlaps with REG_EXT, if more arrangements are to be added,
// move REG_EXT to a higher range and update RBase.*.
export const REG_PARNGZM_END = 12288

// Not registers, but flags that can be combined with regular register
// constants to indicate extended register conversion. When checking,
// you should subtract obj.RBaseARM64 first. From this difference, bit 12
// indicates extended register, bits 8-10 select the conversion mode.
// REG_LSL is the index shift specifier, bit 9 indicates shifted offset register.
export const REG_LSL = obj::R_BASE_ARM64 + (1 << 9)

export const REG_EXT = obj::R_BASE_ARM64 + (1 << 12)

export const REG_UXTB = 12288

export const REG_UXTH = 12544

export const REG_UXTW = 12800

export const REG_UXTX = 13056

export const REG_SXTB = 13312

export const REG_SXTH = 13568

export const REG_SXTW = 13824

export const REG_SXTX = 14080

// Special registers, after subtracting obj.RBaseARM64, bit 13 indicates
// a special register and the low bits select the register.
// SYSREG_END is the last item in the automatically generated system register
// declaration, and it is defined in the sysRegEnc.go file.
// Define the special register after REG_SPECIAL, the first value of it should be
// REG_{name} = SYSREG_END + iota.
export const REG_SPECIAL = obj::R_BASE_ARM64 + (1 << 13)

export const REGMIN = REG_R7

export const REGRT1 = REG_R16

export const REGRT2 = REG_R17

export const REGPR = REG_R18

export const REGMAX = REG_R25

export const REGCTXT = REG_R26

export const REGTMP = REG_R27

export const REGG = REG_R28

export const REGFP = REG_R29

export const REGLINK = REG_R30

// ARM64 uses R31 as both stack pointer and zero register,
// depending on the instruction. To differentiate RSP from ZR,
// we use a different numeric value for REGZERO and REGSP.
export const REGZERO = REG_R31

export const REGSP = REG_RSP

export const FREGRET = REG_F0

export const FREGMIN = REG_F7

export const FREGMAX = REG_F26

export const FREGEXT = REG_F26

//go:linkname arm64_dwarf_registers cmd/internal/obj/arm64.ARM64DWARFRegisters
// http://infocenter.arm.com/help/topic/com.arm.doc.ecm0665627/abi_sve_aadwarf_100985_0000_00_en.pdf
export let arm64_dwarf_registers = {
    REG_R0: 0,
    REG_R1: 1,
    REG_R2: 2,
    REG_R3: 3,
    REG_R4: 4,
    REG_R5: 5,
    REG_R6: 6,
    REG_R7: 7,
    REG_R8: 8,
    REG_R9: 9,
    REG_R10: 10,
    REG_R11: 11,
    REG_R12: 12,
    REG_R13: 13,
    REG_R14: 14,
    REG_R15: 15,
    REG_R16: 16,
    REG_R17: 17,
    REG_R18: 18,
    REG_R19: 19,
    REG_R20: 20,
    REG_R21: 21,
    REG_R22: 22,
    REG_R23: 23,
    REG_R24: 24,
    REG_R25: 25,
    REG_R26: 26,
    REG_R27: 27,
    REG_R28: 28,
    REG_R29: 29,
    REG_R30: 30,
    REG_P0: 48,
    REG_P1: 49,
    REG_P2: 50,
    REG_P3: 51,
    REG_P4: 52,
    REG_P5: 53,
    REG_P6: 54,
    REG_P7: 55,
    REG_P8: 56,
    REG_P9: 57,
    REG_P10: 58,
    REG_P11: 59,
    REG_P12: 60,
    REG_P13: 61,
    REG_P14: 62,
    REG_P15: 63,
    REG_F0: 64,
    REG_F1: 65,
    REG_F2: 66,
    REG_F3: 67,
    REG_F4: 68,
    REG_F5: 69,
    REG_F6: 70,
    REG_F7: 71,
    REG_F8: 72,
    REG_F9: 73,
    REG_F10: 74,
    REG_F11: 75,
    REG_F12: 76,
    REG_F13: 77,
    REG_F14: 78,
    REG_F15: 79,
    REG_F16: 80,
    REG_F17: 81,
    REG_F18: 82,
    REG_F19: 83,
    REG_F20: 84,
    REG_F21: 85,
    REG_F22: 86,
    REG_F23: 87,
    REG_F24: 88,
    REG_F25: 89,
    REG_F26: 90,
    REG_F27: 91,
    REG_F28: 92,
    REG_F29: 93,
    REG_F30: 94,
    REG_F31: 95,
    REG_V0: 64,
    REG_V1: 65,
    REG_V2: 66,
    REG_V3: 67,
    REG_V4: 68,
    REG_V5: 69,
    REG_V6: 70,
    REG_V7: 71,
    REG_V8: 72,
    REG_V9: 73,
    REG_V10: 74,
    REG_V11: 75,
    REG_V12: 76,
    REG_V13: 77,
    REG_V14: 78,
    REG_V15: 79,
    REG_V16: 80,
    REG_V17: 81,
    REG_V18: 82,
    REG_V19: 83,
    REG_V20: 84,
    REG_V21: 85,
    REG_V22: 86,
    REG_V23: 87,
    REG_V24: 88,
    REG_V25: 89,
    REG_V26: 90,
    REG_V27: 91,
    REG_V28: 92,
    REG_V29: 93,
    REG_V30: 94,
    REG_V31: 95,
    REG_Z0: 96,
    REG_Z1: 97,
    REG_Z2: 98,
    REG_Z3: 99,
    REG_Z4: 100,
    REG_Z5: 101,
    REG_Z6: 102,
    REG_Z7: 103,
    REG_Z8: 104,
    REG_Z9: 105,
    REG_Z10: 106,
    REG_Z11: 107,
    REG_Z12: 108,
    REG_Z13: 109,
    REG_Z14: 110,
    REG_Z15: 111,
    REG_Z16: 112,
    REG_Z17: 113,
    REG_Z18: 114,
    REG_Z19: 115,
    REG_Z20: 116,
    REG_Z21: 117,
    REG_Z22: 118,
    REG_Z23: 119,
    REG_Z24: 120,
    REG_Z25: 121,
    REG_Z26: 122,
    REG_Z27: 123,
    REG_Z28: 124,
    REG_Z29: 125,
    REG_Z30: 126,
    REG_Z31: 127,
}

export const BIG = 2048 - 8

// mark flags
export const LABEL = 1

export const LEAF = 2

export const FLOAT = 4

export const BRANCH = 8

export const LOAD = 16

export const FCMP = 32

export const SYNC = 64

export const LIST = 128

export const FOLL = 256

export const NOSCHED = 512

// optab is sorted based on the order of these constants
// and the first match is chosen.
// The more specific class needs to come earlier.
export const C_NONE = 1

export const C_REG = 2

export const C_ZREG = 3

export const C_RSP = 4

export const C_FREG = 5

export const C_VREG = 6

export const C_PAIR = 7

export const C_SHIFT = 8

export const C_EXTREG = 9

export const C_SPR = 10

export const C_COND = 11

export const C_SPOP = 12

export const C_ARNG = 13

export const C_ELEM = 14

export const C_LIST = 15

export const C_ZCON = 16

export const C_ABCON0 = 17

export const C_ADDCON0 = 18

export const C_ABCON = 19

export const C_AMCON = 20

export const C_ADDCON = 21

export const C_MBCON = 22

export const C_MOVCON = 23

export const C_BITCON = 24

export const C_ADDCON2 = 25

export const C_LCON = 26

export const C_MOVCON2 = 27

export const C_MOVCON3 = 28

export const C_VCON = 29

export const C_FCON = 30

export const C_VCONADDR = 31

export const C_AACON = 32

export const C_AACON2 = 33

export const C_LACON = 34

export const C_AECON = 35

// TODO(aram): only one branch class should be enough
export const C_SBRA = 36

export const C_LBRA = 37

export const C_ZAUTO = 38

export const C_NSAUTO_16 = 39

export const C_NSAUTO_8 = 40

export const C_NSAUTO_4 = 41

export const C_NSAUTO = 42

export const C_NPAUTO_16 = 43

export const C_NPAUTO = 44

export const C_NQAUTO_16 = 45

export const C_NAUTO4_K = 46

export const C_PSAUTO_16 = 47

export const C_PSAUTO_8 = 48

export const C_PSAUTO_4 = 49

export const C_PSAUTO = 50

export const C_PPAUTO_16 = 51

export const C_PPAUTO = 52

export const C_PQAUTO_16 = 53

export const C_UAUTO4_K_16 = 54

export const C_UAUTO4_K_8 = 55

export const C_UAUTO4_K_4 = 56

export const C_UAUTO4_K_2 = 57

export const C_UAUTO4_K = 58

export const C_UAUTO8_K_16 = 59

export const C_UAUTO8_K_8 = 60

export const C_UAUTO8_K_4 = 61

export const C_UAUTO8_K = 62

export const C_UAUTO16_K_16 = 63

export const C_UAUTO16_K_8 = 64

export const C_UAUTO16_K = 65

export const C_UAUTO32_K_16 = 66

export const C_UAUTO32_K = 67

export const C_UAUTO64_K = 68

export const C_LAUTOPOOL = 69

export const C_LAUTO = 70

export const C_SEXT1 = 71

export const C_SEXT2 = 72

export const C_SEXT4 = 73

export const C_SEXT8 = 74

export const C_SEXT16 = 75

export const C_LEXT = 76

export const C_ZOREG = 77

export const C_NSOREG_16 = 78

export const C_NSOREG_8 = 79

export const C_NSOREG_4 = 80

export const C_NSOREG = 81

export const C_NPOREG_16 = 82

export const C_NPOREG = 83

export const C_NQOREG_16 = 84

export const C_NOREG4_K = 85

export const C_PSOREG_16 = 86

export const C_PSOREG_8 = 87

export const C_PSOREG_4 = 88

export const C_PSOREG = 89

export const C_PPOREG_16 = 90

export const C_PPOREG = 91

export const C_PQOREG_16 = 92

export const C_UOREG4_K_16 = 93

export const C_UOREG4_K_8 = 94

export const C_UOREG4_K_4 = 95

export const C_UOREG4_K_2 = 96

export const C_UOREG4_K = 97

export const C_UOREG8_K_16 = 98

export const C_UOREG8_K_8 = 99

export const C_UOREG8_K_4 = 100

export const C_UOREG8_K = 101

export const C_UOREG16_K_16 = 102

export const C_UOREG16_K_8 = 103

export const C_UOREG16_K = 104

export const C_UOREG32_K_16 = 105

export const C_UOREG32_K = 106

export const C_UOREG64_K = 107

export const C_LOREGPOOL = 108

export const C_LOREG = 109

export const C_ADDR = 110

// The GOT slot for a symbol in -dynlink mode.
export const C_GOTADDR = 111

// TLS "var" in local exec mode: will become a constant offset from
// thread local base that is ultimately chosen by the program linker.
export const C_TLS_LE = 112

// TLS "var" in initial exec mode: will become a memory address (chosen
// by the program linker) that the dynamic linker will fill with the
// offset from the thread local base.
export const C_TLS_IE = 113

export const C_ROFF = 114

export const C_GOK = 115

export const C_TEXTSIZE = 116

export const C_NCLASS = 117

export const C_XPRE = 1 << 6

export const C_XPOST = 1 << 5

export type AClass = uint16

export const AC_NONE: AClass = 0

// TODO: probably make this AClass split into AC_REG (R0...R30), AC_RSP (R0...R30, RSP), AC_ZR (R0...R30, ZR).
export const AC_SPZGREG: AClass = 1

export const AC_VREG: AClass = 2

export const AC_ZREG: AClass = 3

export const AC_PREG: AClass = 4

export const AC_PREGZM: AClass = 5

export const AC_PREGIDX: AClass = 6

export const AC_ZREGIDX: AClass = 7

export const AC_PREGSEL: AClass = 8

export const AC_ARNG: AClass = 9

export const AC_ARNGIDX: AClass = 10

export const AC_IMM: AClass = 11

export const AC_REGLIST1: AClass = 12

export const AC_REGLIST2: AClass = 13

export const AC_REGLIST3: AClass = 14

export const AC_REGLIST4: AClass = 15

export const AC_REGLIST_RANGE: AClass = 16

export const AC_MEMOFF: AClass = 17

export const AC_MEMOFFMULVL: AClass = 18

export const AC_MEMEXT: AClass = 19

export const AC_PREG_PATTERN: AClass = 20

export const AC_REG_PATTERN: AClass = 21

export const AC_ZREG_PATTERN: AClass = 22

export const AC_SPECIAL: AClass = 23

export const AADC = 10255

export const AADCS = 10256

export const AADCSW = 10257

export const AADCW = 10258

export const AADD = 10259

export const AADDS = 10260

export const AADDSW = 10261

export const AADDW = 10262

export const AADR = 10263

export const AADRP = 10264

export const AAESD = 10265

export const AAESE = 10266

export const AAESIMC = 10267

export const AAESMC = 10268

export const AAND = 10269

export const AANDS = 10270

export const AANDSW = 10271

export const AANDW = 10272

export const AASR = 10273

export const AASRW = 10274

export const AAT = 10275

export const ABCC = 10276

export const ABCS = 10277

export const ABEQ = 10278

export const ABFI = 10279

export const ABFIW = 10280

export const ABFM = 10281

export const ABFMW = 10282

export const ABFXIL = 10283

export const ABFXILW = 10284

export const ABGE = 10285

export const ABGT = 10286

export const ABHI = 10287

export const ABHS = 10288

export const ABIC = 10289

export const ABICS = 10290

export const ABICSW = 10291

export const ABICW = 10292

export const ABLE = 10293

export const ABLO = 10294

export const ABLS = 10295

export const ABLT = 10296

export const ABMI = 10297

export const ABNE = 10298

export const ABPL = 10299

export const ABRK = 10300

export const ABVC = 10301

export const ABVS = 10302

export const ACASAD = 10303

export const ACASALB = 10304

export const ACASALD = 10305

export const ACASALH = 10306

export const ACASALW = 10307

export const ACASAW = 10308

export const ACASB = 10309

export const ACASD = 10310

export const ACASH = 10311

export const ACASLD = 10312

export const ACASLW = 10313

export const ACASPD = 10314

export const ACASPW = 10315

export const ACASW = 10316

export const ACBNZ = 10317

export const ACBNZW = 10318

export const ACBZ = 10319

export const ACBZW = 10320

export const ACCMN = 10321

export const ACCMNW = 10322

export const ACCMP = 10323

export const ACCMPW = 10324

export const ACINC = 10325

export const ACINCW = 10326

export const ACINV = 10327

export const ACINVW = 10328

export const ACLREX = 10329

export const ACLS = 10330

export const ACLSW = 10331

export const ACLZ = 10332

export const ACLZW = 10333

export const ACMN = 10334

export const ACMNW = 10335

export const ACMP = 10336

export const ACMPW = 10337

export const ACNEG = 10338

export const ACNEGW = 10339

export const ACRC32_B = 10340

export const ACRC32_CB = 10341

export const ACRC32_CH = 10342

export const ACRC32_CW = 10343

export const ACRC32_CX = 10344

export const ACRC32_H = 10345

export const ACRC32_W = 10346

export const ACRC32_X = 10347

export const ACSEL = 10348

export const ACSELW = 10349

export const ACSET = 10350

export const ACSETM = 10351

export const ACSETMW = 10352

export const ACSETW = 10353

export const ACSINC = 10354

export const ACSINCW = 10355

export const ACSINV = 10356

export const ACSINVW = 10357

export const ACSNEG = 10358

export const ACSNEGW = 10359

export const ADC = 10360

export const ADCPS1 = 10361

export const ADCPS2 = 10362

export const ADCPS3 = 10363

export const ADMB = 10364

export const ADRPS = 10365

export const ADSB = 10366

export const ADWORD = 10367

export const AEON = 10368

export const AEONW = 10369

export const AEOR = 10370

export const AEORW = 10371

export const AERET = 10372

export const AEXTR = 10373

export const AEXTRW = 10374

export const AFABSD = 10375

export const AFABSS = 10376

export const AFADDD = 10377

export const AFADDS = 10378

export const AFCCMPD = 10379

export const AFCCMPED = 10380

export const AFCCMPES = 10381

export const AFCCMPS = 10382

export const AFCMPD = 10383

export const AFCMPED = 10384

export const AFCMPES = 10385

export const AFCMPS = 10386

export const AFCSELD = 10387

export const AFCSELS = 10388

export const AFCVTDH = 10389

export const AFCVTDS = 10390

export const AFCVTHD = 10391

export const AFCVTHS = 10392

export const AFCVTSD = 10393

export const AFCVTSH = 10394

export const AFCVTZSD = 10395

export const AFCVTZSDW = 10396

export const AFCVTZSS = 10397

export const AFCVTZSSW = 10398

export const AFCVTZUD = 10399

export const AFCVTZUDW = 10400

export const AFCVTZUS = 10401

export const AFCVTZUSW = 10402

export const AFDIVD = 10403

export const AFDIVS = 10404

export const AFLDPD = 10405

export const AFLDPQ = 10406

export const AFLDPS = 10407

export const AFMADDD = 10408

export const AFMADDS = 10409

export const AFMAXD = 10410

export const AFMAXNMD = 10411

export const AFMAXNMS = 10412

export const AFMAXS = 10413

export const AFMIND = 10414

export const AFMINNMD = 10415

export const AFMINNMS = 10416

export const AFMINS = 10417

export const AFMOVD = 10418

export const AFMOVQ = 10419

export const AFMOVS = 10420

export const AFMSUBD = 10421

export const AFMSUBS = 10422

export const AFMULD = 10423

export const AFMULS = 10424

export const AFNEGD = 10425

export const AFNEGS = 10426

export const AFNMADDD = 10427

export const AFNMADDS = 10428

export const AFNMSUBD = 10429

export const AFNMSUBS = 10430

export const AFNMULD = 10431

export const AFNMULS = 10432

export const AFRINTAD = 10433

export const AFRINTAS = 10434

export const AFRINTID = 10435

export const AFRINTIS = 10436

export const AFRINTMD = 10437

export const AFRINTMS = 10438

export const AFRINTND = 10439

export const AFRINTNS = 10440

export const AFRINTPD = 10441

export const AFRINTPS = 10442

export const AFRINTXD = 10443

export const AFRINTXS = 10444

export const AFRINTZD = 10445

export const AFRINTZS = 10446

export const AFSQRTD = 10447

export const AFSQRTS = 10448

export const AFSTPD = 10449

export const AFSTPQ = 10450

export const AFSTPS = 10451

export const AFSUBD = 10452

export const AFSUBS = 10453

export const AHINT = 10454

export const AHLT = 10455

export const AHVC = 10456

export const AIC = 10457

export const AISB = 10458

export const ALDADDAB = 10459

export const ALDADDAD = 10460

export const ALDADDAH = 10461

export const ALDADDALB = 10462

export const ALDADDALD = 10463

export const ALDADDALH = 10464

export const ALDADDALW = 10465

export const ALDADDAW = 10466

export const ALDADDB = 10467

export const ALDADDD = 10468

export const ALDADDH = 10469

export const ALDADDLB = 10470

export const ALDADDLD = 10471

export const ALDADDLH = 10472

export const ALDADDLW = 10473

export const ALDADDW = 10474

export const ALDAR = 10475

export const ALDARB = 10476

export const ALDARH = 10477

export const ALDARW = 10478

export const ALDAXP = 10479

export const ALDAXPW = 10480

export const ALDAXR = 10481

export const ALDAXRB = 10482

export const ALDAXRH = 10483

export const ALDAXRW = 10484

export const ALDCLRAB = 10485

export const ALDCLRAD = 10486

export const ALDCLRAH = 10487

export const ALDCLRALB = 10488

export const ALDCLRALD = 10489

export const ALDCLRALH = 10490

export const ALDCLRALW = 10491

export const ALDCLRAW = 10492

export const ALDCLRB = 10493

export const ALDCLRD = 10494

export const ALDCLRH = 10495

export const ALDCLRLB = 10496

export const ALDCLRLD = 10497

export const ALDCLRLH = 10498

export const ALDCLRLW = 10499

export const ALDCLRW = 10500

export const ALDEORAB = 10501

export const ALDEORAD = 10502

export const ALDEORAH = 10503

export const ALDEORALB = 10504

export const ALDEORALD = 10505

export const ALDEORALH = 10506

export const ALDEORALW = 10507

export const ALDEORAW = 10508

export const ALDEORB = 10509

export const ALDEORD = 10510

export const ALDEORH = 10511

export const ALDEORLB = 10512

export const ALDEORLD = 10513

export const ALDEORLH = 10514

export const ALDEORLW = 10515

export const ALDEORW = 10516

export const ALDORAB = 10517

export const ALDORAD = 10518

export const ALDORAH = 10519

export const ALDORALB = 10520

export const ALDORALD = 10521

export const ALDORALH = 10522

export const ALDORALW = 10523

export const ALDORAW = 10524

export const ALDORB = 10525

export const ALDORD = 10526

export const ALDORH = 10527

export const ALDORLB = 10528

export const ALDORLD = 10529

export const ALDORLH = 10530

export const ALDORLW = 10531

export const ALDORW = 10532

export const ALDP = 10533

export const ALDPSW = 10534

export const ALDPW = 10535

export const ALDXP = 10536

export const ALDXPW = 10537

export const ALDXR = 10538

export const ALDXRB = 10539

export const ALDXRH = 10540

export const ALDXRW = 10541

export const ALSL = 10542

export const ALSLW = 10543

export const ALSR = 10544

export const ALSRW = 10545

export const AMADD = 10546

export const AMADDW = 10547

export const AMNEG = 10548

export const AMNEGW = 10549

export const AMOVB = 10550

export const AMOVBU = 10551

export const AMOVD = 10552

export const AMOVH = 10553

export const AMOVHU = 10554

export const AMOVK = 10555

export const AMOVKW = 10556

export const AMOVN = 10557

export const AMOVNW = 10558

export const AMOVP = 10559

export const AMOVPD = 10560

export const AMOVPQ = 10561

export const AMOVPS = 10562

export const AMOVPSW = 10563

export const AMOVPW = 10564

export const AMOVW = 10565

export const AMOVWU = 10566

export const AMOVZ = 10567

export const AMOVZW = 10568

export const AMRS = 10569

export const AMSR = 10570

export const AMSUB = 10571

export const AMSUBW = 10572

export const AMUL = 10573

export const AMULW = 10574

export const AMVN = 10575

export const AMVNW = 10576

export const ANEG = 10577

export const ANEGS = 10578

export const ANEGSW = 10579

export const ANEGW = 10580

export const ANGC = 10581

export const ANGCS = 10582

export const ANGCSW = 10583

export const ANGCW = 10584

export const ANOOP = 10585

export const AORN = 10586

export const AORNW = 10587

export const AORR = 10588

export const AORRW = 10589

export const APRFM = 10590

export const APRFUM = 10591

export const ARBIT = 10592

export const ARBITW = 10593

export const AREM = 10594

export const AREMW = 10595

export const AREV = 10596

export const AREV16 = 10597

export const AREV16_W = 10598

export const AREV32 = 10599

export const AREVW = 10600

export const AROR = 10601

export const ARORW = 10602

export const ARPRFM = 10603

export const ASB = 10604

export const ASBC = 10605

export const ASBCS = 10606

export const ASBCSW = 10607

export const ASBCW = 10608

export const ASBFIZ = 10609

export const ASBFIZW = 10610

export const ASBFM = 10611

export const ASBFMW = 10612

export const ASBFX = 10613

export const ASBFXW = 10614

export const ASCVTFD = 10615

export const ASCVTFS = 10616

export const ASCVTFWD = 10617

export const ASCVTFWS = 10618

export const ASDIV = 10619

export const ASDIVW = 10620

export const ASEV = 10621

export const ASEVL = 10622

export const ASHA1_C = 10623

export const ASHA1_H = 10624

export const ASHA1_M = 10625

export const ASHA1_P = 10626

export const ASHA1_SU0 = 10627

export const ASHA1_SU1 = 10628

export const ASHA256_H = 10629

export const ASHA256_H2 = 10630

export const ASHA256_SU0 = 10631

export const ASHA256_SU1 = 10632

export const ASHA512_H = 10633

export const ASHA512_H2 = 10634

export const ASHA512_SU0 = 10635

export const ASHA512_SU1 = 10636

export const ASMADDL = 10637

export const ASMC = 10638

export const ASMNEGL = 10639

export const ASMSUBL = 10640

export const ASMULH = 10641

export const ASMULL = 10642

export const ASTLR = 10643

export const ASTLRB = 10644

export const ASTLRH = 10645

export const ASTLRW = 10646

export const ASTLXP = 10647

export const ASTLXPW = 10648

export const ASTLXR = 10649

export const ASTLXRB = 10650

export const ASTLXRH = 10651

export const ASTLXRW = 10652

export const ASTP = 10653

export const ASTPW = 10654

export const ASTXP = 10655

export const ASTXPW = 10656

export const ASTXR = 10657

export const ASTXRB = 10658

export const ASTXRH = 10659

export const ASTXRW = 10660

export const ASUB = 10661

export const ASUBS = 10662

export const ASUBSW = 10663

export const ASUBW = 10664

export const ASVC = 10665

export const ASWPAB = 10666

export const ASWPAD = 10667

export const ASWPAH = 10668

export const ASWPALB = 10669

export const ASWPALD = 10670

export const ASWPALH = 10671

export const ASWPALW = 10672

export const ASWPAW = 10673

export const ASWPB = 10674

export const ASWPD = 10675

export const ASWPH = 10676

export const ASWPLB = 10677

export const ASWPLD = 10678

export const ASWPLH = 10679

export const ASWPLW = 10680

export const ASWPW = 10681

export const ASXTB = 10682

export const ASXTBW = 10683

export const ASXTH = 10684

export const ASXTHW = 10685

export const ASXTW = 10686

export const ASYS = 10687

export const ASYSL = 10688

export const ATBNZ = 10689

export const ATBZ = 10690

export const ATLBI = 10691

export const ATST = 10692

export const ATSTW = 10693

export const AUBFIZ = 10694

export const AUBFIZW = 10695

export const AUBFM = 10696

export const AUBFMW = 10697

export const AUBFX = 10698

export const AUBFXW = 10699

export const AUCVTFD = 10700

export const AUCVTFS = 10701

export const AUCVTFWD = 10702

export const AUCVTFWS = 10703

export const AUDIV = 10704

export const AUDIVW = 10705

export const AUMADDL = 10706

export const AUMNEGL = 10707

export const AUMSUBL = 10708

export const AUMULH = 10709

export const AUMULL = 10710

export const AUREM = 10711

export const AUREMW = 10712

export const AUXTB = 10713

export const AUXTBW = 10714

export const AUXTH = 10715

export const AUXTHW = 10716

export const AUXTW = 10717

export const AVADD = 10718

export const AVADDP = 10719

export const AVSHADD = 10720

export const AVSRHADD = 10721

export const AVADDV = 10722

export const AVFMAXV = 10723

export const AVFMAXNMV = 10724

export const AVFMINV = 10725

export const AVFMINNMV = 10726

export const AVSMAXV = 10727

export const AVSMINV = 10728

export const AVUMAXV = 10729

export const AVUMINV = 10730

export const AVAND = 10731

export const AVBCAX = 10732

export const AVBIF = 10733

export const AVBIT = 10734

export const AVBSL = 10735

export const AVCMEQ = 10736

export const AVCLS = 10737

export const AVCLZ = 10738

export const AVCMGE = 10739

export const AVCMGT = 10740

export const AVCMHI = 10741

export const AVCMHS = 10742

export const AVCMLE = 10743

export const AVCMLT = 10744

export const AVCMTST = 10745

export const AVCNT = 10746

export const AVDUP = 10747

export const AVEOR = 10748

export const AVEOR3 = 10749

export const AVEXT = 10750

export const AVFMLA = 10751

export const AVFMLS = 10752

export const AVFCMEQ = 10753

export const AVFCMGE = 10754

export const AVFCMGT = 10755

export const AVFCMLE = 10756

export const AVFCMLT = 10757

export const AVFADDP = 10758

export const AVFADD = 10759

export const AVFSUB = 10760

export const AVFMUL = 10761

export const AVFDIV = 10762

export const AVFMAX = 10763

export const AVFMAXNM = 10764

export const AVFMAXP = 10765

export const AVFMIN = 10766

export const AVFMINNM = 10767

export const AVFMINP = 10768

export const AVFMAXNMP = 10769

export const AVFMINNMP = 10770

export const AVSQADD = 10771

export const AVUQADD = 10772

export const AVSQSUB = 10773

export const AVSQABS = 10774

export const AVSQNEG = 10775

export const AVUQSUB = 10776

export const AVUHADD = 10777

export const AVURHADD = 10778

export const AVMUL = 10779

export const AVMLA = 10780

export const AVMLS = 10781

export const AVLD1 = 10782

export const AVLD1_R = 10783

export const AVLD2 = 10784

export const AVLD2_R = 10785

export const AVLD3 = 10786

export const AVLD3_R = 10787

export const AVLD4 = 10788

export const AVLD4_R = 10789

export const AVMOV = 10790

export const AVMOVD = 10791

export const AVMOVI = 10792

export const AVMOVQ = 10793

export const AVMOVS = 10794

export const AVORR = 10795

export const AVORN = 10796

export const AVBIC = 10797

export const AVPMULL = 10798

export const AVPMULL2 = 10799

export const AVSMLAL = 10800

export const AVSMLAL2 = 10801

export const AVSMLSL = 10802

export const AVSMLSL2 = 10803

export const AVSMULL = 10804

export const AVSMULL2 = 10805

export const AVUMLAL = 10806

export const AVUMLAL2 = 10807

export const AVUMLSL = 10808

export const AVUMLSL2 = 10809

export const AVUMULL = 10810

export const AVUMULL2 = 10811

export const AVRAX1 = 10812

export const AVRBIT = 10813

export const AVREV16 = 10814

export const AVREV32 = 10815

export const AVREV64 = 10816

export const AVABS = 10817

export const AVFABS = 10818

export const AVFNEG = 10819

export const AVFSQRT = 10820

export const AVFRINTN = 10821

export const AVFRINTP = 10822

export const AVFRINTM = 10823

export const AVFRINTZ = 10824

export const AVNEG = 10825

export const AVNOT = 10826

export const AVSHL = 10827

export const AVSHRN = 10828

export const AVSHRN2 = 10829

export const AVSLI = 10830

export const AVSQSHL = 10831

export const AVSSHL = 10832

export const AVUSHL = 10833

export const AVUQSHL = 10834

export const AVSRI = 10835

export const AVST1 = 10836

export const AVST2 = 10837

export const AVST3 = 10838

export const AVST4 = 10839

export const AVSUB = 10840

export const AVSMAX = 10841

export const AVSMIN = 10842

export const AVSMAXP = 10843

export const AVSMINP = 10844

export const AVTBL = 10845

export const AVTBX = 10846

export const AVTRN1 = 10847

export const AVTRN2 = 10848

export const AVUADDLV = 10849

export const AVUADDW = 10850

export const AVUADDW2 = 10851

export const AVUMAX = 10852

export const AVUMIN = 10853

export const AVUMAXP = 10854

export const AVUMINP = 10855

export const AVUSHLL = 10856

export const AVUSHLL2 = 10857

export const AVUSHR = 10858

export const AVSRSHR = 10859

export const AVSSHR = 10860

export const AVUSRA = 10861

export const AVUXTL = 10862

export const AVUXTL2 = 10863

export const AVXTN = 10864

export const AVXTN2 = 10865

export const AVSSHLL = 10866

export const AVSSHLL2 = 10867

export const AVSXTL = 10868

export const AVSXTL2 = 10869

export const AVSQXTN = 10870

export const AVSQXTN2 = 10871

export const AVSQXTUN = 10872

export const AVSQXTUN2 = 10873

export const AVUQXTN = 10874

export const AVUQXTN2 = 10875

export const AVFCVTZS = 10876

export const AVFCVTZU = 10877

export const AVSCVTF = 10878

export const AVUCVTF = 10879

export const AVFCVTN = 10880

export const AVFCVTN2 = 10881

export const AVFCVTL = 10882

export const AVFCVTL2 = 10883

export const AVUZP1 = 10884

export const AVUZP2 = 10885

export const AVXAR = 10886

export const AVZIP1 = 10887

export const AVZIP2 = 10888

export const AWFE = 10889

export const AWFI = 10890

export const AWORD = 10891

export const AYIELD = 10892

export const ABTI = 10893

export const APACIASP = 10894

export const AAUTIASP = 10895

export const APACIBSP = 10896

export const AAUTIBSP = 10897

export const AAUTIA1716 = 10898

export const AAUTIB1716 = 10899

export const ASVESTART = 10900

export const AB = obj::AJMP

export const ABL = obj::ACALL

// shift types
export const SHIFT_LL = 0 << 22

export const SHIFT_LR = 1 << 22

export const SHIFT_AR = 2 << 22

export const SHIFT_ROR = 3 << 22

// arrangement types
export const ARNG_8_B = 0

export const ARNG_16_B = 1

export const ARNG_1_D = 2

export const ARNG_4_H = 3

export const ARNG_8_H = 4

export const ARNG_2_S = 5

export const ARNG_4_S = 6

export const ARNG_2_D = 7

export const ARNG_1_Q = 8

export const ARNG_B = 9

export const ARNG_H = 10

export const ARNG_S = 11

export const ARNG_D = 12

export const ARNG_Q = 13

export const PRED_M = 14

export const PRED_Z = 15

//go:generate stringer -type SpecialOperand -trimprefix SPOP_
export type SpecialOperand = integer

// PRFM
export const SPOP_PLDL1_KEEP: SpecialOperand = 0

export const SPOP_BEGIN: SpecialOperand = 0

export const SPOP_PLDL1_STRM: SpecialOperand = 1

export const SPOP_PLDL2_KEEP: SpecialOperand = 2

export const SPOP_PLDL2_STRM: SpecialOperand = 3

export const SPOP_PLDL3_KEEP: SpecialOperand = 4

export const SPOP_PLDL3_STRM: SpecialOperand = 5

export const SPOP_PLIL1_KEEP: SpecialOperand = 6

export const SPOP_PLIL1_STRM: SpecialOperand = 7

export const SPOP_PLIL2_KEEP: SpecialOperand = 8

export const SPOP_PLIL2_STRM: SpecialOperand = 9

export const SPOP_PLIL3_KEEP: SpecialOperand = 10

export const SPOP_PLIL3_STRM: SpecialOperand = 11

export const SPOP_PSTL1_KEEP: SpecialOperand = 12

export const SPOP_PSTL1_STRM: SpecialOperand = 13

export const SPOP_PSTL2_KEEP: SpecialOperand = 14

export const SPOP_PSTL2_STRM: SpecialOperand = 15

export const SPOP_PSTL3_KEEP: SpecialOperand = 16

export const SPOP_PSTL3_STRM: SpecialOperand = 17

// VL
export const SPOP_V_LX2: SpecialOperand = 18

export const SPOP_V_LX4: SpecialOperand = 19

// TLBI
export const SPOP_VMALLE1_IS: SpecialOperand = 20

export const SPOP_VAE1_IS: SpecialOperand = 21

export const SPOP_ASIDE1_IS: SpecialOperand = 22

export const SPOP_VAAE1_IS: SpecialOperand = 23

export const SPOP_VALE1_IS: SpecialOperand = 24

export const SPOP_VAALE1_IS: SpecialOperand = 25

export const SPOP_VMALLE1: SpecialOperand = 26

export const SPOP_VAE1: SpecialOperand = 27

export const SPOP_ASIDE1: SpecialOperand = 28

export const SPOP_VAAE1: SpecialOperand = 29

export const SPOP_VALE1: SpecialOperand = 30

export const SPOP_VAALE1: SpecialOperand = 31

export const SPOP_IPAS2_E1_IS: SpecialOperand = 32

export const SPOP_IPAS2_LE1_IS: SpecialOperand = 33

export const SPOP_ALLE2_IS: SpecialOperand = 34

export const SPOP_VAE2_IS: SpecialOperand = 35

export const SPOP_ALLE1_IS: SpecialOperand = 36

export const SPOP_VALE2_IS: SpecialOperand = 37

export const SPOP_VMALLS12_E1_IS: SpecialOperand = 38

export const SPOP_IPAS2_E1: SpecialOperand = 39

export const SPOP_IPAS2_LE1: SpecialOperand = 40

export const SPOP_ALLE2: SpecialOperand = 41

export const SPOP_VAE2: SpecialOperand = 42

export const SPOP_ALLE1: SpecialOperand = 43

export const SPOP_VALE2: SpecialOperand = 44

export const SPOP_VMALLS12_E1: SpecialOperand = 45

export const SPOP_ALLE3_IS: SpecialOperand = 46

export const SPOP_VAE3_IS: SpecialOperand = 47

export const SPOP_VALE3_IS: SpecialOperand = 48

export const SPOP_ALLE3: SpecialOperand = 49

export const SPOP_VAE3: SpecialOperand = 50

export const SPOP_VALE3: SpecialOperand = 51

export const SPOP_VMALLE1_OS: SpecialOperand = 52

export const SPOP_VAE1_OS: SpecialOperand = 53

export const SPOP_ASIDE1_OS: SpecialOperand = 54

export const SPOP_VAAE1_OS: SpecialOperand = 55

export const SPOP_VALE1_OS: SpecialOperand = 56

export const SPOP_VAALE1_OS: SpecialOperand = 57

export const SPOP_RVAE1_IS: SpecialOperand = 58

export const SPOP_RVAAE1_IS: SpecialOperand = 59

export const SPOP_RVALE1_IS: SpecialOperand = 60

export const SPOP_RVAALE1_IS: SpecialOperand = 61

export const SPOP_RVAE1_OS: SpecialOperand = 62

export const SPOP_RVAAE1_OS: SpecialOperand = 63

export const SPOP_RVALE1_OS: SpecialOperand = 64

export const SPOP_RVAALE1_OS: SpecialOperand = 65

export const SPOP_RVAE1: SpecialOperand = 66

export const SPOP_RVAAE1: SpecialOperand = 67

export const SPOP_RVALE1: SpecialOperand = 68

export const SPOP_RVAALE1: SpecialOperand = 69

export const SPOP_RIPAS2_E1_IS: SpecialOperand = 70

export const SPOP_RIPAS2_LE1_IS: SpecialOperand = 71

export const SPOP_ALLE2_OS: SpecialOperand = 72

export const SPOP_VAE2_OS: SpecialOperand = 73

export const SPOP_ALLE1_OS: SpecialOperand = 74

export const SPOP_VALE2_OS: SpecialOperand = 75

export const SPOP_VMALLS12_E1_OS: SpecialOperand = 76

export const SPOP_RVAE2_IS: SpecialOperand = 77

export const SPOP_RVALE2_IS: SpecialOperand = 78

export const SPOP_IPAS2_E1_OS: SpecialOperand = 79

export const SPOP_RIPAS2_E1: SpecialOperand = 80

export const SPOP_RIPAS2_E1_OS: SpecialOperand = 81

export const SPOP_IPAS2_LE1_OS: SpecialOperand = 82

export const SPOP_RIPAS2_LE1: SpecialOperand = 83

export const SPOP_RIPAS2_LE1_OS: SpecialOperand = 84

export const SPOP_RVAE2_OS: SpecialOperand = 85

export const SPOP_RVALE2_OS: SpecialOperand = 86

export const SPOP_RVAE2: SpecialOperand = 87

export const SPOP_RVALE2: SpecialOperand = 88

export const SPOP_ALLE3_OS: SpecialOperand = 89

export const SPOP_VAE3_OS: SpecialOperand = 90

export const SPOP_VALE3_OS: SpecialOperand = 91

export const SPOP_RVAE3_IS: SpecialOperand = 92

export const SPOP_RVALE3_IS: SpecialOperand = 93

export const SPOP_RVAE3_OS: SpecialOperand = 94

export const SPOP_RVALE3_OS: SpecialOperand = 95

export const SPOP_RVAE3: SpecialOperand = 96

export const SPOP_RVALE3: SpecialOperand = 97

// DC
export const SPOP_IVAC: SpecialOperand = 98

export const SPOP_ISW: SpecialOperand = 99

export const SPOP_CSW: SpecialOperand = 100

export const SPOP_CISW: SpecialOperand = 101

export const SPOP_ZVA: SpecialOperand = 102

export const SPOP_CVAC: SpecialOperand = 103

export const SPOP_CVAU: SpecialOperand = 104

export const SPOP_CIVAC: SpecialOperand = 105

export const SPOP_IGVAC: SpecialOperand = 106

export const SPOP_IGSW: SpecialOperand = 107

export const SPOP_IGDVAC: SpecialOperand = 108

export const SPOP_IGDSW: SpecialOperand = 109

export const SPOP_CGSW: SpecialOperand = 110

export const SPOP_CGDSW: SpecialOperand = 111

export const SPOP_CIGSW: SpecialOperand = 112

export const SPOP_CIGDSW: SpecialOperand = 113

export const SPOP_GVA: SpecialOperand = 114

export const SPOP_GZVA: SpecialOperand = 115

export const SPOP_CGVAC: SpecialOperand = 116

export const SPOP_CGDVAC: SpecialOperand = 117

export const SPOP_CGVAP: SpecialOperand = 118

export const SPOP_CGDVAP: SpecialOperand = 119

export const SPOP_CGVADP: SpecialOperand = 120

export const SPOP_CGDVADP: SpecialOperand = 121

export const SPOP_CIGVAC: SpecialOperand = 122

export const SPOP_CIGDVAC: SpecialOperand = 123

export const SPOP_CVAP: SpecialOperand = 124

export const SPOP_CVADP: SpecialOperand = 125

// PSTATE fields
export const SPOP_DAIF_SET: SpecialOperand = 126

export const SPOP_DAIF_CLR: SpecialOperand = 127

// Condition code, EQ, NE, etc. Their relative order to EQ matters.
export const SPOP_EQ: SpecialOperand = 128

export const SPOP_NE: SpecialOperand = 129

export const SPOP_HS: SpecialOperand = 130

export const SPOP_LO: SpecialOperand = 131

export const SPOP_MI: SpecialOperand = 132

export const SPOP_PL: SpecialOperand = 133

export const SPOP_VS: SpecialOperand = 134

export const SPOP_VC: SpecialOperand = 135

export const SPOP_HI: SpecialOperand = 136

export const SPOP_LS: SpecialOperand = 137

export const SPOP_GE: SpecialOperand = 138

export const SPOP_LT: SpecialOperand = 139

export const SPOP_GT: SpecialOperand = 140

export const SPOP_LE: SpecialOperand = 141

export const SPOP_AL: SpecialOperand = 142

export const SPOP_NV: SpecialOperand = 143

// Branch Target Indicator (BTI) targets
export const SPOP_C: SpecialOperand = 144

export const SPOP_J: SpecialOperand = 145

export const SPOP_JC: SpecialOperand = 146

// Range PReFetch of Memory (RPRFM)
export const SPOP_PLDKEEP: SpecialOperand = 147

export const SPOP_PSTKEEP: SpecialOperand = 148

export const SPOP_PLDSTRM: SpecialOperand = 149

export const SPOP_PSTSTRM: SpecialOperand = 150

export const SPOP_END: SpecialOperand = 151
