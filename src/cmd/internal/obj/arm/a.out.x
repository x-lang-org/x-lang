// Inferno utils/5c/5.out.h
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/5c/5.out.h
//
//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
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

// X 0.0.3 — src/cmd/internal/obj/arm/a.out.x
module arm

import cmd.internal.obj

export const NSNAME = 8

export const NSYM = 50

export const NREG = 16

// -1 disables use of REGARG
export const REGARG = -1

export const REG_R0 = 3072

export const REG_R1 = 3073

export const REG_R2 = 3074

export const REG_R3 = 3075

export const REG_R4 = 3076

export const REG_R5 = 3077

export const REG_R6 = 3078

export const REG_R7 = 3079

export const REG_R8 = 3080

export const REG_R9 = 3081

export const REG_R10 = 3082

export const REG_R11 = 3083

export const REG_R12 = 3084

export const REG_R13 = 3085

export const REG_R14 = 3086

export const REG_R15 = 3087

export const REG_F0 = 3088

export const REG_F1 = 3089

export const REG_F2 = 3090

export const REG_F3 = 3091

export const REG_F4 = 3092

export const REG_F5 = 3093

export const REG_F6 = 3094

export const REG_F7 = 3095

export const REG_F8 = 3096

export const REG_F9 = 3097

export const REG_F10 = 3098

export const REG_F11 = 3099

export const REG_F12 = 3100

export const REG_F13 = 3101

export const REG_F14 = 3102

export const REG_F15 = 3103

export const REG_FPSR = 3104

export const REG_FPCR = 3105

export const REG_CPSR = 3106

export const REG_SPSR = 3107

export const REGRET = REG_R0

// compiler allocates R1 up as temps
// compiler allocates register variables R3 up
// compiler allocates external registers R10 down
export const REGEXT = REG_R10

// these two registers are declared in runtime.h
export const REGG = REGEXT - 0

export const REGM = REGEXT - 1

export const REGCTXT = REG_R7

export const REGTMP = REG_R11

export const REGSP = REG_R13

export const REGLINK = REG_R14

export const REGPC = REG_R15

export const NFREG = 16

// compiler allocates register variables F0 up
// compiler allocates external registers F7 down
export const FREGRET = REG_F0

export const FREGEXT = REG_F7

export const FREGTMP = REG_F15

// http://infocenter.arm.com/help/topic/com.arm.doc.ihi0040b/IHI0040B_aadwarf.pdf
export let mutable armdwarf_registers = ({int16: int16})::new()

function init() {
    let f = function(from: int16, to: int16, base: int16, step: int16) {
        {
            let mutable r = from
            while r <= to {
                armdwarf_registers[r] = step * (r - from) + base
                r += 1
            }
        }
    }
    f(REG_R0, REG_R15, 0, 1)
    f(REG_F0, REG_F15, 64, 2)
}

export const REG_SPECIAL = 3584

export const REG_MB_SY = 3585

export const REG_MB_ST = 3586

export const REG_MB_ISH = 3587

export const REG_MB_ISHST = 3588

export const REG_MB_NSH = 3589

export const REG_MB_NSHST = 3590

export const REG_MB_OSH = 3591

export const REG_MB_OSHST = 3592

export const MAXREG = 3593

export const C_NONE = 0

export const C_REG = 1

export const C_REGREG = 2

export const C_REGREG2 = 3

export const C_REGLIST = 4

export const C_SHIFT = 5

export const C_SHIFTADDR = 6

export const C_FREG = 7

export const C_PSR = 8

export const C_FCR = 9

export const C_SPR = 10

export const C_RCON = 11

export const C_NCON = 12

export const C_RCON2_A = 13

export const C_RCON2_S = 14

export const C_SCON = 15

export const C_LCON = 16

export const C_LCONADDR = 17

export const C_ZFCON = 18

export const C_SFCON = 19

export const C_LFCON = 20

export const C_RACON = 21

export const C_LACON = 22

export const C_SBRA = 23

export const C_LBRA = 24

export const C_HAUTO = 25

export const C_FAUTO = 26

export const C_HFAUTO = 27

export const C_SAUTO = 28

export const C_LAUTO = 29

export const C_HOREG = 30

export const C_FOREG = 31

export const C_HFOREG = 32

