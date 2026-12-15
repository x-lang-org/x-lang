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

// X 0.0.2 — src/cmd/internal/obj/arm64/a.out.x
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

//x:linkname arm64_dwarf_registers cmd/internal/obj/arm64.ARM64DWARFRegisters
// http://infocenter.arm.com/help/topic/com.arm.doc.ecm0665627/abi_sve_aadwarf_100985_0000_00_en.pdf
export let arm64_dwarf_registers: {int16: int16} = {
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

export const AADC: obj::As = 10255

export const AADCS: obj::As = 10256

export const AADCSW: obj::As = 10257

export const AADCW: obj::As = 10258

export const AADD: obj::As = 10259

export const AADDS: obj::As = 10260

export const AADDSW: obj::As = 10261

export const AADDW: obj::As = 10262

export const AADR: obj::As = 10263

export const AADRP: obj::As = 10264

export const AAESD: obj::As = 10265

export const AAESE: obj::As = 10266

export const AAESIMC: obj::As = 10267

export const AAESMC: obj::As = 10268

export const AAND: obj::As = 10269

export const AANDS: obj::As = 10270

export const AANDSW: obj::As = 10271

export const AANDW: obj::As = 10272

export const AASR: obj::As = 10273

export const AASRW: obj::As = 10274

export const AAT: obj::As = 10275

export const ABCC: obj::As = 10276

export const ABCS: obj::As = 10277

export const ABEQ: obj::As = 10278

export const ABFI: obj::As = 10279

export const ABFIW: obj::As = 10280

export const ABFM: obj::As = 10281

export const ABFMW: obj::As = 10282

export const ABFXIL: obj::As = 10283

export const ABFXILW: obj::As = 10284

export const ABGE: obj::As = 10285

export const ABGT: obj::As = 10286

export const ABHI: obj::As = 10287

export const ABHS: obj::As = 10288

export const ABIC: obj::As = 10289

export const ABICS: obj::As = 10290

export const ABICSW: obj::As = 10291

export const ABICW: obj::As = 10292

export const ABLE: obj::As = 10293

export const ABLO: obj::As = 10294

export const ABLS: obj::As = 10295

export const ABLT: obj::As = 10296

export const ABMI: obj::As = 10297

export const ABNE: obj::As = 10298

export const ABPL: obj::As = 10299

export const ABRK: obj::As = 10300

export const ABVC: obj::As = 10301

export const ABVS: obj::As = 10302

export const ACASAD: obj::As = 10303

export const ACASALB: obj::As = 10304

export const ACASALD: obj::As = 10305

export const ACASALH: obj::As = 10306

export const ACASALW: obj::As = 10307

export const ACASAW: obj::As = 10308

export const ACASB: obj::As = 10309

export const ACASD: obj::As = 10310

export const ACASH: obj::As = 10311

export const ACASLD: obj::As = 10312

export const ACASLW: obj::As = 10313

export const ACASPD: obj::As = 10314

export const ACASPW: obj::As = 10315

export const ACASW: obj::As = 10316

export const ACBNZ: obj::As = 10317

export const ACBNZW: obj::As = 10318

export const ACBZ: obj::As = 10319

export const ACBZW: obj::As = 10320

export const ACCMN: obj::As = 10321

export const ACCMNW: obj::As = 10322

export const ACCMP: obj::As = 10323

export const ACCMPW: obj::As = 10324

export const ACINC: obj::As = 10325

export const ACINCW: obj::As = 10326

export const ACINV: obj::As = 10327

export const ACINVW: obj::As = 10328

export const ACLREX: obj::As = 10329

export const ACLS: obj::As = 10330

export const ACLSW: obj::As = 10331

export const ACLZ: obj::As = 10332

export const ACLZW: obj::As = 10333

export const ACMN: obj::As = 10334

export const ACMNW: obj::As = 10335

export const ACMP: obj::As = 10336

export const ACMPW: obj::As = 10337

export const ACNEG: obj::As = 10338

export const ACNEGW: obj::As = 10339

export const ACRC32_B: obj::As = 10340

export const ACRC32_CB: obj::As = 10341

export const ACRC32_CH: obj::As = 10342

export const ACRC32_CW: obj::As = 10343

export const ACRC32_CX: obj::As = 10344

export const ACRC32_H: obj::As = 10345

export const ACRC32_W: obj::As = 10346

export const ACRC32_X: obj::As = 10347

export const ACSEL: obj::As = 10348

export const ACSELW: obj::As = 10349

export const ACSET: obj::As = 10350

export const ACSETM: obj::As = 10351

export const ACSETMW: obj::As = 10352

export const ACSETW: obj::As = 10353

export const ACSINC: obj::As = 10354

export const ACSINCW: obj::As = 10355

export const ACSINV: obj::As = 10356

export const ACSINVW: obj::As = 10357

export const ACSNEG: obj::As = 10358

export const ACSNEGW: obj::As = 10359

export const ADC: obj::As = 10360

export const ADCPS1: obj::As = 10361

export const ADCPS2: obj::As = 10362

export const ADCPS3: obj::As = 10363

export const ADMB: obj::As = 10364

export const ADRPS: obj::As = 10365

export const ADSB: obj::As = 10366

export const ADWORD: obj::As = 10367

export const AEON: obj::As = 10368

export const AEONW: obj::As = 10369

export const AEOR: obj::As = 10370

export const AEORW: obj::As = 10371

export const AERET: obj::As = 10372

export const AEXTR: obj::As = 10373

export const AEXTRW: obj::As = 10374

export const AFABSD: obj::As = 10375

export const AFABSS: obj::As = 10376

export const AFADDD: obj::As = 10377

export const AFADDS: obj::As = 10378

export const AFCCMPD: obj::As = 10379

export const AFCCMPED: obj::As = 10380

export const AFCCMPES: obj::As = 10381

export const AFCCMPS: obj::As = 10382

export const AFCMPD: obj::As = 10383

export const AFCMPED: obj::As = 10384

export const AFCMPES: obj::As = 10385

export const AFCMPS: obj::As = 10386

export const AFCSELD: obj::As = 10387

export const AFCSELS: obj::As = 10388

export const AFCVTDH: obj::As = 10389

export const AFCVTDS: obj::As = 10390

export const AFCVTHD: obj::As = 10391

export const AFCVTHS: obj::As = 10392

export const AFCVTSD: obj::As = 10393

export const AFCVTSH: obj::As = 10394

export const AFCVTZSD: obj::As = 10395

export const AFCVTZSDW: obj::As = 10396

export const AFCVTZSS: obj::As = 10397

export const AFCVTZSSW: obj::As = 10398

export const AFCVTZUD: obj::As = 10399

export const AFCVTZUDW: obj::As = 10400

export const AFCVTZUS: obj::As = 10401

export const AFCVTZUSW: obj::As = 10402

export const AFDIVD: obj::As = 10403

export const AFDIVS: obj::As = 10404

export const AFLDPD: obj::As = 10405

export const AFLDPQ: obj::As = 10406

export const AFLDPS: obj::As = 10407

export const AFMADDD: obj::As = 10408

export const AFMADDS: obj::As = 10409

export const AFMAXD: obj::As = 10410

export const AFMAXNMD: obj::As = 10411

export const AFMAXNMS: obj::As = 10412

export const AFMAXS: obj::As = 10413

export const AFMIND: obj::As = 10414

export const AFMINNMD: obj::As = 10415

export const AFMINNMS: obj::As = 10416

export const AFMINS: obj::As = 10417

export const AFMOVD: obj::As = 10418

export const AFMOVQ: obj::As = 10419

export const AFMOVS: obj::As = 10420

export const AFMSUBD: obj::As = 10421

export const AFMSUBS: obj::As = 10422

export const AFMULD: obj::As = 10423

export const AFMULS: obj::As = 10424

export const AFNEGD: obj::As = 10425

export const AFNEGS: obj::As = 10426

export const AFNMADDD: obj::As = 10427

export const AFNMADDS: obj::As = 10428

export const AFNMSUBD: obj::As = 10429

export const AFNMSUBS: obj::As = 10430

export const AFNMULD: obj::As = 10431

export const AFNMULS: obj::As = 10432

export const AFRINTAD: obj::As = 10433

export const AFRINTAS: obj::As = 10434

export const AFRINTID: obj::As = 10435

export const AFRINTIS: obj::As = 10436

export const AFRINTMD: obj::As = 10437

export const AFRINTMS: obj::As = 10438

export const AFRINTND: obj::As = 10439

export const AFRINTNS: obj::As = 10440

export const AFRINTPD: obj::As = 10441

export const AFRINTPS: obj::As = 10442

export const AFRINTXD: obj::As = 10443

export const AFRINTXS: obj::As = 10444

export const AFRINTZD: obj::As = 10445

export const AFRINTZS: obj::As = 10446

export const AFSQRTD: obj::As = 10447

export const AFSQRTS: obj::As = 10448

export const AFSTPD: obj::As = 10449

export const AFSTPQ: obj::As = 10450

export const AFSTPS: obj::As = 10451

export const AFSUBD: obj::As = 10452

export const AFSUBS: obj::As = 10453

export const AHINT: obj::As = 10454

export const AHLT: obj::As = 10455

export const AHVC: obj::As = 10456

export const AIC: obj::As = 10457

export const AISB: obj::As = 10458

export const ALDADDAB: obj::As = 10459

export const ALDADDAD: obj::As = 10460

export const ALDADDAH: obj::As = 10461

export const ALDADDALB: obj::As = 10462

export const ALDADDALD: obj::As = 10463

export const ALDADDALH: obj::As = 10464

export const ALDADDALW: obj::As = 10465

export const ALDADDAW: obj::As = 10466

export const ALDADDB: obj::As = 10467

export const ALDADDD: obj::As = 10468

export const ALDADDH: obj::As = 10469

export const ALDADDLB: obj::As = 10470

export const ALDADDLD: obj::As = 10471

export const ALDADDLH: obj::As = 10472

export const ALDADDLW: obj::As = 10473

export const ALDADDW: obj::As = 10474

export const ALDAR: obj::As = 10475

export const ALDARB: obj::As = 10476

export const ALDARH: obj::As = 10477

export const ALDARW: obj::As = 10478

export const ALDAXP: obj::As = 10479

export const ALDAXPW: obj::As = 10480

export const ALDAXR: obj::As = 10481

export const ALDAXRB: obj::As = 10482

export const ALDAXRH: obj::As = 10483

export const ALDAXRW: obj::As = 10484

export const ALDCLRAB: obj::As = 10485

export const ALDCLRAD: obj::As = 10486

export const ALDCLRAH: obj::As = 10487

export const ALDCLRALB: obj::As = 10488

export const ALDCLRALD: obj::As = 10489

export const ALDCLRALH: obj::As = 10490

export const ALDCLRALW: obj::As = 10491

export const ALDCLRAW: obj::As = 10492

export const ALDCLRB: obj::As = 10493

export const ALDCLRD: obj::As = 10494

export const ALDCLRH: obj::As = 10495

export const ALDCLRLB: obj::As = 10496

export const ALDCLRLD: obj::As = 10497

export const ALDCLRLH: obj::As = 10498

export const ALDCLRLW: obj::As = 10499

export const ALDCLRW: obj::As = 10500

export const ALDEORAB: obj::As = 10501

export const ALDEORAD: obj::As = 10502

export const ALDEORAH: obj::As = 10503

export const ALDEORALB: obj::As = 10504

export const ALDEORALD: obj::As = 10505

export const ALDEORALH: obj::As = 10506

export const ALDEORALW: obj::As = 10507

export const ALDEORAW: obj::As = 10508

export const ALDEORB: obj::As = 10509

export const ALDEORD: obj::As = 10510

export const ALDEORH: obj::As = 10511

export const ALDEORLB: obj::As = 10512

export const ALDEORLD: obj::As = 10513

export const ALDEORLH: obj::As = 10514

export const ALDEORLW: obj::As = 10515

export const ALDEORW: obj::As = 10516

export const ALDORAB: obj::As = 10517

export const ALDORAD: obj::As = 10518

export const ALDORAH: obj::As = 10519

export const ALDORALB: obj::As = 10520

export const ALDORALD: obj::As = 10521

export const ALDORALH: obj::As = 10522

export const ALDORALW: obj::As = 10523

export const ALDORAW: obj::As = 10524

export const ALDORB: obj::As = 10525

export const ALDORD: obj::As = 10526

export const ALDORH: obj::As = 10527

export const ALDORLB: obj::As = 10528

export const ALDORLD: obj::As = 10529

export const ALDORLH: obj::As = 10530

export const ALDORLW: obj::As = 10531

export const ALDORW: obj::As = 10532

export const ALDP: obj::As = 10533

export const ALDPSW: obj::As = 10534

export const ALDPW: obj::As = 10535

export const ALDXP: obj::As = 10536

export const ALDXPW: obj::As = 10537

export const ALDXR: obj::As = 10538

export const ALDXRB: obj::As = 10539

export const ALDXRH: obj::As = 10540

export const ALDXRW: obj::As = 10541

export const ALSL: obj::As = 10542

export const ALSLW: obj::As = 10543

export const ALSR: obj::As = 10544

export const ALSRW: obj::As = 10545

export const AMADD: obj::As = 10546

export const AMADDW: obj::As = 10547

export const AMNEG: obj::As = 10548

export const AMNEGW: obj::As = 10549

export const AMOVB: obj::As = 10550

export const AMOVBU: obj::As = 10551

export const AMOVD: obj::As = 10552

export const AMOVH: obj::As = 10553

export const AMOVHU: obj::As = 10554

export const AMOVK: obj::As = 10555

export const AMOVKW: obj::As = 10556

export const AMOVN: obj::As = 10557

export const AMOVNW: obj::As = 10558

export const AMOVP: obj::As = 10559

export const AMOVPD: obj::As = 10560

export const AMOVPQ: obj::As = 10561

export const AMOVPS: obj::As = 10562

export const AMOVPSW: obj::As = 10563

export const AMOVPW: obj::As = 10564

export const AMOVW: obj::As = 10565

export const AMOVWU: obj::As = 10566

export const AMOVZ: obj::As = 10567

export const AMOVZW: obj::As = 10568

export const AMRS: obj::As = 10569

export const AMSR: obj::As = 10570

export const AMSUB: obj::As = 10571

export const AMSUBW: obj::As = 10572

export const AMUL: obj::As = 10573

export const AMULW: obj::As = 10574

export const AMVN: obj::As = 10575

export const AMVNW: obj::As = 10576

export const ANEG: obj::As = 10577

export const ANEGS: obj::As = 10578

export const ANEGSW: obj::As = 10579

export const ANEGW: obj::As = 10580

export const ANGC: obj::As = 10581

export const ANGCS: obj::As = 10582

export const ANGCSW: obj::As = 10583

export const ANGCW: obj::As = 10584

export const ANOOP: obj::As = 10585

export const AORN: obj::As = 10586

export const AORNW: obj::As = 10587

export const AORR: obj::As = 10588

export const AORRW: obj::As = 10589

export const APRFM: obj::As = 10590

export const APRFUM: obj::As = 10591

export const ARBIT: obj::As = 10592

export const ARBITW: obj::As = 10593

export const AREM: obj::As = 10594

export const AREMW: obj::As = 10595

export const AREV: obj::As = 10596

export const AREV16: obj::As = 10597

export const AREV16_W: obj::As = 10598

export const AREV32: obj::As = 10599

export const AREVW: obj::As = 10600

export const AROR: obj::As = 10601

export const ARORW: obj::As = 10602

export const ARPRFM: obj::As = 10603

export const ASB: obj::As = 10604

export const ASBC: obj::As = 10605

export const ASBCS: obj::As = 10606

export const ASBCSW: obj::As = 10607

export const ASBCW: obj::As = 10608

export const ASBFIZ: obj::As = 10609

export const ASBFIZW: obj::As = 10610

export const ASBFM: obj::As = 10611

export const ASBFMW: obj::As = 10612

export const ASBFX: obj::As = 10613

export const ASBFXW: obj::As = 10614

export const ASCVTFD: obj::As = 10615

export const ASCVTFS: obj::As = 10616

export const ASCVTFWD: obj::As = 10617

export const ASCVTFWS: obj::As = 10618

export const ASDIV: obj::As = 10619

export const ASDIVW: obj::As = 10620

export const ASEV: obj::As = 10621

export const ASEVL: obj::As = 10622

export const ASHA1_C: obj::As = 10623

export const ASHA1_H: obj::As = 10624

export const ASHA1_M: obj::As = 10625

export const ASHA1_P: obj::As = 10626

export const ASHA1_SU0: obj::As = 10627

export const ASHA1_SU1: obj::As = 10628

export const ASHA256_H: obj::As = 10629

export const ASHA256_H2: obj::As = 10630

export const ASHA256_SU0: obj::As = 10631

export const ASHA256_SU1: obj::As = 10632

export const ASHA512_H: obj::As = 10633

export const ASHA512_H2: obj::As = 10634

export const ASHA512_SU0: obj::As = 10635

export const ASHA512_SU1: obj::As = 10636

export const ASMADDL: obj::As = 10637

export const ASMC: obj::As = 10638

export const ASMNEGL: obj::As = 10639

export const ASMSUBL: obj::As = 10640

export const ASMULH: obj::As = 10641

export const ASMULL: obj::As = 10642

export const ASTLR: obj::As = 10643

export const ASTLRB: obj::As = 10644

export const ASTLRH: obj::As = 10645

export const ASTLRW: obj::As = 10646

export const ASTLXP: obj::As = 10647

export const ASTLXPW: obj::As = 10648

export const ASTLXR: obj::As = 10649

export const ASTLXRB: obj::As = 10650

export const ASTLXRH: obj::As = 10651

export const ASTLXRW: obj::As = 10652

export const ASTP: obj::As = 10653

export const ASTPW: obj::As = 10654

export const ASTXP: obj::As = 10655

export const ASTXPW: obj::As = 10656

export const ASTXR: obj::As = 10657

export const ASTXRB: obj::As = 10658

export const ASTXRH: obj::As = 10659

export const ASTXRW: obj::As = 10660

export const ASUB: obj::As = 10661

export const ASUBS: obj::As = 10662

export const ASUBSW: obj::As = 10663

export const ASUBW: obj::As = 10664

export const ASVC: obj::As = 10665

export const ASWPAB: obj::As = 10666

export const ASWPAD: obj::As = 10667

export const ASWPAH: obj::As = 10668

export const ASWPALB: obj::As = 10669

export const ASWPALD: obj::As = 10670

export const ASWPALH: obj::As = 10671

export const ASWPALW: obj::As = 10672

export const ASWPAW: obj::As = 10673

export const ASWPB: obj::As = 10674

export const ASWPD: obj::As = 10675

export const ASWPH: obj::As = 10676

export const ASWPLB: obj::As = 10677

export const ASWPLD: obj::As = 10678

export const ASWPLH: obj::As = 10679

export const ASWPLW: obj::As = 10680

export const ASWPW: obj::As = 10681

export const ASXTB: obj::As = 10682

export const ASXTBW: obj::As = 10683

export const ASXTH: obj::As = 10684

export const ASXTHW: obj::As = 10685

export const ASXTW: obj::As = 10686

export const ASYS: obj::As = 10687

export const ASYSL: obj::As = 10688

export const ATBNZ: obj::As = 10689

export const ATBZ: obj::As = 10690

export const ATLBI: obj::As = 10691

export const ATST: obj::As = 10692

export const ATSTW: obj::As = 10693

export const AUBFIZ: obj::As = 10694

export const AUBFIZW: obj::As = 10695

export const AUBFM: obj::As = 10696

export const AUBFMW: obj::As = 10697

export const AUBFX: obj::As = 10698

export const AUBFXW: obj::As = 10699

export const AUCVTFD: obj::As = 10700

export const AUCVTFS: obj::As = 10701

export const AUCVTFWD: obj::As = 10702

export const AUCVTFWS: obj::As = 10703

export const AUDIV: obj::As = 10704

export const AUDIVW: obj::As = 10705

export const AUMADDL: obj::As = 10706

export const AUMNEGL: obj::As = 10707

export const AUMSUBL: obj::As = 10708

export const AUMULH: obj::As = 10709

export const AUMULL: obj::As = 10710

export const AUREM: obj::As = 10711

export const AUREMW: obj::As = 10712

export const AUXTB: obj::As = 10713

export const AUXTBW: obj::As = 10714

export const AUXTH: obj::As = 10715

export const AUXTHW: obj::As = 10716

export const AUXTW: obj::As = 10717

export const AVADD: obj::As = 10718

export const AVADDP: obj::As = 10719

export const AVSHADD: obj::As = 10720

export const AVSRHADD: obj::As = 10721

export const AVADDV: obj::As = 10722

export const AVFMAXV: obj::As = 10723

export const AVFMAXNMV: obj::As = 10724

export const AVFMINV: obj::As = 10725

export const AVFMINNMV: obj::As = 10726

export const AVSMAXV: obj::As = 10727

export const AVSMINV: obj::As = 10728

export const AVUMAXV: obj::As = 10729

export const AVUMINV: obj::As = 10730

export const AVAND: obj::As = 10731

export const AVBCAX: obj::As = 10732

export const AVBIF: obj::As = 10733

export const AVBIT: obj::As = 10734

export const AVBSL: obj::As = 10735

export const AVCMEQ: obj::As = 10736

export const AVCLS: obj::As = 10737

export const AVCLZ: obj::As = 10738

export const AVCMGE: obj::As = 10739

export const AVCMGT: obj::As = 10740

export const AVCMHI: obj::As = 10741

export const AVCMHS: obj::As = 10742

export const AVCMLE: obj::As = 10743

export const AVCMLT: obj::As = 10744

export const AVCMTST: obj::As = 10745

export const AVCNT: obj::As = 10746

export const AVDUP: obj::As = 10747

export const AVEOR: obj::As = 10748

export const AVEOR3: obj::As = 10749

export const AVEXT: obj::As = 10750

export const AVFMLA: obj::As = 10751

export const AVFMLS: obj::As = 10752

export const AVFCMEQ: obj::As = 10753

export const AVFCMGE: obj::As = 10754

export const AVFCMGT: obj::As = 10755

export const AVFCMLE: obj::As = 10756

export const AVFCMLT: obj::As = 10757

export const AVFADDP: obj::As = 10758

export const AVFADD: obj::As = 10759

export const AVFSUB: obj::As = 10760

export const AVFMUL: obj::As = 10761

export const AVFDIV: obj::As = 10762

export const AVFMAX: obj::As = 10763

export const AVFMAXNM: obj::As = 10764

export const AVFMAXP: obj::As = 10765

export const AVFMIN: obj::As = 10766

export const AVFMINNM: obj::As = 10767

export const AVFMINP: obj::As = 10768

export const AVFMAXNMP: obj::As = 10769

export const AVFMINNMP: obj::As = 10770

export const AVSQADD: obj::As = 10771

export const AVUQADD: obj::As = 10772

export const AVSQSUB: obj::As = 10773

export const AVSQABS: obj::As = 10774

export const AVSQNEG: obj::As = 10775

export const AVUQSUB: obj::As = 10776

export const AVUHADD: obj::As = 10777

export const AVURHADD: obj::As = 10778

export const AVMUL: obj::As = 10779

export const AVMLA: obj::As = 10780

export const AVMLS: obj::As = 10781

export const AVLD1: obj::As = 10782

export const AVLD1_R: obj::As = 10783

export const AVLD2: obj::As = 10784

export const AVLD2_R: obj::As = 10785

export const AVLD3: obj::As = 10786

export const AVLD3_R: obj::As = 10787

export const AVLD4: obj::As = 10788

export const AVLD4_R: obj::As = 10789

export const AVMOV: obj::As = 10790

export const AVMOVD: obj::As = 10791

export const AVMOVI: obj::As = 10792

export const AVMOVQ: obj::As = 10793

export const AVMOVS: obj::As = 10794

export const AVORR: obj::As = 10795

export const AVORN: obj::As = 10796

export const AVBIC: obj::As = 10797

export const AVPMULL: obj::As = 10798

export const AVPMULL2: obj::As = 10799

export const AVSMLAL: obj::As = 10800

export const AVSMLAL2: obj::As = 10801

export const AVSMLSL: obj::As = 10802

export const AVSMLSL2: obj::As = 10803

export const AVSMULL: obj::As = 10804

export const AVSMULL2: obj::As = 10805

export const AVUMLAL: obj::As = 10806

export const AVUMLAL2: obj::As = 10807

export const AVUMLSL: obj::As = 10808

export const AVUMLSL2: obj::As = 10809

export const AVUMULL: obj::As = 10810

export const AVUMULL2: obj::As = 10811

export const AVRAX1: obj::As = 10812

export const AVRBIT: obj::As = 10813

export const AVREV16: obj::As = 10814

export const AVREV32: obj::As = 10815

export const AVREV64: obj::As = 10816

export const AVABS: obj::As = 10817

export const AVFABS: obj::As = 10818

export const AVFNEG: obj::As = 10819

export const AVFSQRT: obj::As = 10820

export const AVFRINTN: obj::As = 10821

export const AVFRINTP: obj::As = 10822

export const AVFRINTM: obj::As = 10823

export const AVFRINTZ: obj::As = 10824

export const AVNEG: obj::As = 10825

export const AVNOT: obj::As = 10826

export const AVSHL: obj::As = 10827

export const AVSHRN: obj::As = 10828

export const AVSHRN2: obj::As = 10829

export const AVSLI: obj::As = 10830

export const AVSQSHL: obj::As = 10831

export const AVSSHL: obj::As = 10832

export const AVUSHL: obj::As = 10833

export const AVUQSHL: obj::As = 10834

export const AVSRI: obj::As = 10835

export const AVST1: obj::As = 10836

export const AVST2: obj::As = 10837

export const AVST3: obj::As = 10838

export const AVST4: obj::As = 10839

export const AVSUB: obj::As = 10840

export const AVSMAX: obj::As = 10841

export const AVSMIN: obj::As = 10842

export const AVSMAXP: obj::As = 10843

export const AVSMINP: obj::As = 10844

export const AVTBL: obj::As = 10845

export const AVTBX: obj::As = 10846

export const AVTRN1: obj::As = 10847

export const AVTRN2: obj::As = 10848

export const AVUADDLV: obj::As = 10849

export const AVUADDW: obj::As = 10850

export const AVUADDW2: obj::As = 10851

export const AVUMAX: obj::As = 10852

export const AVUMIN: obj::As = 10853

export const AVUMAXP: obj::As = 10854

export const AVUMINP: obj::As = 10855

export const AVUSHLL: obj::As = 10856

export const AVUSHLL2: obj::As = 10857

export const AVUSHR: obj::As = 10858

export const AVSRSHR: obj::As = 10859

export const AVSSHR: obj::As = 10860

export const AVUSRA: obj::As = 10861

export const AVUXTL: obj::As = 10862

export const AVUXTL2: obj::As = 10863

export const AVXTN: obj::As = 10864

export const AVXTN2: obj::As = 10865

export const AVSSHLL: obj::As = 10866

export const AVSSHLL2: obj::As = 10867

export const AVSXTL: obj::As = 10868

export const AVSXTL2: obj::As = 10869

export const AVSQXTN: obj::As = 10870

export const AVSQXTN2: obj::As = 10871

export const AVSQXTUN: obj::As = 10872

export const AVSQXTUN2: obj::As = 10873

export const AVUQXTN: obj::As = 10874

export const AVUQXTN2: obj::As = 10875

export const AVFCVTZS: obj::As = 10876

export const AVFCVTZU: obj::As = 10877

export const AVSCVTF: obj::As = 10878

export const AVUCVTF: obj::As = 10879

export const AVFCVTN: obj::As = 10880

export const AVFCVTN2: obj::As = 10881

export const AVFCVTL: obj::As = 10882

export const AVFCVTL2: obj::As = 10883

export const AVUZP1: obj::As = 10884

export const AVUZP2: obj::As = 10885

export const AVXAR: obj::As = 10886

export const AVZIP1: obj::As = 10887

export const AVZIP2: obj::As = 10888

export const AWFE: obj::As = 10889

export const AWFI: obj::As = 10890

export const AWORD: obj::As = 10891

export const AYIELD: obj::As = 10892

export const ABTI: obj::As = 10893

export const APACIASP: obj::As = 10894

export const AAUTIASP: obj::As = 10895

export const APACIBSP: obj::As = 10896

export const AAUTIBSP: obj::As = 10897

export const AAUTIA1716: obj::As = 10898

export const AAUTIB1716: obj::As = 10899

export const ASVESTART: obj::As = 10900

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

//x:generate stringer -type SpecialOperand -trimprefix SPOP_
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
