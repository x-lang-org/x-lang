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

// X 0.0.2 — src/cmd/internal/obj/ppc64/a.out.x
module ppc64

import cmd.internal.obj

export const NSNAME = 8

export const NSYM = 50

export const NREG = 32

export const NFREG = 32

// RBasePPC64 = 4096
// R0=4096 ... R31=4127
export const REG_R0 = 4096

export const REG_R1 = 4097

export const REG_R2 = 4098

export const REG_R3 = 4099

export const REG_R4 = 4100

export const REG_R5 = 4101

export const REG_R6 = 4102

export const REG_R7 = 4103

export const REG_R8 = 4104

export const REG_R9 = 4105

export const REG_R10 = 4106

export const REG_R11 = 4107

export const REG_R12 = 4108

export const REG_R13 = 4109

export const REG_R14 = 4110

export const REG_R15 = 4111

export const REG_R16 = 4112

export const REG_R17 = 4113

export const REG_R18 = 4114

export const REG_R19 = 4115

export const REG_R20 = 4116

export const REG_R21 = 4117

export const REG_R22 = 4118

export const REG_R23 = 4119

export const REG_R24 = 4120

export const REG_R25 = 4121

export const REG_R26 = 4122

export const REG_R27 = 4123

export const REG_R28 = 4124

export const REG_R29 = 4125

export const REG_R30 = 4126

export const REG_R31 = 4127

// CR bits. Use Book 1, chapter 2 naming for bits. Keep aligned to 32
export const REG_CR0_LT = 4128

export const REG_CR0_GT = 4129

export const REG_CR0_EQ = 4130

export const REG_CR0_SO = 4131

export const REG_CR1_LT = 4132

export const REG_CR1_GT = 4133

export const REG_CR1_EQ = 4134

export const REG_CR1_SO = 4135

export const REG_CR2_LT = 4136

export const REG_CR2_GT = 4137

export const REG_CR2_EQ = 4138

export const REG_CR2_SO = 4139

export const REG_CR3_LT = 4140

export const REG_CR3_GT = 4141

export const REG_CR3_EQ = 4142

export const REG_CR3_SO = 4143

export const REG_CR4_LT = 4144

export const REG_CR4_GT = 4145

export const REG_CR4_EQ = 4146

export const REG_CR4_SO = 4147

export const REG_CR5_LT = 4148

export const REG_CR5_GT = 4149

export const REG_CR5_EQ = 4150

export const REG_CR5_SO = 4151

export const REG_CR6_LT = 4152

export const REG_CR6_GT = 4153

export const REG_CR6_EQ = 4154

export const REG_CR6_SO = 4155

export const REG_CR7_LT = 4156

export const REG_CR7_GT = 4157

export const REG_CR7_EQ = 4158

export const REG_CR7_SO = 4159

// Align FPR and VSR vectors such that when masked with 0x3F they produce
// an equivalent VSX register.
// F0=4160 ... F31=4191
export const REG_F0 = 4160

export const REG_F1 = 4161

export const REG_F2 = 4162

export const REG_F3 = 4163

export const REG_F4 = 4164

export const REG_F5 = 4165

export const REG_F6 = 4166

export const REG_F7 = 4167

export const REG_F8 = 4168

export const REG_F9 = 4169

export const REG_F10 = 4170

export const REG_F11 = 4171

export const REG_F12 = 4172

export const REG_F13 = 4173

export const REG_F14 = 4174

export const REG_F15 = 4175

export const REG_F16 = 4176

export const REG_F17 = 4177

export const REG_F18 = 4178

export const REG_F19 = 4179

export const REG_F20 = 4180

export const REG_F21 = 4181

export const REG_F22 = 4182

export const REG_F23 = 4183

export const REG_F24 = 4184

export const REG_F25 = 4185

export const REG_F26 = 4186

export const REG_F27 = 4187

export const REG_F28 = 4188

export const REG_F29 = 4189

export const REG_F30 = 4190

export const REG_F31 = 4191

// V0=4192 ... V31=4223
export const REG_V0 = 4192

export const REG_V1 = 4193

export const REG_V2 = 4194

export const REG_V3 = 4195

export const REG_V4 = 4196

export const REG_V5 = 4197

export const REG_V6 = 4198

export const REG_V7 = 4199

export const REG_V8 = 4200

export const REG_V9 = 4201

export const REG_V10 = 4202

export const REG_V11 = 4203

export const REG_V12 = 4204

export const REG_V13 = 4205

export const REG_V14 = 4206

export const REG_V15 = 4207

export const REG_V16 = 4208

export const REG_V17 = 4209

export const REG_V18 = 4210

export const REG_V19 = 4211

export const REG_V20 = 4212

export const REG_V21 = 4213

export const REG_V22 = 4214

export const REG_V23 = 4215

export const REG_V24 = 4216

export const REG_V25 = 4217

export const REG_V26 = 4218

export const REG_V27 = 4219

export const REG_V28 = 4220

export const REG_V29 = 4221

export const REG_V30 = 4222

export const REG_V31 = 4223

// VS0=4224 ... VS63=4287
export const REG_VS0 = 4224

export const REG_VS1 = 4225

export const REG_VS2 = 4226

export const REG_VS3 = 4227

export const REG_VS4 = 4228

export const REG_VS5 = 4229

