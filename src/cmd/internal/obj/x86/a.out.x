// Inferno utils/6c/6.out.h
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6c/6.out.h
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

// Translated from go1.27.5 src/cmd/internal/obj/x86/a.out.go
module x86

import cmd.internal.obj

export const REG_NONE = 0

export const REG_AL = 2048

export const REG_CL = 2049

export const REG_DL = 2050

export const REG_BL = 2051

export const REG_SPB = 2052

export const REG_BPB = 2053

export const REG_SIB = 2054

export const REG_DIB = 2055

export const REG_R8_B = 2056

export const REG_R9_B = 2057

export const REG_R10_B = 2058

export const REG_R11_B = 2059

export const REG_R12_B = 2060

export const REG_R13_B = 2061

export const REG_R14_B = 2062

export const REG_R15_B = 2063

export const REG_AX = 2064

export const REG_CX = 2065

export const REG_DX = 2066

export const REG_BX = 2067

export const REG_SP = 2068

export const REG_BP = 2069

export const REG_SI = 2070

export const REG_DI = 2071

export const REG_R8 = 2072

export const REG_R9 = 2073

export const REG_R10 = 2074

export const REG_R11 = 2075

export const REG_R12 = 2076

export const REG_R13 = 2077

export const REG_R14 = 2078

export const REG_R15 = 2079

export const REG_AH = 2080

export const REG_CH = 2081

export const REG_DH = 2082

export const REG_BH = 2083

export const REG_F0 = 2084

export const REG_F1 = 2085

export const REG_F2 = 2086

export const REG_F3 = 2087

export const REG_F4 = 2088

export const REG_F5 = 2089

export const REG_F6 = 2090

export const REG_F7 = 2091

export const REG_M0 = 2092

export const REG_M1 = 2093

export const REG_M2 = 2094

export const REG_M3 = 2095

export const REG_M4 = 2096

export const REG_M5 = 2097

export const REG_M6 = 2098

export const REG_M7 = 2099

export const REG_K0 = 2100

export const REG_K1 = 2101

export const REG_K2 = 2102

export const REG_K3 = 2103

export const REG_K4 = 2104

export const REG_K5 = 2105

export const REG_K6 = 2106

export const REG_K7 = 2107

export const REG_X0 = 2108

export const REG_X1 = 2109

export const REG_X2 = 2110

export const REG_X3 = 2111

export const REG_X4 = 2112

export const REG_X5 = 2113

export const REG_X6 = 2114

export const REG_X7 = 2115

export const REG_X8 = 2116

export const REG_X9 = 2117

export const REG_X10 = 2118

export const REG_X11 = 2119

export const REG_X12 = 2120

export const REG_X13 = 2121

export const REG_X14 = 2122

export const REG_X15 = 2123

export const REG_X16 = 2124

export const REG_X17 = 2125

export const REG_X18 = 2126

export const REG_X19 = 2127

export const REG_X20 = 2128

export const REG_X21 = 2129

export const REG_X22 = 2130

export const REG_X23 = 2131

export const REG_X24 = 2132

export const REG_X25 = 2133

export const REG_X26 = 2134

export const REG_X27 = 2135

export const REG_X28 = 2136

export const REG_X29 = 2137

export const REG_X30 = 2138

export const REG_X31 = 2139

export const REG_Y0 = 2140

export const REG_Y1 = 2141

export const REG_Y2 = 2142

export const REG_Y3 = 2143

export const REG_Y4 = 2144

export const REG_Y5 = 2145

export const REG_Y6 = 2146

export const REG_Y7 = 2147

export const REG_Y8 = 2148

export const REG_Y9 = 2149

export const REG_Y10 = 2150

export const REG_Y11 = 2151

export const REG_Y12 = 2152

export const REG_Y13 = 2153

export const REG_Y14 = 2154

export const REG_Y15 = 2155

export const REG_Y16 = 2156

export const REG_Y17 = 2157

export const REG_Y18 = 2158

export const REG_Y19 = 2159

export const REG_Y20 = 2160

export const REG_Y21 = 2161

export const REG_Y22 = 2162

export const REG_Y23 = 2163

export const REG_Y24 = 2164

export const REG_Y25 = 2165

export const REG_Y26 = 2166

export const REG_Y27 = 2167

export const REG_Y28 = 2168

export const REG_Y29 = 2169

export const REG_Y30 = 2170

export const REG_Y31 = 2171

export const REG_Z0 = 2172

export const REG_Z1 = 2173

export const REG_Z2 = 2174

export const REG_Z3 = 2175

export const REG_Z4 = 2176

export const REG_Z5 = 2177

export const REG_Z6 = 2178

export const REG_Z7 = 2179

export const REG_Z8 = 2180

export const REG_Z9 = 2181

export const REG_Z10 = 2182

export const REG_Z11 = 2183

export const REG_Z12 = 2184

export const REG_Z13 = 2185

export const REG_Z14 = 2186

export const REG_Z15 = 2187

export const REG_Z16 = 2188

export const REG_Z17 = 2189

export const REG_Z18 = 2190

export const REG_Z19 = 2191

export const REG_Z20 = 2192

export const REG_Z21 = 2193

export const REG_Z22 = 2194

export const REG_Z23 = 2195

export const REG_Z24 = 2196

export const REG_Z25 = 2197

export const REG_Z26 = 2198

export const REG_Z27 = 2199

export const REG_Z28 = 2200

export const REG_Z29 = 2201

export const REG_Z30 = 2202

export const REG_Z31 = 2203

export const REG_CS = 2204

export const REG_SS = 2205

export const REG_DS = 2206

export const REG_ES = 2207

export const REG_FS = 2208

export const REG_GS = 2209

export const REG_GDTR = 2210