export const C_SOREG = 33

export const C_ROREG = 34

export const C_SROREG = 35

export const C_LOREG = 36

export const C_PC = 37

export const C_SP = 38

export const C_HREG = 39

export const C_ADDR = 40

// TLS "var" in local exec mode: will become a constant offset from
// thread local base that is ultimately chosen by the program linker.
export const C_TLS_LE = 41

// TLS "var" in initial exec mode: will become a memory address (chosen
// by the program linker) that the dynamic linker will fill with the
// offset from the thread local base.
export const C_TLS_IE = 42

export const C_TEXTSIZE = 43

export const C_GOK = 44

export const C_NCLASS = 45

export const AAND: obj::As = 4111

export const AEOR: obj::As = 4112

export const ASUB: obj::As = 4113

export const ARSB: obj::As = 4114

export const AADD: obj::As = 4115

export const AADC: obj::As = 4116

export const ASBC: obj::As = 4117

export const ARSC: obj::As = 4118

export const ATST: obj::As = 4119

export const ATEQ: obj::As = 4120

export const ACMP: obj::As = 4121

export const ACMN: obj::As = 4122

export const AORR: obj::As = 4123

export const ABIC: obj::As = 4124

export const AMVN: obj::As = 4125

// Do not reorder or fragment the conditional branch
// opcodes, or the predication code will break
export const ABEQ: obj::As = 4126

export const ABNE: obj::As = 4127

export const ABCS: obj::As = 4128

export const ABHS: obj::As = 4129

export const ABCC: obj::As = 4130

export const ABLO: obj::As = 4131

export const ABMI: obj::As = 4132

export const ABPL: obj::As = 4133

export const ABVS: obj::As = 4134

export const ABVC: obj::As = 4135

export const ABHI: obj::As = 4136

export const ABLS: obj::As = 4137

export const ABGE: obj::As = 4138

export const ABLT: obj::As = 4139

export const ABGT: obj::As = 4140

export const ABLE: obj::As = 4141

export const AMOVWD: obj::As = 4142

export const AMOVWF: obj::As = 4143

export const AMOVDW: obj::As = 4144

export const AMOVFW: obj::As = 4145

export const AMOVFD: obj::As = 4146

export const AMOVDF: obj::As = 4147

export const AMOVF: obj::As = 4148

export const AMOVD: obj::As = 4149

export const ACMPF: obj::As = 4150

export const ACMPD: obj::As = 4151

export const AADDF: obj::As = 4152

export const AADDD: obj::As = 4153

export const ASUBF: obj::As = 4154

export const ASUBD: obj::As = 4155

export const AMULF: obj::As = 4156

export const AMULD: obj::As = 4157

export const ANMULF: obj::As = 4158

export const ANMULD: obj::As = 4159

export const AMULAF: obj::As = 4160

export const AMULAD: obj::As = 4161

export const ANMULAF: obj::As = 4162

export const ANMULAD: obj::As = 4163

export const AMULSF: obj::As = 4164

export const AMULSD: obj::As = 4165

export const ANMULSF: obj::As = 4166

export const ANMULSD: obj::As = 4167

export const AFMULAF: obj::As = 4168

export const AFMULAD: obj::As = 4169

export const AFNMULAF: obj::As = 4170

export const AFNMULAD: obj::As = 4171

export const AFMULSF: obj::As = 4172

export const AFMULSD: obj::As = 4173

export const AFNMULSF: obj::As = 4174

export const AFNMULSD: obj::As = 4175

export const ADIVF: obj::As = 4176

export const ADIVD: obj::As = 4177

export const ASQRTF: obj::As = 4178

export const ASQRTD: obj::As = 4179

export const AABSF: obj::As = 4180

export const AABSD: obj::As = 4181

export const ANEGF: obj::As = 4182

export const ANEGD: obj::As = 4183

export const ASRL: obj::As = 4184

export const ASRA: obj::As = 4185

export const ASLL: obj::As = 4186

export const AMULU: obj::As = 4187

export const ADIVU: obj::As = 4188

export const AMUL: obj::As = 4189

export const AMMUL: obj::As = 4190

export const ADIV: obj::As = 4191

export const AMOD: obj::As = 4192

export const AMODU: obj::As = 4193