export const REG_VS6 = 4230

export const REG_VS7 = 4231

export const REG_VS8 = 4232

export const REG_VS9 = 4233

export const REG_VS10 = 4234

export const REG_VS11 = 4235

export const REG_VS12 = 4236

export const REG_VS13 = 4237

export const REG_VS14 = 4238

export const REG_VS15 = 4239

export const REG_VS16 = 4240

export const REG_VS17 = 4241

export const REG_VS18 = 4242

export const REG_VS19 = 4243

export const REG_VS20 = 4244

export const REG_VS21 = 4245

export const REG_VS22 = 4246

export const REG_VS23 = 4247

export const REG_VS24 = 4248

export const REG_VS25 = 4249

export const REG_VS26 = 4250

export const REG_VS27 = 4251

export const REG_VS28 = 4252

export const REG_VS29 = 4253

export const REG_VS30 = 4254

export const REG_VS31 = 4255

export const REG_VS32 = 4256

export const REG_VS33 = 4257

export const REG_VS34 = 4258

export const REG_VS35 = 4259

export const REG_VS36 = 4260

export const REG_VS37 = 4261

export const REG_VS38 = 4262

export const REG_VS39 = 4263

export const REG_VS40 = 4264

export const REG_VS41 = 4265

export const REG_VS42 = 4266

export const REG_VS43 = 4267

export const REG_VS44 = 4268

export const REG_VS45 = 4269

export const REG_VS46 = 4270

export const REG_VS47 = 4271

export const REG_VS48 = 4272

export const REG_VS49 = 4273

export const REG_VS50 = 4274

export const REG_VS51 = 4275

export const REG_VS52 = 4276

export const REG_VS53 = 4277

export const REG_VS54 = 4278

export const REG_VS55 = 4279

export const REG_VS56 = 4280

export const REG_VS57 = 4281

export const REG_VS58 = 4282

export const REG_VS59 = 4283

export const REG_VS60 = 4284

export const REG_VS61 = 4285

export const REG_VS62 = 4286

export const REG_VS63 = 4287

export const REG_CR0 = 4288

export const REG_CR1 = 4289

export const REG_CR2 = 4290

export const REG_CR3 = 4291

export const REG_CR4 = 4292

export const REG_CR5 = 4293

export const REG_CR6 = 4294

export const REG_CR7 = 4295

// MMA accumulator registers, these shadow VSR 0-31
// e.g MMAx shadows VSRx*4-VSRx*4+3 or
// MMA0 shadows VSR0-VSR3
export const REG_A0 = 4296

export const REG_A1 = 4297

export const REG_A2 = 4298

export const REG_A3 = 4299

export const REG_A4 = 4300

export const REG_A5 = 4301

export const REG_A6 = 4302

export const REG_A7 = 4303

export const REG_MSR = 4304

export const REG_FPSCR = 4305

export const REG_CR = 4306

export const REG_SPECIAL = REG_CR0

export const REG_CRBIT0 = REG_CR0_LT

export const REG_SPR0 = obj::R_BASE_PPC64 + 1024

export const REG_XER = REG_SPR0 + 1

export const REG_LR = REG_SPR0 + 8

export const REG_CTR = REG_SPR0 + 9

export const REGZERO = REG_R0

export const REGSP = REG_R1

export const REGSB = REG_R2

export const REGRET = REG_R3

export const REGARG = -1

export const REGRT1 = REG_R20

export const REGRT2 = REG_R21

export const REGMIN = REG_R7

export const REGCTXT = REG_R11

export const REGTLS = REG_R13

export const REGMAX = REG_R27

export const REGEXT = REG_R30

export const REGG = REG_R30

export const REGTMP = REG_R31

export const FREGRET = REG_F0

export const FREGMIN = REG_F17

export const FREGMAX = REG_F26

export const FREGEXT = REG_F26

// OpenPOWER ABI for Linux Supplement Power Architecture 64-Bit ELF V2 ABI
// https://openpowerfoundation.org/?resource_lib=64-bit-elf-v2-abi-specification-power-architecture
export let mutable ppc64_dwarf_registers = ({int16: int16})::new()

function init() {
    let f = function(from: int16, to: int16, base: int16) {
        {
            let mutable r = from
            while r <= to {
                ppc64_dwarf_registers[r] = r - from + base
                r += 1
            }
        }
    }
    f(REG_R0, REG_R31, 0)
    f(REG_F0, REG_F31, 32)
    f(REG_V0, REG_V31, 77)
    f(REG_CR0, REG_CR7, 68)
    f(REG_VS0, REG_VS31, 32)
    f(REG_VS32, REG_VS63, 77)
    ppc64_dwarf_registers[REG_LR] = 65
    ppc64_dwarf_registers[REG_CTR] = 66
    ppc64_dwarf_registers[REG_XER] = 76
}

// GENERAL:
// compiler allocates R3 up as temps
// compiler allocates register variables R7-R27
// compiler allocates external registers R30 down
// compiler allocates register variables F17-F26
// compiler allocates external registers F26 down
export const BIG = 32768 - 8

// mark flags
export const LABEL = 1 << 0

export const LEAF = 1 << 1

export const FLOAT = 1 << 2

export const BRANCH = 1 << 3

export const LOAD = 1 << 4

export const FCMP = 1 << 5

export const SYNC = 1 << 6

