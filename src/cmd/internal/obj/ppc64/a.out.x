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

// Translated from go1.27.5 src/cmd/internal/obj/ppc64/a.out.go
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

export const AADD = 8207

export const AADDCC = 8208

export const AADDIS = 8209

export const AADDV = 8210

export const AADDVCC = 8211

export const AADDC = 8212

export const AADDCCC = 8213

export const AADDCV = 8214

export const AADDCVCC = 8215

export const AADDME = 8216

export const AADDMECC = 8217

export const AADDMEVCC = 8218

export const AADDMEV = 8219

export const AADDE = 8220

export const AADDECC = 8221

export const AADDEVCC = 8222

export const AADDEV = 8223

export const AADDZE = 8224

export const AADDZECC = 8225

export const AADDZEVCC = 8226

export const AADDZEV = 8227

export const AADDEX = 8228

export const AAND = 8229

export const AANDCC = 8230

export const AANDN = 8231

export const AANDNCC = 8232

export const AANDISCC = 8233

export const ABC = 8234

export const ABCL = 8235

export const ABEQ = 8236

export const ABGE = 8237

export const ABGT = 8238

export const ABLE = 8239

export const ABLT = 8240

export const ABNE = 8241

export const ABVC = 8242

export const ABVS = 8243

export const ABDNZ = 8244

export const ABDZ = 8245

export const ACMP = 8246

export const ACMPU = 8247

export const ACMPEQB = 8248

export const ACNTLZW = 8249

export const ACNTLZWCC = 8250

export const ACRAND = 8251

export const ACRANDN = 8252

export const ACREQV = 8253

export const ACRNAND = 8254

export const ACRNOR = 8255

export const ACROR = 8256

export const ACRORN = 8257

export const ACRXOR = 8258

export const ADADD = 8259

export const ADADDQ = 8260

export const ADCMPO = 8261

export const ADCMPOQ = 8262

export const ADCMPU = 8263

export const ADCMPUQ = 8264

export const ADDIV = 8265

export const ADDIVQ = 8266

export const ADIVW = 8267

export const ADIVWCC = 8268

export const ADIVWVCC = 8269

export const ADIVWV = 8270

export const ADIVWU = 8271

export const ADIVWUCC = 8272

export const ADIVWUVCC = 8273

export const ADIVWUV = 8274

export const ADMUL = 8275

export const ADMULQ = 8276

export const ADSUB = 8277

export const ADSUBQ = 8278

export const AMODUD = 8279

export const AMODUW = 8280

export const AMODSD = 8281

export const AMODSW = 8282

export const AEQV = 8283

export const AEQVCC = 8284

export const AEXTSB = 8285

export const AEXTSBCC = 8286

export const AEXTSH = 8287

export const AEXTSHCC = 8288

export const AFABS = 8289

export const AFABSCC = 8290

export const AFADD = 8291

export const AFADDCC = 8292

export const AFADDS = 8293

export const AFADDSCC = 8294

export const AFCMPO = 8295

export const AFCMPU = 8296

export const AFCTIW = 8297

export const AFCTIWCC = 8298

export const AFCTIWZ = 8299

export const AFCTIWZCC = 8300

export const AFDIV = 8301

export const AFDIVCC = 8302

export const AFDIVS = 8303

export const AFDIVSCC = 8304

export const AFMADD = 8305

export const AFMADDCC = 8306

export const AFMADDS = 8307

export const AFMADDSCC = 8308

export const AFMOVD = 8309

export const AFMOVDCC = 8310

export const AFMOVDU = 8311

export const AFMOVS = 8312

export const AFMOVSU = 8313

export const AFMOVSX = 8314

export const AFMOVSZ = 8315

export const AFMSUB = 8316

export const AFMSUBCC = 8317

export const AFMSUBS = 8318

export const AFMSUBSCC = 8319

export const AFMUL = 8320

export const AFMULCC = 8321

export const AFMULS = 8322

export const AFMULSCC = 8323

export const AFNABS = 8324

export const AFNABSCC = 8325

export const AFNEG = 8326

export const AFNEGCC = 8327

export const AFNMADD = 8328

export const AFNMADDCC = 8329

export const AFNMADDS = 8330

export const AFNMADDSCC = 8331

export const AFNMSUB = 8332

export const AFNMSUBCC = 8333

export const AFNMSUBS = 8334

export const AFNMSUBSCC = 8335