export const ADIVHW: obj::As = 4194

export const ADIVUHW: obj::As = 4195

export const AMOVB: obj::As = 4196

export const AMOVBS: obj::As = 4197

export const AMOVBU: obj::As = 4198

export const AMOVH: obj::As = 4199

export const AMOVHS: obj::As = 4200

export const AMOVHU: obj::As = 4201

export const AMOVW: obj::As = 4202

export const AMOVM: obj::As = 4203

export const ASWPBU: obj::As = 4204

export const ASWPW: obj::As = 4205

export const ARFE: obj::As = 4206

export const ASWI: obj::As = 4207

export const AMULA: obj::As = 4208

export const AMULS: obj::As = 4209

export const AMMULA: obj::As = 4210

export const AMMULS: obj::As = 4211

export const AWORD: obj::As = 4212

export const AMULL: obj::As = 4213

export const AMULAL: obj::As = 4214

export const AMULLU: obj::As = 4215

export const AMULALU: obj::As = 4216

export const ABX: obj::As = 4217

export const ABXRET: obj::As = 4218

export const ADWORD: obj::As = 4219

export const ALDREX: obj::As = 4220

export const ASTREX: obj::As = 4221

export const ALDREXD: obj::As = 4222

export const ALDREXB: obj::As = 4223

export const ASTREXD: obj::As = 4224

export const ASTREXB: obj::As = 4225

export const ADMB: obj::As = 4226

export const APLD: obj::As = 4227

export const ACLZ: obj::As = 4228

export const AREV: obj::As = 4229

export const AREV16: obj::As = 4230

export const AREVSH: obj::As = 4231

export const ARBIT: obj::As = 4232

export const AXTAB: obj::As = 4233

export const AXTAH: obj::As = 4234

export const AXTABU: obj::As = 4235

export const AXTAHU: obj::As = 4236

export const ABFX: obj::As = 4237

export const ABFXU: obj::As = 4238

export const ABFC: obj::As = 4239

export const ABFI: obj::As = 4240

export const AMULWT: obj::As = 4241

export const AMULWB: obj::As = 4242

export const AMULBB: obj::As = 4243

export const AMULAWT: obj::As = 4244

export const AMULAWB: obj::As = 4245

export const AMULABB: obj::As = 4246

export const AMRC: obj::As = 4247

export const ALAST: obj::As = 4248

// aliases
export const AB = obj::AJMP

export const ABL = obj::ACALL

export const C_SCOND = (1 << 4) - 1

export const C_SBIT = 1 << 4

export const C_PBIT = 1 << 5

export const C_WBIT = 1 << 6

export const C_FBIT = 1 << 7

export const C_UBIT = 1 << 7

// These constants are the ARM condition codes encodings,
// XORed with 14 so that C_SCOND_NONE has value 0,
// so that a zeroed Prog.scond means "always execute".
export const C_SCOND_XOR = 14

export const C_SCOND_EQ = 0 ^ C_SCOND_XOR

export const C_SCOND_NE = 1 ^ C_SCOND_XOR

export const C_SCOND_HS = 2 ^ C_SCOND_XOR

export const C_SCOND_LO = 3 ^ C_SCOND_XOR

export const C_SCOND_MI = 4 ^ C_SCOND_XOR

export const C_SCOND_PL = 5 ^ C_SCOND_XOR

export const C_SCOND_VS = 6 ^ C_SCOND_XOR

export const C_SCOND_VC = 7 ^ C_SCOND_XOR

export const C_SCOND_HI = 8 ^ C_SCOND_XOR

export const C_SCOND_LS = 9 ^ C_SCOND_XOR

export const C_SCOND_GE = 10 ^ C_SCOND_XOR

export const C_SCOND_LT = 11 ^ C_SCOND_XOR

export const C_SCOND_GT = 12 ^ C_SCOND_XOR

export const C_SCOND_LE = 13 ^ C_SCOND_XOR

export const C_SCOND_NONE = 14 ^ C_SCOND_XOR

export const C_SCOND_NV = 15 ^ C_SCOND_XOR

// D_SHIFT type
export const SHIFT_LL = 0 << 5

export const SHIFT_LR = 1 << 5

export const SHIFT_AR = 2 << 5

export const SHIFT_RR = 3 << 5