export const LIST = 1 << 7

export const FOLL = 1 << 8

export const NOSCHED = 1 << 9

export const PFX_X64_B = 1 << 10

export const BI_CR0 = 0

export const BI_CR1 = 4

export const BI_CR2 = 8

export const BI_CR3 = 12

export const BI_CR4 = 16

export const BI_CR5 = 20

export const BI_CR6 = 24

export const BI_CR7 = 28

export const BI_LT = 0

export const BI_GT = 1

export const BI_EQ = 2

export const BI_FU = 3

export const BO_ALWAYS = 20

export const BO_BCTR = 16

export const BO_NOTBCTR = 18

export const BO_BCR = 12

export const BO_BCRBCTR = 8

export const BO_NOTBCR = 4

export const C_COND_LT = 0

export const C_COND_GT = 1

export const C_COND_EQ = 2

export const C_COND_SO = 3

export const C_NONE = 0

export const C_REGP = 1

export const C_REG = 2

export const C_FREGP = 3

export const C_FREG = 4

export const C_VREG = 5

export const C_VSREGP = 6

export const C_VSREG = 7

export const C_CREG = 8

export const C_CRBIT = 9

export const C_SPR = 10

export const C_AREG = 11

export const C_ZCON = 12

export const C_U1_CON = 13

export const C_U2_CON = 14

export const C_U3_CON = 15

export const C_U4_CON = 16

export const C_U5_CON = 17

export const C_U8_CON = 18

export const C_U15_CON = 19

export const C_S16_CON = 20

export const C_U16_CON = 21

export const C_16_CON = 22

export const C_U31_CON = 23

export const C_S32_CON = 24

export const C_U32_CON = 25

export const C_32_CON = 26

export const C_S34_CON = 27

export const C_64_CON = 28

export const C_SACON = 29

export const C_LACON = 30

export const C_DACON = 31

export const C_BRA = 32

export const C_BRAPIC = 33

export const C_ZOREG = 34

export const C_SOREG = 35

export const C_LOREG = 36

export const C_XOREG = 37

export const C_FPSCR = 38

export const C_LR = 39

export const C_CTR = 40

export const C_ANY = 41

export const C_GOK = 42

export const C_ADDR = 43

export const C_TLS_LE = 44

export const C_TLS_IE = 45

export const C_TEXTSIZE = 46

export const C_NCLASS = 47

export const AADD: obj::As = 8207

export const AADDCC: obj::As = 8208

export const AADDIS: obj::As = 8209

export const AADDV: obj::As = 8210

export const AADDVCC: obj::As = 8211

export const AADDC: obj::As = 8212

export const AADDCCC: obj::As = 8213

export const AADDCV: obj::As = 8214

export const AADDCVCC: obj::As = 8215

export const AADDME: obj::As = 8216

export const AADDMECC: obj::As = 8217

export const AADDMEVCC: obj::As = 8218

export const AADDMEV: obj::As = 8219

export const AADDE: obj::As = 8220

export const AADDECC: obj::As = 8221

export const AADDEVCC: obj::As = 8222

export const AADDEV: obj::As = 8223

export const AADDZE: obj::As = 8224

export const AADDZECC: obj::As = 8225

export const AADDZEVCC: obj::As = 8226

export const AADDZEV: obj::As = 8227

export const AADDEX: obj::As = 8228

export const AAND: obj::As = 8229

export const AANDCC: obj::As = 8230

export const AANDN: obj::As = 8231

export const AANDNCC: obj::As = 8232

export const AANDISCC: obj::As = 8233

export const ABC: obj::As = 8234

export const ABCL: obj::As = 8235

export const ABEQ: obj::As = 8236

export const ABGE: obj::As = 8237

export const ABGT: obj::As = 8238

export const ABLE: obj::As = 8239

export const ABLT: obj::As = 8240

export const ABNE: obj::As = 8241

export const ABVC: obj::As = 8242

export const ABVS: obj::As = 8243

export const ABDNZ: obj::As = 8244

export const ABDZ: obj::As = 8245

export const ACMP: obj::As = 8246

export const ACMPU: obj::As = 8247

export const ACMPEQB: obj::As = 8248

export const ACNTLZW: obj::As = 8249

export const ACNTLZWCC: obj::As = 8250

export const ACRAND: obj::As = 8251

export const ACRANDN: obj::As = 8252

export const ACREQV: obj::As = 8253

export const ACRNAND: obj::As = 8254

export const ACRNOR: obj::As = 8255

export const ACROR: obj::As = 8256

export const ACRORN: obj::As = 8257

export const ACRXOR: obj::As = 8258

export const ADADD: obj::As = 8259

export const ADADDQ: obj::As = 8260

export const ADCMPO: obj::As = 8261

export const ADCMPOQ: obj::As = 8262

export const ADCMPU: obj::As = 8263

export const ADCMPUQ: obj::As = 8264

export const ADDIV: obj::As = 8265

export const ADDIVQ: obj::As = 8266

export const ADIVW: obj::As = 8267

export const ADIVWCC: obj::As = 8268

export const ADIVWVCC: obj::As = 8269

export const ADIVWV: obj::As = 8270

export const ADIVWU: obj::As = 8271

export const ADIVWUCC: obj::As = 8272

export const ADIVWUVCC: obj::As = 8273