export const AFRSP = 8336

export const AFRSPCC = 8337

export const AFSUB = 8338

export const AFSUBCC = 8339

export const AFSUBS = 8340

export const AFSUBSCC = 8341

export const AISEL = 8342

export const AMOVMW = 8343

export const ALBAR = 8344

export const ALHAR = 8345

export const ALSW = 8346

export const ALWAR = 8347

export const ALWSYNC = 8348

export const AMOVDBR = 8349

export const AMOVWBR = 8350

export const AMOVB = 8351

export const AMOVBU = 8352

export const AMOVBZ = 8353

export const AMOVBZU = 8354

export const AMOVH = 8355

export const AMOVHBR = 8356

export const AMOVHU = 8357

export const AMOVHZ = 8358

export const AMOVHZU = 8359

export const AMOVW = 8360

export const AMOVWU = 8361

export const AMOVFL = 8362

export const AMOVCRFS = 8363

export const AMTFSB0 = 8364

export const AMTFSB0_CC = 8365

export const AMTFSB1 = 8366

export const AMTFSB1_CC = 8367

export const AMULHW = 8368

export const AMULHWCC = 8369

export const AMULHWU = 8370

export const AMULHWUCC = 8371

export const AMULLW = 8372

export const AMULLWCC = 8373

export const AMULLWVCC = 8374

export const AMULLWV = 8375

export const ANAND = 8376

export const ANANDCC = 8377

export const ANEG = 8378

export const ANEGCC = 8379

export const ANEGVCC = 8380

export const ANEGV = 8381

export const ANOR = 8382

export const ANORCC = 8383

export const AOR = 8384

export const AORCC = 8385

export const AORN = 8386

export const AORNCC = 8387

export const AORIS = 8388

export const AREM = 8389

export const AREMU = 8390

export const ARFI = 8391

export const ARLWMI = 8392

export const ARLWMICC = 8393

export const ARLWNM = 8394

export const ARLWNMCC = 8395

export const ACLRLSLWI = 8396

export const ASLW = 8397

export const ASLWCC = 8398

export const ASRW = 8399

export const ASRAW = 8400

export const ASRAWCC = 8401

export const ASRWCC = 8402

export const ASTBCCC = 8403

export const ASTHCCC = 8404

export const ASTSW = 8405

export const ASTWCCC = 8406

export const ASUB = 8407

export const ASUBCC = 8408

export const ASUBVCC = 8409

export const ASUBC = 8410

export const ASUBCCC = 8411

export const ASUBCV = 8412

export const ASUBCVCC = 8413

export const ASUBME = 8414

export const ASUBMECC = 8415

export const ASUBMEVCC = 8416

export const ASUBMEV = 8417

export const ASUBV = 8418

export const ASUBE = 8419

export const ASUBECC = 8420

export const ASUBEV = 8421

export const ASUBEVCC = 8422

export const ASUBZE = 8423

export const ASUBZECC = 8424

export const ASUBZEVCC = 8425

export const ASUBZEV = 8426

export const ASYNC = 8427

export const AXOR = 8428

export const AXORCC = 8429

export const AXORIS = 8430

export const ADCBF = 8431

export const ADCBI = 8432

export const ADCBST = 8433

export const ADCBT = 8434

export const ADCBTST = 8435

export const ADCBZ = 8436

export const AEIEIO = 8437

export const AICBI = 8438

export const AISYNC = 8439

export const APTESYNC = 8440

export const ATLBIE = 8441

export const ATLBIEL = 8442

export const ATLBSYNC = 8443

export const ATW = 8444

export const ASYSCALL = 8445

export const AWORD = 8446

export const ARFCI = 8447

export const AFCPSGN = 8448

export const AFCPSGNCC = 8449

// optional on 32-bit
export const AFRES = 8450

export const AFRESCC = 8451

export const AFRIM = 8452

export const AFRIMCC = 8453

export const AFRIP = 8454

export const AFRIPCC = 8455

export const AFRIZ = 8456

export const AFRIZCC = 8457

export const AFRIN = 8458

export const AFRINCC = 8459

export const AFRSQRTE = 8460

export const AFRSQRTECC = 8461

export const AFSEL = 8462

export const AFSELCC = 8463

export const AFSQRT = 8464

export const AFSQRTCC = 8465

export const AFSQRTS = 8466

export const AFSQRTSCC = 8467

export const ACNTLZD = 8468