export const REG_IDTR = 2211

export const REG_LDTR = 2212

export const REG_MSW = 2213

export const REG_TASK = 2214

export const REG_CR0 = 2215

export const REG_CR1 = 2216

export const REG_CR2 = 2217

export const REG_CR3 = 2218

export const REG_CR4 = 2219

export const REG_CR5 = 2220

export const REG_CR6 = 2221

export const REG_CR7 = 2222

export const REG_CR8 = 2223

export const REG_CR9 = 2224

export const REG_CR10 = 2225

export const REG_CR11 = 2226

export const REG_CR12 = 2227

export const REG_CR13 = 2228

export const REG_CR14 = 2229

export const REG_CR15 = 2230

export const REG_DR0 = 2231

export const REG_DR1 = 2232

export const REG_DR2 = 2233

export const REG_DR3 = 2234

export const REG_DR4 = 2235

export const REG_DR5 = 2236

export const REG_DR6 = 2237

export const REG_DR7 = 2238

export const REG_TR0 = 2239

export const REG_TR1 = 2240

export const REG_TR2 = 2241

export const REG_TR3 = 2242

export const REG_TR4 = 2243

export const REG_TR5 = 2244

export const REG_TR6 = 2245

export const REG_TR7 = 2246

export const REG_TLS = 2247

export const MAXREG = 2248

export const REG_CR = REG_CR0

export const REG_DR = REG_DR0

export const REG_TR = REG_TR0

export const REGARG = -1

export const REGRET = REG_AX

export const FREGRET = REG_X0

export const REGSP = REG_SP

export const REGCTXT = REG_DX

export const REGENTRYTMP0 = REG_R12

export const REGENTRYTMP1 = REG_R13

export const REGG = REG_R14

export const REGEXT = REG_R15

export const FREGMIN = REG_X0 + 5

export const FREGEXT = REG_X0 + 15

export const T_TYPE = 1 << 0

export const T_INDEX = 1 << 1

export const T_OFFSET = 1 << 2

export const T_FCONST = 1 << 3

export const T_SYM = 1 << 4

export const T_SCONST = 1 << 5

export const T_64 = 1 << 6

export const T_GOTYPE = 1 << 7

// https://www.uclibc.org/docs/psABI-x86_64.pdf, figure 3.36
export let amd64_dwarf_registers = {
    REG_AX: 0,
    REG_DX: 1,
    REG_CX: 2,
    REG_BX: 3,
    REG_SI: 4,
    REG_DI: 5,
    REG_BP: 6,
    REG_SP: 7,
    REG_R8: 8,
    REG_R9: 9,
    REG_R10: 10,
    REG_R11: 11,
    REG_R12: 12,
    REG_R13: 13,
    REG_R14: 14,
    REG_R15: 15,
    REG_X0: 17,
    REG_X1: 18,
    REG_X2: 19,
    REG_X3: 20,
    REG_X4: 21,
    REG_X5: 22,
    REG_X6: 23,
    REG_X7: 24,
    REG_X8: 25,
    REG_X9: 26,
    REG_X10: 27,
    REG_X11: 28,
    REG_X12: 29,
    REG_X13: 30,
    REG_X14: 31,
    REG_X15: 32,
    REG_F0: 33,
    REG_F1: 34,
    REG_F2: 35,
    REG_F3: 36,
    REG_F4: 37,
    REG_F5: 38,
    REG_F6: 39,
    REG_F7: 40,
    REG_M0: 41,
    REG_M1: 42,
    REG_M2: 43,
    REG_M3: 44,
    REG_M4: 45,
    REG_M5: 46,
    REG_M6: 47,
    REG_M7: 48,
    REG_ES: 50,
    REG_CS: 51,
    REG_SS: 52,
    REG_DS: 53,
    REG_FS: 54,
    REG_GS: 55,
    REG_TR: 62,
    REG_LDTR: 63,
    REG_X16: 67,
    REG_X17: 68,
    REG_X18: 69,
    REG_X19: 70,
    REG_X20: 71,
    REG_X21: 72,
    REG_X22: 73,
    REG_X23: 74,
    REG_X24: 75,
    REG_X25: 76,
    REG_X26: 77,
    REG_X27: 78,
    REG_X28: 79,
    REG_X29: 80,
    REG_X30: 81,
    REG_X31: 82,
    REG_K0: 118,
    REG_K1: 119,
    REG_K2: 120,
    REG_K3: 121,
    REG_K4: 122,
    REG_K5: 123,
    REG_K6: 124,
    REG_K7: 125,
}

// https://www.uclibc.org/docs/psABI-i386.pdf, table 2.14
export let x86_dwarf_registers = {
    REG_AX: 0,
    REG_CX: 1,
    REG_DX: 2,
    REG_BX: 3,
    REG_SP: 4,
    REG_BP: 5,
    REG_SI: 6,
    REG_DI: 7,
    REG_F0: 11,
    REG_F1: 12,
    REG_F2: 13,
    REG_F3: 14,
    REG_F4: 15,
    REG_F5: 16,
    REG_F6: 17,
    REG_F7: 18,
    REG_X0: 21,
    REG_X1: 22,
    REG_X2: 23,
    REG_X3: 24,
    REG_X4: 25,
    REG_X5: 26,
    REG_X6: 27,
    REG_X7: 28,
    REG_M0: 29,
    REG_M1: 30,
    REG_M2: 31,
    REG_M3: 32,
    REG_M4: 33,
    REG_M5: 34,
    REG_M6: 35,
    REG_M7: 36,
    REG_ES: 40,
    REG_CS: 41,
    REG_SS: 42,
    REG_DS: 43,
    REG_FS: 44,
    REG_GS: 45,
    REG_TR: 48,
    REG_LDTR: 49,
}