export const ADIVWUV: obj::As = 8274

export const ADMUL: obj::As = 8275

export const ADMULQ: obj::As = 8276

export const ADSUB: obj::As = 8277

export const ADSUBQ: obj::As = 8278

export const AMODUD: obj::As = 8279

export const AMODUW: obj::As = 8280

export const AMODSD: obj::As = 8281

export const AMODSW: obj::As = 8282

export const AEQV: obj::As = 8283

export const AEQVCC: obj::As = 8284

export const AEXTSB: obj::As = 8285

export const AEXTSBCC: obj::As = 8286

export const AEXTSH: obj::As = 8287

export const AEXTSHCC: obj::As = 8288

export const AFABS: obj::As = 8289

export const AFABSCC: obj::As = 8290

export const AFADD: obj::As = 8291

export const AFADDCC: obj::As = 8292

export const AFADDS: obj::As = 8293

export const AFADDSCC: obj::As = 8294

export const AFCMPO: obj::As = 8295

export const AFCMPU: obj::As = 8296

export const AFCTIW: obj::As = 8297

export const AFCTIWCC: obj::As = 8298

export const AFCTIWZ: obj::As = 8299

export const AFCTIWZCC: obj::As = 8300

export const AFDIV: obj::As = 8301

export const AFDIVCC: obj::As = 8302

export const AFDIVS: obj::As = 8303

export const AFDIVSCC: obj::As = 8304

export const AFMADD: obj::As = 8305

export const AFMADDCC: obj::As = 8306

export const AFMADDS: obj::As = 8307

export const AFMADDSCC: obj::As = 8308

export const AFMOVD: obj::As = 8309

export const AFMOVDCC: obj::As = 8310

export const AFMOVDU: obj::As = 8311

export const AFMOVS: obj::As = 8312

export const AFMOVSU: obj::As = 8313

export const AFMOVSX: obj::As = 8314

export const AFMOVSZ: obj::As = 8315

export const AFMSUB: obj::As = 8316

export const AFMSUBCC: obj::As = 8317

export const AFMSUBS: obj::As = 8318

export const AFMSUBSCC: obj::As = 8319

export const AFMUL: obj::As = 8320

export const AFMULCC: obj::As = 8321

export const AFMULS: obj::As = 8322

export const AFMULSCC: obj::As = 8323

export const AFNABS: obj::As = 8324

export const AFNABSCC: obj::As = 8325

export const AFNEG: obj::As = 8326

export const AFNEGCC: obj::As = 8327

export const AFNMADD: obj::As = 8328

export const AFNMADDCC: obj::As = 8329

export const AFNMADDS: obj::As = 8330

export const AFNMADDSCC: obj::As = 8331

export const AFNMSUB: obj::As = 8332

export const AFNMSUBCC: obj::As = 8333

export const AFNMSUBS: obj::As = 8334

export const AFNMSUBSCC: obj::As = 8335

export const AFRSP: obj::As = 8336

export const AFRSPCC: obj::As = 8337

export const AFSUB: obj::As = 8338

export const AFSUBCC: obj::As = 8339

export const AFSUBS: obj::As = 8340

export const AFSUBSCC: obj::As = 8341

export const AISEL: obj::As = 8342

export const AMOVMW: obj::As = 8343

export const ALBAR: obj::As = 8344

export const ALHAR: obj::As = 8345

export const ALSW: obj::As = 8346

export const ALWAR: obj::As = 8347

export const ALWSYNC: obj::As = 8348

export const AMOVDBR: obj::As = 8349

export const AMOVWBR: obj::As = 8350

export const AMOVB: obj::As = 8351

export const AMOVBU: obj::As = 8352

export const AMOVBZ: obj::As = 8353

export const AMOVBZU: obj::As = 8354

export const AMOVH: obj::As = 8355

export const AMOVHBR: obj::As = 8356

export const AMOVHU: obj::As = 8357

export const AMOVHZ: obj::As = 8358

export const AMOVHZU: obj::As = 8359

export const AMOVW: obj::As = 8360

export const AMOVWU: obj::As = 8361

export const AMOVFL: obj::As = 8362

export const AMOVCRFS: obj::As = 8363

export const AMTFSB0: obj::As = 8364

export const AMTFSB0_CC: obj::As = 8365

export const AMTFSB1: obj::As = 8366

export const AMTFSB1_CC: obj::As = 8367

export const AMULHW: obj::As = 8368

export const AMULHWCC: obj::As = 8369

export const AMULHWU: obj::As = 8370

export const AMULHWUCC: obj::As = 8371

export const AMULLW: obj::As = 8372

export const AMULLWCC: obj::As = 8373

export const AMULLWVCC: obj::As = 8374

export const AMULLWV: obj::As = 8375

export const ANAND: obj::As = 8376

export const ANANDCC: obj::As = 8377

export const ANEG: obj::As = 8378

export const ANEGCC: obj::As = 8379

export const ANEGVCC: obj::As = 8380

export const ANEGV: obj::As = 8381

export const ANOR: obj::As = 8382

export const ANORCC: obj::As = 8383

export const AOR: obj::As = 8384

export const AORCC: obj::As = 8385

export const AORN: obj::As = 8386

export const AORNCC: obj::As = 8387

export const AORIS: obj::As = 8388

export const AREM: obj::As = 8389