export const ACNTLZDCC = 8469

export const ACMPW = 8470

export const ACMPWU = 8471

export const ACMPB = 8472

export const AFTDIV = 8473

export const AFTSQRT = 8474

export const ADIVD = 8475

export const ADIVDCC = 8476

export const ADIVDE = 8477

export const ADIVDECC = 8478

export const ADIVDEU = 8479

export const ADIVDEUCC = 8480

export const ADIVDVCC = 8481

export const ADIVDV = 8482

export const ADIVDU = 8483

export const ADIVDUCC = 8484

export const ADIVDUVCC = 8485

export const ADIVDUV = 8486

export const AEXTSW = 8487

export const AEXTSWCC = 8488

// AFCFIW; AFCFIWCC
export const AFCFID = 8489

export const AFCFIDCC = 8490

export const AFCFIDU = 8491

export const AFCFIDUCC = 8492

export const AFCFIDS = 8493

export const AFCFIDSCC = 8494

export const AFCTID = 8495

export const AFCTIDCC = 8496

export const AFCTIDZ = 8497

export const AFCTIDZCC = 8498

export const ALDAR = 8499

export const AMOVD = 8500

export const AMOVDU = 8501

export const AMOVWZ = 8502

export const AMOVWZU = 8503

export const AMULHD = 8504

export const AMULHDCC = 8505

export const AMULHDU = 8506

export const AMULHDUCC = 8507

export const AMULLD = 8508

export const AMULLDCC = 8509

export const AMULLDVCC = 8510

export const AMULLDV = 8511

export const ARFID = 8512

export const ARLDMI = 8513

export const ARLDMICC = 8514

export const ARLDIMI = 8515

export const ARLDIMICC = 8516

export const ARLDC = 8517

export const ARLDCCC = 8518

export const ARLDCR = 8519

export const ARLDCRCC = 8520

export const ARLDICR = 8521

export const ARLDICRCC = 8522

export const ARLDCL = 8523

export const ARLDCLCC = 8524

export const ARLDICL = 8525

export const ARLDICLCC = 8526

export const ARLDIC = 8527

export const ARLDICCC = 8528

export const ACLRLSLDI = 8529

export const AROTL = 8530

export const AROTLW = 8531

export const ASLBIA = 8532

export const ASLBIE = 8533

export const ASLBMFEE = 8534

export const ASLBMFEV = 8535

export const ASLBMTE = 8536

export const ASLD = 8537

export const ASLDCC = 8538

export const ASRD = 8539

export const ASRAD = 8540

export const ASRADCC = 8541

export const ASRDCC = 8542

export const AEXTSWSLI = 8543

export const AEXTSWSLICC = 8544

export const ASTDCCC = 8545

export const ATD = 8546

export const ASETB = 8547

// 64-bit pseudo operation
export const ADWORD = 8548

export const AREMD = 8549

export const AREMDU = 8550

// more 64-bit operations
export const AHRFID = 8551

export const APOPCNTD = 8552

export const APOPCNTW = 8553

export const APOPCNTB = 8554

export const ACNTTZW = 8555

export const ACNTTZWCC = 8556

export const ACNTTZD = 8557

export const ACNTTZDCC = 8558

export const ACOPY = 8559

export const APASTECC = 8560

export const ADARN = 8561

export const AMADDHD = 8562

export const AMADDHDU = 8563

export const AMADDLD = 8564

// Vector
export const ALVEBX = 8565

export const ALVEHX = 8566

export const ALVEWX = 8567

export const ALVX = 8568

export const ALVXL = 8569

export const ALVSL = 8570

export const ALVSR = 8571

export const ASTVEBX = 8572

export const ASTVEHX = 8573

export const ASTVEWX = 8574

export const ASTVX = 8575

export const ASTVXL = 8576

export const AVAND = 8577

export const AVANDC = 8578

export const AVNAND = 8579

export const AVOR = 8580

export const AVORC = 8581

export const AVNOR = 8582

export const AVXOR = 8583

export const AVEQV = 8584

export const AVADDUM = 8585

export const AVADDUBM = 8586

export const AVADDUHM = 8587

export const AVADDUWM = 8588

export const AVADDUDM = 8589

export const AVADDUQM = 8590

export const AVADDCU = 8591

export const AVADDCUQ = 8592

export const AVADDCUW = 8593

export const AVADDUS = 8594

export const AVADDUBS = 8595