export const AREMU: obj::As = 8390

export const ARFI: obj::As = 8391

export const ARLWMI: obj::As = 8392

export const ARLWMICC: obj::As = 8393

export const ARLWNM: obj::As = 8394

export const ARLWNMCC: obj::As = 8395

export const ACLRLSLWI: obj::As = 8396

export const ASLW: obj::As = 8397

export const ASLWCC: obj::As = 8398

export const ASRW: obj::As = 8399

export const ASRAW: obj::As = 8400

export const ASRAWCC: obj::As = 8401

export const ASRWCC: obj::As = 8402

export const ASTBCCC: obj::As = 8403

export const ASTHCCC: obj::As = 8404

export const ASTSW: obj::As = 8405

export const ASTWCCC: obj::As = 8406

export const ASUB: obj::As = 8407

export const ASUBCC: obj::As = 8408

export const ASUBVCC: obj::As = 8409

export const ASUBC: obj::As = 8410

export const ASUBCCC: obj::As = 8411

export const ASUBCV: obj::As = 8412

export const ASUBCVCC: obj::As = 8413

export const ASUBME: obj::As = 8414

export const ASUBMECC: obj::As = 8415

export const ASUBMEVCC: obj::As = 8416

export const ASUBMEV: obj::As = 8417

export const ASUBV: obj::As = 8418

export const ASUBE: obj::As = 8419

export const ASUBECC: obj::As = 8420

export const ASUBEV: obj::As = 8421

export const ASUBEVCC: obj::As = 8422

export const ASUBZE: obj::As = 8423

export const ASUBZECC: obj::As = 8424

export const ASUBZEVCC: obj::As = 8425

export const ASUBZEV: obj::As = 8426

export const ASYNC: obj::As = 8427

export const AXOR: obj::As = 8428

export const AXORCC: obj::As = 8429

export const AXORIS: obj::As = 8430

export const ADCBF: obj::As = 8431

export const ADCBI: obj::As = 8432

export const ADCBST: obj::As = 8433

export const ADCBT: obj::As = 8434

export const ADCBTST: obj::As = 8435

export const ADCBZ: obj::As = 8436

export const AEIEIO: obj::As = 8437

export const AICBI: obj::As = 8438

export const AISYNC: obj::As = 8439

export const APTESYNC: obj::As = 8440

export const ATLBIE: obj::As = 8441

export const ATLBIEL: obj::As = 8442

export const ATLBSYNC: obj::As = 8443

export const ATW: obj::As = 8444

export const ASYSCALL: obj::As = 8445

export const AWORD: obj::As = 8446

export const ARFCI: obj::As = 8447

export const AFCPSGN: obj::As = 8448

export const AFCPSGNCC: obj::As = 8449

// optional on 32-bit
export const AFRES: obj::As = 8450

export const AFRESCC: obj::As = 8451

export const AFRIM: obj::As = 8452

export const AFRIMCC: obj::As = 8453

export const AFRIP: obj::As = 8454

export const AFRIPCC: obj::As = 8455

export const AFRIZ: obj::As = 8456

export const AFRIZCC: obj::As = 8457

export const AFRIN: obj::As = 8458

export const AFRINCC: obj::As = 8459

export const AFRSQRTE: obj::As = 8460

export const AFRSQRTECC: obj::As = 8461

export const AFSEL: obj::As = 8462

export const AFSELCC: obj::As = 8463

export const AFSQRT: obj::As = 8464

export const AFSQRTCC: obj::As = 8465

export const AFSQRTS: obj::As = 8466

export const AFSQRTSCC: obj::As = 8467

export const ACNTLZD: obj::As = 8468

export const ACNTLZDCC: obj::As = 8469

export const ACMPW: obj::As = 8470

export const ACMPWU: obj::As = 8471

export const ACMPB: obj::As = 8472

export const AFTDIV: obj::As = 8473

export const AFTSQRT: obj::As = 8474

export const ADIVD: obj::As = 8475

export const ADIVDCC: obj::As = 8476

export const ADIVDE: obj::As = 8477

export const ADIVDECC: obj::As = 8478

export const ADIVDEU: obj::As = 8479

export const ADIVDEUCC: obj::As = 8480

export const ADIVDVCC: obj::As = 8481

export const ADIVDV: obj::As = 8482

export const ADIVDU: obj::As = 8483

export const ADIVDUCC: obj::As = 8484

export const ADIVDUVCC: obj::As = 8485

export const ADIVDUV: obj::As = 8486

export const AEXTSW: obj::As = 8487

export const AEXTSWCC: obj::As = 8488

// AFCFIW; AFCFIWCC
export const AFCFID: obj::As = 8489

export const AFCFIDCC: obj::As = 8490

export const AFCFIDU: obj::As = 8491

export const AFCFIDUCC: obj::As = 8492

export const AFCFIDS: obj::As = 8493

export const AFCFIDSCC: obj::As = 8494

export const AFCTID: obj::As = 8495

export const AFCTIDCC: obj::As = 8496

export const AFCTIDZ: obj::As = 8497

export const AFCTIDZCC: obj::As = 8498

export const ALDAR: obj::As = 8499

export const AMOVD: obj::As = 8500

export const AMOVDU: obj::As = 8501

export const AMOVWZ: obj::As = 8502

export const AMOVWZU: obj::As = 8503

export const AMULHD: obj::As = 8504

export const AMULHDCC: obj::As = 8505

export const AMULHDU: obj::As = 8506

export const AMULHDUCC: obj::As = 8507

export const AMULLD: obj::As = 8508

export const AMULLDCC: obj::As = 8509

export const AMULLDVCC: obj::As = 8510

export const AMULLDV: obj::As = 8511

export const ARFID: obj::As = 8512

export const ARLDMI: obj::As = 8513

export const ARLDMICC: obj::As = 8514

export const ARLDIMI: obj::As = 8515

export const ARLDIMICC: obj::As = 8516

export const ARLDC: obj::As = 8517

export const ARLDCCC: obj::As = 8518

export const ARLDCR: obj::As = 8519

export const ARLDCRCC: obj::As = 8520

export const ARLDICR: obj::As = 8521

export const ARLDICRCC: obj::As = 8522

export const ARLDCL: obj::As = 8523

export const ARLDCLCC: obj::As = 8524

export const ARLDICL: obj::As = 8525

export const ARLDICLCC: obj::As = 8526

export const ARLDIC: obj::As = 8527

export const ARLDICCC: obj::As = 8528

export const ACLRLSLDI: obj::As = 8529

export const AROTL: obj::As = 8530

export const AROTLW: obj::As = 8531

export const ASLBIA: obj::As = 8532

export const ASLBIE: obj::As = 8533

export const ASLBMFEE: obj::As = 8534

export const ASLBMFEV: obj::As = 8535

export const ASLBMTE: obj::As = 8536

export const ASLD: obj::As = 8537

export const ASLDCC: obj::As = 8538

export const ASRD: obj::As = 8539

export const ASRAD: obj::As = 8540

export const ASRADCC: obj::As = 8541

export const ASRDCC: obj::As = 8542

export const AEXTSWSLI: obj::As = 8543

export const AEXTSWSLICC: obj::As = 8544

export const ASTDCCC: obj::As = 8545

export const ATD: obj::As = 8546

export const ASETB: obj::As = 8547

// 64-bit pseudo operation
export const ADWORD: obj::As = 8548

export const AREMD: obj::As = 8549

export const AREMDU: obj::As = 8550

// more 64-bit operations
export const AHRFID: obj::As = 8551

export const APOPCNTD: obj::As = 8552

export const APOPCNTW: obj::As = 8553

export const APOPCNTB: obj::As = 8554

export const ACNTTZW: obj::As = 8555

export const ACNTTZWCC: obj::As = 8556

export const ACNTTZD: obj::As = 8557

export const ACNTTZDCC: obj::As = 8558

export const ACOPY: obj::As = 8559

export const APASTECC: obj::As = 8560

export const ADARN: obj::As = 8561

export const AMADDHD: obj::As = 8562

export const AMADDHDU: obj::As = 8563

export const AMADDLD: obj::As = 8564

// Vector
export const ALVEBX: obj::As = 8565

export const ALVEHX: obj::As = 8566

export const ALVEWX: obj::As = 8567

export const ALVX: obj::As = 8568

export const ALVXL: obj::As = 8569

export const ALVSL: obj::As = 8570

export const ALVSR: obj::As = 8571

export const ASTVEBX: obj::As = 8572

export const ASTVEHX: obj::As = 8573

export const ASTVEWX: obj::As = 8574

export const ASTVX: obj::As = 8575

export const ASTVXL: obj::As = 8576

export const AVAND: obj::As = 8577

export const AVANDC: obj::As = 8578

export const AVNAND: obj::As = 8579

export const AVOR: obj::As = 8580

export const AVORC: obj::As = 8581

export const AVNOR: obj::As = 8582

export const AVXOR: obj::As = 8583

export const AVEQV: obj::As = 8584

export const AVADDUM: obj::As = 8585

export const AVADDUBM: obj::As = 8586

export const AVADDUHM: obj::As = 8587

export const AVADDUWM: obj::As = 8588

export const AVADDUDM: obj::As = 8589

export const AVADDUQM: obj::As = 8590

export const AVADDCU: obj::As = 8591

export const AVADDCUQ: obj::As = 8592

export const AVADDCUW: obj::As = 8593

export const AVADDUS: obj::As = 8594

export const AVADDUBS: obj::As = 8595

export const AVADDUHS: obj::As = 8596

export const AVADDUWS: obj::As = 8597

export const AVADDSS: obj::As = 8598

export const AVADDSBS: obj::As = 8599

export const AVADDSHS: obj::As = 8600

export const AVADDSWS: obj::As = 8601

export const AVADDE: obj::As = 8602

export const AVADDEUQM: obj::As = 8603

export const AVADDECUQ: obj::As = 8604

export const AVSUBUM: obj::As = 8605

export const AVSUBUBM: obj::As = 8606

export const AVSUBUHM: obj::As = 8607

export const AVSUBUWM: obj::As = 8608

export const AVSUBUDM: obj::As = 8609

export const AVSUBUQM: obj::As = 8610

export const AVSUBCU: obj::As = 8611

export const AVSUBCUQ: obj::As = 8612

export const AVSUBCUW: obj::As = 8613

export const AVSUBUS: obj::As = 8614

export const AVSUBUBS: obj::As = 8615

export const AVSUBUHS: obj::As = 8616