export const AVADDUHS = 8596

export const AVADDUWS = 8597

export const AVADDSS = 8598

export const AVADDSBS = 8599

export const AVADDSHS = 8600

export const AVADDSWS = 8601

export const AVADDE = 8602

export const AVADDEUQM = 8603

export const AVADDECUQ = 8604

export const AVSUBUM = 8605

export const AVSUBUBM = 8606

export const AVSUBUHM = 8607

export const AVSUBUWM = 8608

export const AVSUBUDM = 8609

export const AVSUBUQM = 8610

export const AVSUBCU = 8611

export const AVSUBCUQ = 8612

export const AVSUBCUW = 8613

export const AVSUBUS = 8614

export const AVSUBUBS = 8615

export const AVSUBUHS = 8616

export const AVSUBUWS = 8617

export const AVSUBSS = 8618

export const AVSUBSBS = 8619

export const AVSUBSHS = 8620

export const AVSUBSWS = 8621

export const AVSUBE = 8622

export const AVSUBEUQM = 8623

export const AVSUBECUQ = 8624

export const AVMULESB = 8625

export const AVMULOSB = 8626

export const AVMULEUB = 8627

export const AVMULOUB = 8628

export const AVMULESH = 8629

export const AVMULOSH = 8630

export const AVMULEUH = 8631

export const AVMULOUH = 8632

export const AVMULESW = 8633

export const AVMULOSW = 8634

export const AVMULEUW = 8635

export const AVMULOUW = 8636

export const AVMULUWM = 8637

export const AVPMSUM = 8638

export const AVPMSUMB = 8639

export const AVPMSUMH = 8640

export const AVPMSUMW = 8641

export const AVPMSUMD = 8642

export const AVMSUMUDM = 8643

export const AVR = 8644

export const AVRLB = 8645

export const AVRLH = 8646

export const AVRLW = 8647

export const AVRLD = 8648

export const AVS = 8649

export const AVSLB = 8650

export const AVSLH = 8651

export const AVSLW = 8652

export const AVSL = 8653

export const AVSLO = 8654

export const AVSRB = 8655

export const AVSRH = 8656

export const AVSRW = 8657

export const AVSR = 8658

export const AVSRO = 8659

export const AVSLD = 8660

export const AVSRD = 8661

export const AVSA = 8662

export const AVSRAB = 8663

export const AVSRAH = 8664

export const AVSRAW = 8665

export const AVSRAD = 8666

export const AVSOI = 8667

export const AVSLDOI = 8668

export const AVCLZ = 8669

export const AVCLZB = 8670

export const AVCLZH = 8671

export const AVCLZW = 8672

export const AVCLZD = 8673

export const AVPOPCNT = 8674

export const AVPOPCNTB = 8675

export const AVPOPCNTH = 8676

export const AVPOPCNTW = 8677

export const AVPOPCNTD = 8678

export const AVCMPEQ = 8679

export const AVCMPEQUB = 8680

export const AVCMPEQUBCC = 8681

export const AVCMPEQUH = 8682

export const AVCMPEQUHCC = 8683

export const AVCMPEQUW = 8684

export const AVCMPEQUWCC = 8685

export const AVCMPEQUD = 8686

export const AVCMPEQUDCC = 8687

export const AVCMPGT = 8688

export const AVCMPGTUB = 8689

export const AVCMPGTUBCC = 8690

export const AVCMPGTUH = 8691

export const AVCMPGTUHCC = 8692

export const AVCMPGTUW = 8693

export const AVCMPGTUWCC = 8694

export const AVCMPGTUD = 8695

export const AVCMPGTUDCC = 8696

export const AVCMPGTSB = 8697

export const AVCMPGTSBCC = 8698

export const AVCMPGTSH = 8699

export const AVCMPGTSHCC = 8700

export const AVCMPGTSW = 8701

export const AVCMPGTSWCC = 8702

export const AVCMPGTSD = 8703

export const AVCMPGTSDCC = 8704

export const AVCMPNEZB = 8705

export const AVCMPNEZBCC = 8706

export const AVCMPNEB = 8707

export const AVCMPNEBCC = 8708

export const AVCMPNEH = 8709

export const AVCMPNEHCC = 8710

export const AVCMPNEW = 8711

export const AVCMPNEWCC = 8712

export const AVPERM = 8713

export const AVPERMXOR = 8714

export const AVPERMR = 8715