export const AVSUBUWS: obj::As = 8617

export const AVSUBSS: obj::As = 8618

export const AVSUBSBS: obj::As = 8619

export const AVSUBSHS: obj::As = 8620

export const AVSUBSWS: obj::As = 8621

export const AVSUBE: obj::As = 8622

export const AVSUBEUQM: obj::As = 8623

export const AVSUBECUQ: obj::As = 8624

export const AVMULESB: obj::As = 8625

export const AVMULOSB: obj::As = 8626

export const AVMULEUB: obj::As = 8627

export const AVMULOUB: obj::As = 8628

export const AVMULESH: obj::As = 8629

export const AVMULOSH: obj::As = 8630

export const AVMULEUH: obj::As = 8631

export const AVMULOUH: obj::As = 8632

export const AVMULESW: obj::As = 8633

export const AVMULOSW: obj::As = 8634

export const AVMULEUW: obj::As = 8635

export const AVMULOUW: obj::As = 8636

export const AVMULUWM: obj::As = 8637

export const AVPMSUM: obj::As = 8638

export const AVPMSUMB: obj::As = 8639

export const AVPMSUMH: obj::As = 8640

export const AVPMSUMW: obj::As = 8641

export const AVPMSUMD: obj::As = 8642

export const AVMSUMUDM: obj::As = 8643

export const AVR: obj::As = 8644

export const AVRLB: obj::As = 8645

export const AVRLH: obj::As = 8646

export const AVRLW: obj::As = 8647

export const AVRLD: obj::As = 8648

export const AVS: obj::As = 8649

export const AVSLB: obj::As = 8650

export const AVSLH: obj::As = 8651

export const AVSLW: obj::As = 8652

export const AVSL: obj::As = 8653

export const AVSLO: obj::As = 8654

export const AVSRB: obj::As = 8655

export const AVSRH: obj::As = 8656

export const AVSRW: obj::As = 8657

export const AVSR: obj::As = 8658

export const AVSRO: obj::As = 8659

export const AVSLD: obj::As = 8660

export const AVSRD: obj::As = 8661

export const AVSA: obj::As = 8662

export const AVSRAB: obj::As = 8663

export const AVSRAH: obj::As = 8664

export const AVSRAW: obj::As = 8665

export const AVSRAD: obj::As = 8666

export const AVSOI: obj::As = 8667

export const AVSLDOI: obj::As = 8668

export const AVCLZ: obj::As = 8669

export const AVCLZB: obj::As = 8670

export const AVCLZH: obj::As = 8671

export const AVCLZW: obj::As = 8672

export const AVCLZD: obj::As = 8673

export const AVPOPCNT: obj::As = 8674

export const AVPOPCNTB: obj::As = 8675

export const AVPOPCNTH: obj::As = 8676

export const AVPOPCNTW: obj::As = 8677

export const AVPOPCNTD: obj::As = 8678

export const AVCMPEQ: obj::As = 8679

export const AVCMPEQUB: obj::As = 8680

export const AVCMPEQUBCC: obj::As = 8681

export const AVCMPEQUH: obj::As = 8682

export const AVCMPEQUHCC: obj::As = 8683

export const AVCMPEQUW: obj::As = 8684

export const AVCMPEQUWCC: obj::As = 8685

export const AVCMPEQUD: obj::As = 8686

export const AVCMPEQUDCC: obj::As = 8687

export const AVCMPGT: obj::As = 8688

export const AVCMPGTUB: obj::As = 8689

export const AVCMPGTUBCC: obj::As = 8690

export const AVCMPGTUH: obj::As = 8691

export const AVCMPGTUHCC: obj::As = 8692

export const AVCMPGTUW: obj::As = 8693

export const AVCMPGTUWCC: obj::As = 8694

export const AVCMPGTUD: obj::As = 8695

export const AVCMPGTUDCC: obj::As = 8696

export const AVCMPGTSB: obj::As = 8697

export const AVCMPGTSBCC: obj::As = 8698

export const AVCMPGTSH: obj::As = 8699

export const AVCMPGTSHCC: obj::As = 8700

export const AVCMPGTSW: obj::As = 8701

export const AVCMPGTSWCC: obj::As = 8702

export const AVCMPGTSD: obj::As = 8703

export const AVCMPGTSDCC: obj::As = 8704

export const AVCMPNEZB: obj::As = 8705

export const AVCMPNEZBCC: obj::As = 8706

export const AVCMPNEB: obj::As = 8707

export const AVCMPNEBCC: obj::As = 8708

export const AVCMPNEH: obj::As = 8709

export const AVCMPNEHCC: obj::As = 8710

export const AVCMPNEW: obj::As = 8711

export const AVCMPNEWCC: obj::As = 8712

export const AVPERM: obj::As = 8713

export const AVPERMXOR: obj::As = 8714

export const AVPERMR: obj::As = 8715

export const AVBPERMQ: obj::As = 8716

export const AVBPERMD: obj::As = 8717

export const AVSEL: obj::As = 8718

export const AVSPLTB: obj::As = 8719

export const AVSPLTH: obj::As = 8720

export const AVSPLTW: obj::As = 8721

export const AVSPLTISB: obj::As = 8722

export const AVSPLTISH: obj::As = 8723

export const AVSPLTISW: obj::As = 8724

export const AVCIPH: obj::As = 8725

export const AVCIPHER: obj::As = 8726

export const AVCIPHERLAST: obj::As = 8727

export const AVNCIPH: obj::As = 8728

export const AVNCIPHER: obj::As = 8729

export const AVNCIPHERLAST: obj::As = 8730

export const AVSBOX: obj::As = 8731

export const AVSHASIGMA: obj::As = 8732

export const AVSHASIGMAW: obj::As = 8733

export const AVSHASIGMAD: obj::As = 8734

export const AVMRGEW: obj::As = 8735

export const AVMRGOW: obj::As = 8736

export const AVCLZLSBB: obj::As = 8737

export const AVCTZLSBB: obj::As = 8738

// VSX
export const ALXV: obj::As = 8739

export const ALXVL: obj::As = 8740

export const ALXVLL: obj::As = 8741

export const ALXVD2_X: obj::As = 8742

export const ALXVW4_X: obj::As = 8743

export const ALXVH8_X: obj::As = 8744

export const ALXVB16_X: obj::As = 8745

export const ALXVX: obj::As = 8746

export const ALXVDSX: obj::As = 8747

export const ASTXV: obj::As = 8748

export const ASTXVL: obj::As = 8749

export const ASTXVLL: obj::As = 8750

export const ASTXVD2_X: obj::As = 8751

export const ASTXVW4_X: obj::As = 8752

export const ASTXVH8_X: obj::As = 8753

export const ASTXVB16_X: obj::As = 8754

export const ASTXVX: obj::As = 8755

export const ALXSDX: obj::As = 8756

export const ASTXSDX: obj::As = 8757

export const ALXSIWAX: obj::As = 8758

export const ALXSIWZX: obj::As = 8759

export const ASTXSIWX: obj::As = 8760

export const AMFVSRD: obj::As = 8761

export const AMFFPRD: obj::As = 8762

export const AMFVRD: obj::As = 8763

export const AMFVSRWZ: obj::As = 8764

export const AMFVSRLD: obj::As = 8765

export const AMTVSRD: obj::As = 8766

export const AMTFPRD: obj::As = 8767

export const AMTVRD: obj::As = 8768

export const AMTVSRWA: obj::As = 8769

export const AMTVSRWZ: obj::As = 8770

export const AMTVSRDD: obj::As = 8771

export const AMTVSRWS: obj::As = 8772

export const AXXLAND: obj::As = 8773

export const AXXLANDC: obj::As = 8774

export const AXXLEQV: obj::As = 8775

export const AXXLNAND: obj::As = 8776

export const AXXLOR: obj::As = 8777

export const AXXLORC: obj::As = 8778

export const AXXLNOR: obj::As = 8779

export const AXXLORQ: obj::As = 8780

export const AXXLXOR: obj::As = 8781

export const AXXSEL: obj::As = 8782

export const AXXMRGHW: obj::As = 8783

export const AXXMRGLW: obj::As = 8784

export const AXXSPLTW: obj::As = 8785

export const AXXSPLTIB: obj::As = 8786

export const AXXPERM: obj::As = 8787

export const AXXPERMDI: obj::As = 8788

export const AXXSLDWI: obj::As = 8789

export const AXXBRQ: obj::As = 8790

export const AXXBRD: obj::As = 8791

export const AXXBRW: obj::As = 8792

export const AXXBRH: obj::As = 8793

export const AXSCVDPSP: obj::As = 8794

export const AXSCVSPDP: obj::As = 8795

export const AXSCVDPSPN: obj::As = 8796

export const AXSCVSPDPN: obj::As = 8797

export const AXVCVDPSP: obj::As = 8798

export const AXVCVSPDP: obj::As = 8799

export const AXSCVDPSXDS: obj::As = 8800

export const AXSCVDPSXWS: obj::As = 8801

export const AXSCVDPUXDS: obj::As = 8802

export const AXSCVDPUXWS: obj::As = 8803

export const AXSCVSXDDP: obj::As = 8804

export const AXSCVUXDDP: obj::As = 8805

export const AXSCVSXDSP: obj::As = 8806

export const AXSCVUXDSP: obj::As = 8807

export const AXVCVDPSXDS: obj::As = 8808

export const AXVCVDPSXWS: obj::As = 8809

export const AXVCVDPUXDS: obj::As = 8810

export const AXVCVDPUXWS: obj::As = 8811

export const AXVCVSPSXDS: obj::As = 8812

export const AXVCVSPSXWS: obj::As = 8813

export const AXVCVSPUXDS: obj::As = 8814

export const AXVCVSPUXWS: obj::As = 8815

export const AXVCVSXDDP: obj::As = 8816

export const AXVCVSXWDP: obj::As = 8817

export const AXVCVUXDDP: obj::As = 8818

export const AXVCVUXWDP: obj::As = 8819

export const AXVCVSXDSP: obj::As = 8820

export const AXVCVSXWSP: obj::As = 8821

export const AXVCVUXDSP: obj::As = 8822

export const AXVCVUXWSP: obj::As = 8823

export const AXSMAXJDP: obj::As = 8824

export const AXSMINJDP: obj::As = 8825

export const ALASTAOUT: obj::As = 8826

// aliases
export const ABR = obj::AJMP

export const ABL = obj::ACALL

export const ALAST = ALASTGEN