export const AVBPERMQ = 8716

export const AVBPERMD = 8717

export const AVSEL = 8718

export const AVSPLTB = 8719

export const AVSPLTH = 8720

export const AVSPLTW = 8721

export const AVSPLTISB = 8722

export const AVSPLTISH = 8723

export const AVSPLTISW = 8724

export const AVCIPH = 8725

export const AVCIPHER = 8726

export const AVCIPHERLAST = 8727

export const AVNCIPH = 8728

export const AVNCIPHER = 8729

export const AVNCIPHERLAST = 8730

export const AVSBOX = 8731

export const AVSHASIGMA = 8732

export const AVSHASIGMAW = 8733

export const AVSHASIGMAD = 8734

export const AVMRGEW = 8735

export const AVMRGOW = 8736

export const AVCLZLSBB = 8737

export const AVCTZLSBB = 8738

// VSX
export const ALXV = 8739

export const ALXVL = 8740

export const ALXVLL = 8741

export const ALXVD2_X = 8742

export const ALXVW4_X = 8743

export const ALXVH8_X = 8744

export const ALXVB16_X = 8745

export const ALXVX = 8746

export const ALXVDSX = 8747

export const ASTXV = 8748

export const ASTXVL = 8749

export const ASTXVLL = 8750

export const ASTXVD2_X = 8751

export const ASTXVW4_X = 8752

export const ASTXVH8_X = 8753

export const ASTXVB16_X = 8754

export const ASTXVX = 8755

export const ALXSDX = 8756

export const ASTXSDX = 8757

export const ALXSIWAX = 8758

export const ALXSIWZX = 8759

export const ASTXSIWX = 8760

export const AMFVSRD = 8761

export const AMFFPRD = 8762

export const AMFVRD = 8763

export const AMFVSRWZ = 8764

export const AMFVSRLD = 8765

export const AMTVSRD = 8766

export const AMTFPRD = 8767

export const AMTVRD = 8768

export const AMTVSRWA = 8769

export const AMTVSRWZ = 8770

export const AMTVSRDD = 8771

export const AMTVSRWS = 8772

export const AXXLAND = 8773

export const AXXLANDC = 8774

export const AXXLEQV = 8775

export const AXXLNAND = 8776

export const AXXLOR = 8777

export const AXXLORC = 8778

export const AXXLNOR = 8779

export const AXXLORQ = 8780

export const AXXLXOR = 8781

export const AXXSEL = 8782

export const AXXMRGHW = 8783

export const AXXMRGLW = 8784

export const AXXSPLTW = 8785

export const AXXSPLTIB = 8786

export const AXXPERM = 8787

export const AXXPERMDI = 8788

export const AXXSLDWI = 8789

export const AXXBRQ = 8790

export const AXXBRD = 8791

export const AXXBRW = 8792

export const AXXBRH = 8793

export const AXSCVDPSP = 8794

export const AXSCVSPDP = 8795

export const AXSCVDPSPN = 8796

export const AXSCVSPDPN = 8797

export const AXVCVDPSP = 8798

export const AXVCVSPDP = 8799

export const AXSCVDPSXDS = 8800

export const AXSCVDPSXWS = 8801

export const AXSCVDPUXDS = 8802

export const AXSCVDPUXWS = 8803

export const AXSCVSXDDP = 8804

export const AXSCVUXDDP = 8805

export const AXSCVSXDSP = 8806

export const AXSCVUXDSP = 8807

export const AXVCVDPSXDS = 8808

export const AXVCVDPSXWS = 8809

export const AXVCVDPUXDS = 8810

export const AXVCVDPUXWS = 8811

export const AXVCVSPSXDS = 8812

export const AXVCVSPSXWS = 8813

export const AXVCVSPUXDS = 8814

export const AXVCVSPUXWS = 8815

export const AXVCVSXDDP = 8816

export const AXVCVSXWDP = 8817

export const AXVCVUXDDP = 8818

export const AXVCVUXWDP = 8819

export const AXVCVSXDSP = 8820

export const AXVCVSXWSP = 8821

export const AXVCVUXDSP = 8822

export const AXVCVUXWSP = 8823

export const AXSMAXJDP = 8824

export const AXSMINJDP = 8825

export const ALASTAOUT = 8826

// aliases
export const ABR = obj::AJMP

export const ABL = obj::ACALL

export const ALAST = ALASTGEN
