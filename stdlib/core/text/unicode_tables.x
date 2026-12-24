// X standard library: Unicode RangeTable data (module unicode_tables)
//
// Implements Go language unicode.RangeTable/Range16/Range32/Is/In/IsOneOf
// over tables converted from Go 1.27 unicode/tables.go (Unicode 17.0.0).
// Table membership walks R16 then R32 ranges with their strides, matching
// Go unicode.Is (unicode.Is handles the Latin-1 fast path identically).

module unicode_tables

import errors

record UnicodeRange {
    lo: integer,
    hi: integer,
    stride: integer,
}

record UnicodeRangeTable {
    name: string,
    latin_offset: integer,
    r16: [UnicodeRange],
    r32: [UnicodeRange],
}

constant UNICODE_TABLES_VERSION = "17.0.0"
constant UNICODE_TABLES_MAX_CASE = 3
constant UNICODE_TABLES_UPPER_CASE = 0
constant UNICODE_TABLES_LOWER_CASE = 1
constant UNICODE_TABLES_TITLE_CASE = 2
constant UNICODE_TABLES_MAX_RUNE = 1114111
constant UNICODE_TABLES_REPLACEMENT_CHAR = 65533

function unicode_tables_ascii_hex_digit() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 48, hi: 57, stride: 1), UnicodeRange(lo: 65, hi: 70, stride: 1), UnicodeRange(lo: 97, hi: 102, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "ASCII_Hex_Digit", latin_offset: 3, r16: r16, r32: r32)
}

function unicode_tables_adlam() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 125184, hi: 125259, stride: 1), UnicodeRange(lo: 125264, hi: 125273, stride: 1), UnicodeRange(lo: 125278, hi: 125279, stride: 1),
    ]
    return UnicodeRangeTable(name: "Adlam", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_ahom() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 71424, hi: 71450, stride: 1), UnicodeRange(lo: 71453, hi: 71467, stride: 1), UnicodeRange(lo: 71472, hi: 71494, stride: 1),
    ]
    return UnicodeRangeTable(name: "Ahom", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_anatolian_hieroglyphs() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 82944, hi: 83526, stride: 1),
    ]
    return UnicodeRangeTable(name: "Anatolian_Hieroglyphs", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_arabic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 1536, hi: 1540, stride: 1), UnicodeRange(lo: 1542, hi: 1547, stride: 1), UnicodeRange(lo: 1549, hi: 1562, stride: 1), UnicodeRange(lo: 1564, hi: 1566, stride: 1), UnicodeRange(lo: 1568, hi: 1599, stride: 1), UnicodeRange(lo: 1601, hi: 1610, stride: 1),
        UnicodeRange(lo: 1622, hi: 1647, stride: 1), UnicodeRange(lo: 1649, hi: 1756, stride: 1), UnicodeRange(lo: 1758, hi: 1791, stride: 1), UnicodeRange(lo: 1872, hi: 1919, stride: 1), UnicodeRange(lo: 2160, hi: 2193, stride: 1), UnicodeRange(lo: 2199, hi: 2273, stride: 1),
        UnicodeRange(lo: 2275, hi: 2303, stride: 1), UnicodeRange(lo: 64336, hi: 64829, stride: 1), UnicodeRange(lo: 64832, hi: 64975, stride: 1), UnicodeRange(lo: 65008, hi: 65023, stride: 1), UnicodeRange(lo: 65136, hi: 65140, stride: 1), UnicodeRange(lo: 65142, hi: 65276, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 69216, hi: 69246, stride: 1), UnicodeRange(lo: 69314, hi: 69319, stride: 1), UnicodeRange(lo: 69328, hi: 69336, stride: 1), UnicodeRange(lo: 69370, hi: 69375, stride: 1), UnicodeRange(lo: 126464, hi: 126467, stride: 1), UnicodeRange(lo: 126469, hi: 126495, stride: 1),
        UnicodeRange(lo: 126497, hi: 126498, stride: 1), UnicodeRange(lo: 126500, hi: 126503, stride: 3), UnicodeRange(lo: 126505, hi: 126514, stride: 1), UnicodeRange(lo: 126516, hi: 126519, stride: 1), UnicodeRange(lo: 126521, hi: 126523, stride: 2), UnicodeRange(lo: 126530, hi: 126535, stride: 5),
        UnicodeRange(lo: 126537, hi: 126541, stride: 2), UnicodeRange(lo: 126542, hi: 126543, stride: 1), UnicodeRange(lo: 126545, hi: 126546, stride: 1), UnicodeRange(lo: 126548, hi: 126551, stride: 3), UnicodeRange(lo: 126553, hi: 126561, stride: 2), UnicodeRange(lo: 126562, hi: 126564, stride: 2),
        UnicodeRange(lo: 126567, hi: 126570, stride: 1), UnicodeRange(lo: 126572, hi: 126578, stride: 1), UnicodeRange(lo: 126580, hi: 126583, stride: 1), UnicodeRange(lo: 126585, hi: 126588, stride: 1), UnicodeRange(lo: 126590, hi: 126592, stride: 2), UnicodeRange(lo: 126593, hi: 126601, stride: 1),
        UnicodeRange(lo: 126603, hi: 126619, stride: 1), UnicodeRange(lo: 126625, hi: 126627, stride: 1), UnicodeRange(lo: 126629, hi: 126633, stride: 1), UnicodeRange(lo: 126635, hi: 126651, stride: 1), UnicodeRange(lo: 126704, hi: 126705, stride: 1),
    ]
    return UnicodeRangeTable(name: "Arabic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_armenian() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 1329, hi: 1366, stride: 1), UnicodeRange(lo: 1369, hi: 1418, stride: 1), UnicodeRange(lo: 1421, hi: 1423, stride: 1), UnicodeRange(lo: 64275, hi: 64279, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Armenian", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_avestan() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 68352, hi: 68405, stride: 1), UnicodeRange(lo: 68409, hi: 68415, stride: 1),
    ]
    return UnicodeRangeTable(name: "Avestan", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_balinese() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 6912, hi: 6988, stride: 1), UnicodeRange(lo: 6990, hi: 7039, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Balinese", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_bamum() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 42656, hi: 42743, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 92160, hi: 92728, stride: 1),
    ]
    return UnicodeRangeTable(name: "Bamum", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_bassa_vah() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 92880, hi: 92909, stride: 1), UnicodeRange(lo: 92912, hi: 92917, stride: 1),
    ]
    return UnicodeRangeTable(name: "Bassa_Vah", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_batak() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 7104, hi: 7155, stride: 1), UnicodeRange(lo: 7164, hi: 7167, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Batak", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_bengali() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 2432, hi: 2435, stride: 1), UnicodeRange(lo: 2437, hi: 2444, stride: 1), UnicodeRange(lo: 2447, hi: 2448, stride: 1), UnicodeRange(lo: 2451, hi: 2472, stride: 1), UnicodeRange(lo: 2474, hi: 2480, stride: 1), UnicodeRange(lo: 2482, hi: 2486, stride: 4),
        UnicodeRange(lo: 2487, hi: 2489, stride: 1), UnicodeRange(lo: 2492, hi: 2500, stride: 1), UnicodeRange(lo: 2503, hi: 2504, stride: 1), UnicodeRange(lo: 2507, hi: 2510, stride: 1), UnicodeRange(lo: 2519, hi: 2524, stride: 5), UnicodeRange(lo: 2525, hi: 2527, stride: 2),
        UnicodeRange(lo: 2528, hi: 2531, stride: 1), UnicodeRange(lo: 2534, hi: 2558, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Bengali", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_beria_erfe() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 93856, hi: 93880, stride: 1), UnicodeRange(lo: 93883, hi: 93907, stride: 1),
    ]
    return UnicodeRangeTable(name: "Beria_Erfe", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_bhaiksuki() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 72704, hi: 72712, stride: 1), UnicodeRange(lo: 72714, hi: 72758, stride: 1), UnicodeRange(lo: 72760, hi: 72773, stride: 1), UnicodeRange(lo: 72784, hi: 72812, stride: 1),
    ]
    return UnicodeRangeTable(name: "Bhaiksuki", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_bidi_control() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 1564, hi: 8206, stride: 6642), UnicodeRange(lo: 8207, hi: 8234, stride: 27), UnicodeRange(lo: 8235, hi: 8238, stride: 1), UnicodeRange(lo: 8294, hi: 8297, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Bidi_Control", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_bopomofo() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 746, hi: 747, stride: 1), UnicodeRange(lo: 12549, hi: 12591, stride: 1), UnicodeRange(lo: 12704, hi: 12735, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Bopomofo", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_brahmi() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 69632, hi: 69709, stride: 1), UnicodeRange(lo: 69714, hi: 69749, stride: 1), UnicodeRange(lo: 69759, hi: 69759, stride: 1),
    ]
    return UnicodeRangeTable(name: "Brahmi", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_braille() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 10240, hi: 10495, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Braille", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_buginese() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 6656, hi: 6683, stride: 1), UnicodeRange(lo: 6686, hi: 6687, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Buginese", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_buhid() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 5952, hi: 5971, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Buhid", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_c() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 0, hi: 31, stride: 1), UnicodeRange(lo: 127, hi: 159, stride: 1), UnicodeRange(lo: 173, hi: 888, stride: 715), UnicodeRange(lo: 889, hi: 896, stride: 7), UnicodeRange(lo: 897, hi: 899, stride: 1), UnicodeRange(lo: 907, hi: 909, stride: 2),
        UnicodeRange(lo: 930, hi: 1328, stride: 398), UnicodeRange(lo: 1367, hi: 1368, stride: 1), UnicodeRange(lo: 1419, hi: 1420, stride: 1), UnicodeRange(lo: 1424, hi: 1480, stride: 56), UnicodeRange(lo: 1481, hi: 1487, stride: 1), UnicodeRange(lo: 1515, hi: 1518, stride: 1),
        UnicodeRange(lo: 1525, hi: 1541, stride: 1), UnicodeRange(lo: 1564, hi: 1757, stride: 193), UnicodeRange(lo: 1806, hi: 1807, stride: 1), UnicodeRange(lo: 1867, hi: 1868, stride: 1), UnicodeRange(lo: 1970, hi: 1983, stride: 1), UnicodeRange(lo: 2043, hi: 2044, stride: 1),
        UnicodeRange(lo: 2094, hi: 2095, stride: 1), UnicodeRange(lo: 2111, hi: 2140, stride: 29), UnicodeRange(lo: 2141, hi: 2143, stride: 2), UnicodeRange(lo: 2155, hi: 2159, stride: 1), UnicodeRange(lo: 2192, hi: 2198, stride: 1), UnicodeRange(lo: 2274, hi: 2436, stride: 162),
        UnicodeRange(lo: 2445, hi: 2446, stride: 1), UnicodeRange(lo: 2449, hi: 2450, stride: 1), UnicodeRange(lo: 2473, hi: 2481, stride: 8), UnicodeRange(lo: 2483, hi: 2485, stride: 1), UnicodeRange(lo: 2490, hi: 2491, stride: 1), UnicodeRange(lo: 2501, hi: 2502, stride: 1),
        UnicodeRange(lo: 2505, hi: 2506, stride: 1), UnicodeRange(lo: 2511, hi: 2518, stride: 1), UnicodeRange(lo: 2520, hi: 2523, stride: 1), UnicodeRange(lo: 2526, hi: 2532, stride: 6), UnicodeRange(lo: 2533, hi: 2559, stride: 26), UnicodeRange(lo: 2560, hi: 2564, stride: 4),
        UnicodeRange(lo: 2571, hi: 2574, stride: 1), UnicodeRange(lo: 2577, hi: 2578, stride: 1), UnicodeRange(lo: 2601, hi: 2609, stride: 8), UnicodeRange(lo: 2612, hi: 2618, stride: 3), UnicodeRange(lo: 2619, hi: 2621, stride: 2), UnicodeRange(lo: 2627, hi: 2630, stride: 1),
        UnicodeRange(lo: 2633, hi: 2634, stride: 1), UnicodeRange(lo: 2638, hi: 2640, stride: 1), UnicodeRange(lo: 2642, hi: 2648, stride: 1), UnicodeRange(lo: 2653, hi: 2655, stride: 2), UnicodeRange(lo: 2656, hi: 2661, stride: 1), UnicodeRange(lo: 2679, hi: 2688, stride: 1),
        UnicodeRange(lo: 2692, hi: 2702, stride: 10), UnicodeRange(lo: 2706, hi: 2729, stride: 23), UnicodeRange(lo: 2737, hi: 2740, stride: 3), UnicodeRange(lo: 2746, hi: 2747, stride: 1), UnicodeRange(lo: 2758, hi: 2766, stride: 4), UnicodeRange(lo: 2767, hi: 2769, stride: 2),
        UnicodeRange(lo: 2770, hi: 2783, stride: 1), UnicodeRange(lo: 2788, hi: 2789, stride: 1), UnicodeRange(lo: 2802, hi: 2808, stride: 1), UnicodeRange(lo: 2816, hi: 2820, stride: 4), UnicodeRange(lo: 2829, hi: 2830, stride: 1), UnicodeRange(lo: 2833, hi: 2834, stride: 1),
        UnicodeRange(lo: 2857, hi: 2865, stride: 8), UnicodeRange(lo: 2868, hi: 2874, stride: 6), UnicodeRange(lo: 2875, hi: 2885, stride: 10), UnicodeRange(lo: 2886, hi: 2889, stride: 3), UnicodeRange(lo: 2890, hi: 2894, stride: 4), UnicodeRange(lo: 2895, hi: 2900, stride: 1),
        UnicodeRange(lo: 2904, hi: 2907, stride: 1), UnicodeRange(lo: 2910, hi: 2916, stride: 6), UnicodeRange(lo: 2917, hi: 2936, stride: 19), UnicodeRange(lo: 2937, hi: 2945, stride: 1), UnicodeRange(lo: 2948, hi: 2955, stride: 7), UnicodeRange(lo: 2956, hi: 2957, stride: 1),
        UnicodeRange(lo: 2961, hi: 2966, stride: 5), UnicodeRange(lo: 2967, hi: 2968, stride: 1), UnicodeRange(lo: 2971, hi: 2973, stride: 2), UnicodeRange(lo: 2976, hi: 2978, stride: 1), UnicodeRange(lo: 2981, hi: 2983, stride: 1), UnicodeRange(lo: 2987, hi: 2989, stride: 1),
        UnicodeRange(lo: 3002, hi: 3005, stride: 1), UnicodeRange(lo: 3011, hi: 3013, stride: 1), UnicodeRange(lo: 3017, hi: 3022, stride: 5), UnicodeRange(lo: 3023, hi: 3025, stride: 2), UnicodeRange(lo: 3026, hi: 3030, stride: 1), UnicodeRange(lo: 3032, hi: 3045, stride: 1),
        UnicodeRange(lo: 3067, hi: 3071, stride: 1), UnicodeRange(lo: 3085, hi: 3089, stride: 4), UnicodeRange(lo: 3113, hi: 3130, stride: 17), UnicodeRange(lo: 3131, hi: 3141, stride: 10), UnicodeRange(lo: 3145, hi: 3150, stride: 5), UnicodeRange(lo: 3151, hi: 3156, stride: 1),
        UnicodeRange(lo: 3159, hi: 3163, stride: 4), UnicodeRange(lo: 3166, hi: 3167, stride: 1), UnicodeRange(lo: 3172, hi: 3173, stride: 1), UnicodeRange(lo: 3184, hi: 3190, stride: 1), UnicodeRange(lo: 3213, hi: 3217, stride: 4), UnicodeRange(lo: 3241, hi: 3252, stride: 11),
        UnicodeRange(lo: 3258, hi: 3259, stride: 1), UnicodeRange(lo: 3269, hi: 3273, stride: 4), UnicodeRange(lo: 3278, hi: 3284, stride: 1), UnicodeRange(lo: 3287, hi: 3291, stride: 1), UnicodeRange(lo: 3295, hi: 3300, stride: 5), UnicodeRange(lo: 3301, hi: 3312, stride: 11),
        UnicodeRange(lo: 3316, hi: 3327, stride: 1), UnicodeRange(lo: 3341, hi: 3345, stride: 4), UnicodeRange(lo: 3397, hi: 3401, stride: 4), UnicodeRange(lo: 3408, hi: 3411, stride: 1), UnicodeRange(lo: 3428, hi: 3429, stride: 1), UnicodeRange(lo: 3456, hi: 3460, stride: 4),
        UnicodeRange(lo: 3479, hi: 3481, stride: 1), UnicodeRange(lo: 3506, hi: 3516, stride: 10), UnicodeRange(lo: 3518, hi: 3519, stride: 1), UnicodeRange(lo: 3527, hi: 3529, stride: 1), UnicodeRange(lo: 3531, hi: 3534, stride: 1), UnicodeRange(lo: 3541, hi: 3543, stride: 2),
        UnicodeRange(lo: 3552, hi: 3557, stride: 1), UnicodeRange(lo: 3568, hi: 3569, stride: 1), UnicodeRange(lo: 3573, hi: 3584, stride: 1), UnicodeRange(lo: 3643, hi: 3646, stride: 1), UnicodeRange(lo: 3676, hi: 3712, stride: 1), UnicodeRange(lo: 3715, hi: 3717, stride: 2),
        UnicodeRange(lo: 3723, hi: 3748, stride: 25), UnicodeRange(lo: 3750, hi: 3774, stride: 24), UnicodeRange(lo: 3775, hi: 3781, stride: 6), UnicodeRange(lo: 3783, hi: 3791, stride: 8), UnicodeRange(lo: 3802, hi: 3803, stride: 1), UnicodeRange(lo: 3808, hi: 3839, stride: 1),
        UnicodeRange(lo: 3912, hi: 3949, stride: 37), UnicodeRange(lo: 3950, hi: 3952, stride: 1), UnicodeRange(lo: 3992, hi: 4029, stride: 37), UnicodeRange(lo: 4045, hi: 4059, stride: 14), UnicodeRange(lo: 4060, hi: 4095, stride: 1), UnicodeRange(lo: 4294, hi: 4296, stride: 2),
        UnicodeRange(lo: 4297, hi: 4300, stride: 1), UnicodeRange(lo: 4302, hi: 4303, stride: 1), UnicodeRange(lo: 4681, hi: 4686, stride: 5), UnicodeRange(lo: 4687, hi: 4695, stride: 8), UnicodeRange(lo: 4697, hi: 4702, stride: 5), UnicodeRange(lo: 4703, hi: 4745, stride: 42),
        UnicodeRange(lo: 4750, hi: 4751, stride: 1), UnicodeRange(lo: 4785, hi: 4790, stride: 5), UnicodeRange(lo: 4791, hi: 4799, stride: 8), UnicodeRange(lo: 4801, hi: 4806, stride: 5), UnicodeRange(lo: 4807, hi: 4823, stride: 16), UnicodeRange(lo: 4881, hi: 4886, stride: 5),
        UnicodeRange(lo: 4887, hi: 4955, stride: 68), UnicodeRange(lo: 4956, hi: 4989, stride: 33), UnicodeRange(lo: 4990, hi: 4991, stride: 1), UnicodeRange(lo: 5018, hi: 5023, stride: 1), UnicodeRange(lo: 5110, hi: 5111, stride: 1), UnicodeRange(lo: 5118, hi: 5119, stride: 1),
        UnicodeRange(lo: 5789, hi: 5791, stride: 1), UnicodeRange(lo: 5881, hi: 5887, stride: 1), UnicodeRange(lo: 5910, hi: 5918, stride: 1), UnicodeRange(lo: 5943, hi: 5951, stride: 1), UnicodeRange(lo: 5972, hi: 5983, stride: 1), UnicodeRange(lo: 5997, hi: 6001, stride: 4),
        UnicodeRange(lo: 6004, hi: 6015, stride: 1), UnicodeRange(lo: 6110, hi: 6111, stride: 1), UnicodeRange(lo: 6122, hi: 6127, stride: 1), UnicodeRange(lo: 6138, hi: 6143, stride: 1), UnicodeRange(lo: 6158, hi: 6170, stride: 12), UnicodeRange(lo: 6171, hi: 6175, stride: 1),
        UnicodeRange(lo: 6265, hi: 6271, stride: 1), UnicodeRange(lo: 6315, hi: 6319, stride: 1), UnicodeRange(lo: 6390, hi: 6399, stride: 1), UnicodeRange(lo: 6431, hi: 6444, stride: 13), UnicodeRange(lo: 6445, hi: 6447, stride: 1), UnicodeRange(lo: 6460, hi: 6463, stride: 1),
        UnicodeRange(lo: 6465, hi: 6467, stride: 1), UnicodeRange(lo: 6510, hi: 6511, stride: 1), UnicodeRange(lo: 6517, hi: 6527, stride: 1), UnicodeRange(lo: 6572, hi: 6575, stride: 1), UnicodeRange(lo: 6602, hi: 6607, stride: 1), UnicodeRange(lo: 6619, hi: 6621, stride: 1),
        UnicodeRange(lo: 6684, hi: 6685, stride: 1), UnicodeRange(lo: 6751, hi: 6781, stride: 30), UnicodeRange(lo: 6782, hi: 6794, stride: 12), UnicodeRange(lo: 6795, hi: 6799, stride: 1), UnicodeRange(lo: 6810, hi: 6815, stride: 1), UnicodeRange(lo: 6830, hi: 6831, stride: 1),
        UnicodeRange(lo: 6878, hi: 6879, stride: 1), UnicodeRange(lo: 6892, hi: 6911, stride: 1), UnicodeRange(lo: 6989, hi: 7156, stride: 167), UnicodeRange(lo: 7157, hi: 7163, stride: 1), UnicodeRange(lo: 7224, hi: 7226, stride: 1), UnicodeRange(lo: 7242, hi: 7244, stride: 1),
        UnicodeRange(lo: 7307, hi: 7311, stride: 1), UnicodeRange(lo: 7355, hi: 7356, stride: 1), UnicodeRange(lo: 7368, hi: 7375, stride: 1), UnicodeRange(lo: 7419, hi: 7423, stride: 1), UnicodeRange(lo: 7958, hi: 7959, stride: 1), UnicodeRange(lo: 7966, hi: 7967, stride: 1),
        UnicodeRange(lo: 8006, hi: 8007, stride: 1), UnicodeRange(lo: 8014, hi: 8015, stride: 1), UnicodeRange(lo: 8024, hi: 8030, stride: 2), UnicodeRange(lo: 8062, hi: 8063, stride: 1), UnicodeRange(lo: 8117, hi: 8133, stride: 16), UnicodeRange(lo: 8148, hi: 8149, stride: 1),
        UnicodeRange(lo: 8156, hi: 8176, stride: 20), UnicodeRange(lo: 8177, hi: 8181, stride: 4), UnicodeRange(lo: 8191, hi: 8203, stride: 12), UnicodeRange(lo: 8204, hi: 8207, stride: 1), UnicodeRange(lo: 8234, hi: 8238, stride: 1), UnicodeRange(lo: 8288, hi: 8303, stride: 1),
        UnicodeRange(lo: 8306, hi: 8307, stride: 1), UnicodeRange(lo: 8335, hi: 8349, stride: 14), UnicodeRange(lo: 8350, hi: 8351, stride: 1), UnicodeRange(lo: 8386, hi: 8399, stride: 1), UnicodeRange(lo: 8433, hi: 8447, stride: 1), UnicodeRange(lo: 8588, hi: 8591, stride: 1),
        UnicodeRange(lo: 9258, hi: 9279, stride: 1), UnicodeRange(lo: 9291, hi: 9311, stride: 1), UnicodeRange(lo: 11124, hi: 11125, stride: 1), UnicodeRange(lo: 11508, hi: 11512, stride: 1), UnicodeRange(lo: 11558, hi: 11560, stride: 2), UnicodeRange(lo: 11561, hi: 11564, stride: 1),
        UnicodeRange(lo: 11566, hi: 11567, stride: 1), UnicodeRange(lo: 11624, hi: 11630, stride: 1), UnicodeRange(lo: 11633, hi: 11646, stride: 1), UnicodeRange(lo: 11671, hi: 11679, stride: 1), UnicodeRange(lo: 11687, hi: 11743, stride: 8), UnicodeRange(lo: 11870, hi: 11903, stride: 1),
        UnicodeRange(lo: 11930, hi: 12020, stride: 90), UnicodeRange(lo: 12021, hi: 12031, stride: 1), UnicodeRange(lo: 12246, hi: 12271, stride: 1), UnicodeRange(lo: 12352, hi: 12439, stride: 87), UnicodeRange(lo: 12440, hi: 12544, stride: 104), UnicodeRange(lo: 12545, hi: 12548, stride: 1),
        UnicodeRange(lo: 12592, hi: 12687, stride: 95), UnicodeRange(lo: 12774, hi: 12782, stride: 1), UnicodeRange(lo: 12831, hi: 42125, stride: 29294), UnicodeRange(lo: 42126, hi: 42127, stride: 1), UnicodeRange(lo: 42183, hi: 42191, stride: 1), UnicodeRange(lo: 42540, hi: 42559, stride: 1),
        UnicodeRange(lo: 42744, hi: 42751, stride: 1), UnicodeRange(lo: 42973, hi: 42992, stride: 1), UnicodeRange(lo: 43053, hi: 43055, stride: 1), UnicodeRange(lo: 43066, hi: 43071, stride: 1), UnicodeRange(lo: 43128, hi: 43135, stride: 1), UnicodeRange(lo: 43206, hi: 43213, stride: 1),
        UnicodeRange(lo: 43226, hi: 43231, stride: 1), UnicodeRange(lo: 43348, hi: 43358, stride: 1), UnicodeRange(lo: 43389, hi: 43391, stride: 1), UnicodeRange(lo: 43470, hi: 43482, stride: 12), UnicodeRange(lo: 43483, hi: 43485, stride: 1), UnicodeRange(lo: 43519, hi: 43575, stride: 56),
        UnicodeRange(lo: 43576, hi: 43583, stride: 1), UnicodeRange(lo: 43598, hi: 43599, stride: 1), UnicodeRange(lo: 43610, hi: 43611, stride: 1), UnicodeRange(lo: 43715, hi: 43738, stride: 1), UnicodeRange(lo: 43767, hi: 43776, stride: 1), UnicodeRange(lo: 43783, hi: 43784, stride: 1),
        UnicodeRange(lo: 43791, hi: 43792, stride: 1), UnicodeRange(lo: 43799, hi: 43807, stride: 1), UnicodeRange(lo: 43815, hi: 43823, stride: 8), UnicodeRange(lo: 43884, hi: 43887, stride: 1), UnicodeRange(lo: 44014, hi: 44015, stride: 1), UnicodeRange(lo: 44026, hi: 44031, stride: 1),
        UnicodeRange(lo: 55204, hi: 55215, stride: 1), UnicodeRange(lo: 55239, hi: 55242, stride: 1), UnicodeRange(lo: 55292, hi: 63743, stride: 1), UnicodeRange(lo: 64110, hi: 64111, stride: 1), UnicodeRange(lo: 64218, hi: 64255, stride: 1), UnicodeRange(lo: 64263, hi: 64274, stride: 1),
        UnicodeRange(lo: 64280, hi: 64284, stride: 1), UnicodeRange(lo: 64311, hi: 64317, stride: 6), UnicodeRange(lo: 64319, hi: 64325, stride: 3), UnicodeRange(lo: 64976, hi: 65007, stride: 1), UnicodeRange(lo: 65050, hi: 65055, stride: 1), UnicodeRange(lo: 65107, hi: 65127, stride: 20),
        UnicodeRange(lo: 65132, hi: 65135, stride: 1), UnicodeRange(lo: 65141, hi: 65277, stride: 136), UnicodeRange(lo: 65278, hi: 65280, stride: 1), UnicodeRange(lo: 65471, hi: 65473, stride: 1), UnicodeRange(lo: 65480, hi: 65481, stride: 1), UnicodeRange(lo: 65488, hi: 65489, stride: 1),
        UnicodeRange(lo: 65496, hi: 65497, stride: 1), UnicodeRange(lo: 65501, hi: 65503, stride: 1), UnicodeRange(lo: 65511, hi: 65519, stride: 8), UnicodeRange(lo: 65520, hi: 65531, stride: 1), UnicodeRange(lo: 65534, hi: 65535, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 65548, hi: 65575, stride: 27), UnicodeRange(lo: 65595, hi: 65598, stride: 3), UnicodeRange(lo: 65614, hi: 65615, stride: 1), UnicodeRange(lo: 65630, hi: 65663, stride: 1), UnicodeRange(lo: 65787, hi: 65791, stride: 1), UnicodeRange(lo: 65795, hi: 65798, stride: 1),
        UnicodeRange(lo: 65844, hi: 65846, stride: 1), UnicodeRange(lo: 65935, hi: 65949, stride: 14), UnicodeRange(lo: 65950, hi: 65951, stride: 1), UnicodeRange(lo: 65953, hi: 65999, stride: 1), UnicodeRange(lo: 66046, hi: 66175, stride: 1), UnicodeRange(lo: 66205, hi: 66207, stride: 1),
        UnicodeRange(lo: 66257, hi: 66271, stride: 1), UnicodeRange(lo: 66300, hi: 66303, stride: 1), UnicodeRange(lo: 66340, hi: 66348, stride: 1), UnicodeRange(lo: 66379, hi: 66383, stride: 1), UnicodeRange(lo: 66427, hi: 66431, stride: 1), UnicodeRange(lo: 66462, hi: 66500, stride: 38),
        UnicodeRange(lo: 66501, hi: 66503, stride: 1), UnicodeRange(lo: 66518, hi: 66559, stride: 1), UnicodeRange(lo: 66718, hi: 66719, stride: 1), UnicodeRange(lo: 66730, hi: 66735, stride: 1), UnicodeRange(lo: 66772, hi: 66775, stride: 1), UnicodeRange(lo: 66812, hi: 66815, stride: 1),
        UnicodeRange(lo: 66856, hi: 66863, stride: 1), UnicodeRange(lo: 66916, hi: 66926, stride: 1), UnicodeRange(lo: 66939, hi: 66955, stride: 16), UnicodeRange(lo: 66963, hi: 66966, stride: 3), UnicodeRange(lo: 66978, hi: 66994, stride: 16), UnicodeRange(lo: 67002, hi: 67005, stride: 3),
        UnicodeRange(lo: 67006, hi: 67007, stride: 1), UnicodeRange(lo: 67060, hi: 67071, stride: 1), UnicodeRange(lo: 67383, hi: 67391, stride: 1), UnicodeRange(lo: 67414, hi: 67423, stride: 1), UnicodeRange(lo: 67432, hi: 67455, stride: 1), UnicodeRange(lo: 67462, hi: 67505, stride: 43),
        UnicodeRange(lo: 67515, hi: 67583, stride: 1), UnicodeRange(lo: 67590, hi: 67591, stride: 1), UnicodeRange(lo: 67593, hi: 67638, stride: 45), UnicodeRange(lo: 67641, hi: 67643, stride: 1), UnicodeRange(lo: 67645, hi: 67646, stride: 1), UnicodeRange(lo: 67670, hi: 67743, stride: 73),
        UnicodeRange(lo: 67744, hi: 67750, stride: 1), UnicodeRange(lo: 67760, hi: 67807, stride: 1), UnicodeRange(lo: 67827, hi: 67830, stride: 3), UnicodeRange(lo: 67831, hi: 67834, stride: 1), UnicodeRange(lo: 67868, hi: 67870, stride: 1), UnicodeRange(lo: 67898, hi: 67902, stride: 1),
        UnicodeRange(lo: 67930, hi: 67967, stride: 1), UnicodeRange(lo: 68024, hi: 68027, stride: 1), UnicodeRange(lo: 68048, hi: 68049, stride: 1), UnicodeRange(lo: 68100, hi: 68103, stride: 3), UnicodeRange(lo: 68104, hi: 68107, stride: 1), UnicodeRange(lo: 68116, hi: 68120, stride: 4),
        UnicodeRange(lo: 68150, hi: 68151, stride: 1), UnicodeRange(lo: 68155, hi: 68158, stride: 1), UnicodeRange(lo: 68169, hi: 68175, stride: 1), UnicodeRange(lo: 68185, hi: 68191, stride: 1), UnicodeRange(lo: 68256, hi: 68287, stride: 1), UnicodeRange(lo: 68327, hi: 68330, stride: 1),
        UnicodeRange(lo: 68343, hi: 68351, stride: 1), UnicodeRange(lo: 68406, hi: 68408, stride: 1), UnicodeRange(lo: 68438, hi: 68439, stride: 1), UnicodeRange(lo: 68467, hi: 68471, stride: 1), UnicodeRange(lo: 68498, hi: 68504, stride: 1), UnicodeRange(lo: 68509, hi: 68520, stride: 1),
        UnicodeRange(lo: 68528, hi: 68607, stride: 1), UnicodeRange(lo: 68681, hi: 68735, stride: 1), UnicodeRange(lo: 68787, hi: 68799, stride: 1), UnicodeRange(lo: 68851, hi: 68857, stride: 1), UnicodeRange(lo: 68904, hi: 68911, stride: 1), UnicodeRange(lo: 68922, hi: 68927, stride: 1),
        UnicodeRange(lo: 68966, hi: 68968, stride: 1), UnicodeRange(lo: 68998, hi: 69005, stride: 1), UnicodeRange(lo: 69008, hi: 69215, stride: 1), UnicodeRange(lo: 69247, hi: 69290, stride: 43), UnicodeRange(lo: 69294, hi: 69295, stride: 1), UnicodeRange(lo: 69298, hi: 69313, stride: 1),
        UnicodeRange(lo: 69320, hi: 69327, stride: 1), UnicodeRange(lo: 69337, hi: 69369, stride: 1), UnicodeRange(lo: 69416, hi: 69423, stride: 1), UnicodeRange(lo: 69466, hi: 69487, stride: 1), UnicodeRange(lo: 69514, hi: 69551, stride: 1), UnicodeRange(lo: 69580, hi: 69599, stride: 1),
        UnicodeRange(lo: 69623, hi: 69631, stride: 1), UnicodeRange(lo: 69710, hi: 69713, stride: 1), UnicodeRange(lo: 69750, hi: 69758, stride: 1), UnicodeRange(lo: 69821, hi: 69827, stride: 6), UnicodeRange(lo: 69828, hi: 69839, stride: 1), UnicodeRange(lo: 69865, hi: 69871, stride: 1),
        UnicodeRange(lo: 69882, hi: 69887, stride: 1), UnicodeRange(lo: 69941, hi: 69960, stride: 19), UnicodeRange(lo: 69961, hi: 69967, stride: 1), UnicodeRange(lo: 70007, hi: 70015, stride: 1), UnicodeRange(lo: 70112, hi: 70133, stride: 21), UnicodeRange(lo: 70134, hi: 70143, stride: 1),
        UnicodeRange(lo: 70162, hi: 70210, stride: 48), UnicodeRange(lo: 70211, hi: 70271, stride: 1), UnicodeRange(lo: 70279, hi: 70281, stride: 2), UnicodeRange(lo: 70286, hi: 70302, stride: 16), UnicodeRange(lo: 70314, hi: 70319, stride: 1), UnicodeRange(lo: 70379, hi: 70383, stride: 1),
        UnicodeRange(lo: 70394, hi: 70399, stride: 1), UnicodeRange(lo: 70404, hi: 70413, stride: 9), UnicodeRange(lo: 70414, hi: 70417, stride: 3), UnicodeRange(lo: 70418, hi: 70441, stride: 23), UnicodeRange(lo: 70449, hi: 70452, stride: 3), UnicodeRange(lo: 70458, hi: 70469, stride: 11),
        UnicodeRange(lo: 70470, hi: 70473, stride: 3), UnicodeRange(lo: 70474, hi: 70478, stride: 4), UnicodeRange(lo: 70479, hi: 70481, stride: 2), UnicodeRange(lo: 70482, hi: 70486, stride: 1), UnicodeRange(lo: 70488, hi: 70492, stride: 1), UnicodeRange(lo: 70500, hi: 70501, stride: 1),
        UnicodeRange(lo: 70509, hi: 70511, stride: 1), UnicodeRange(lo: 70517, hi: 70527, stride: 1), UnicodeRange(lo: 70538, hi: 70540, stride: 2), UnicodeRange(lo: 70541, hi: 70543, stride: 2), UnicodeRange(lo: 70582, hi: 70593, stride: 11), UnicodeRange(lo: 70595, hi: 70596, stride: 1),
        UnicodeRange(lo: 70598, hi: 70603, stride: 5), UnicodeRange(lo: 70614, hi: 70617, stride: 3), UnicodeRange(lo: 70618, hi: 70624, stride: 1), UnicodeRange(lo: 70627, hi: 70655, stride: 1), UnicodeRange(lo: 70748, hi: 70754, stride: 6), UnicodeRange(lo: 70755, hi: 70783, stride: 1),
        UnicodeRange(lo: 70856, hi: 70863, stride: 1), UnicodeRange(lo: 70874, hi: 71039, stride: 1), UnicodeRange(lo: 71094, hi: 71095, stride: 1), UnicodeRange(lo: 71134, hi: 71167, stride: 1), UnicodeRange(lo: 71237, hi: 71247, stride: 1), UnicodeRange(lo: 71258, hi: 71263, stride: 1),
        UnicodeRange(lo: 71277, hi: 71295, stride: 1), UnicodeRange(lo: 71354, hi: 71359, stride: 1), UnicodeRange(lo: 71370, hi: 71375, stride: 1), UnicodeRange(lo: 71396, hi: 71423, stride: 1), UnicodeRange(lo: 71451, hi: 71452, stride: 1), UnicodeRange(lo: 71468, hi: 71471, stride: 1),
        UnicodeRange(lo: 71495, hi: 71679, stride: 1), UnicodeRange(lo: 71740, hi: 71839, stride: 1), UnicodeRange(lo: 71923, hi: 71934, stride: 1), UnicodeRange(lo: 71943, hi: 71944, stride: 1), UnicodeRange(lo: 71946, hi: 71947, stride: 1), UnicodeRange(lo: 71956, hi: 71959, stride: 3),
        UnicodeRange(lo: 71990, hi: 71993, stride: 3), UnicodeRange(lo: 71994, hi: 72007, stride: 13), UnicodeRange(lo: 72008, hi: 72015, stride: 1), UnicodeRange(lo: 72026, hi: 72095, stride: 1), UnicodeRange(lo: 72104, hi: 72105, stride: 1), UnicodeRange(lo: 72152, hi: 72153, stride: 1),
        UnicodeRange(lo: 72165, hi: 72191, stride: 1), UnicodeRange(lo: 72264, hi: 72271, stride: 1), UnicodeRange(lo: 72355, hi: 72367, stride: 1), UnicodeRange(lo: 72441, hi: 72447, stride: 1), UnicodeRange(lo: 72458, hi: 72543, stride: 1), UnicodeRange(lo: 72552, hi: 72639, stride: 1),
        UnicodeRange(lo: 72674, hi: 72687, stride: 1), UnicodeRange(lo: 72698, hi: 72703, stride: 1), UnicodeRange(lo: 72713, hi: 72759, stride: 46), UnicodeRange(lo: 72774, hi: 72783, stride: 1), UnicodeRange(lo: 72813, hi: 72815, stride: 1), UnicodeRange(lo: 72848, hi: 72849, stride: 1),
        UnicodeRange(lo: 72872, hi: 72887, stride: 15), UnicodeRange(lo: 72888, hi: 72959, stride: 1), UnicodeRange(lo: 72967, hi: 72970, stride: 3), UnicodeRange(lo: 73015, hi: 73017, stride: 1), UnicodeRange(lo: 73019, hi: 73022, stride: 3), UnicodeRange(lo: 73032, hi: 73039, stride: 1),
        UnicodeRange(lo: 73050, hi: 73055, stride: 1), UnicodeRange(lo: 73062, hi: 73065, stride: 3), UnicodeRange(lo: 73103, hi: 73106, stride: 3), UnicodeRange(lo: 73113, hi: 73119, stride: 1), UnicodeRange(lo: 73130, hi: 73135, stride: 1), UnicodeRange(lo: 73180, hi: 73183, stride: 1),
        UnicodeRange(lo: 73194, hi: 73439, stride: 1), UnicodeRange(lo: 73465, hi: 73471, stride: 1), UnicodeRange(lo: 73489, hi: 73531, stride: 42), UnicodeRange(lo: 73532, hi: 73533, stride: 1), UnicodeRange(lo: 73563, hi: 73647, stride: 1), UnicodeRange(lo: 73649, hi: 73663, stride: 1),
        UnicodeRange(lo: 73714, hi: 73726, stride: 1), UnicodeRange(lo: 74650, hi: 74751, stride: 1), UnicodeRange(lo: 74863, hi: 74869, stride: 6), UnicodeRange(lo: 74870, hi: 74879, stride: 1), UnicodeRange(lo: 75076, hi: 77711, stride: 1), UnicodeRange(lo: 77811, hi: 77823, stride: 1),
        UnicodeRange(lo: 78896, hi: 78911, stride: 1), UnicodeRange(lo: 78934, hi: 78943, stride: 1), UnicodeRange(lo: 82939, hi: 82943, stride: 1), UnicodeRange(lo: 83527, hi: 90367, stride: 1), UnicodeRange(lo: 90426, hi: 92159, stride: 1), UnicodeRange(lo: 92729, hi: 92735, stride: 1),
        UnicodeRange(lo: 92767, hi: 92778, stride: 11), UnicodeRange(lo: 92779, hi: 92781, stride: 1), UnicodeRange(lo: 92863, hi: 92874, stride: 11), UnicodeRange(lo: 92875, hi: 92879, stride: 1), UnicodeRange(lo: 92910, hi: 92911, stride: 1), UnicodeRange(lo: 92918, hi: 92927, stride: 1),
        UnicodeRange(lo: 92998, hi: 93007, stride: 1), UnicodeRange(lo: 93018, hi: 93026, stride: 8), UnicodeRange(lo: 93048, hi: 93052, stride: 1), UnicodeRange(lo: 93072, hi: 93503, stride: 1), UnicodeRange(lo: 93562, hi: 93759, stride: 1), UnicodeRange(lo: 93851, hi: 93855, stride: 1),
        UnicodeRange(lo: 93881, hi: 93882, stride: 1), UnicodeRange(lo: 93908, hi: 93951, stride: 1), UnicodeRange(lo: 94027, hi: 94030, stride: 1), UnicodeRange(lo: 94088, hi: 94094, stride: 1), UnicodeRange(lo: 94112, hi: 94175, stride: 1), UnicodeRange(lo: 94181, hi: 94191, stride: 1),
        UnicodeRange(lo: 94199, hi: 94207, stride: 1), UnicodeRange(lo: 101590, hi: 101630, stride: 1), UnicodeRange(lo: 101663, hi: 101759, stride: 1), UnicodeRange(lo: 101875, hi: 110575, stride: 1), UnicodeRange(lo: 110580, hi: 110588, stride: 8), UnicodeRange(lo: 110591, hi: 110883, stride: 292),
        UnicodeRange(lo: 110884, hi: 110897, stride: 1), UnicodeRange(lo: 110899, hi: 110927, stride: 1), UnicodeRange(lo: 110931, hi: 110932, stride: 1), UnicodeRange(lo: 110934, hi: 110947, stride: 1), UnicodeRange(lo: 110952, hi: 110959, stride: 1), UnicodeRange(lo: 111356, hi: 113663, stride: 1),
        UnicodeRange(lo: 113771, hi: 113775, stride: 1), UnicodeRange(lo: 113789, hi: 113791, stride: 1), UnicodeRange(lo: 113801, hi: 113807, stride: 1), UnicodeRange(lo: 113818, hi: 113819, stride: 1), UnicodeRange(lo: 113824, hi: 117759, stride: 1), UnicodeRange(lo: 118013, hi: 118015, stride: 1),
        UnicodeRange(lo: 118452, hi: 118457, stride: 1), UnicodeRange(lo: 118481, hi: 118495, stride: 1), UnicodeRange(lo: 118513, hi: 118527, stride: 1), UnicodeRange(lo: 118574, hi: 118575, stride: 1), UnicodeRange(lo: 118599, hi: 118607, stride: 1), UnicodeRange(lo: 118724, hi: 118783, stride: 1),
        UnicodeRange(lo: 119030, hi: 119039, stride: 1), UnicodeRange(lo: 119079, hi: 119080, stride: 1), UnicodeRange(lo: 119155, hi: 119162, stride: 1), UnicodeRange(lo: 119275, hi: 119295, stride: 1), UnicodeRange(lo: 119366, hi: 119487, stride: 1), UnicodeRange(lo: 119508, hi: 119519, stride: 1),
        UnicodeRange(lo: 119540, hi: 119551, stride: 1), UnicodeRange(lo: 119639, hi: 119647, stride: 1), UnicodeRange(lo: 119673, hi: 119807, stride: 1), UnicodeRange(lo: 119893, hi: 119965, stride: 72), UnicodeRange(lo: 119968, hi: 119969, stride: 1), UnicodeRange(lo: 119971, hi: 119972, stride: 1),
        UnicodeRange(lo: 119975, hi: 119976, stride: 1), UnicodeRange(lo: 119981, hi: 119994, stride: 13), UnicodeRange(lo: 119996, hi: 120004, stride: 8), UnicodeRange(lo: 120070, hi: 120075, stride: 5), UnicodeRange(lo: 120076, hi: 120085, stride: 9), UnicodeRange(lo: 120093, hi: 120122, stride: 29),
        UnicodeRange(lo: 120127, hi: 120133, stride: 6), UnicodeRange(lo: 120135, hi: 120137, stride: 1), UnicodeRange(lo: 120145, hi: 120486, stride: 341), UnicodeRange(lo: 120487, hi: 120780, stride: 293), UnicodeRange(lo: 120781, hi: 121484, stride: 703), UnicodeRange(lo: 121485, hi: 121498, stride: 1),
        UnicodeRange(lo: 121504, hi: 121520, stride: 16), UnicodeRange(lo: 121521, hi: 122623, stride: 1), UnicodeRange(lo: 122655, hi: 122660, stride: 1), UnicodeRange(lo: 122667, hi: 122879, stride: 1), UnicodeRange(lo: 122887, hi: 122905, stride: 18), UnicodeRange(lo: 122906, hi: 122914, stride: 8),
        UnicodeRange(lo: 122917, hi: 122923, stride: 6), UnicodeRange(lo: 122924, hi: 122927, stride: 1), UnicodeRange(lo: 122990, hi: 123022, stride: 1), UnicodeRange(lo: 123024, hi: 123135, stride: 1), UnicodeRange(lo: 123181, hi: 123183, stride: 1), UnicodeRange(lo: 123198, hi: 123199, stride: 1),
        UnicodeRange(lo: 123210, hi: 123213, stride: 1), UnicodeRange(lo: 123216, hi: 123535, stride: 1), UnicodeRange(lo: 123567, hi: 123583, stride: 1), UnicodeRange(lo: 123642, hi: 123646, stride: 1), UnicodeRange(lo: 123648, hi: 124111, stride: 1), UnicodeRange(lo: 124154, hi: 124367, stride: 1),
        UnicodeRange(lo: 124411, hi: 124414, stride: 1), UnicodeRange(lo: 124416, hi: 124607, stride: 1), UnicodeRange(lo: 124639, hi: 124662, stride: 23), UnicodeRange(lo: 124663, hi: 124669, stride: 1), UnicodeRange(lo: 124672, hi: 124895, stride: 1), UnicodeRange(lo: 124903, hi: 124908, stride: 5),
        UnicodeRange(lo: 124911, hi: 124927, stride: 16), UnicodeRange(lo: 125125, hi: 125126, stride: 1), UnicodeRange(lo: 125143, hi: 125183, stride: 1), UnicodeRange(lo: 125260, hi: 125263, stride: 1), UnicodeRange(lo: 125274, hi: 125277, stride: 1), UnicodeRange(lo: 125280, hi: 126064, stride: 1),
        UnicodeRange(lo: 126133, hi: 126208, stride: 1), UnicodeRange(lo: 126270, hi: 126463, stride: 1), UnicodeRange(lo: 126468, hi: 126496, stride: 28), UnicodeRange(lo: 126499, hi: 126501, stride: 2), UnicodeRange(lo: 126502, hi: 126504, stride: 2), UnicodeRange(lo: 126515, hi: 126520, stride: 5),
        UnicodeRange(lo: 126522, hi: 126524, stride: 2), UnicodeRange(lo: 126525, hi: 126529, stride: 1), UnicodeRange(lo: 126531, hi: 126534, stride: 1), UnicodeRange(lo: 126536, hi: 126540, stride: 2), UnicodeRange(lo: 126544, hi: 126547, stride: 3), UnicodeRange(lo: 126549, hi: 126550, stride: 1),
        UnicodeRange(lo: 126552, hi: 126560, stride: 2), UnicodeRange(lo: 126563, hi: 126565, stride: 2), UnicodeRange(lo: 126566, hi: 126571, stride: 5), UnicodeRange(lo: 126579, hi: 126589, stride: 5), UnicodeRange(lo: 126591, hi: 126602, stride: 11), UnicodeRange(lo: 126620, hi: 126624, stride: 1),
        UnicodeRange(lo: 126628, hi: 126634, stride: 6), UnicodeRange(lo: 126652, hi: 126703, stride: 1), UnicodeRange(lo: 126706, hi: 126975, stride: 1), UnicodeRange(lo: 127020, hi: 127023, stride: 1), UnicodeRange(lo: 127124, hi: 127135, stride: 1), UnicodeRange(lo: 127151, hi: 127152, stride: 1),
        UnicodeRange(lo: 127168, hi: 127184, stride: 16), UnicodeRange(lo: 127222, hi: 127231, stride: 1), UnicodeRange(lo: 127406, hi: 127461, stride: 1), UnicodeRange(lo: 127491, hi: 127503, stride: 1), UnicodeRange(lo: 127548, hi: 127551, stride: 1), UnicodeRange(lo: 127561, hi: 127567, stride: 1),
        UnicodeRange(lo: 127570, hi: 127583, stride: 1), UnicodeRange(lo: 127590, hi: 127743, stride: 1), UnicodeRange(lo: 128729, hi: 128731, stride: 1), UnicodeRange(lo: 128749, hi: 128751, stride: 1), UnicodeRange(lo: 128765, hi: 128767, stride: 1), UnicodeRange(lo: 128986, hi: 128991, stride: 1),
        UnicodeRange(lo: 129004, hi: 129007, stride: 1), UnicodeRange(lo: 129009, hi: 129023, stride: 1), UnicodeRange(lo: 129036, hi: 129039, stride: 1), UnicodeRange(lo: 129096, hi: 129103, stride: 1), UnicodeRange(lo: 129114, hi: 129119, stride: 1), UnicodeRange(lo: 129160, hi: 129167, stride: 1),
        UnicodeRange(lo: 129198, hi: 129199, stride: 1), UnicodeRange(lo: 129212, hi: 129215, stride: 1), UnicodeRange(lo: 129218, hi: 129231, stride: 1), UnicodeRange(lo: 129241, hi: 129279, stride: 1), UnicodeRange(lo: 129624, hi: 129631, stride: 1), UnicodeRange(lo: 129646, hi: 129647, stride: 1),
        UnicodeRange(lo: 129661, hi: 129663, stride: 1), UnicodeRange(lo: 129675, hi: 129677, stride: 1), UnicodeRange(lo: 129735, hi: 129737, stride: 2), UnicodeRange(lo: 129738, hi: 129740, stride: 1), UnicodeRange(lo: 129757, hi: 129758, stride: 1), UnicodeRange(lo: 129771, hi: 129774, stride: 1),
        UnicodeRange(lo: 129785, hi: 129791, stride: 1), UnicodeRange(lo: 129939, hi: 130043, stride: 104), UnicodeRange(lo: 130044, hi: 131071, stride: 1), UnicodeRange(lo: 173792, hi: 173823, stride: 1), UnicodeRange(lo: 178206, hi: 178207, stride: 1), UnicodeRange(lo: 183982, hi: 183983, stride: 1),
        UnicodeRange(lo: 191457, hi: 191471, stride: 1), UnicodeRange(lo: 192094, hi: 194559, stride: 1), UnicodeRange(lo: 195102, hi: 196607, stride: 1), UnicodeRange(lo: 201547, hi: 201551, stride: 1), UnicodeRange(lo: 210042, hi: 917759, stride: 1), UnicodeRange(lo: 918000, hi: 1114111, stride: 1),
    ]
    return UnicodeRangeTable(name: "C", latin_offset: 2, r16: r16, r32: r32)
}

function unicode_tables_canadian_aboriginal() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 5120, hi: 5759, stride: 1), UnicodeRange(lo: 6320, hi: 6389, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 72368, hi: 72383, stride: 1),
    ]
    return UnicodeRangeTable(name: "Canadian_Aboriginal", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_carian() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66208, hi: 66256, stride: 1),
    ]
    return UnicodeRangeTable(name: "Carian", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_caucasian_albanian() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66864, hi: 66915, stride: 1), UnicodeRange(lo: 66927, hi: 66927, stride: 1),
    ]
    return UnicodeRangeTable(name: "Caucasian_Albanian", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_cc() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 0, hi: 31, stride: 1), UnicodeRange(lo: 127, hi: 159, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Cc", latin_offset: 2, r16: r16, r32: r32)
}

function unicode_tables_cf() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 173, hi: 1536, stride: 1363), UnicodeRange(lo: 1537, hi: 1541, stride: 1), UnicodeRange(lo: 1564, hi: 1757, stride: 193), UnicodeRange(lo: 1807, hi: 2192, stride: 385), UnicodeRange(lo: 2193, hi: 2274, stride: 81), UnicodeRange(lo: 6158, hi: 8203, stride: 2045),
        UnicodeRange(lo: 8204, hi: 8207, stride: 1), UnicodeRange(lo: 8234, hi: 8238, stride: 1), UnicodeRange(lo: 8288, hi: 8292, stride: 1), UnicodeRange(lo: 8294, hi: 8303, stride: 1), UnicodeRange(lo: 65279, hi: 65529, stride: 250), UnicodeRange(lo: 65530, hi: 65531, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 69821, hi: 69837, stride: 16), UnicodeRange(lo: 78896, hi: 78911, stride: 1), UnicodeRange(lo: 113824, hi: 113827, stride: 1), UnicodeRange(lo: 119155, hi: 119162, stride: 1), UnicodeRange(lo: 917505, hi: 917536, stride: 31), UnicodeRange(lo: 917537, hi: 917631, stride: 1),
    ]
    return UnicodeRangeTable(name: "Cf", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_chakma() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 69888, hi: 69940, stride: 1), UnicodeRange(lo: 69942, hi: 69959, stride: 1),
    ]
    return UnicodeRangeTable(name: "Chakma", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_cham() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 43520, hi: 43574, stride: 1), UnicodeRange(lo: 43584, hi: 43597, stride: 1), UnicodeRange(lo: 43600, hi: 43609, stride: 1), UnicodeRange(lo: 43612, hi: 43615, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Cham", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_cherokee() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 5024, hi: 5109, stride: 1), UnicodeRange(lo: 5112, hi: 5117, stride: 1), UnicodeRange(lo: 43888, hi: 43967, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Cherokee", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_chorasmian() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 69552, hi: 69579, stride: 1),
    ]
    return UnicodeRangeTable(name: "Chorasmian", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_cn() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 888, hi: 889, stride: 1), UnicodeRange(lo: 896, hi: 899, stride: 1), UnicodeRange(lo: 907, hi: 909, stride: 2), UnicodeRange(lo: 930, hi: 1328, stride: 398), UnicodeRange(lo: 1367, hi: 1368, stride: 1), UnicodeRange(lo: 1419, hi: 1420, stride: 1),
        UnicodeRange(lo: 1424, hi: 1480, stride: 56), UnicodeRange(lo: 1481, hi: 1487, stride: 1), UnicodeRange(lo: 1515, hi: 1518, stride: 1), UnicodeRange(lo: 1525, hi: 1535, stride: 1), UnicodeRange(lo: 1806, hi: 1867, stride: 61), UnicodeRange(lo: 1868, hi: 1970, stride: 102),
        UnicodeRange(lo: 1971, hi: 1983, stride: 1), UnicodeRange(lo: 2043, hi: 2044, stride: 1), UnicodeRange(lo: 2094, hi: 2095, stride: 1), UnicodeRange(lo: 2111, hi: 2140, stride: 29), UnicodeRange(lo: 2141, hi: 2143, stride: 2), UnicodeRange(lo: 2155, hi: 2159, stride: 1),
        UnicodeRange(lo: 2194, hi: 2198, stride: 1), UnicodeRange(lo: 2436, hi: 2445, stride: 9), UnicodeRange(lo: 2446, hi: 2449, stride: 3), UnicodeRange(lo: 2450, hi: 2473, stride: 23), UnicodeRange(lo: 2481, hi: 2483, stride: 2), UnicodeRange(lo: 2484, hi: 2485, stride: 1),
        UnicodeRange(lo: 2490, hi: 2491, stride: 1), UnicodeRange(lo: 2501, hi: 2502, stride: 1), UnicodeRange(lo: 2505, hi: 2506, stride: 1), UnicodeRange(lo: 2511, hi: 2518, stride: 1), UnicodeRange(lo: 2520, hi: 2523, stride: 1), UnicodeRange(lo: 2526, hi: 2532, stride: 6),
        UnicodeRange(lo: 2533, hi: 2559, stride: 26), UnicodeRange(lo: 2560, hi: 2564, stride: 4), UnicodeRange(lo: 2571, hi: 2574, stride: 1), UnicodeRange(lo: 2577, hi: 2578, stride: 1), UnicodeRange(lo: 2601, hi: 2609, stride: 8), UnicodeRange(lo: 2612, hi: 2618, stride: 3),
        UnicodeRange(lo: 2619, hi: 2621, stride: 2), UnicodeRange(lo: 2627, hi: 2630, stride: 1), UnicodeRange(lo: 2633, hi: 2634, stride: 1), UnicodeRange(lo: 2638, hi: 2640, stride: 1), UnicodeRange(lo: 2642, hi: 2648, stride: 1), UnicodeRange(lo: 2653, hi: 2655, stride: 2),
        UnicodeRange(lo: 2656, hi: 2661, stride: 1), UnicodeRange(lo: 2679, hi: 2688, stride: 1), UnicodeRange(lo: 2692, hi: 2702, stride: 10), UnicodeRange(lo: 2706, hi: 2729, stride: 23), UnicodeRange(lo: 2737, hi: 2740, stride: 3), UnicodeRange(lo: 2746, hi: 2747, stride: 1),
        UnicodeRange(lo: 2758, hi: 2766, stride: 4), UnicodeRange(lo: 2767, hi: 2769, stride: 2), UnicodeRange(lo: 2770, hi: 2783, stride: 1), UnicodeRange(lo: 2788, hi: 2789, stride: 1), UnicodeRange(lo: 2802, hi: 2808, stride: 1), UnicodeRange(lo: 2816, hi: 2820, stride: 4),
        UnicodeRange(lo: 2829, hi: 2830, stride: 1), UnicodeRange(lo: 2833, hi: 2834, stride: 1), UnicodeRange(lo: 2857, hi: 2865, stride: 8), UnicodeRange(lo: 2868, hi: 2874, stride: 6), UnicodeRange(lo: 2875, hi: 2885, stride: 10), UnicodeRange(lo: 2886, hi: 2889, stride: 3),
        UnicodeRange(lo: 2890, hi: 2894, stride: 4), UnicodeRange(lo: 2895, hi: 2900, stride: 1), UnicodeRange(lo: 2904, hi: 2907, stride: 1), UnicodeRange(lo: 2910, hi: 2916, stride: 6), UnicodeRange(lo: 2917, hi: 2936, stride: 19), UnicodeRange(lo: 2937, hi: 2945, stride: 1),
        UnicodeRange(lo: 2948, hi: 2955, stride: 7), UnicodeRange(lo: 2956, hi: 2957, stride: 1), UnicodeRange(lo: 2961, hi: 2966, stride: 5), UnicodeRange(lo: 2967, hi: 2968, stride: 1), UnicodeRange(lo: 2971, hi: 2973, stride: 2), UnicodeRange(lo: 2976, hi: 2978, stride: 1),
        UnicodeRange(lo: 2981, hi: 2983, stride: 1), UnicodeRange(lo: 2987, hi: 2989, stride: 1), UnicodeRange(lo: 3002, hi: 3005, stride: 1), UnicodeRange(lo: 3011, hi: 3013, stride: 1), UnicodeRange(lo: 3017, hi: 3022, stride: 5), UnicodeRange(lo: 3023, hi: 3025, stride: 2),
        UnicodeRange(lo: 3026, hi: 3030, stride: 1), UnicodeRange(lo: 3032, hi: 3045, stride: 1), UnicodeRange(lo: 3067, hi: 3071, stride: 1), UnicodeRange(lo: 3085, hi: 3089, stride: 4), UnicodeRange(lo: 3113, hi: 3130, stride: 17), UnicodeRange(lo: 3131, hi: 3141, stride: 10),
        UnicodeRange(lo: 3145, hi: 3150, stride: 5), UnicodeRange(lo: 3151, hi: 3156, stride: 1), UnicodeRange(lo: 3159, hi: 3163, stride: 4), UnicodeRange(lo: 3166, hi: 3167, stride: 1), UnicodeRange(lo: 3172, hi: 3173, stride: 1), UnicodeRange(lo: 3184, hi: 3190, stride: 1),
        UnicodeRange(lo: 3213, hi: 3217, stride: 4), UnicodeRange(lo: 3241, hi: 3252, stride: 11), UnicodeRange(lo: 3258, hi: 3259, stride: 1), UnicodeRange(lo: 3269, hi: 3273, stride: 4), UnicodeRange(lo: 3278, hi: 3284, stride: 1), UnicodeRange(lo: 3287, hi: 3291, stride: 1),
        UnicodeRange(lo: 3295, hi: 3300, stride: 5), UnicodeRange(lo: 3301, hi: 3312, stride: 11), UnicodeRange(lo: 3316, hi: 3327, stride: 1), UnicodeRange(lo: 3341, hi: 3345, stride: 4), UnicodeRange(lo: 3397, hi: 3401, stride: 4), UnicodeRange(lo: 3408, hi: 3411, stride: 1),
        UnicodeRange(lo: 3428, hi: 3429, stride: 1), UnicodeRange(lo: 3456, hi: 3460, stride: 4), UnicodeRange(lo: 3479, hi: 3481, stride: 1), UnicodeRange(lo: 3506, hi: 3516, stride: 10), UnicodeRange(lo: 3518, hi: 3519, stride: 1), UnicodeRange(lo: 3527, hi: 3529, stride: 1),
        UnicodeRange(lo: 3531, hi: 3534, stride: 1), UnicodeRange(lo: 3541, hi: 3543, stride: 2), UnicodeRange(lo: 3552, hi: 3557, stride: 1), UnicodeRange(lo: 3568, hi: 3569, stride: 1), UnicodeRange(lo: 3573, hi: 3584, stride: 1), UnicodeRange(lo: 3643, hi: 3646, stride: 1),
        UnicodeRange(lo: 3676, hi: 3712, stride: 1), UnicodeRange(lo: 3715, hi: 3717, stride: 2), UnicodeRange(lo: 3723, hi: 3748, stride: 25), UnicodeRange(lo: 3750, hi: 3774, stride: 24), UnicodeRange(lo: 3775, hi: 3781, stride: 6), UnicodeRange(lo: 3783, hi: 3791, stride: 8),
        UnicodeRange(lo: 3802, hi: 3803, stride: 1), UnicodeRange(lo: 3808, hi: 3839, stride: 1), UnicodeRange(lo: 3912, hi: 3949, stride: 37), UnicodeRange(lo: 3950, hi: 3952, stride: 1), UnicodeRange(lo: 3992, hi: 4029, stride: 37), UnicodeRange(lo: 4045, hi: 4059, stride: 14),
        UnicodeRange(lo: 4060, hi: 4095, stride: 1), UnicodeRange(lo: 4294, hi: 4296, stride: 2), UnicodeRange(lo: 4297, hi: 4300, stride: 1), UnicodeRange(lo: 4302, hi: 4303, stride: 1), UnicodeRange(lo: 4681, hi: 4686, stride: 5), UnicodeRange(lo: 4687, hi: 4695, stride: 8),
        UnicodeRange(lo: 4697, hi: 4702, stride: 5), UnicodeRange(lo: 4703, hi: 4745, stride: 42), UnicodeRange(lo: 4750, hi: 4751, stride: 1), UnicodeRange(lo: 4785, hi: 4790, stride: 5), UnicodeRange(lo: 4791, hi: 4799, stride: 8), UnicodeRange(lo: 4801, hi: 4806, stride: 5),
        UnicodeRange(lo: 4807, hi: 4823, stride: 16), UnicodeRange(lo: 4881, hi: 4886, stride: 5), UnicodeRange(lo: 4887, hi: 4955, stride: 68), UnicodeRange(lo: 4956, hi: 4989, stride: 33), UnicodeRange(lo: 4990, hi: 4991, stride: 1), UnicodeRange(lo: 5018, hi: 5023, stride: 1),
        UnicodeRange(lo: 5110, hi: 5111, stride: 1), UnicodeRange(lo: 5118, hi: 5119, stride: 1), UnicodeRange(lo: 5789, hi: 5791, stride: 1), UnicodeRange(lo: 5881, hi: 5887, stride: 1), UnicodeRange(lo: 5910, hi: 5918, stride: 1), UnicodeRange(lo: 5943, hi: 5951, stride: 1),
        UnicodeRange(lo: 5972, hi: 5983, stride: 1), UnicodeRange(lo: 5997, hi: 6001, stride: 4), UnicodeRange(lo: 6004, hi: 6015, stride: 1), UnicodeRange(lo: 6110, hi: 6111, stride: 1), UnicodeRange(lo: 6122, hi: 6127, stride: 1), UnicodeRange(lo: 6138, hi: 6143, stride: 1),
        UnicodeRange(lo: 6170, hi: 6175, stride: 1), UnicodeRange(lo: 6265, hi: 6271, stride: 1), UnicodeRange(lo: 6315, hi: 6319, stride: 1), UnicodeRange(lo: 6390, hi: 6399, stride: 1), UnicodeRange(lo: 6431, hi: 6444, stride: 13), UnicodeRange(lo: 6445, hi: 6447, stride: 1),
        UnicodeRange(lo: 6460, hi: 6463, stride: 1), UnicodeRange(lo: 6465, hi: 6467, stride: 1), UnicodeRange(lo: 6510, hi: 6511, stride: 1), UnicodeRange(lo: 6517, hi: 6527, stride: 1), UnicodeRange(lo: 6572, hi: 6575, stride: 1), UnicodeRange(lo: 6602, hi: 6607, stride: 1),
        UnicodeRange(lo: 6619, hi: 6621, stride: 1), UnicodeRange(lo: 6684, hi: 6685, stride: 1), UnicodeRange(lo: 6751, hi: 6781, stride: 30), UnicodeRange(lo: 6782, hi: 6794, stride: 12), UnicodeRange(lo: 6795, hi: 6799, stride: 1), UnicodeRange(lo: 6810, hi: 6815, stride: 1),
        UnicodeRange(lo: 6830, hi: 6831, stride: 1), UnicodeRange(lo: 6878, hi: 6879, stride: 1), UnicodeRange(lo: 6892, hi: 6911, stride: 1), UnicodeRange(lo: 6989, hi: 7156, stride: 167), UnicodeRange(lo: 7157, hi: 7163, stride: 1), UnicodeRange(lo: 7224, hi: 7226, stride: 1),
        UnicodeRange(lo: 7242, hi: 7244, stride: 1), UnicodeRange(lo: 7307, hi: 7311, stride: 1), UnicodeRange(lo: 7355, hi: 7356, stride: 1), UnicodeRange(lo: 7368, hi: 7375, stride: 1), UnicodeRange(lo: 7419, hi: 7423, stride: 1), UnicodeRange(lo: 7958, hi: 7959, stride: 1),
        UnicodeRange(lo: 7966, hi: 7967, stride: 1), UnicodeRange(lo: 8006, hi: 8007, stride: 1), UnicodeRange(lo: 8014, hi: 8015, stride: 1), UnicodeRange(lo: 8024, hi: 8030, stride: 2), UnicodeRange(lo: 8062, hi: 8063, stride: 1), UnicodeRange(lo: 8117, hi: 8133, stride: 16),
        UnicodeRange(lo: 8148, hi: 8149, stride: 1), UnicodeRange(lo: 8156, hi: 8176, stride: 20), UnicodeRange(lo: 8177, hi: 8181, stride: 4), UnicodeRange(lo: 8191, hi: 8293, stride: 102), UnicodeRange(lo: 8306, hi: 8307, stride: 1), UnicodeRange(lo: 8335, hi: 8349, stride: 14),
        UnicodeRange(lo: 8350, hi: 8351, stride: 1), UnicodeRange(lo: 8386, hi: 8399, stride: 1), UnicodeRange(lo: 8433, hi: 8447, stride: 1), UnicodeRange(lo: 8588, hi: 8591, stride: 1), UnicodeRange(lo: 9258, hi: 9279, stride: 1), UnicodeRange(lo: 9291, hi: 9311, stride: 1),
        UnicodeRange(lo: 11124, hi: 11125, stride: 1), UnicodeRange(lo: 11508, hi: 11512, stride: 1), UnicodeRange(lo: 11558, hi: 11560, stride: 2), UnicodeRange(lo: 11561, hi: 11564, stride: 1), UnicodeRange(lo: 11566, hi: 11567, stride: 1), UnicodeRange(lo: 11624, hi: 11630, stride: 1),
        UnicodeRange(lo: 11633, hi: 11646, stride: 1), UnicodeRange(lo: 11671, hi: 11679, stride: 1), UnicodeRange(lo: 11687, hi: 11743, stride: 8), UnicodeRange(lo: 11870, hi: 11903, stride: 1), UnicodeRange(lo: 11930, hi: 12020, stride: 90), UnicodeRange(lo: 12021, hi: 12031, stride: 1),
        UnicodeRange(lo: 12246, hi: 12271, stride: 1), UnicodeRange(lo: 12352, hi: 12439, stride: 87), UnicodeRange(lo: 12440, hi: 12544, stride: 104), UnicodeRange(lo: 12545, hi: 12548, stride: 1), UnicodeRange(lo: 12592, hi: 12687, stride: 95), UnicodeRange(lo: 12774, hi: 12782, stride: 1),
        UnicodeRange(lo: 12831, hi: 42125, stride: 29294), UnicodeRange(lo: 42126, hi: 42127, stride: 1), UnicodeRange(lo: 42183, hi: 42191, stride: 1), UnicodeRange(lo: 42540, hi: 42559, stride: 1), UnicodeRange(lo: 42744, hi: 42751, stride: 1), UnicodeRange(lo: 42973, hi: 42992, stride: 1),
        UnicodeRange(lo: 43053, hi: 43055, stride: 1), UnicodeRange(lo: 43066, hi: 43071, stride: 1), UnicodeRange(lo: 43128, hi: 43135, stride: 1), UnicodeRange(lo: 43206, hi: 43213, stride: 1), UnicodeRange(lo: 43226, hi: 43231, stride: 1), UnicodeRange(lo: 43348, hi: 43358, stride: 1),
        UnicodeRange(lo: 43389, hi: 43391, stride: 1), UnicodeRange(lo: 43470, hi: 43482, stride: 12), UnicodeRange(lo: 43483, hi: 43485, stride: 1), UnicodeRange(lo: 43519, hi: 43575, stride: 56), UnicodeRange(lo: 43576, hi: 43583, stride: 1), UnicodeRange(lo: 43598, hi: 43599, stride: 1),
        UnicodeRange(lo: 43610, hi: 43611, stride: 1), UnicodeRange(lo: 43715, hi: 43738, stride: 1), UnicodeRange(lo: 43767, hi: 43776, stride: 1), UnicodeRange(lo: 43783, hi: 43784, stride: 1), UnicodeRange(lo: 43791, hi: 43792, stride: 1), UnicodeRange(lo: 43799, hi: 43807, stride: 1),
        UnicodeRange(lo: 43815, hi: 43823, stride: 8), UnicodeRange(lo: 43884, hi: 43887, stride: 1), UnicodeRange(lo: 44014, hi: 44015, stride: 1), UnicodeRange(lo: 44026, hi: 44031, stride: 1), UnicodeRange(lo: 55204, hi: 55215, stride: 1), UnicodeRange(lo: 55239, hi: 55242, stride: 1),
        UnicodeRange(lo: 55292, hi: 55295, stride: 1), UnicodeRange(lo: 64110, hi: 64111, stride: 1), UnicodeRange(lo: 64218, hi: 64255, stride: 1), UnicodeRange(lo: 64263, hi: 64274, stride: 1), UnicodeRange(lo: 64280, hi: 64284, stride: 1), UnicodeRange(lo: 64311, hi: 64317, stride: 6),
        UnicodeRange(lo: 64319, hi: 64325, stride: 3), UnicodeRange(lo: 64976, hi: 65007, stride: 1), UnicodeRange(lo: 65050, hi: 65055, stride: 1), UnicodeRange(lo: 65107, hi: 65127, stride: 20), UnicodeRange(lo: 65132, hi: 65135, stride: 1), UnicodeRange(lo: 65141, hi: 65277, stride: 136),
        UnicodeRange(lo: 65278, hi: 65280, stride: 2), UnicodeRange(lo: 65471, hi: 65473, stride: 1), UnicodeRange(lo: 65480, hi: 65481, stride: 1), UnicodeRange(lo: 65488, hi: 65489, stride: 1), UnicodeRange(lo: 65496, hi: 65497, stride: 1), UnicodeRange(lo: 65501, hi: 65503, stride: 1),
        UnicodeRange(lo: 65511, hi: 65519, stride: 8), UnicodeRange(lo: 65520, hi: 65528, stride: 1), UnicodeRange(lo: 65534, hi: 65535, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 65548, hi: 65575, stride: 27), UnicodeRange(lo: 65595, hi: 65598, stride: 3), UnicodeRange(lo: 65614, hi: 65615, stride: 1), UnicodeRange(lo: 65630, hi: 65663, stride: 1), UnicodeRange(lo: 65787, hi: 65791, stride: 1), UnicodeRange(lo: 65795, hi: 65798, stride: 1),
        UnicodeRange(lo: 65844, hi: 65846, stride: 1), UnicodeRange(lo: 65935, hi: 65949, stride: 14), UnicodeRange(lo: 65950, hi: 65951, stride: 1), UnicodeRange(lo: 65953, hi: 65999, stride: 1), UnicodeRange(lo: 66046, hi: 66175, stride: 1), UnicodeRange(lo: 66205, hi: 66207, stride: 1),
        UnicodeRange(lo: 66257, hi: 66271, stride: 1), UnicodeRange(lo: 66300, hi: 66303, stride: 1), UnicodeRange(lo: 66340, hi: 66348, stride: 1), UnicodeRange(lo: 66379, hi: 66383, stride: 1), UnicodeRange(lo: 66427, hi: 66431, stride: 1), UnicodeRange(lo: 66462, hi: 66500, stride: 38),
        UnicodeRange(lo: 66501, hi: 66503, stride: 1), UnicodeRange(lo: 66518, hi: 66559, stride: 1), UnicodeRange(lo: 66718, hi: 66719, stride: 1), UnicodeRange(lo: 66730, hi: 66735, stride: 1), UnicodeRange(lo: 66772, hi: 66775, stride: 1), UnicodeRange(lo: 66812, hi: 66815, stride: 1),
        UnicodeRange(lo: 66856, hi: 66863, stride: 1), UnicodeRange(lo: 66916, hi: 66926, stride: 1), UnicodeRange(lo: 66939, hi: 66955, stride: 16), UnicodeRange(lo: 66963, hi: 66966, stride: 3), UnicodeRange(lo: 66978, hi: 66994, stride: 16), UnicodeRange(lo: 67002, hi: 67005, stride: 3),
        UnicodeRange(lo: 67006, hi: 67007, stride: 1), UnicodeRange(lo: 67060, hi: 67071, stride: 1), UnicodeRange(lo: 67383, hi: 67391, stride: 1), UnicodeRange(lo: 67414, hi: 67423, stride: 1), UnicodeRange(lo: 67432, hi: 67455, stride: 1), UnicodeRange(lo: 67462, hi: 67505, stride: 43),
        UnicodeRange(lo: 67515, hi: 67583, stride: 1), UnicodeRange(lo: 67590, hi: 67591, stride: 1), UnicodeRange(lo: 67593, hi: 67638, stride: 45), UnicodeRange(lo: 67641, hi: 67643, stride: 1), UnicodeRange(lo: 67645, hi: 67646, stride: 1), UnicodeRange(lo: 67670, hi: 67743, stride: 73),
        UnicodeRange(lo: 67744, hi: 67750, stride: 1), UnicodeRange(lo: 67760, hi: 67807, stride: 1), UnicodeRange(lo: 67827, hi: 67830, stride: 3), UnicodeRange(lo: 67831, hi: 67834, stride: 1), UnicodeRange(lo: 67868, hi: 67870, stride: 1), UnicodeRange(lo: 67898, hi: 67902, stride: 1),
        UnicodeRange(lo: 67930, hi: 67967, stride: 1), UnicodeRange(lo: 68024, hi: 68027, stride: 1), UnicodeRange(lo: 68048, hi: 68049, stride: 1), UnicodeRange(lo: 68100, hi: 68103, stride: 3), UnicodeRange(lo: 68104, hi: 68107, stride: 1), UnicodeRange(lo: 68116, hi: 68120, stride: 4),
        UnicodeRange(lo: 68150, hi: 68151, stride: 1), UnicodeRange(lo: 68155, hi: 68158, stride: 1), UnicodeRange(lo: 68169, hi: 68175, stride: 1), UnicodeRange(lo: 68185, hi: 68191, stride: 1), UnicodeRange(lo: 68256, hi: 68287, stride: 1), UnicodeRange(lo: 68327, hi: 68330, stride: 1),
        UnicodeRange(lo: 68343, hi: 68351, stride: 1), UnicodeRange(lo: 68406, hi: 68408, stride: 1), UnicodeRange(lo: 68438, hi: 68439, stride: 1), UnicodeRange(lo: 68467, hi: 68471, stride: 1), UnicodeRange(lo: 68498, hi: 68504, stride: 1), UnicodeRange(lo: 68509, hi: 68520, stride: 1),
        UnicodeRange(lo: 68528, hi: 68607, stride: 1), UnicodeRange(lo: 68681, hi: 68735, stride: 1), UnicodeRange(lo: 68787, hi: 68799, stride: 1), UnicodeRange(lo: 68851, hi: 68857, stride: 1), UnicodeRange(lo: 68904, hi: 68911, stride: 1), UnicodeRange(lo: 68922, hi: 68927, stride: 1),
        UnicodeRange(lo: 68966, hi: 68968, stride: 1), UnicodeRange(lo: 68998, hi: 69005, stride: 1), UnicodeRange(lo: 69008, hi: 69215, stride: 1), UnicodeRange(lo: 69247, hi: 69290, stride: 43), UnicodeRange(lo: 69294, hi: 69295, stride: 1), UnicodeRange(lo: 69298, hi: 69313, stride: 1),
        UnicodeRange(lo: 69320, hi: 69327, stride: 1), UnicodeRange(lo: 69337, hi: 69369, stride: 1), UnicodeRange(lo: 69416, hi: 69423, stride: 1), UnicodeRange(lo: 69466, hi: 69487, stride: 1), UnicodeRange(lo: 69514, hi: 69551, stride: 1), UnicodeRange(lo: 69580, hi: 69599, stride: 1),
        UnicodeRange(lo: 69623, hi: 69631, stride: 1), UnicodeRange(lo: 69710, hi: 69713, stride: 1), UnicodeRange(lo: 69750, hi: 69758, stride: 1), UnicodeRange(lo: 69827, hi: 69836, stride: 1), UnicodeRange(lo: 69838, hi: 69839, stride: 1), UnicodeRange(lo: 69865, hi: 69871, stride: 1),
        UnicodeRange(lo: 69882, hi: 69887, stride: 1), UnicodeRange(lo: 69941, hi: 69960, stride: 19), UnicodeRange(lo: 69961, hi: 69967, stride: 1), UnicodeRange(lo: 70007, hi: 70015, stride: 1), UnicodeRange(lo: 70112, hi: 70133, stride: 21), UnicodeRange(lo: 70134, hi: 70143, stride: 1),
        UnicodeRange(lo: 70162, hi: 70210, stride: 48), UnicodeRange(lo: 70211, hi: 70271, stride: 1), UnicodeRange(lo: 70279, hi: 70281, stride: 2), UnicodeRange(lo: 70286, hi: 70302, stride: 16), UnicodeRange(lo: 70314, hi: 70319, stride: 1), UnicodeRange(lo: 70379, hi: 70383, stride: 1),
        UnicodeRange(lo: 70394, hi: 70399, stride: 1), UnicodeRange(lo: 70404, hi: 70413, stride: 9), UnicodeRange(lo: 70414, hi: 70417, stride: 3), UnicodeRange(lo: 70418, hi: 70441, stride: 23), UnicodeRange(lo: 70449, hi: 70452, stride: 3), UnicodeRange(lo: 70458, hi: 70469, stride: 11),
        UnicodeRange(lo: 70470, hi: 70473, stride: 3), UnicodeRange(lo: 70474, hi: 70478, stride: 4), UnicodeRange(lo: 70479, hi: 70481, stride: 2), UnicodeRange(lo: 70482, hi: 70486, stride: 1), UnicodeRange(lo: 70488, hi: 70492, stride: 1), UnicodeRange(lo: 70500, hi: 70501, stride: 1),
        UnicodeRange(lo: 70509, hi: 70511, stride: 1), UnicodeRange(lo: 70517, hi: 70527, stride: 1), UnicodeRange(lo: 70538, hi: 70540, stride: 2), UnicodeRange(lo: 70541, hi: 70543, stride: 2), UnicodeRange(lo: 70582, hi: 70593, stride: 11), UnicodeRange(lo: 70595, hi: 70596, stride: 1),
        UnicodeRange(lo: 70598, hi: 70603, stride: 5), UnicodeRange(lo: 70614, hi: 70617, stride: 3), UnicodeRange(lo: 70618, hi: 70624, stride: 1), UnicodeRange(lo: 70627, hi: 70655, stride: 1), UnicodeRange(lo: 70748, hi: 70754, stride: 6), UnicodeRange(lo: 70755, hi: 70783, stride: 1),
        UnicodeRange(lo: 70856, hi: 70863, stride: 1), UnicodeRange(lo: 70874, hi: 71039, stride: 1), UnicodeRange(lo: 71094, hi: 71095, stride: 1), UnicodeRange(lo: 71134, hi: 71167, stride: 1), UnicodeRange(lo: 71237, hi: 71247, stride: 1), UnicodeRange(lo: 71258, hi: 71263, stride: 1),
        UnicodeRange(lo: 71277, hi: 71295, stride: 1), UnicodeRange(lo: 71354, hi: 71359, stride: 1), UnicodeRange(lo: 71370, hi: 71375, stride: 1), UnicodeRange(lo: 71396, hi: 71423, stride: 1), UnicodeRange(lo: 71451, hi: 71452, stride: 1), UnicodeRange(lo: 71468, hi: 71471, stride: 1),
        UnicodeRange(lo: 71495, hi: 71679, stride: 1), UnicodeRange(lo: 71740, hi: 71839, stride: 1), UnicodeRange(lo: 71923, hi: 71934, stride: 1), UnicodeRange(lo: 71943, hi: 71944, stride: 1), UnicodeRange(lo: 71946, hi: 71947, stride: 1), UnicodeRange(lo: 71956, hi: 71959, stride: 3),
        UnicodeRange(lo: 71990, hi: 71993, stride: 3), UnicodeRange(lo: 71994, hi: 72007, stride: 13), UnicodeRange(lo: 72008, hi: 72015, stride: 1), UnicodeRange(lo: 72026, hi: 72095, stride: 1), UnicodeRange(lo: 72104, hi: 72105, stride: 1), UnicodeRange(lo: 72152, hi: 72153, stride: 1),
        UnicodeRange(lo: 72165, hi: 72191, stride: 1), UnicodeRange(lo: 72264, hi: 72271, stride: 1), UnicodeRange(lo: 72355, hi: 72367, stride: 1), UnicodeRange(lo: 72441, hi: 72447, stride: 1), UnicodeRange(lo: 72458, hi: 72543, stride: 1), UnicodeRange(lo: 72552, hi: 72639, stride: 1),
        UnicodeRange(lo: 72674, hi: 72687, stride: 1), UnicodeRange(lo: 72698, hi: 72703, stride: 1), UnicodeRange(lo: 72713, hi: 72759, stride: 46), UnicodeRange(lo: 72774, hi: 72783, stride: 1), UnicodeRange(lo: 72813, hi: 72815, stride: 1), UnicodeRange(lo: 72848, hi: 72849, stride: 1),
        UnicodeRange(lo: 72872, hi: 72887, stride: 15), UnicodeRange(lo: 72888, hi: 72959, stride: 1), UnicodeRange(lo: 72967, hi: 72970, stride: 3), UnicodeRange(lo: 73015, hi: 73017, stride: 1), UnicodeRange(lo: 73019, hi: 73022, stride: 3), UnicodeRange(lo: 73032, hi: 73039, stride: 1),
        UnicodeRange(lo: 73050, hi: 73055, stride: 1), UnicodeRange(lo: 73062, hi: 73065, stride: 3), UnicodeRange(lo: 73103, hi: 73106, stride: 3), UnicodeRange(lo: 73113, hi: 73119, stride: 1), UnicodeRange(lo: 73130, hi: 73135, stride: 1), UnicodeRange(lo: 73180, hi: 73183, stride: 1),
        UnicodeRange(lo: 73194, hi: 73439, stride: 1), UnicodeRange(lo: 73465, hi: 73471, stride: 1), UnicodeRange(lo: 73489, hi: 73531, stride: 42), UnicodeRange(lo: 73532, hi: 73533, stride: 1), UnicodeRange(lo: 73563, hi: 73647, stride: 1), UnicodeRange(lo: 73649, hi: 73663, stride: 1),
        UnicodeRange(lo: 73714, hi: 73726, stride: 1), UnicodeRange(lo: 74650, hi: 74751, stride: 1), UnicodeRange(lo: 74863, hi: 74869, stride: 6), UnicodeRange(lo: 74870, hi: 74879, stride: 1), UnicodeRange(lo: 75076, hi: 77711, stride: 1), UnicodeRange(lo: 77811, hi: 77823, stride: 1),
        UnicodeRange(lo: 78934, hi: 78943, stride: 1), UnicodeRange(lo: 82939, hi: 82943, stride: 1), UnicodeRange(lo: 83527, hi: 90367, stride: 1), UnicodeRange(lo: 90426, hi: 92159, stride: 1), UnicodeRange(lo: 92729, hi: 92735, stride: 1), UnicodeRange(lo: 92767, hi: 92778, stride: 11),
        UnicodeRange(lo: 92779, hi: 92781, stride: 1), UnicodeRange(lo: 92863, hi: 92874, stride: 11), UnicodeRange(lo: 92875, hi: 92879, stride: 1), UnicodeRange(lo: 92910, hi: 92911, stride: 1), UnicodeRange(lo: 92918, hi: 92927, stride: 1), UnicodeRange(lo: 92998, hi: 93007, stride: 1),
        UnicodeRange(lo: 93018, hi: 93026, stride: 8), UnicodeRange(lo: 93048, hi: 93052, stride: 1), UnicodeRange(lo: 93072, hi: 93503, stride: 1), UnicodeRange(lo: 93562, hi: 93759, stride: 1), UnicodeRange(lo: 93851, hi: 93855, stride: 1), UnicodeRange(lo: 93881, hi: 93882, stride: 1),
        UnicodeRange(lo: 93908, hi: 93951, stride: 1), UnicodeRange(lo: 94027, hi: 94030, stride: 1), UnicodeRange(lo: 94088, hi: 94094, stride: 1), UnicodeRange(lo: 94112, hi: 94175, stride: 1), UnicodeRange(lo: 94181, hi: 94191, stride: 1), UnicodeRange(lo: 94199, hi: 94207, stride: 1),
        UnicodeRange(lo: 101590, hi: 101630, stride: 1), UnicodeRange(lo: 101663, hi: 101759, stride: 1), UnicodeRange(lo: 101875, hi: 110575, stride: 1), UnicodeRange(lo: 110580, hi: 110588, stride: 8), UnicodeRange(lo: 110591, hi: 110883, stride: 292), UnicodeRange(lo: 110884, hi: 110897, stride: 1),
        UnicodeRange(lo: 110899, hi: 110927, stride: 1), UnicodeRange(lo: 110931, hi: 110932, stride: 1), UnicodeRange(lo: 110934, hi: 110947, stride: 1), UnicodeRange(lo: 110952, hi: 110959, stride: 1), UnicodeRange(lo: 111356, hi: 113663, stride: 1), UnicodeRange(lo: 113771, hi: 113775, stride: 1),
        UnicodeRange(lo: 113789, hi: 113791, stride: 1), UnicodeRange(lo: 113801, hi: 113807, stride: 1), UnicodeRange(lo: 113818, hi: 113819, stride: 1), UnicodeRange(lo: 113828, hi: 117759, stride: 1), UnicodeRange(lo: 118013, hi: 118015, stride: 1), UnicodeRange(lo: 118452, hi: 118457, stride: 1),
        UnicodeRange(lo: 118481, hi: 118495, stride: 1), UnicodeRange(lo: 118513, hi: 118527, stride: 1), UnicodeRange(lo: 118574, hi: 118575, stride: 1), UnicodeRange(lo: 118599, hi: 118607, stride: 1), UnicodeRange(lo: 118724, hi: 118783, stride: 1), UnicodeRange(lo: 119030, hi: 119039, stride: 1),
        UnicodeRange(lo: 119079, hi: 119080, stride: 1), UnicodeRange(lo: 119275, hi: 119295, stride: 1), UnicodeRange(lo: 119366, hi: 119487, stride: 1), UnicodeRange(lo: 119508, hi: 119519, stride: 1), UnicodeRange(lo: 119540, hi: 119551, stride: 1), UnicodeRange(lo: 119639, hi: 119647, stride: 1),
        UnicodeRange(lo: 119673, hi: 119807, stride: 1), UnicodeRange(lo: 119893, hi: 119965, stride: 72), UnicodeRange(lo: 119968, hi: 119969, stride: 1), UnicodeRange(lo: 119971, hi: 119972, stride: 1), UnicodeRange(lo: 119975, hi: 119976, stride: 1), UnicodeRange(lo: 119981, hi: 119994, stride: 13),
        UnicodeRange(lo: 119996, hi: 120004, stride: 8), UnicodeRange(lo: 120070, hi: 120075, stride: 5), UnicodeRange(lo: 120076, hi: 120085, stride: 9), UnicodeRange(lo: 120093, hi: 120122, stride: 29), UnicodeRange(lo: 120127, hi: 120133, stride: 6), UnicodeRange(lo: 120135, hi: 120137, stride: 1),
        UnicodeRange(lo: 120145, hi: 120486, stride: 341), UnicodeRange(lo: 120487, hi: 120780, stride: 293), UnicodeRange(lo: 120781, hi: 121484, stride: 703), UnicodeRange(lo: 121485, hi: 121498, stride: 1), UnicodeRange(lo: 121504, hi: 121520, stride: 16), UnicodeRange(lo: 121521, hi: 122623, stride: 1),
        UnicodeRange(lo: 122655, hi: 122660, stride: 1), UnicodeRange(lo: 122667, hi: 122879, stride: 1), UnicodeRange(lo: 122887, hi: 122905, stride: 18), UnicodeRange(lo: 122906, hi: 122914, stride: 8), UnicodeRange(lo: 122917, hi: 122923, stride: 6), UnicodeRange(lo: 122924, hi: 122927, stride: 1),
        UnicodeRange(lo: 122990, hi: 123022, stride: 1), UnicodeRange(lo: 123024, hi: 123135, stride: 1), UnicodeRange(lo: 123181, hi: 123183, stride: 1), UnicodeRange(lo: 123198, hi: 123199, stride: 1), UnicodeRange(lo: 123210, hi: 123213, stride: 1), UnicodeRange(lo: 123216, hi: 123535, stride: 1),
        UnicodeRange(lo: 123567, hi: 123583, stride: 1), UnicodeRange(lo: 123642, hi: 123646, stride: 1), UnicodeRange(lo: 123648, hi: 124111, stride: 1), UnicodeRange(lo: 124154, hi: 124367, stride: 1), UnicodeRange(lo: 124411, hi: 124414, stride: 1), UnicodeRange(lo: 124416, hi: 124607, stride: 1),
        UnicodeRange(lo: 124639, hi: 124662, stride: 23), UnicodeRange(lo: 124663, hi: 124669, stride: 1), UnicodeRange(lo: 124672, hi: 124895, stride: 1), UnicodeRange(lo: 124903, hi: 124908, stride: 5), UnicodeRange(lo: 124911, hi: 124927, stride: 16), UnicodeRange(lo: 125125, hi: 125126, stride: 1),
        UnicodeRange(lo: 125143, hi: 125183, stride: 1), UnicodeRange(lo: 125260, hi: 125263, stride: 1), UnicodeRange(lo: 125274, hi: 125277, stride: 1), UnicodeRange(lo: 125280, hi: 126064, stride: 1), UnicodeRange(lo: 126133, hi: 126208, stride: 1), UnicodeRange(lo: 126270, hi: 126463, stride: 1),
        UnicodeRange(lo: 126468, hi: 126496, stride: 28), UnicodeRange(lo: 126499, hi: 126501, stride: 2), UnicodeRange(lo: 126502, hi: 126504, stride: 2), UnicodeRange(lo: 126515, hi: 126520, stride: 5), UnicodeRange(lo: 126522, hi: 126524, stride: 2), UnicodeRange(lo: 126525, hi: 126529, stride: 1),
        UnicodeRange(lo: 126531, hi: 126534, stride: 1), UnicodeRange(lo: 126536, hi: 126540, stride: 2), UnicodeRange(lo: 126544, hi: 126547, stride: 3), UnicodeRange(lo: 126549, hi: 126550, stride: 1), UnicodeRange(lo: 126552, hi: 126560, stride: 2), UnicodeRange(lo: 126563, hi: 126565, stride: 2),
        UnicodeRange(lo: 126566, hi: 126571, stride: 5), UnicodeRange(lo: 126579, hi: 126589, stride: 5), UnicodeRange(lo: 126591, hi: 126602, stride: 11), UnicodeRange(lo: 126620, hi: 126624, stride: 1), UnicodeRange(lo: 126628, hi: 126634, stride: 6), UnicodeRange(lo: 126652, hi: 126703, stride: 1),
        UnicodeRange(lo: 126706, hi: 126975, stride: 1), UnicodeRange(lo: 127020, hi: 127023, stride: 1), UnicodeRange(lo: 127124, hi: 127135, stride: 1), UnicodeRange(lo: 127151, hi: 127152, stride: 1), UnicodeRange(lo: 127168, hi: 127184, stride: 16), UnicodeRange(lo: 127222, hi: 127231, stride: 1),
        UnicodeRange(lo: 127406, hi: 127461, stride: 1), UnicodeRange(lo: 127491, hi: 127503, stride: 1), UnicodeRange(lo: 127548, hi: 127551, stride: 1), UnicodeRange(lo: 127561, hi: 127567, stride: 1), UnicodeRange(lo: 127570, hi: 127583, stride: 1), UnicodeRange(lo: 127590, hi: 127743, stride: 1),
        UnicodeRange(lo: 128729, hi: 128731, stride: 1), UnicodeRange(lo: 128749, hi: 128751, stride: 1), UnicodeRange(lo: 128765, hi: 128767, stride: 1), UnicodeRange(lo: 128986, hi: 128991, stride: 1), UnicodeRange(lo: 129004, hi: 129007, stride: 1), UnicodeRange(lo: 129009, hi: 129023, stride: 1),
        UnicodeRange(lo: 129036, hi: 129039, stride: 1), UnicodeRange(lo: 129096, hi: 129103, stride: 1), UnicodeRange(lo: 129114, hi: 129119, stride: 1), UnicodeRange(lo: 129160, hi: 129167, stride: 1), UnicodeRange(lo: 129198, hi: 129199, stride: 1), UnicodeRange(lo: 129212, hi: 129215, stride: 1),
        UnicodeRange(lo: 129218, hi: 129231, stride: 1), UnicodeRange(lo: 129241, hi: 129279, stride: 1), UnicodeRange(lo: 129624, hi: 129631, stride: 1), UnicodeRange(lo: 129646, hi: 129647, stride: 1), UnicodeRange(lo: 129661, hi: 129663, stride: 1), UnicodeRange(lo: 129675, hi: 129677, stride: 1),
        UnicodeRange(lo: 129735, hi: 129737, stride: 2), UnicodeRange(lo: 129738, hi: 129740, stride: 1), UnicodeRange(lo: 129757, hi: 129758, stride: 1), UnicodeRange(lo: 129771, hi: 129774, stride: 1), UnicodeRange(lo: 129785, hi: 129791, stride: 1), UnicodeRange(lo: 129939, hi: 130043, stride: 104),
        UnicodeRange(lo: 130044, hi: 131071, stride: 1), UnicodeRange(lo: 173792, hi: 173823, stride: 1), UnicodeRange(lo: 178206, hi: 178207, stride: 1), UnicodeRange(lo: 183982, hi: 183983, stride: 1), UnicodeRange(lo: 191457, hi: 191471, stride: 1), UnicodeRange(lo: 192094, hi: 194559, stride: 1),
        UnicodeRange(lo: 195102, hi: 196607, stride: 1), UnicodeRange(lo: 201547, hi: 201551, stride: 1), UnicodeRange(lo: 210042, hi: 917504, stride: 1), UnicodeRange(lo: 917506, hi: 917535, stride: 1), UnicodeRange(lo: 917632, hi: 917759, stride: 1), UnicodeRange(lo: 918000, hi: 983039, stride: 1),
        UnicodeRange(lo: 1048574, hi: 1048575, stride: 1), UnicodeRange(lo: 1114110, hi: 1114111, stride: 1),
    ]
    return UnicodeRangeTable(name: "Cn", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_co() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 57344, hi: 63743, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 983040, hi: 1048573, stride: 1), UnicodeRange(lo: 1048576, hi: 1114109, stride: 1),
    ]
    return UnicodeRangeTable(name: "Co", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_common() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 0, hi: 64, stride: 1), UnicodeRange(lo: 91, hi: 96, stride: 1), UnicodeRange(lo: 123, hi: 169, stride: 1), UnicodeRange(lo: 171, hi: 185, stride: 1), UnicodeRange(lo: 187, hi: 191, stride: 1), UnicodeRange(lo: 215, hi: 247, stride: 32),
        UnicodeRange(lo: 697, hi: 735, stride: 1), UnicodeRange(lo: 741, hi: 745, stride: 1), UnicodeRange(lo: 748, hi: 767, stride: 1), UnicodeRange(lo: 884, hi: 894, stride: 10), UnicodeRange(lo: 901, hi: 903, stride: 2), UnicodeRange(lo: 1541, hi: 1548, stride: 7),
        UnicodeRange(lo: 1563, hi: 1567, stride: 4), UnicodeRange(lo: 1600, hi: 1757, stride: 157), UnicodeRange(lo: 2274, hi: 2404, stride: 130), UnicodeRange(lo: 2405, hi: 3647, stride: 1242), UnicodeRange(lo: 4053, hi: 4056, stride: 1), UnicodeRange(lo: 4347, hi: 5867, stride: 1520),
        UnicodeRange(lo: 5868, hi: 5869, stride: 1), UnicodeRange(lo: 5941, hi: 5942, stride: 1), UnicodeRange(lo: 6146, hi: 6147, stride: 1), UnicodeRange(lo: 6149, hi: 7379, stride: 1230), UnicodeRange(lo: 7393, hi: 7401, stride: 8), UnicodeRange(lo: 7402, hi: 7404, stride: 1),
        UnicodeRange(lo: 7406, hi: 7411, stride: 1), UnicodeRange(lo: 7413, hi: 7415, stride: 1), UnicodeRange(lo: 7418, hi: 8192, stride: 774), UnicodeRange(lo: 8193, hi: 8203, stride: 1), UnicodeRange(lo: 8206, hi: 8292, stride: 1), UnicodeRange(lo: 8294, hi: 8304, stride: 1),
        UnicodeRange(lo: 8308, hi: 8318, stride: 1), UnicodeRange(lo: 8320, hi: 8334, stride: 1), UnicodeRange(lo: 8352, hi: 8385, stride: 1), UnicodeRange(lo: 8448, hi: 8485, stride: 1), UnicodeRange(lo: 8487, hi: 8489, stride: 1), UnicodeRange(lo: 8492, hi: 8497, stride: 1),
        UnicodeRange(lo: 8499, hi: 8525, stride: 1), UnicodeRange(lo: 8527, hi: 8543, stride: 1), UnicodeRange(lo: 8585, hi: 8587, stride: 1), UnicodeRange(lo: 8592, hi: 9257, stride: 1), UnicodeRange(lo: 9280, hi: 9290, stride: 1), UnicodeRange(lo: 9312, hi: 10239, stride: 1),
        UnicodeRange(lo: 10496, hi: 11123, stride: 1), UnicodeRange(lo: 11126, hi: 11263, stride: 1), UnicodeRange(lo: 11776, hi: 11869, stride: 1), UnicodeRange(lo: 12272, hi: 12292, stride: 1), UnicodeRange(lo: 12294, hi: 12296, stride: 2), UnicodeRange(lo: 12297, hi: 12320, stride: 1),
        UnicodeRange(lo: 12336, hi: 12343, stride: 1), UnicodeRange(lo: 12348, hi: 12351, stride: 1), UnicodeRange(lo: 12443, hi: 12444, stride: 1), UnicodeRange(lo: 12448, hi: 12539, stride: 91), UnicodeRange(lo: 12540, hi: 12688, stride: 148), UnicodeRange(lo: 12689, hi: 12703, stride: 1),
        UnicodeRange(lo: 12736, hi: 12773, stride: 1), UnicodeRange(lo: 12783, hi: 12832, stride: 49), UnicodeRange(lo: 12833, hi: 12895, stride: 1), UnicodeRange(lo: 12927, hi: 13007, stride: 1), UnicodeRange(lo: 13055, hi: 13144, stride: 89), UnicodeRange(lo: 13145, hi: 13311, stride: 1),
        UnicodeRange(lo: 19904, hi: 19967, stride: 1), UnicodeRange(lo: 42752, hi: 42785, stride: 1), UnicodeRange(lo: 42888, hi: 42890, stride: 1), UnicodeRange(lo: 43056, hi: 43065, stride: 1), UnicodeRange(lo: 43310, hi: 43471, stride: 161), UnicodeRange(lo: 43867, hi: 43882, stride: 15),
        UnicodeRange(lo: 43883, hi: 64830, stride: 20947), UnicodeRange(lo: 64831, hi: 65040, stride: 209), UnicodeRange(lo: 65041, hi: 65049, stride: 1), UnicodeRange(lo: 65072, hi: 65106, stride: 1), UnicodeRange(lo: 65108, hi: 65126, stride: 1), UnicodeRange(lo: 65128, hi: 65131, stride: 1),
        UnicodeRange(lo: 65279, hi: 65281, stride: 2), UnicodeRange(lo: 65282, hi: 65312, stride: 1), UnicodeRange(lo: 65339, hi: 65344, stride: 1), UnicodeRange(lo: 65371, hi: 65381, stride: 1), UnicodeRange(lo: 65392, hi: 65438, stride: 46), UnicodeRange(lo: 65439, hi: 65504, stride: 65),
        UnicodeRange(lo: 65505, hi: 65510, stride: 1), UnicodeRange(lo: 65512, hi: 65518, stride: 1), UnicodeRange(lo: 65529, hi: 65533, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 65792, hi: 65794, stride: 1), UnicodeRange(lo: 65799, hi: 65843, stride: 1), UnicodeRange(lo: 65847, hi: 65855, stride: 1), UnicodeRange(lo: 65936, hi: 65948, stride: 1), UnicodeRange(lo: 66000, hi: 66044, stride: 1), UnicodeRange(lo: 66273, hi: 66299, stride: 1),
        UnicodeRange(lo: 113824, hi: 113827, stride: 1), UnicodeRange(lo: 117760, hi: 118012, stride: 1), UnicodeRange(lo: 118016, hi: 118451, stride: 1), UnicodeRange(lo: 118458, hi: 118480, stride: 1), UnicodeRange(lo: 118496, hi: 118512, stride: 1), UnicodeRange(lo: 118608, hi: 118723, stride: 1),
        UnicodeRange(lo: 118784, hi: 119029, stride: 1), UnicodeRange(lo: 119040, hi: 119078, stride: 1), UnicodeRange(lo: 119081, hi: 119142, stride: 1), UnicodeRange(lo: 119146, hi: 119162, stride: 1), UnicodeRange(lo: 119171, hi: 119172, stride: 1), UnicodeRange(lo: 119180, hi: 119209, stride: 1),
        UnicodeRange(lo: 119214, hi: 119274, stride: 1), UnicodeRange(lo: 119488, hi: 119507, stride: 1), UnicodeRange(lo: 119520, hi: 119539, stride: 1), UnicodeRange(lo: 119552, hi: 119638, stride: 1), UnicodeRange(lo: 119648, hi: 119672, stride: 1), UnicodeRange(lo: 119808, hi: 119892, stride: 1),
        UnicodeRange(lo: 119894, hi: 119964, stride: 1), UnicodeRange(lo: 119966, hi: 119967, stride: 1), UnicodeRange(lo: 119970, hi: 119973, stride: 3), UnicodeRange(lo: 119974, hi: 119977, stride: 3), UnicodeRange(lo: 119978, hi: 119980, stride: 1), UnicodeRange(lo: 119982, hi: 119993, stride: 1),
        UnicodeRange(lo: 119995, hi: 119997, stride: 2), UnicodeRange(lo: 119998, hi: 120003, stride: 1), UnicodeRange(lo: 120005, hi: 120069, stride: 1), UnicodeRange(lo: 120071, hi: 120074, stride: 1), UnicodeRange(lo: 120077, hi: 120084, stride: 1), UnicodeRange(lo: 120086, hi: 120092, stride: 1),
        UnicodeRange(lo: 120094, hi: 120121, stride: 1), UnicodeRange(lo: 120123, hi: 120126, stride: 1), UnicodeRange(lo: 120128, hi: 120132, stride: 1), UnicodeRange(lo: 120134, hi: 120138, stride: 4), UnicodeRange(lo: 120139, hi: 120144, stride: 1), UnicodeRange(lo: 120146, hi: 120485, stride: 1),
        UnicodeRange(lo: 120488, hi: 120779, stride: 1), UnicodeRange(lo: 120782, hi: 120831, stride: 1), UnicodeRange(lo: 126065, hi: 126132, stride: 1), UnicodeRange(lo: 126209, hi: 126269, stride: 1), UnicodeRange(lo: 126976, hi: 127019, stride: 1), UnicodeRange(lo: 127024, hi: 127123, stride: 1),
        UnicodeRange(lo: 127136, hi: 127150, stride: 1), UnicodeRange(lo: 127153, hi: 127167, stride: 1), UnicodeRange(lo: 127169, hi: 127183, stride: 1), UnicodeRange(lo: 127185, hi: 127221, stride: 1), UnicodeRange(lo: 127232, hi: 127405, stride: 1), UnicodeRange(lo: 127462, hi: 127487, stride: 1),
        UnicodeRange(lo: 127489, hi: 127490, stride: 1), UnicodeRange(lo: 127504, hi: 127547, stride: 1), UnicodeRange(lo: 127552, hi: 127560, stride: 1), UnicodeRange(lo: 127568, hi: 127569, stride: 1), UnicodeRange(lo: 127584, hi: 127589, stride: 1), UnicodeRange(lo: 127744, hi: 128728, stride: 1),
        UnicodeRange(lo: 128732, hi: 128748, stride: 1), UnicodeRange(lo: 128752, hi: 128764, stride: 1), UnicodeRange(lo: 128768, hi: 128985, stride: 1), UnicodeRange(lo: 128992, hi: 129003, stride: 1), UnicodeRange(lo: 129008, hi: 129024, stride: 16), UnicodeRange(lo: 129025, hi: 129035, stride: 1),
        UnicodeRange(lo: 129040, hi: 129095, stride: 1), UnicodeRange(lo: 129104, hi: 129113, stride: 1), UnicodeRange(lo: 129120, hi: 129159, stride: 1), UnicodeRange(lo: 129168, hi: 129197, stride: 1), UnicodeRange(lo: 129200, hi: 129211, stride: 1), UnicodeRange(lo: 129216, hi: 129217, stride: 1),
        UnicodeRange(lo: 129232, hi: 129240, stride: 1), UnicodeRange(lo: 129280, hi: 129623, stride: 1), UnicodeRange(lo: 129632, hi: 129645, stride: 1), UnicodeRange(lo: 129648, hi: 129660, stride: 1), UnicodeRange(lo: 129664, hi: 129674, stride: 1), UnicodeRange(lo: 129678, hi: 129734, stride: 1),
        UnicodeRange(lo: 129736, hi: 129741, stride: 5), UnicodeRange(lo: 129742, hi: 129756, stride: 1), UnicodeRange(lo: 129759, hi: 129770, stride: 1), UnicodeRange(lo: 129775, hi: 129784, stride: 1), UnicodeRange(lo: 129792, hi: 129938, stride: 1), UnicodeRange(lo: 129940, hi: 130042, stride: 1),
        UnicodeRange(lo: 917505, hi: 917536, stride: 31), UnicodeRange(lo: 917537, hi: 917631, stride: 1),
    ]
    return UnicodeRangeTable(name: "Common", latin_offset: 6, r16: r16, r32: r32)
}

function unicode_tables_coptic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 994, hi: 1007, stride: 1), UnicodeRange(lo: 11392, hi: 11507, stride: 1), UnicodeRange(lo: 11513, hi: 11519, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Coptic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_cs() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 55296, hi: 57343, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Cs", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_cuneiform() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 73728, hi: 74649, stride: 1), UnicodeRange(lo: 74752, hi: 74862, stride: 1), UnicodeRange(lo: 74864, hi: 74868, stride: 1), UnicodeRange(lo: 74880, hi: 75075, stride: 1),
    ]
    return UnicodeRangeTable(name: "Cuneiform", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_cypriot() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 67584, hi: 67589, stride: 1), UnicodeRange(lo: 67592, hi: 67594, stride: 2), UnicodeRange(lo: 67595, hi: 67637, stride: 1), UnicodeRange(lo: 67639, hi: 67640, stride: 1), UnicodeRange(lo: 67644, hi: 67647, stride: 3),
    ]
    return UnicodeRangeTable(name: "Cypriot", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_cypro_minoan() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 77712, hi: 77810, stride: 1),
    ]
    return UnicodeRangeTable(name: "Cypro_Minoan", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_cyrillic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 1024, hi: 1156, stride: 1), UnicodeRange(lo: 1159, hi: 1327, stride: 1), UnicodeRange(lo: 7296, hi: 7306, stride: 1), UnicodeRange(lo: 7467, hi: 7544, stride: 77), UnicodeRange(lo: 11744, hi: 11775, stride: 1), UnicodeRange(lo: 42560, hi: 42655, stride: 1),
        UnicodeRange(lo: 65070, hi: 65071, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 122928, hi: 122989, stride: 1), UnicodeRange(lo: 123023, hi: 123023, stride: 1),
    ]
    return UnicodeRangeTable(name: "Cyrillic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_dash() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 45, hi: 1418, stride: 1373), UnicodeRange(lo: 1470, hi: 5120, stride: 3650), UnicodeRange(lo: 6150, hi: 8208, stride: 2058), UnicodeRange(lo: 8209, hi: 8213, stride: 1), UnicodeRange(lo: 8275, hi: 8315, stride: 40), UnicodeRange(lo: 8331, hi: 8722, stride: 391),
        UnicodeRange(lo: 11799, hi: 11802, stride: 3), UnicodeRange(lo: 11834, hi: 11835, stride: 1), UnicodeRange(lo: 11840, hi: 11869, stride: 29), UnicodeRange(lo: 12316, hi: 12336, stride: 20), UnicodeRange(lo: 12448, hi: 65073, stride: 52625), UnicodeRange(lo: 65074, hi: 65112, stride: 38),
        UnicodeRange(lo: 65123, hi: 65293, stride: 170),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 68974, hi: 69293, stride: 319),
    ]
    return UnicodeRangeTable(name: "Dash", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_deprecated() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 329, hi: 1651, stride: 1322), UnicodeRange(lo: 3959, hi: 3961, stride: 2), UnicodeRange(lo: 6051, hi: 6052, stride: 1), UnicodeRange(lo: 8298, hi: 8303, stride: 1), UnicodeRange(lo: 9001, hi: 9002, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 917505, hi: 917505, stride: 1),
    ]
    return UnicodeRangeTable(name: "Deprecated", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_deseret() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66560, hi: 66639, stride: 1),
    ]
    return UnicodeRangeTable(name: "Deseret", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_devanagari() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 2304, hi: 2384, stride: 1), UnicodeRange(lo: 2389, hi: 2403, stride: 1), UnicodeRange(lo: 2406, hi: 2431, stride: 1), UnicodeRange(lo: 43232, hi: 43263, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 72448, hi: 72457, stride: 1),
    ]
    return UnicodeRangeTable(name: "Devanagari", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_diacritic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 94, hi: 96, stride: 2), UnicodeRange(lo: 168, hi: 175, stride: 7), UnicodeRange(lo: 180, hi: 183, stride: 3), UnicodeRange(lo: 184, hi: 688, stride: 504), UnicodeRange(lo: 689, hi: 846, stride: 1), UnicodeRange(lo: 848, hi: 855, stride: 1),
        UnicodeRange(lo: 861, hi: 866, stride: 1), UnicodeRange(lo: 884, hi: 885, stride: 1), UnicodeRange(lo: 890, hi: 900, stride: 10), UnicodeRange(lo: 901, hi: 1155, stride: 254), UnicodeRange(lo: 1156, hi: 1159, stride: 1), UnicodeRange(lo: 1369, hi: 1425, stride: 56),
        UnicodeRange(lo: 1426, hi: 1469, stride: 1), UnicodeRange(lo: 1471, hi: 1473, stride: 2), UnicodeRange(lo: 1474, hi: 1476, stride: 2), UnicodeRange(lo: 1477, hi: 1479, stride: 2), UnicodeRange(lo: 1611, hi: 1618, stride: 1), UnicodeRange(lo: 1623, hi: 1624, stride: 1),
        UnicodeRange(lo: 1759, hi: 1760, stride: 1), UnicodeRange(lo: 1765, hi: 1766, stride: 1), UnicodeRange(lo: 1770, hi: 1772, stride: 1), UnicodeRange(lo: 1840, hi: 1866, stride: 1), UnicodeRange(lo: 1958, hi: 1968, stride: 1), UnicodeRange(lo: 2027, hi: 2037, stride: 1),
        UnicodeRange(lo: 2072, hi: 2073, stride: 1), UnicodeRange(lo: 2200, hi: 2207, stride: 1), UnicodeRange(lo: 2249, hi: 2258, stride: 1), UnicodeRange(lo: 2275, hi: 2302, stride: 1), UnicodeRange(lo: 2364, hi: 2381, stride: 17), UnicodeRange(lo: 2385, hi: 2388, stride: 1),
        UnicodeRange(lo: 2417, hi: 2492, stride: 75), UnicodeRange(lo: 2509, hi: 2620, stride: 111), UnicodeRange(lo: 2637, hi: 2748, stride: 111), UnicodeRange(lo: 2765, hi: 2813, stride: 48), UnicodeRange(lo: 2814, hi: 2815, stride: 1), UnicodeRange(lo: 2876, hi: 2893, stride: 17),
        UnicodeRange(lo: 2901, hi: 3021, stride: 120), UnicodeRange(lo: 3132, hi: 3149, stride: 17), UnicodeRange(lo: 3260, hi: 3277, stride: 17), UnicodeRange(lo: 3387, hi: 3388, stride: 1), UnicodeRange(lo: 3405, hi: 3530, stride: 125), UnicodeRange(lo: 3642, hi: 3655, stride: 13),
        UnicodeRange(lo: 3656, hi: 3660, stride: 1), UnicodeRange(lo: 3662, hi: 3770, stride: 108), UnicodeRange(lo: 3784, hi: 3788, stride: 1), UnicodeRange(lo: 3864, hi: 3865, stride: 1), UnicodeRange(lo: 3893, hi: 3897, stride: 2), UnicodeRange(lo: 3902, hi: 3903, stride: 1),
        UnicodeRange(lo: 3970, hi: 3972, stride: 1), UnicodeRange(lo: 3974, hi: 3975, stride: 1), UnicodeRange(lo: 4038, hi: 4151, stride: 113), UnicodeRange(lo: 4153, hi: 4154, stride: 1), UnicodeRange(lo: 4195, hi: 4196, stride: 1), UnicodeRange(lo: 4201, hi: 4205, stride: 1),
        UnicodeRange(lo: 4231, hi: 4237, stride: 1), UnicodeRange(lo: 4239, hi: 4250, stride: 11), UnicodeRange(lo: 4251, hi: 4957, stride: 706), UnicodeRange(lo: 4958, hi: 4959, stride: 1), UnicodeRange(lo: 5908, hi: 5909, stride: 1), UnicodeRange(lo: 5940, hi: 6089, stride: 149),
        UnicodeRange(lo: 6090, hi: 6099, stride: 1), UnicodeRange(lo: 6109, hi: 6457, stride: 348), UnicodeRange(lo: 6458, hi: 6459, stride: 1), UnicodeRange(lo: 6752, hi: 6773, stride: 21), UnicodeRange(lo: 6774, hi: 6780, stride: 1), UnicodeRange(lo: 6783, hi: 6832, stride: 49),
        UnicodeRange(lo: 6833, hi: 6846, stride: 1), UnicodeRange(lo: 6849, hi: 6859, stride: 1), UnicodeRange(lo: 6863, hi: 6877, stride: 1), UnicodeRange(lo: 6880, hi: 6891, stride: 1), UnicodeRange(lo: 6964, hi: 6980, stride: 16), UnicodeRange(lo: 7019, hi: 7027, stride: 1),
        UnicodeRange(lo: 7082, hi: 7083, stride: 1), UnicodeRange(lo: 7142, hi: 7154, stride: 12), UnicodeRange(lo: 7155, hi: 7222, stride: 67), UnicodeRange(lo: 7223, hi: 7288, stride: 65), UnicodeRange(lo: 7289, hi: 7293, stride: 1), UnicodeRange(lo: 7376, hi: 7400, stride: 1),
        UnicodeRange(lo: 7405, hi: 7412, stride: 7), UnicodeRange(lo: 7415, hi: 7417, stride: 1), UnicodeRange(lo: 7468, hi: 7530, stride: 1), UnicodeRange(lo: 7579, hi: 7614, stride: 1), UnicodeRange(lo: 7620, hi: 7631, stride: 1), UnicodeRange(lo: 7669, hi: 7679, stride: 1),
        UnicodeRange(lo: 8125, hi: 8127, stride: 2), UnicodeRange(lo: 8128, hi: 8129, stride: 1), UnicodeRange(lo: 8141, hi: 8143, stride: 1), UnicodeRange(lo: 8157, hi: 8159, stride: 1), UnicodeRange(lo: 8173, hi: 8175, stride: 1), UnicodeRange(lo: 8189, hi: 8190, stride: 1),
        UnicodeRange(lo: 11503, hi: 11505, stride: 1), UnicodeRange(lo: 11823, hi: 12330, stride: 507), UnicodeRange(lo: 12331, hi: 12335, stride: 1), UnicodeRange(lo: 12441, hi: 12444, stride: 1), UnicodeRange(lo: 12540, hi: 42607, stride: 30067), UnicodeRange(lo: 42620, hi: 42621, stride: 1),
        UnicodeRange(lo: 42623, hi: 42652, stride: 29), UnicodeRange(lo: 42653, hi: 42736, stride: 83), UnicodeRange(lo: 42737, hi: 42752, stride: 15), UnicodeRange(lo: 42753, hi: 42785, stride: 1), UnicodeRange(lo: 42888, hi: 42890, stride: 1), UnicodeRange(lo: 42993, hi: 43000, stride: 7),
        UnicodeRange(lo: 43001, hi: 43014, stride: 13), UnicodeRange(lo: 43052, hi: 43204, stride: 152), UnicodeRange(lo: 43232, hi: 43249, stride: 1), UnicodeRange(lo: 43307, hi: 43310, stride: 1), UnicodeRange(lo: 43347, hi: 43443, stride: 96), UnicodeRange(lo: 43456, hi: 43493, stride: 37),
        UnicodeRange(lo: 43643, hi: 43645, stride: 1), UnicodeRange(lo: 43711, hi: 43714, stride: 1), UnicodeRange(lo: 43766, hi: 43867, stride: 101), UnicodeRange(lo: 43868, hi: 43871, stride: 1), UnicodeRange(lo: 43881, hi: 43883, stride: 1), UnicodeRange(lo: 44012, hi: 44013, stride: 1),
        UnicodeRange(lo: 64286, hi: 65056, stride: 770), UnicodeRange(lo: 65057, hi: 65071, stride: 1), UnicodeRange(lo: 65342, hi: 65344, stride: 2), UnicodeRange(lo: 65392, hi: 65438, stride: 46), UnicodeRange(lo: 65439, hi: 65507, stride: 68),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66272, hi: 67456, stride: 1184), UnicodeRange(lo: 67457, hi: 67461, stride: 1), UnicodeRange(lo: 67463, hi: 67504, stride: 1), UnicodeRange(lo: 67506, hi: 67514, stride: 1), UnicodeRange(lo: 68152, hi: 68154, stride: 1), UnicodeRange(lo: 68159, hi: 68325, stride: 166),
        UnicodeRange(lo: 68326, hi: 68898, stride: 572), UnicodeRange(lo: 68899, hi: 68903, stride: 1), UnicodeRange(lo: 68942, hi: 68969, stride: 27), UnicodeRange(lo: 68970, hi: 68973, stride: 1), UnicodeRange(lo: 69370, hi: 69373, stride: 3), UnicodeRange(lo: 69374, hi: 69375, stride: 1),
        UnicodeRange(lo: 69446, hi: 69456, stride: 1), UnicodeRange(lo: 69506, hi: 69509, stride: 1), UnicodeRange(lo: 69702, hi: 69744, stride: 42), UnicodeRange(lo: 69817, hi: 69818, stride: 1), UnicodeRange(lo: 69939, hi: 69940, stride: 1), UnicodeRange(lo: 70003, hi: 70080, stride: 77),
        UnicodeRange(lo: 70090, hi: 70092, stride: 1), UnicodeRange(lo: 70197, hi: 70198, stride: 1), UnicodeRange(lo: 70377, hi: 70378, stride: 1), UnicodeRange(lo: 70459, hi: 70460, stride: 1), UnicodeRange(lo: 70477, hi: 70502, stride: 25), UnicodeRange(lo: 70503, hi: 70508, stride: 1),
        UnicodeRange(lo: 70512, hi: 70516, stride: 1), UnicodeRange(lo: 70606, hi: 70608, stride: 1), UnicodeRange(lo: 70610, hi: 70611, stride: 1), UnicodeRange(lo: 70625, hi: 70626, stride: 1), UnicodeRange(lo: 70722, hi: 70726, stride: 4), UnicodeRange(lo: 70850, hi: 70851, stride: 1),
        UnicodeRange(lo: 71103, hi: 71104, stride: 1), UnicodeRange(lo: 71231, hi: 71350, stride: 119), UnicodeRange(lo: 71351, hi: 71467, stride: 116), UnicodeRange(lo: 71737, hi: 71738, stride: 1), UnicodeRange(lo: 71997, hi: 71998, stride: 1), UnicodeRange(lo: 72003, hi: 72160, stride: 157),
        UnicodeRange(lo: 72244, hi: 72263, stride: 19), UnicodeRange(lo: 72345, hi: 72767, stride: 422), UnicodeRange(lo: 73026, hi: 73028, stride: 2), UnicodeRange(lo: 73029, hi: 73111, stride: 82), UnicodeRange(lo: 73177, hi: 73537, stride: 360), UnicodeRange(lo: 73538, hi: 73562, stride: 24),
        UnicodeRange(lo: 78919, hi: 78933, stride: 1), UnicodeRange(lo: 90415, hi: 92912, stride: 2497), UnicodeRange(lo: 92913, hi: 92916, stride: 1), UnicodeRange(lo: 92976, hi: 92982, stride: 1), UnicodeRange(lo: 93547, hi: 93548, stride: 1), UnicodeRange(lo: 94095, hi: 94111, stride: 1),
        UnicodeRange(lo: 94192, hi: 94193, stride: 1), UnicodeRange(lo: 110576, hi: 110579, stride: 1), UnicodeRange(lo: 110581, hi: 110587, stride: 1), UnicodeRange(lo: 110589, hi: 110590, stride: 1), UnicodeRange(lo: 118528, hi: 118573, stride: 1), UnicodeRange(lo: 118576, hi: 118598, stride: 1),
        UnicodeRange(lo: 119143, hi: 119145, stride: 1), UnicodeRange(lo: 119149, hi: 119154, stride: 1), UnicodeRange(lo: 119163, hi: 119170, stride: 1), UnicodeRange(lo: 119173, hi: 119179, stride: 1), UnicodeRange(lo: 119210, hi: 119213, stride: 1), UnicodeRange(lo: 122928, hi: 122989, stride: 1),
        UnicodeRange(lo: 123184, hi: 123190, stride: 1), UnicodeRange(lo: 123566, hi: 123628, stride: 62), UnicodeRange(lo: 123629, hi: 123631, stride: 1), UnicodeRange(lo: 124398, hi: 124399, stride: 1), UnicodeRange(lo: 125136, hi: 125142, stride: 1), UnicodeRange(lo: 125252, hi: 125254, stride: 1),
        UnicodeRange(lo: 125256, hi: 125258, stride: 1),
    ]
    return UnicodeRangeTable(name: "Diacritic", latin_offset: 3, r16: r16, r32: r32)
}

function unicode_tables_dives_akuru() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 71936, hi: 71942, stride: 1), UnicodeRange(lo: 71945, hi: 71948, stride: 3), UnicodeRange(lo: 71949, hi: 71955, stride: 1), UnicodeRange(lo: 71957, hi: 71958, stride: 1), UnicodeRange(lo: 71960, hi: 71989, stride: 1), UnicodeRange(lo: 71991, hi: 71992, stride: 1),
        UnicodeRange(lo: 71995, hi: 72006, stride: 1), UnicodeRange(lo: 72016, hi: 72025, stride: 1),
    ]
    return UnicodeRangeTable(name: "Dives_Akuru", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_dogra() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 71680, hi: 71739, stride: 1),
    ]
    return UnicodeRangeTable(name: "Dogra", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_duployan() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 113664, hi: 113770, stride: 1), UnicodeRange(lo: 113776, hi: 113788, stride: 1), UnicodeRange(lo: 113792, hi: 113800, stride: 1), UnicodeRange(lo: 113808, hi: 113817, stride: 1), UnicodeRange(lo: 113820, hi: 113823, stride: 1),
    ]
    return UnicodeRangeTable(name: "Duployan", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_egyptian_hieroglyphs() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 77824, hi: 78933, stride: 1), UnicodeRange(lo: 78944, hi: 82938, stride: 1),
    ]
    return UnicodeRangeTable(name: "Egyptian_Hieroglyphs", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_elbasan() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66816, hi: 66855, stride: 1),
    ]
    return UnicodeRangeTable(name: "Elbasan", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_elymaic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 69600, hi: 69622, stride: 1),
    ]
    return UnicodeRangeTable(name: "Elymaic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_ethiopic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 4608, hi: 4680, stride: 1), UnicodeRange(lo: 4682, hi: 4685, stride: 1), UnicodeRange(lo: 4688, hi: 4694, stride: 1), UnicodeRange(lo: 4696, hi: 4698, stride: 2), UnicodeRange(lo: 4699, hi: 4701, stride: 1), UnicodeRange(lo: 4704, hi: 4744, stride: 1),
        UnicodeRange(lo: 4746, hi: 4749, stride: 1), UnicodeRange(lo: 4752, hi: 4784, stride: 1), UnicodeRange(lo: 4786, hi: 4789, stride: 1), UnicodeRange(lo: 4792, hi: 4798, stride: 1), UnicodeRange(lo: 4800, hi: 4802, stride: 2), UnicodeRange(lo: 4803, hi: 4805, stride: 1),
        UnicodeRange(lo: 4808, hi: 4822, stride: 1), UnicodeRange(lo: 4824, hi: 4880, stride: 1), UnicodeRange(lo: 4882, hi: 4885, stride: 1), UnicodeRange(lo: 4888, hi: 4954, stride: 1), UnicodeRange(lo: 4957, hi: 4988, stride: 1), UnicodeRange(lo: 4992, hi: 5017, stride: 1),
        UnicodeRange(lo: 11648, hi: 11670, stride: 1), UnicodeRange(lo: 11680, hi: 11686, stride: 1), UnicodeRange(lo: 11688, hi: 11694, stride: 1), UnicodeRange(lo: 11696, hi: 11702, stride: 1), UnicodeRange(lo: 11704, hi: 11710, stride: 1), UnicodeRange(lo: 11712, hi: 11718, stride: 1),
        UnicodeRange(lo: 11720, hi: 11726, stride: 1), UnicodeRange(lo: 11728, hi: 11734, stride: 1), UnicodeRange(lo: 11736, hi: 11742, stride: 1), UnicodeRange(lo: 43777, hi: 43782, stride: 1), UnicodeRange(lo: 43785, hi: 43790, stride: 1), UnicodeRange(lo: 43793, hi: 43798, stride: 1),
        UnicodeRange(lo: 43808, hi: 43814, stride: 1), UnicodeRange(lo: 43816, hi: 43822, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 124896, hi: 124902, stride: 1), UnicodeRange(lo: 124904, hi: 124907, stride: 1), UnicodeRange(lo: 124909, hi: 124910, stride: 1), UnicodeRange(lo: 124912, hi: 124926, stride: 1),
    ]
    return UnicodeRangeTable(name: "Ethiopic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_extender() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 183, hi: 720, stride: 537), UnicodeRange(lo: 721, hi: 1600, stride: 879), UnicodeRange(lo: 2042, hi: 2673, stride: 631), UnicodeRange(lo: 2811, hi: 2901, stride: 90), UnicodeRange(lo: 3654, hi: 3782, stride: 128), UnicodeRange(lo: 6154, hi: 6211, stride: 57),
        UnicodeRange(lo: 6823, hi: 7222, stride: 399), UnicodeRange(lo: 7291, hi: 12293, stride: 5002), UnicodeRange(lo: 12337, hi: 12341, stride: 1), UnicodeRange(lo: 12445, hi: 12446, stride: 1), UnicodeRange(lo: 12540, hi: 12542, stride: 1), UnicodeRange(lo: 40981, hi: 42508, stride: 1527),
        UnicodeRange(lo: 43471, hi: 43494, stride: 23), UnicodeRange(lo: 43632, hi: 43741, stride: 109), UnicodeRange(lo: 43763, hi: 43764, stride: 1), UnicodeRange(lo: 65392, hi: 65392, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 67457, hi: 67458, stride: 1), UnicodeRange(lo: 68942, hi: 68970, stride: 28), UnicodeRange(lo: 68975, hi: 70199, stride: 1224), UnicodeRange(lo: 70493, hi: 70610, stride: 117), UnicodeRange(lo: 70611, hi: 71110, stride: 499), UnicodeRange(lo: 71111, hi: 71112, stride: 1),
        UnicodeRange(lo: 72344, hi: 73177, stride: 833), UnicodeRange(lo: 92994, hi: 92995, stride: 1), UnicodeRange(lo: 94176, hi: 94177, stride: 1), UnicodeRange(lo: 94179, hi: 94194, stride: 15), UnicodeRange(lo: 94195, hi: 123196, stride: 29001), UnicodeRange(lo: 123197, hi: 124399, stride: 1202),
        UnicodeRange(lo: 125252, hi: 125254, stride: 1),
    ]
    return UnicodeRangeTable(name: "Extender", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_garay() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 68928, hi: 68965, stride: 1), UnicodeRange(lo: 68969, hi: 68997, stride: 1), UnicodeRange(lo: 69006, hi: 69007, stride: 1),
    ]
    return UnicodeRangeTable(name: "Garay", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_georgian() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 4256, hi: 4293, stride: 1), UnicodeRange(lo: 4295, hi: 4301, stride: 6), UnicodeRange(lo: 4304, hi: 4346, stride: 1), UnicodeRange(lo: 4348, hi: 4351, stride: 1), UnicodeRange(lo: 7312, hi: 7354, stride: 1), UnicodeRange(lo: 7357, hi: 7359, stride: 1),
        UnicodeRange(lo: 11520, hi: 11557, stride: 1), UnicodeRange(lo: 11559, hi: 11565, stride: 6),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Georgian", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_glagolitic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 11264, hi: 11359, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 122880, hi: 122886, stride: 1), UnicodeRange(lo: 122888, hi: 122904, stride: 1), UnicodeRange(lo: 122907, hi: 122913, stride: 1), UnicodeRange(lo: 122915, hi: 122916, stride: 1), UnicodeRange(lo: 122918, hi: 122922, stride: 1),
    ]
    return UnicodeRangeTable(name: "Glagolitic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_gothic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66352, hi: 66378, stride: 1),
    ]
    return UnicodeRangeTable(name: "Gothic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_grantha() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 70400, hi: 70403, stride: 1), UnicodeRange(lo: 70405, hi: 70412, stride: 1), UnicodeRange(lo: 70415, hi: 70416, stride: 1), UnicodeRange(lo: 70419, hi: 70440, stride: 1), UnicodeRange(lo: 70442, hi: 70448, stride: 1), UnicodeRange(lo: 70450, hi: 70451, stride: 1),
        UnicodeRange(lo: 70453, hi: 70457, stride: 1), UnicodeRange(lo: 70460, hi: 70468, stride: 1), UnicodeRange(lo: 70471, hi: 70472, stride: 1), UnicodeRange(lo: 70475, hi: 70477, stride: 1), UnicodeRange(lo: 70480, hi: 70487, stride: 7), UnicodeRange(lo: 70493, hi: 70499, stride: 1),
        UnicodeRange(lo: 70502, hi: 70508, stride: 1), UnicodeRange(lo: 70512, hi: 70516, stride: 1),
    ]
    return UnicodeRangeTable(name: "Grantha", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_greek() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 880, hi: 883, stride: 1), UnicodeRange(lo: 885, hi: 887, stride: 1), UnicodeRange(lo: 890, hi: 893, stride: 1), UnicodeRange(lo: 895, hi: 900, stride: 5), UnicodeRange(lo: 902, hi: 904, stride: 2), UnicodeRange(lo: 905, hi: 906, stride: 1),
        UnicodeRange(lo: 908, hi: 910, stride: 2), UnicodeRange(lo: 911, hi: 929, stride: 1), UnicodeRange(lo: 931, hi: 993, stride: 1), UnicodeRange(lo: 1008, hi: 1023, stride: 1), UnicodeRange(lo: 7462, hi: 7466, stride: 1), UnicodeRange(lo: 7517, hi: 7521, stride: 1),
        UnicodeRange(lo: 7526, hi: 7530, stride: 1), UnicodeRange(lo: 7615, hi: 7936, stride: 321), UnicodeRange(lo: 7937, hi: 7957, stride: 1), UnicodeRange(lo: 7960, hi: 7965, stride: 1), UnicodeRange(lo: 7968, hi: 8005, stride: 1), UnicodeRange(lo: 8008, hi: 8013, stride: 1),
        UnicodeRange(lo: 8016, hi: 8023, stride: 1), UnicodeRange(lo: 8025, hi: 8031, stride: 2), UnicodeRange(lo: 8032, hi: 8061, stride: 1), UnicodeRange(lo: 8064, hi: 8116, stride: 1), UnicodeRange(lo: 8118, hi: 8132, stride: 1), UnicodeRange(lo: 8134, hi: 8147, stride: 1),
        UnicodeRange(lo: 8150, hi: 8155, stride: 1), UnicodeRange(lo: 8157, hi: 8175, stride: 1), UnicodeRange(lo: 8178, hi: 8180, stride: 1), UnicodeRange(lo: 8182, hi: 8190, stride: 1), UnicodeRange(lo: 8486, hi: 43877, stride: 35391),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 65856, hi: 65934, stride: 1), UnicodeRange(lo: 65952, hi: 119296, stride: 53344), UnicodeRange(lo: 119297, hi: 119365, stride: 1),
    ]
    return UnicodeRangeTable(name: "Greek", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_gujarati() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 2689, hi: 2691, stride: 1), UnicodeRange(lo: 2693, hi: 2701, stride: 1), UnicodeRange(lo: 2703, hi: 2705, stride: 1), UnicodeRange(lo: 2707, hi: 2728, stride: 1), UnicodeRange(lo: 2730, hi: 2736, stride: 1), UnicodeRange(lo: 2738, hi: 2739, stride: 1),
        UnicodeRange(lo: 2741, hi: 2745, stride: 1), UnicodeRange(lo: 2748, hi: 2757, stride: 1), UnicodeRange(lo: 2759, hi: 2761, stride: 1), UnicodeRange(lo: 2763, hi: 2765, stride: 1), UnicodeRange(lo: 2768, hi: 2784, stride: 16), UnicodeRange(lo: 2785, hi: 2787, stride: 1),
        UnicodeRange(lo: 2790, hi: 2801, stride: 1), UnicodeRange(lo: 2809, hi: 2815, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Gujarati", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_gunjala_gondi() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 73056, hi: 73061, stride: 1), UnicodeRange(lo: 73063, hi: 73064, stride: 1), UnicodeRange(lo: 73066, hi: 73102, stride: 1), UnicodeRange(lo: 73104, hi: 73105, stride: 1), UnicodeRange(lo: 73107, hi: 73112, stride: 1), UnicodeRange(lo: 73120, hi: 73129, stride: 1),
    ]
    return UnicodeRangeTable(name: "Gunjala_Gondi", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_gurmukhi() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 2561, hi: 2563, stride: 1), UnicodeRange(lo: 2565, hi: 2570, stride: 1), UnicodeRange(lo: 2575, hi: 2576, stride: 1), UnicodeRange(lo: 2579, hi: 2600, stride: 1), UnicodeRange(lo: 2602, hi: 2608, stride: 1), UnicodeRange(lo: 2610, hi: 2611, stride: 1),
        UnicodeRange(lo: 2613, hi: 2614, stride: 1), UnicodeRange(lo: 2616, hi: 2617, stride: 1), UnicodeRange(lo: 2620, hi: 2622, stride: 2), UnicodeRange(lo: 2623, hi: 2626, stride: 1), UnicodeRange(lo: 2631, hi: 2632, stride: 1), UnicodeRange(lo: 2635, hi: 2637, stride: 1),
        UnicodeRange(lo: 2641, hi: 2649, stride: 8), UnicodeRange(lo: 2650, hi: 2652, stride: 1), UnicodeRange(lo: 2654, hi: 2662, stride: 8), UnicodeRange(lo: 2663, hi: 2678, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Gurmukhi", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_gurung_khema() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 90368, hi: 90425, stride: 1),
    ]
    return UnicodeRangeTable(name: "Gurung_Khema", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_han() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 11904, hi: 11929, stride: 1), UnicodeRange(lo: 11931, hi: 12019, stride: 1), UnicodeRange(lo: 12032, hi: 12245, stride: 1), UnicodeRange(lo: 12293, hi: 12295, stride: 2), UnicodeRange(lo: 12321, hi: 12329, stride: 1), UnicodeRange(lo: 12344, hi: 12347, stride: 1),
        UnicodeRange(lo: 13312, hi: 19903, stride: 1), UnicodeRange(lo: 19968, hi: 40959, stride: 1), UnicodeRange(lo: 63744, hi: 64109, stride: 1), UnicodeRange(lo: 64112, hi: 64217, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 94178, hi: 94179, stride: 1), UnicodeRange(lo: 94192, hi: 94198, stride: 1), UnicodeRange(lo: 131072, hi: 173791, stride: 1), UnicodeRange(lo: 173824, hi: 178205, stride: 1), UnicodeRange(lo: 178208, hi: 183981, stride: 1), UnicodeRange(lo: 183984, hi: 191456, stride: 1),
        UnicodeRange(lo: 191472, hi: 192093, stride: 1), UnicodeRange(lo: 194560, hi: 195101, stride: 1), UnicodeRange(lo: 196608, hi: 201546, stride: 1), UnicodeRange(lo: 201552, hi: 210041, stride: 1),
    ]
    return UnicodeRangeTable(name: "Han", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_hangul() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 4352, hi: 4607, stride: 1), UnicodeRange(lo: 12334, hi: 12335, stride: 1), UnicodeRange(lo: 12593, hi: 12686, stride: 1), UnicodeRange(lo: 12800, hi: 12830, stride: 1), UnicodeRange(lo: 12896, hi: 12926, stride: 1), UnicodeRange(lo: 43360, hi: 43388, stride: 1),
        UnicodeRange(lo: 44032, hi: 55203, stride: 1), UnicodeRange(lo: 55216, hi: 55238, stride: 1), UnicodeRange(lo: 55243, hi: 55291, stride: 1), UnicodeRange(lo: 65440, hi: 65470, stride: 1), UnicodeRange(lo: 65474, hi: 65479, stride: 1), UnicodeRange(lo: 65482, hi: 65487, stride: 1),
        UnicodeRange(lo: 65490, hi: 65495, stride: 1), UnicodeRange(lo: 65498, hi: 65500, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Hangul", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_hanifi_rohingya() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 68864, hi: 68903, stride: 1), UnicodeRange(lo: 68912, hi: 68921, stride: 1),
    ]
    return UnicodeRangeTable(name: "Hanifi_Rohingya", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_hanunoo() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 5920, hi: 5940, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Hanunoo", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_hatran() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 67808, hi: 67826, stride: 1), UnicodeRange(lo: 67828, hi: 67829, stride: 1), UnicodeRange(lo: 67835, hi: 67839, stride: 1),
    ]
    return UnicodeRangeTable(name: "Hatran", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_hebrew() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 1425, hi: 1479, stride: 1), UnicodeRange(lo: 1488, hi: 1514, stride: 1), UnicodeRange(lo: 1519, hi: 1524, stride: 1), UnicodeRange(lo: 64285, hi: 64310, stride: 1), UnicodeRange(lo: 64312, hi: 64316, stride: 1), UnicodeRange(lo: 64318, hi: 64320, stride: 2),
        UnicodeRange(lo: 64321, hi: 64323, stride: 2), UnicodeRange(lo: 64324, hi: 64326, stride: 2), UnicodeRange(lo: 64327, hi: 64335, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Hebrew", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_hex_digit() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 48, hi: 57, stride: 1), UnicodeRange(lo: 65, hi: 70, stride: 1), UnicodeRange(lo: 97, hi: 102, stride: 1), UnicodeRange(lo: 65296, hi: 65305, stride: 1), UnicodeRange(lo: 65313, hi: 65318, stride: 1), UnicodeRange(lo: 65345, hi: 65350, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Hex_Digit", latin_offset: 3, r16: r16, r32: r32)
}

function unicode_tables_hiragana() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 12353, hi: 12438, stride: 1), UnicodeRange(lo: 12445, hi: 12447, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 110593, hi: 110879, stride: 1), UnicodeRange(lo: 110898, hi: 110928, stride: 30), UnicodeRange(lo: 110929, hi: 110930, stride: 1), UnicodeRange(lo: 127488, hi: 127488, stride: 1),
    ]
    return UnicodeRangeTable(name: "Hiragana", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_hyphen() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 45, hi: 173, stride: 128), UnicodeRange(lo: 1418, hi: 6150, stride: 4732), UnicodeRange(lo: 8208, hi: 8209, stride: 1), UnicodeRange(lo: 11799, hi: 12539, stride: 740), UnicodeRange(lo: 65123, hi: 65293, stride: 170), UnicodeRange(lo: 65381, hi: 65381, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Hyphen", latin_offset: 1, r16: r16, r32: r32)
}

function unicode_tables_ids_binary_operator() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 12272, hi: 12273, stride: 1), UnicodeRange(lo: 12276, hi: 12285, stride: 1), UnicodeRange(lo: 12783, hi: 12783, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "IDS_Binary_Operator", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_ids_trinary_operator() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 12274, hi: 12275, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "IDS_Trinary_Operator", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_ids_unary_operator() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 12286, hi: 12287, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "IDS_Unary_Operator", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_id_compat_math_continue() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 178, hi: 179, stride: 1), UnicodeRange(lo: 185, hi: 8304, stride: 8119), UnicodeRange(lo: 8308, hi: 8318, stride: 1), UnicodeRange(lo: 8320, hi: 8334, stride: 1), UnicodeRange(lo: 8706, hi: 8711, stride: 5), UnicodeRange(lo: 8734, hi: 8734, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 120513, hi: 120539, stride: 26), UnicodeRange(lo: 120571, hi: 120597, stride: 26), UnicodeRange(lo: 120629, hi: 120655, stride: 26), UnicodeRange(lo: 120687, hi: 120713, stride: 26), UnicodeRange(lo: 120745, hi: 120771, stride: 26),
    ]
    return UnicodeRangeTable(name: "ID_Compat_Math_Continue", latin_offset: 1, r16: r16, r32: r32)
}

function unicode_tables_id_compat_math_start() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 8706, hi: 8711, stride: 5), UnicodeRange(lo: 8734, hi: 8734, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 120513, hi: 120539, stride: 26), UnicodeRange(lo: 120571, hi: 120597, stride: 26), UnicodeRange(lo: 120629, hi: 120655, stride: 26), UnicodeRange(lo: 120687, hi: 120713, stride: 26), UnicodeRange(lo: 120745, hi: 120771, stride: 26),
    ]
    return UnicodeRangeTable(name: "ID_Compat_Math_Start", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_ideographic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 12294, hi: 12295, stride: 1), UnicodeRange(lo: 12321, hi: 12329, stride: 1), UnicodeRange(lo: 12344, hi: 12346, stride: 1), UnicodeRange(lo: 13312, hi: 19903, stride: 1), UnicodeRange(lo: 19968, hi: 40959, stride: 1), UnicodeRange(lo: 63744, hi: 64109, stride: 1),
        UnicodeRange(lo: 64112, hi: 64217, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 94180, hi: 94194, stride: 14), UnicodeRange(lo: 94195, hi: 94198, stride: 1), UnicodeRange(lo: 94208, hi: 101589, stride: 1), UnicodeRange(lo: 101631, hi: 101662, stride: 1), UnicodeRange(lo: 101760, hi: 101874, stride: 1), UnicodeRange(lo: 110960, hi: 111355, stride: 1),
        UnicodeRange(lo: 131072, hi: 173791, stride: 1), UnicodeRange(lo: 173824, hi: 178205, stride: 1), UnicodeRange(lo: 178208, hi: 183981, stride: 1), UnicodeRange(lo: 183984, hi: 191456, stride: 1), UnicodeRange(lo: 191472, hi: 192093, stride: 1), UnicodeRange(lo: 194560, hi: 195101, stride: 1),
        UnicodeRange(lo: 196608, hi: 201546, stride: 1), UnicodeRange(lo: 201552, hi: 210041, stride: 1),
    ]
    return UnicodeRangeTable(name: "Ideographic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_imperial_aramaic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 67648, hi: 67669, stride: 1), UnicodeRange(lo: 67671, hi: 67679, stride: 1),
    ]
    return UnicodeRangeTable(name: "Imperial_Aramaic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_inherited() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 768, hi: 879, stride: 1), UnicodeRange(lo: 1157, hi: 1158, stride: 1), UnicodeRange(lo: 1611, hi: 1621, stride: 1), UnicodeRange(lo: 1648, hi: 2385, stride: 737), UnicodeRange(lo: 2386, hi: 2388, stride: 1), UnicodeRange(lo: 6832, hi: 6877, stride: 1),
        UnicodeRange(lo: 6880, hi: 6891, stride: 1), UnicodeRange(lo: 7376, hi: 7378, stride: 1), UnicodeRange(lo: 7380, hi: 7392, stride: 1), UnicodeRange(lo: 7394, hi: 7400, stride: 1), UnicodeRange(lo: 7405, hi: 7412, stride: 7), UnicodeRange(lo: 7416, hi: 7417, stride: 1),
        UnicodeRange(lo: 7616, hi: 7679, stride: 1), UnicodeRange(lo: 8204, hi: 8205, stride: 1), UnicodeRange(lo: 8400, hi: 8432, stride: 1), UnicodeRange(lo: 12330, hi: 12333, stride: 1), UnicodeRange(lo: 12441, hi: 12442, stride: 1), UnicodeRange(lo: 65024, hi: 65039, stride: 1),
        UnicodeRange(lo: 65056, hi: 65069, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66045, hi: 66272, stride: 227), UnicodeRange(lo: 70459, hi: 118528, stride: 48069), UnicodeRange(lo: 118529, hi: 118573, stride: 1), UnicodeRange(lo: 118576, hi: 118598, stride: 1), UnicodeRange(lo: 119143, hi: 119145, stride: 1), UnicodeRange(lo: 119163, hi: 119170, stride: 1),
        UnicodeRange(lo: 119173, hi: 119179, stride: 1), UnicodeRange(lo: 119210, hi: 119213, stride: 1), UnicodeRange(lo: 917760, hi: 917999, stride: 1),
    ]
    return UnicodeRangeTable(name: "Inherited", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_inscriptional_pahlavi() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 68448, hi: 68466, stride: 1), UnicodeRange(lo: 68472, hi: 68479, stride: 1),
    ]
    return UnicodeRangeTable(name: "Inscriptional_Pahlavi", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_inscriptional_parthian() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 68416, hi: 68437, stride: 1), UnicodeRange(lo: 68440, hi: 68447, stride: 1),
    ]
    return UnicodeRangeTable(name: "Inscriptional_Parthian", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_javanese() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 43392, hi: 43469, stride: 1), UnicodeRange(lo: 43472, hi: 43481, stride: 1), UnicodeRange(lo: 43486, hi: 43487, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Javanese", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_join_control() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 8204, hi: 8205, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Join_Control", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_kaithi() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 69760, hi: 69826, stride: 1), UnicodeRange(lo: 69837, hi: 69837, stride: 1),
    ]
    return UnicodeRangeTable(name: "Kaithi", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_kannada() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 3200, hi: 3212, stride: 1), UnicodeRange(lo: 3214, hi: 3216, stride: 1), UnicodeRange(lo: 3218, hi: 3240, stride: 1), UnicodeRange(lo: 3242, hi: 3251, stride: 1), UnicodeRange(lo: 3253, hi: 3257, stride: 1), UnicodeRange(lo: 3260, hi: 3268, stride: 1),
        UnicodeRange(lo: 3270, hi: 3272, stride: 1), UnicodeRange(lo: 3274, hi: 3277, stride: 1), UnicodeRange(lo: 3285, hi: 3286, stride: 1), UnicodeRange(lo: 3292, hi: 3294, stride: 1), UnicodeRange(lo: 3296, hi: 3299, stride: 1), UnicodeRange(lo: 3302, hi: 3311, stride: 1),
        UnicodeRange(lo: 3313, hi: 3315, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Kannada", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_katakana() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 12449, hi: 12538, stride: 1), UnicodeRange(lo: 12541, hi: 12543, stride: 1), UnicodeRange(lo: 12784, hi: 12799, stride: 1), UnicodeRange(lo: 13008, hi: 13054, stride: 1), UnicodeRange(lo: 13056, hi: 13143, stride: 1), UnicodeRange(lo: 65382, hi: 65391, stride: 1),
        UnicodeRange(lo: 65393, hi: 65437, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 110576, hi: 110579, stride: 1), UnicodeRange(lo: 110581, hi: 110587, stride: 1), UnicodeRange(lo: 110589, hi: 110590, stride: 1), UnicodeRange(lo: 110592, hi: 110880, stride: 288), UnicodeRange(lo: 110881, hi: 110882, stride: 1), UnicodeRange(lo: 110933, hi: 110948, stride: 15),
        UnicodeRange(lo: 110949, hi: 110951, stride: 1),
    ]
    return UnicodeRangeTable(name: "Katakana", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_kawi() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 73472, hi: 73488, stride: 1), UnicodeRange(lo: 73490, hi: 73530, stride: 1), UnicodeRange(lo: 73534, hi: 73562, stride: 1),
    ]
    return UnicodeRangeTable(name: "Kawi", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_kayah_li() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 43264, hi: 43309, stride: 1), UnicodeRange(lo: 43311, hi: 43311, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Kayah_Li", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_kharoshthi() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 68096, hi: 68099, stride: 1), UnicodeRange(lo: 68101, hi: 68102, stride: 1), UnicodeRange(lo: 68108, hi: 68115, stride: 1), UnicodeRange(lo: 68117, hi: 68119, stride: 1), UnicodeRange(lo: 68121, hi: 68149, stride: 1), UnicodeRange(lo: 68152, hi: 68154, stride: 1),
        UnicodeRange(lo: 68159, hi: 68168, stride: 1), UnicodeRange(lo: 68176, hi: 68184, stride: 1),
    ]
    return UnicodeRangeTable(name: "Kharoshthi", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_khitan_small_script() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 94180, hi: 101120, stride: 6940), UnicodeRange(lo: 101121, hi: 101589, stride: 1), UnicodeRange(lo: 101631, hi: 101631, stride: 1),
    ]
    return UnicodeRangeTable(name: "Khitan_Small_Script", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_khmer() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 6016, hi: 6109, stride: 1), UnicodeRange(lo: 6112, hi: 6121, stride: 1), UnicodeRange(lo: 6128, hi: 6137, stride: 1), UnicodeRange(lo: 6624, hi: 6655, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Khmer", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_khojki() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 70144, hi: 70161, stride: 1), UnicodeRange(lo: 70163, hi: 70209, stride: 1),
    ]
    return UnicodeRangeTable(name: "Khojki", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_khudawadi() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 70320, hi: 70378, stride: 1), UnicodeRange(lo: 70384, hi: 70393, stride: 1),
    ]
    return UnicodeRangeTable(name: "Khudawadi", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_kirat_rai() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 93504, hi: 93561, stride: 1),
    ]
    return UnicodeRangeTable(name: "Kirat_Rai", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_l() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 65, hi: 90, stride: 1), UnicodeRange(lo: 97, hi: 122, stride: 1), UnicodeRange(lo: 170, hi: 181, stride: 11), UnicodeRange(lo: 186, hi: 192, stride: 6), UnicodeRange(lo: 193, hi: 214, stride: 1), UnicodeRange(lo: 216, hi: 246, stride: 1),
        UnicodeRange(lo: 248, hi: 705, stride: 1), UnicodeRange(lo: 710, hi: 721, stride: 1), UnicodeRange(lo: 736, hi: 740, stride: 1), UnicodeRange(lo: 748, hi: 750, stride: 2), UnicodeRange(lo: 880, hi: 884, stride: 1), UnicodeRange(lo: 886, hi: 887, stride: 1),
        UnicodeRange(lo: 890, hi: 893, stride: 1), UnicodeRange(lo: 895, hi: 902, stride: 7), UnicodeRange(lo: 904, hi: 906, stride: 1), UnicodeRange(lo: 908, hi: 910, stride: 2), UnicodeRange(lo: 911, hi: 929, stride: 1), UnicodeRange(lo: 931, hi: 1013, stride: 1),
        UnicodeRange(lo: 1015, hi: 1153, stride: 1), UnicodeRange(lo: 1162, hi: 1327, stride: 1), UnicodeRange(lo: 1329, hi: 1366, stride: 1), UnicodeRange(lo: 1369, hi: 1376, stride: 7), UnicodeRange(lo: 1377, hi: 1416, stride: 1), UnicodeRange(lo: 1488, hi: 1514, stride: 1),
        UnicodeRange(lo: 1519, hi: 1522, stride: 1), UnicodeRange(lo: 1568, hi: 1610, stride: 1), UnicodeRange(lo: 1646, hi: 1647, stride: 1), UnicodeRange(lo: 1649, hi: 1747, stride: 1), UnicodeRange(lo: 1749, hi: 1765, stride: 16), UnicodeRange(lo: 1766, hi: 1774, stride: 8),
        UnicodeRange(lo: 1775, hi: 1786, stride: 11), UnicodeRange(lo: 1787, hi: 1788, stride: 1), UnicodeRange(lo: 1791, hi: 1808, stride: 17), UnicodeRange(lo: 1810, hi: 1839, stride: 1), UnicodeRange(lo: 1869, hi: 1957, stride: 1), UnicodeRange(lo: 1969, hi: 1994, stride: 25),
        UnicodeRange(lo: 1995, hi: 2026, stride: 1), UnicodeRange(lo: 2036, hi: 2037, stride: 1), UnicodeRange(lo: 2042, hi: 2048, stride: 6), UnicodeRange(lo: 2049, hi: 2069, stride: 1), UnicodeRange(lo: 2074, hi: 2084, stride: 10), UnicodeRange(lo: 2088, hi: 2112, stride: 24),
        UnicodeRange(lo: 2113, hi: 2136, stride: 1), UnicodeRange(lo: 2144, hi: 2154, stride: 1), UnicodeRange(lo: 2160, hi: 2183, stride: 1), UnicodeRange(lo: 2185, hi: 2191, stride: 1), UnicodeRange(lo: 2208, hi: 2249, stride: 1), UnicodeRange(lo: 2308, hi: 2361, stride: 1),
        UnicodeRange(lo: 2365, hi: 2384, stride: 19), UnicodeRange(lo: 2392, hi: 2401, stride: 1), UnicodeRange(lo: 2417, hi: 2432, stride: 1), UnicodeRange(lo: 2437, hi: 2444, stride: 1), UnicodeRange(lo: 2447, hi: 2448, stride: 1), UnicodeRange(lo: 2451, hi: 2472, stride: 1),
        UnicodeRange(lo: 2474, hi: 2480, stride: 1), UnicodeRange(lo: 2482, hi: 2486, stride: 4), UnicodeRange(lo: 2487, hi: 2489, stride: 1), UnicodeRange(lo: 2493, hi: 2510, stride: 17), UnicodeRange(lo: 2524, hi: 2525, stride: 1), UnicodeRange(lo: 2527, hi: 2529, stride: 1),
        UnicodeRange(lo: 2544, hi: 2545, stride: 1), UnicodeRange(lo: 2556, hi: 2565, stride: 9), UnicodeRange(lo: 2566, hi: 2570, stride: 1), UnicodeRange(lo: 2575, hi: 2576, stride: 1), UnicodeRange(lo: 2579, hi: 2600, stride: 1), UnicodeRange(lo: 2602, hi: 2608, stride: 1),
        UnicodeRange(lo: 2610, hi: 2611, stride: 1), UnicodeRange(lo: 2613, hi: 2614, stride: 1), UnicodeRange(lo: 2616, hi: 2617, stride: 1), UnicodeRange(lo: 2649, hi: 2652, stride: 1), UnicodeRange(lo: 2654, hi: 2674, stride: 20), UnicodeRange(lo: 2675, hi: 2676, stride: 1),
        UnicodeRange(lo: 2693, hi: 2701, stride: 1), UnicodeRange(lo: 2703, hi: 2705, stride: 1), UnicodeRange(lo: 2707, hi: 2728, stride: 1), UnicodeRange(lo: 2730, hi: 2736, stride: 1), UnicodeRange(lo: 2738, hi: 2739, stride: 1), UnicodeRange(lo: 2741, hi: 2745, stride: 1),
        UnicodeRange(lo: 2749, hi: 2768, stride: 19), UnicodeRange(lo: 2784, hi: 2785, stride: 1), UnicodeRange(lo: 2809, hi: 2821, stride: 12), UnicodeRange(lo: 2822, hi: 2828, stride: 1), UnicodeRange(lo: 2831, hi: 2832, stride: 1), UnicodeRange(lo: 2835, hi: 2856, stride: 1),
        UnicodeRange(lo: 2858, hi: 2864, stride: 1), UnicodeRange(lo: 2866, hi: 2867, stride: 1), UnicodeRange(lo: 2869, hi: 2873, stride: 1), UnicodeRange(lo: 2877, hi: 2908, stride: 31), UnicodeRange(lo: 2909, hi: 2911, stride: 2), UnicodeRange(lo: 2912, hi: 2913, stride: 1),
        UnicodeRange(lo: 2929, hi: 2947, stride: 18), UnicodeRange(lo: 2949, hi: 2954, stride: 1), UnicodeRange(lo: 2958, hi: 2960, stride: 1), UnicodeRange(lo: 2962, hi: 2965, stride: 1), UnicodeRange(lo: 2969, hi: 2970, stride: 1), UnicodeRange(lo: 2972, hi: 2974, stride: 2),
        UnicodeRange(lo: 2975, hi: 2979, stride: 4), UnicodeRange(lo: 2980, hi: 2984, stride: 4), UnicodeRange(lo: 2985, hi: 2986, stride: 1), UnicodeRange(lo: 2990, hi: 3001, stride: 1), UnicodeRange(lo: 3024, hi: 3077, stride: 53), UnicodeRange(lo: 3078, hi: 3084, stride: 1),
        UnicodeRange(lo: 3086, hi: 3088, stride: 1), UnicodeRange(lo: 3090, hi: 3112, stride: 1), UnicodeRange(lo: 3114, hi: 3129, stride: 1), UnicodeRange(lo: 3133, hi: 3160, stride: 27), UnicodeRange(lo: 3161, hi: 3162, stride: 1), UnicodeRange(lo: 3164, hi: 3165, stride: 1),
        UnicodeRange(lo: 3168, hi: 3169, stride: 1), UnicodeRange(lo: 3200, hi: 3205, stride: 5), UnicodeRange(lo: 3206, hi: 3212, stride: 1), UnicodeRange(lo: 3214, hi: 3216, stride: 1), UnicodeRange(lo: 3218, hi: 3240, stride: 1), UnicodeRange(lo: 3242, hi: 3251, stride: 1),
        UnicodeRange(lo: 3253, hi: 3257, stride: 1), UnicodeRange(lo: 3261, hi: 3292, stride: 31), UnicodeRange(lo: 3293, hi: 3294, stride: 1), UnicodeRange(lo: 3296, hi: 3297, stride: 1), UnicodeRange(lo: 3313, hi: 3314, stride: 1), UnicodeRange(lo: 3332, hi: 3340, stride: 1),
        UnicodeRange(lo: 3342, hi: 3344, stride: 1), UnicodeRange(lo: 3346, hi: 3386, stride: 1), UnicodeRange(lo: 3389, hi: 3406, stride: 17), UnicodeRange(lo: 3412, hi: 3414, stride: 1), UnicodeRange(lo: 3423, hi: 3425, stride: 1), UnicodeRange(lo: 3450, hi: 3455, stride: 1),
        UnicodeRange(lo: 3461, hi: 3478, stride: 1), UnicodeRange(lo: 3482, hi: 3505, stride: 1), UnicodeRange(lo: 3507, hi: 3515, stride: 1), UnicodeRange(lo: 3517, hi: 3520, stride: 3), UnicodeRange(lo: 3521, hi: 3526, stride: 1), UnicodeRange(lo: 3585, hi: 3632, stride: 1),
        UnicodeRange(lo: 3634, hi: 3635, stride: 1), UnicodeRange(lo: 3648, hi: 3654, stride: 1), UnicodeRange(lo: 3713, hi: 3714, stride: 1), UnicodeRange(lo: 3716, hi: 3718, stride: 2), UnicodeRange(lo: 3719, hi: 3722, stride: 1), UnicodeRange(lo: 3724, hi: 3747, stride: 1),
        UnicodeRange(lo: 3749, hi: 3751, stride: 2), UnicodeRange(lo: 3752, hi: 3760, stride: 1), UnicodeRange(lo: 3762, hi: 3763, stride: 1), UnicodeRange(lo: 3773, hi: 3776, stride: 3), UnicodeRange(lo: 3777, hi: 3780, stride: 1), UnicodeRange(lo: 3782, hi: 3804, stride: 22),
        UnicodeRange(lo: 3805, hi: 3807, stride: 1), UnicodeRange(lo: 3840, hi: 3904, stride: 64), UnicodeRange(lo: 3905, hi: 3911, stride: 1), UnicodeRange(lo: 3913, hi: 3948, stride: 1), UnicodeRange(lo: 3976, hi: 3980, stride: 1), UnicodeRange(lo: 4096, hi: 4138, stride: 1),
        UnicodeRange(lo: 4159, hi: 4176, stride: 17), UnicodeRange(lo: 4177, hi: 4181, stride: 1), UnicodeRange(lo: 4186, hi: 4189, stride: 1), UnicodeRange(lo: 4193, hi: 4197, stride: 4), UnicodeRange(lo: 4198, hi: 4206, stride: 8), UnicodeRange(lo: 4207, hi: 4208, stride: 1),
        UnicodeRange(lo: 4213, hi: 4225, stride: 1), UnicodeRange(lo: 4238, hi: 4256, stride: 18), UnicodeRange(lo: 4257, hi: 4293, stride: 1), UnicodeRange(lo: 4295, hi: 4301, stride: 6), UnicodeRange(lo: 4304, hi: 4346, stride: 1), UnicodeRange(lo: 4348, hi: 4680, stride: 1),
        UnicodeRange(lo: 4682, hi: 4685, stride: 1), UnicodeRange(lo: 4688, hi: 4694, stride: 1), UnicodeRange(lo: 4696, hi: 4698, stride: 2), UnicodeRange(lo: 4699, hi: 4701, stride: 1), UnicodeRange(lo: 4704, hi: 4744, stride: 1), UnicodeRange(lo: 4746, hi: 4749, stride: 1),
        UnicodeRange(lo: 4752, hi: 4784, stride: 1), UnicodeRange(lo: 4786, hi: 4789, stride: 1), UnicodeRange(lo: 4792, hi: 4798, stride: 1), UnicodeRange(lo: 4800, hi: 4802, stride: 2), UnicodeRange(lo: 4803, hi: 4805, stride: 1), UnicodeRange(lo: 4808, hi: 4822, stride: 1),
        UnicodeRange(lo: 4824, hi: 4880, stride: 1), UnicodeRange(lo: 4882, hi: 4885, stride: 1), UnicodeRange(lo: 4888, hi: 4954, stride: 1), UnicodeRange(lo: 4992, hi: 5007, stride: 1), UnicodeRange(lo: 5024, hi: 5109, stride: 1), UnicodeRange(lo: 5112, hi: 5117, stride: 1),
        UnicodeRange(lo: 5121, hi: 5740, stride: 1), UnicodeRange(lo: 5743, hi: 5759, stride: 1), UnicodeRange(lo: 5761, hi: 5786, stride: 1), UnicodeRange(lo: 5792, hi: 5866, stride: 1), UnicodeRange(lo: 5873, hi: 5880, stride: 1), UnicodeRange(lo: 5888, hi: 5905, stride: 1),
        UnicodeRange(lo: 5919, hi: 5937, stride: 1), UnicodeRange(lo: 5952, hi: 5969, stride: 1), UnicodeRange(lo: 5984, hi: 5996, stride: 1), UnicodeRange(lo: 5998, hi: 6000, stride: 1), UnicodeRange(lo: 6016, hi: 6067, stride: 1), UnicodeRange(lo: 6103, hi: 6108, stride: 5),
        UnicodeRange(lo: 6176, hi: 6264, stride: 1), UnicodeRange(lo: 6272, hi: 6276, stride: 1), UnicodeRange(lo: 6279, hi: 6312, stride: 1), UnicodeRange(lo: 6314, hi: 6320, stride: 6), UnicodeRange(lo: 6321, hi: 6389, stride: 1), UnicodeRange(lo: 6400, hi: 6430, stride: 1),
        UnicodeRange(lo: 6480, hi: 6509, stride: 1), UnicodeRange(lo: 6512, hi: 6516, stride: 1), UnicodeRange(lo: 6528, hi: 6571, stride: 1), UnicodeRange(lo: 6576, hi: 6601, stride: 1), UnicodeRange(lo: 6656, hi: 6678, stride: 1), UnicodeRange(lo: 6688, hi: 6740, stride: 1),
        UnicodeRange(lo: 6823, hi: 6917, stride: 94), UnicodeRange(lo: 6918, hi: 6963, stride: 1), UnicodeRange(lo: 6981, hi: 6988, stride: 1), UnicodeRange(lo: 7043, hi: 7072, stride: 1), UnicodeRange(lo: 7086, hi: 7087, stride: 1), UnicodeRange(lo: 7098, hi: 7141, stride: 1),
        UnicodeRange(lo: 7168, hi: 7203, stride: 1), UnicodeRange(lo: 7245, hi: 7247, stride: 1), UnicodeRange(lo: 7258, hi: 7293, stride: 1), UnicodeRange(lo: 7296, hi: 7306, stride: 1), UnicodeRange(lo: 7312, hi: 7354, stride: 1), UnicodeRange(lo: 7357, hi: 7359, stride: 1),
        UnicodeRange(lo: 7401, hi: 7404, stride: 1), UnicodeRange(lo: 7406, hi: 7411, stride: 1), UnicodeRange(lo: 7413, hi: 7414, stride: 1), UnicodeRange(lo: 7418, hi: 7424, stride: 6), UnicodeRange(lo: 7425, hi: 7615, stride: 1), UnicodeRange(lo: 7680, hi: 7957, stride: 1),
        UnicodeRange(lo: 7960, hi: 7965, stride: 1), UnicodeRange(lo: 7968, hi: 8005, stride: 1), UnicodeRange(lo: 8008, hi: 8013, stride: 1), UnicodeRange(lo: 8016, hi: 8023, stride: 1), UnicodeRange(lo: 8025, hi: 8031, stride: 2), UnicodeRange(lo: 8032, hi: 8061, stride: 1),
        UnicodeRange(lo: 8064, hi: 8116, stride: 1), UnicodeRange(lo: 8118, hi: 8124, stride: 1), UnicodeRange(lo: 8126, hi: 8130, stride: 4), UnicodeRange(lo: 8131, hi: 8132, stride: 1), UnicodeRange(lo: 8134, hi: 8140, stride: 1), UnicodeRange(lo: 8144, hi: 8147, stride: 1),
        UnicodeRange(lo: 8150, hi: 8155, stride: 1), UnicodeRange(lo: 8160, hi: 8172, stride: 1), UnicodeRange(lo: 8178, hi: 8180, stride: 1), UnicodeRange(lo: 8182, hi: 8188, stride: 1), UnicodeRange(lo: 8305, hi: 8319, stride: 14), UnicodeRange(lo: 8336, hi: 8348, stride: 1),
        UnicodeRange(lo: 8450, hi: 8455, stride: 5), UnicodeRange(lo: 8458, hi: 8467, stride: 1), UnicodeRange(lo: 8469, hi: 8473, stride: 4), UnicodeRange(lo: 8474, hi: 8477, stride: 1), UnicodeRange(lo: 8484, hi: 8490, stride: 2), UnicodeRange(lo: 8491, hi: 8493, stride: 1),
        UnicodeRange(lo: 8495, hi: 8505, stride: 1), UnicodeRange(lo: 8508, hi: 8511, stride: 1), UnicodeRange(lo: 8517, hi: 8521, stride: 1), UnicodeRange(lo: 8526, hi: 8579, stride: 53), UnicodeRange(lo: 8580, hi: 11264, stride: 2684), UnicodeRange(lo: 11265, hi: 11492, stride: 1),
        UnicodeRange(lo: 11499, hi: 11502, stride: 1), UnicodeRange(lo: 11506, hi: 11507, stride: 1), UnicodeRange(lo: 11520, hi: 11557, stride: 1), UnicodeRange(lo: 11559, hi: 11565, stride: 6), UnicodeRange(lo: 11568, hi: 11623, stride: 1), UnicodeRange(lo: 11631, hi: 11648, stride: 17),
        UnicodeRange(lo: 11649, hi: 11670, stride: 1), UnicodeRange(lo: 11680, hi: 11686, stride: 1), UnicodeRange(lo: 11688, hi: 11694, stride: 1), UnicodeRange(lo: 11696, hi: 11702, stride: 1), UnicodeRange(lo: 11704, hi: 11710, stride: 1), UnicodeRange(lo: 11712, hi: 11718, stride: 1),
        UnicodeRange(lo: 11720, hi: 11726, stride: 1), UnicodeRange(lo: 11728, hi: 11734, stride: 1), UnicodeRange(lo: 11736, hi: 11742, stride: 1), UnicodeRange(lo: 11823, hi: 12293, stride: 470), UnicodeRange(lo: 12294, hi: 12337, stride: 43), UnicodeRange(lo: 12338, hi: 12341, stride: 1),
        UnicodeRange(lo: 12347, hi: 12348, stride: 1), UnicodeRange(lo: 12353, hi: 12438, stride: 1), UnicodeRange(lo: 12445, hi: 12447, stride: 1), UnicodeRange(lo: 12449, hi: 12538, stride: 1), UnicodeRange(lo: 12540, hi: 12543, stride: 1), UnicodeRange(lo: 12549, hi: 12591, stride: 1),
        UnicodeRange(lo: 12593, hi: 12686, stride: 1), UnicodeRange(lo: 12704, hi: 12735, stride: 1), UnicodeRange(lo: 12784, hi: 12799, stride: 1), UnicodeRange(lo: 13312, hi: 19903, stride: 1), UnicodeRange(lo: 19968, hi: 42124, stride: 1), UnicodeRange(lo: 42192, hi: 42237, stride: 1),
        UnicodeRange(lo: 42240, hi: 42508, stride: 1), UnicodeRange(lo: 42512, hi: 42527, stride: 1), UnicodeRange(lo: 42538, hi: 42539, stride: 1), UnicodeRange(lo: 42560, hi: 42606, stride: 1), UnicodeRange(lo: 42623, hi: 42653, stride: 1), UnicodeRange(lo: 42656, hi: 42725, stride: 1),
        UnicodeRange(lo: 42775, hi: 42783, stride: 1), UnicodeRange(lo: 42786, hi: 42888, stride: 1), UnicodeRange(lo: 42891, hi: 42972, stride: 1), UnicodeRange(lo: 42993, hi: 43009, stride: 1), UnicodeRange(lo: 43011, hi: 43013, stride: 1), UnicodeRange(lo: 43015, hi: 43018, stride: 1),
        UnicodeRange(lo: 43020, hi: 43042, stride: 1), UnicodeRange(lo: 43072, hi: 43123, stride: 1), UnicodeRange(lo: 43138, hi: 43187, stride: 1), UnicodeRange(lo: 43250, hi: 43255, stride: 1), UnicodeRange(lo: 43259, hi: 43261, stride: 2), UnicodeRange(lo: 43262, hi: 43274, stride: 12),
        UnicodeRange(lo: 43275, hi: 43301, stride: 1), UnicodeRange(lo: 43312, hi: 43334, stride: 1), UnicodeRange(lo: 43360, hi: 43388, stride: 1), UnicodeRange(lo: 43396, hi: 43442, stride: 1), UnicodeRange(lo: 43471, hi: 43488, stride: 17), UnicodeRange(lo: 43489, hi: 43492, stride: 1),
        UnicodeRange(lo: 43494, hi: 43503, stride: 1), UnicodeRange(lo: 43514, hi: 43518, stride: 1), UnicodeRange(lo: 43520, hi: 43560, stride: 1), UnicodeRange(lo: 43584, hi: 43586, stride: 1), UnicodeRange(lo: 43588, hi: 43595, stride: 1), UnicodeRange(lo: 43616, hi: 43638, stride: 1),
        UnicodeRange(lo: 43642, hi: 43646, stride: 4), UnicodeRange(lo: 43647, hi: 43695, stride: 1), UnicodeRange(lo: 43697, hi: 43701, stride: 4), UnicodeRange(lo: 43702, hi: 43705, stride: 3), UnicodeRange(lo: 43706, hi: 43709, stride: 1), UnicodeRange(lo: 43712, hi: 43714, stride: 2),
        UnicodeRange(lo: 43739, hi: 43741, stride: 1), UnicodeRange(lo: 43744, hi: 43754, stride: 1), UnicodeRange(lo: 43762, hi: 43764, stride: 1), UnicodeRange(lo: 43777, hi: 43782, stride: 1), UnicodeRange(lo: 43785, hi: 43790, stride: 1), UnicodeRange(lo: 43793, hi: 43798, stride: 1),
        UnicodeRange(lo: 43808, hi: 43814, stride: 1), UnicodeRange(lo: 43816, hi: 43822, stride: 1), UnicodeRange(lo: 43824, hi: 43866, stride: 1), UnicodeRange(lo: 43868, hi: 43881, stride: 1), UnicodeRange(lo: 43888, hi: 44002, stride: 1), UnicodeRange(lo: 44032, hi: 55203, stride: 1),
        UnicodeRange(lo: 55216, hi: 55238, stride: 1), UnicodeRange(lo: 55243, hi: 55291, stride: 1), UnicodeRange(lo: 63744, hi: 64109, stride: 1), UnicodeRange(lo: 64112, hi: 64217, stride: 1), UnicodeRange(lo: 64256, hi: 64262, stride: 1), UnicodeRange(lo: 64275, hi: 64279, stride: 1),
        UnicodeRange(lo: 64285, hi: 64287, stride: 2), UnicodeRange(lo: 64288, hi: 64296, stride: 1), UnicodeRange(lo: 64298, hi: 64310, stride: 1), UnicodeRange(lo: 64312, hi: 64316, stride: 1), UnicodeRange(lo: 64318, hi: 64320, stride: 2), UnicodeRange(lo: 64321, hi: 64323, stride: 2),
        UnicodeRange(lo: 64324, hi: 64326, stride: 2), UnicodeRange(lo: 64327, hi: 64433, stride: 1), UnicodeRange(lo: 64467, hi: 64829, stride: 1), UnicodeRange(lo: 64848, hi: 64911, stride: 1), UnicodeRange(lo: 64914, hi: 64967, stride: 1), UnicodeRange(lo: 65008, hi: 65019, stride: 1),
        UnicodeRange(lo: 65136, hi: 65140, stride: 1), UnicodeRange(lo: 65142, hi: 65276, stride: 1), UnicodeRange(lo: 65313, hi: 65338, stride: 1), UnicodeRange(lo: 65345, hi: 65370, stride: 1), UnicodeRange(lo: 65382, hi: 65470, stride: 1), UnicodeRange(lo: 65474, hi: 65479, stride: 1),
        UnicodeRange(lo: 65482, hi: 65487, stride: 1), UnicodeRange(lo: 65490, hi: 65495, stride: 1), UnicodeRange(lo: 65498, hi: 65500, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 65536, hi: 65547, stride: 1), UnicodeRange(lo: 65549, hi: 65574, stride: 1), UnicodeRange(lo: 65576, hi: 65594, stride: 1), UnicodeRange(lo: 65596, hi: 65597, stride: 1), UnicodeRange(lo: 65599, hi: 65613, stride: 1), UnicodeRange(lo: 65616, hi: 65629, stride: 1),
        UnicodeRange(lo: 65664, hi: 65786, stride: 1), UnicodeRange(lo: 66176, hi: 66204, stride: 1), UnicodeRange(lo: 66208, hi: 66256, stride: 1), UnicodeRange(lo: 66304, hi: 66335, stride: 1), UnicodeRange(lo: 66349, hi: 66368, stride: 1), UnicodeRange(lo: 66370, hi: 66377, stride: 1),
        UnicodeRange(lo: 66384, hi: 66421, stride: 1), UnicodeRange(lo: 66432, hi: 66461, stride: 1), UnicodeRange(lo: 66464, hi: 66499, stride: 1), UnicodeRange(lo: 66504, hi: 66511, stride: 1), UnicodeRange(lo: 66560, hi: 66717, stride: 1), UnicodeRange(lo: 66736, hi: 66771, stride: 1),
        UnicodeRange(lo: 66776, hi: 66811, stride: 1), UnicodeRange(lo: 66816, hi: 66855, stride: 1), UnicodeRange(lo: 66864, hi: 66915, stride: 1), UnicodeRange(lo: 66928, hi: 66938, stride: 1), UnicodeRange(lo: 66940, hi: 66954, stride: 1), UnicodeRange(lo: 66956, hi: 66962, stride: 1),
        UnicodeRange(lo: 66964, hi: 66965, stride: 1), UnicodeRange(lo: 66967, hi: 66977, stride: 1), UnicodeRange(lo: 66979, hi: 66993, stride: 1), UnicodeRange(lo: 66995, hi: 67001, stride: 1), UnicodeRange(lo: 67003, hi: 67004, stride: 1), UnicodeRange(lo: 67008, hi: 67059, stride: 1),
        UnicodeRange(lo: 67072, hi: 67382, stride: 1), UnicodeRange(lo: 67392, hi: 67413, stride: 1), UnicodeRange(lo: 67424, hi: 67431, stride: 1), UnicodeRange(lo: 67456, hi: 67461, stride: 1), UnicodeRange(lo: 67463, hi: 67504, stride: 1), UnicodeRange(lo: 67506, hi: 67514, stride: 1),
        UnicodeRange(lo: 67584, hi: 67589, stride: 1), UnicodeRange(lo: 67592, hi: 67594, stride: 2), UnicodeRange(lo: 67595, hi: 67637, stride: 1), UnicodeRange(lo: 67639, hi: 67640, stride: 1), UnicodeRange(lo: 67644, hi: 67647, stride: 3), UnicodeRange(lo: 67648, hi: 67669, stride: 1),
        UnicodeRange(lo: 67680, hi: 67702, stride: 1), UnicodeRange(lo: 67712, hi: 67742, stride: 1), UnicodeRange(lo: 67808, hi: 67826, stride: 1), UnicodeRange(lo: 67828, hi: 67829, stride: 1), UnicodeRange(lo: 67840, hi: 67861, stride: 1), UnicodeRange(lo: 67872, hi: 67897, stride: 1),
        UnicodeRange(lo: 67904, hi: 67929, stride: 1), UnicodeRange(lo: 67968, hi: 68023, stride: 1), UnicodeRange(lo: 68030, hi: 68031, stride: 1), UnicodeRange(lo: 68096, hi: 68112, stride: 16), UnicodeRange(lo: 68113, hi: 68115, stride: 1), UnicodeRange(lo: 68117, hi: 68119, stride: 1),
        UnicodeRange(lo: 68121, hi: 68149, stride: 1), UnicodeRange(lo: 68192, hi: 68220, stride: 1), UnicodeRange(lo: 68224, hi: 68252, stride: 1), UnicodeRange(lo: 68288, hi: 68295, stride: 1), UnicodeRange(lo: 68297, hi: 68324, stride: 1), UnicodeRange(lo: 68352, hi: 68405, stride: 1),
        UnicodeRange(lo: 68416, hi: 68437, stride: 1), UnicodeRange(lo: 68448, hi: 68466, stride: 1), UnicodeRange(lo: 68480, hi: 68497, stride: 1), UnicodeRange(lo: 68608, hi: 68680, stride: 1), UnicodeRange(lo: 68736, hi: 68786, stride: 1), UnicodeRange(lo: 68800, hi: 68850, stride: 1),
        UnicodeRange(lo: 68864, hi: 68899, stride: 1), UnicodeRange(lo: 68938, hi: 68965, stride: 1), UnicodeRange(lo: 68975, hi: 68997, stride: 1), UnicodeRange(lo: 69248, hi: 69289, stride: 1), UnicodeRange(lo: 69296, hi: 69297, stride: 1), UnicodeRange(lo: 69314, hi: 69319, stride: 1),
        UnicodeRange(lo: 69376, hi: 69404, stride: 1), UnicodeRange(lo: 69415, hi: 69424, stride: 9), UnicodeRange(lo: 69425, hi: 69445, stride: 1), UnicodeRange(lo: 69488, hi: 69505, stride: 1), UnicodeRange(lo: 69552, hi: 69572, stride: 1), UnicodeRange(lo: 69600, hi: 69622, stride: 1),
        UnicodeRange(lo: 69635, hi: 69687, stride: 1), UnicodeRange(lo: 69745, hi: 69746, stride: 1), UnicodeRange(lo: 69749, hi: 69763, stride: 14), UnicodeRange(lo: 69764, hi: 69807, stride: 1), UnicodeRange(lo: 69840, hi: 69864, stride: 1), UnicodeRange(lo: 69891, hi: 69926, stride: 1),
        UnicodeRange(lo: 69956, hi: 69959, stride: 3), UnicodeRange(lo: 69968, hi: 70002, stride: 1), UnicodeRange(lo: 70006, hi: 70019, stride: 13), UnicodeRange(lo: 70020, hi: 70066, stride: 1), UnicodeRange(lo: 70081, hi: 70084, stride: 1), UnicodeRange(lo: 70106, hi: 70108, stride: 2),
        UnicodeRange(lo: 70144, hi: 70161, stride: 1), UnicodeRange(lo: 70163, hi: 70187, stride: 1), UnicodeRange(lo: 70207, hi: 70208, stride: 1), UnicodeRange(lo: 70272, hi: 70278, stride: 1), UnicodeRange(lo: 70280, hi: 70282, stride: 2), UnicodeRange(lo: 70283, hi: 70285, stride: 1),
        UnicodeRange(lo: 70287, hi: 70301, stride: 1), UnicodeRange(lo: 70303, hi: 70312, stride: 1), UnicodeRange(lo: 70320, hi: 70366, stride: 1), UnicodeRange(lo: 70405, hi: 70412, stride: 1), UnicodeRange(lo: 70415, hi: 70416, stride: 1), UnicodeRange(lo: 70419, hi: 70440, stride: 1),
        UnicodeRange(lo: 70442, hi: 70448, stride: 1), UnicodeRange(lo: 70450, hi: 70451, stride: 1), UnicodeRange(lo: 70453, hi: 70457, stride: 1), UnicodeRange(lo: 70461, hi: 70480, stride: 19), UnicodeRange(lo: 70493, hi: 70497, stride: 1), UnicodeRange(lo: 70528, hi: 70537, stride: 1),
        UnicodeRange(lo: 70539, hi: 70542, stride: 3), UnicodeRange(lo: 70544, hi: 70581, stride: 1), UnicodeRange(lo: 70583, hi: 70609, stride: 26), UnicodeRange(lo: 70611, hi: 70656, stride: 45), UnicodeRange(lo: 70657, hi: 70708, stride: 1), UnicodeRange(lo: 70727, hi: 70730, stride: 1),
        UnicodeRange(lo: 70751, hi: 70753, stride: 1), UnicodeRange(lo: 70784, hi: 70831, stride: 1), UnicodeRange(lo: 70852, hi: 70853, stride: 1), UnicodeRange(lo: 70855, hi: 71040, stride: 185), UnicodeRange(lo: 71041, hi: 71086, stride: 1), UnicodeRange(lo: 71128, hi: 71131, stride: 1),
        UnicodeRange(lo: 71168, hi: 71215, stride: 1), UnicodeRange(lo: 71236, hi: 71296, stride: 60), UnicodeRange(lo: 71297, hi: 71338, stride: 1), UnicodeRange(lo: 71352, hi: 71424, stride: 72), UnicodeRange(lo: 71425, hi: 71450, stride: 1), UnicodeRange(lo: 71488, hi: 71494, stride: 1),
        UnicodeRange(lo: 71680, hi: 71723, stride: 1), UnicodeRange(lo: 71840, hi: 71903, stride: 1), UnicodeRange(lo: 71935, hi: 71942, stride: 1), UnicodeRange(lo: 71945, hi: 71948, stride: 3), UnicodeRange(lo: 71949, hi: 71955, stride: 1), UnicodeRange(lo: 71957, hi: 71958, stride: 1),
        UnicodeRange(lo: 71960, hi: 71983, stride: 1), UnicodeRange(lo: 71999, hi: 72001, stride: 2), UnicodeRange(lo: 72096, hi: 72103, stride: 1), UnicodeRange(lo: 72106, hi: 72144, stride: 1), UnicodeRange(lo: 72161, hi: 72163, stride: 2), UnicodeRange(lo: 72192, hi: 72203, stride: 11),
        UnicodeRange(lo: 72204, hi: 72242, stride: 1), UnicodeRange(lo: 72250, hi: 72272, stride: 22), UnicodeRange(lo: 72284, hi: 72329, stride: 1), UnicodeRange(lo: 72349, hi: 72368, stride: 19), UnicodeRange(lo: 72369, hi: 72440, stride: 1), UnicodeRange(lo: 72640, hi: 72672, stride: 1),
        UnicodeRange(lo: 72704, hi: 72712, stride: 1), UnicodeRange(lo: 72714, hi: 72750, stride: 1), UnicodeRange(lo: 72768, hi: 72818, stride: 50), UnicodeRange(lo: 72819, hi: 72847, stride: 1), UnicodeRange(lo: 72960, hi: 72966, stride: 1), UnicodeRange(lo: 72968, hi: 72969, stride: 1),
        UnicodeRange(lo: 72971, hi: 73008, stride: 1), UnicodeRange(lo: 73030, hi: 73056, stride: 26), UnicodeRange(lo: 73057, hi: 73061, stride: 1), UnicodeRange(lo: 73063, hi: 73064, stride: 1), UnicodeRange(lo: 73066, hi: 73097, stride: 1), UnicodeRange(lo: 73112, hi: 73136, stride: 24),
        UnicodeRange(lo: 73137, hi: 73179, stride: 1), UnicodeRange(lo: 73440, hi: 73458, stride: 1), UnicodeRange(lo: 73474, hi: 73476, stride: 2), UnicodeRange(lo: 73477, hi: 73488, stride: 1), UnicodeRange(lo: 73490, hi: 73523, stride: 1), UnicodeRange(lo: 73648, hi: 73728, stride: 80),
        UnicodeRange(lo: 73729, hi: 74649, stride: 1), UnicodeRange(lo: 74880, hi: 75075, stride: 1), UnicodeRange(lo: 77712, hi: 77808, stride: 1), UnicodeRange(lo: 77824, hi: 78895, stride: 1), UnicodeRange(lo: 78913, hi: 78918, stride: 1), UnicodeRange(lo: 78944, hi: 82938, stride: 1),
        UnicodeRange(lo: 82944, hi: 83526, stride: 1), UnicodeRange(lo: 90368, hi: 90397, stride: 1), UnicodeRange(lo: 92160, hi: 92728, stride: 1), UnicodeRange(lo: 92736, hi: 92766, stride: 1), UnicodeRange(lo: 92784, hi: 92862, stride: 1), UnicodeRange(lo: 92880, hi: 92909, stride: 1),
        UnicodeRange(lo: 92928, hi: 92975, stride: 1), UnicodeRange(lo: 92992, hi: 92995, stride: 1), UnicodeRange(lo: 93027, hi: 93047, stride: 1), UnicodeRange(lo: 93053, hi: 93071, stride: 1), UnicodeRange(lo: 93504, hi: 93548, stride: 1), UnicodeRange(lo: 93760, hi: 93823, stride: 1),
        UnicodeRange(lo: 93856, hi: 93880, stride: 1), UnicodeRange(lo: 93883, hi: 93907, stride: 1), UnicodeRange(lo: 93952, hi: 94026, stride: 1), UnicodeRange(lo: 94032, hi: 94099, stride: 67), UnicodeRange(lo: 94100, hi: 94111, stride: 1), UnicodeRange(lo: 94176, hi: 94177, stride: 1),
        UnicodeRange(lo: 94179, hi: 94194, stride: 15), UnicodeRange(lo: 94195, hi: 94208, stride: 13), UnicodeRange(lo: 94209, hi: 101589, stride: 1), UnicodeRange(lo: 101631, hi: 101662, stride: 1), UnicodeRange(lo: 101760, hi: 101874, stride: 1), UnicodeRange(lo: 110576, hi: 110579, stride: 1),
        UnicodeRange(lo: 110581, hi: 110587, stride: 1), UnicodeRange(lo: 110589, hi: 110590, stride: 1), UnicodeRange(lo: 110592, hi: 110882, stride: 1), UnicodeRange(lo: 110898, hi: 110928, stride: 30), UnicodeRange(lo: 110929, hi: 110930, stride: 1), UnicodeRange(lo: 110933, hi: 110948, stride: 15),
        UnicodeRange(lo: 110949, hi: 110951, stride: 1), UnicodeRange(lo: 110960, hi: 111355, stride: 1), UnicodeRange(lo: 113664, hi: 113770, stride: 1), UnicodeRange(lo: 113776, hi: 113788, stride: 1), UnicodeRange(lo: 113792, hi: 113800, stride: 1), UnicodeRange(lo: 113808, hi: 113817, stride: 1),
        UnicodeRange(lo: 119808, hi: 119892, stride: 1), UnicodeRange(lo: 119894, hi: 119964, stride: 1), UnicodeRange(lo: 119966, hi: 119967, stride: 1), UnicodeRange(lo: 119970, hi: 119973, stride: 3), UnicodeRange(lo: 119974, hi: 119977, stride: 3), UnicodeRange(lo: 119978, hi: 119980, stride: 1),
        UnicodeRange(lo: 119982, hi: 119993, stride: 1), UnicodeRange(lo: 119995, hi: 119997, stride: 2), UnicodeRange(lo: 119998, hi: 120003, stride: 1), UnicodeRange(lo: 120005, hi: 120069, stride: 1), UnicodeRange(lo: 120071, hi: 120074, stride: 1), UnicodeRange(lo: 120077, hi: 120084, stride: 1),
        UnicodeRange(lo: 120086, hi: 120092, stride: 1), UnicodeRange(lo: 120094, hi: 120121, stride: 1), UnicodeRange(lo: 120123, hi: 120126, stride: 1), UnicodeRange(lo: 120128, hi: 120132, stride: 1), UnicodeRange(lo: 120134, hi: 120138, stride: 4), UnicodeRange(lo: 120139, hi: 120144, stride: 1),
        UnicodeRange(lo: 120146, hi: 120485, stride: 1), UnicodeRange(lo: 120488, hi: 120512, stride: 1), UnicodeRange(lo: 120514, hi: 120538, stride: 1), UnicodeRange(lo: 120540, hi: 120570, stride: 1), UnicodeRange(lo: 120572, hi: 120596, stride: 1), UnicodeRange(lo: 120598, hi: 120628, stride: 1),
        UnicodeRange(lo: 120630, hi: 120654, stride: 1), UnicodeRange(lo: 120656, hi: 120686, stride: 1), UnicodeRange(lo: 120688, hi: 120712, stride: 1), UnicodeRange(lo: 120714, hi: 120744, stride: 1), UnicodeRange(lo: 120746, hi: 120770, stride: 1), UnicodeRange(lo: 120772, hi: 120779, stride: 1),
        UnicodeRange(lo: 122624, hi: 122654, stride: 1), UnicodeRange(lo: 122661, hi: 122666, stride: 1), UnicodeRange(lo: 122928, hi: 122989, stride: 1), UnicodeRange(lo: 123136, hi: 123180, stride: 1), UnicodeRange(lo: 123191, hi: 123197, stride: 1), UnicodeRange(lo: 123214, hi: 123536, stride: 322),
        UnicodeRange(lo: 123537, hi: 123565, stride: 1), UnicodeRange(lo: 123584, hi: 123627, stride: 1), UnicodeRange(lo: 124112, hi: 124139, stride: 1), UnicodeRange(lo: 124368, hi: 124397, stride: 1), UnicodeRange(lo: 124400, hi: 124608, stride: 208), UnicodeRange(lo: 124609, hi: 124638, stride: 1),
        UnicodeRange(lo: 124640, hi: 124642, stride: 1), UnicodeRange(lo: 124644, hi: 124645, stride: 1), UnicodeRange(lo: 124647, hi: 124653, stride: 1), UnicodeRange(lo: 124656, hi: 124660, stride: 1), UnicodeRange(lo: 124670, hi: 124671, stride: 1), UnicodeRange(lo: 124896, hi: 124902, stride: 1),
        UnicodeRange(lo: 124904, hi: 124907, stride: 1), UnicodeRange(lo: 124909, hi: 124910, stride: 1), UnicodeRange(lo: 124912, hi: 124926, stride: 1), UnicodeRange(lo: 124928, hi: 125124, stride: 1), UnicodeRange(lo: 125184, hi: 125251, stride: 1), UnicodeRange(lo: 125259, hi: 126464, stride: 1205),
        UnicodeRange(lo: 126465, hi: 126467, stride: 1), UnicodeRange(lo: 126469, hi: 126495, stride: 1), UnicodeRange(lo: 126497, hi: 126498, stride: 1), UnicodeRange(lo: 126500, hi: 126503, stride: 3), UnicodeRange(lo: 126505, hi: 126514, stride: 1), UnicodeRange(lo: 126516, hi: 126519, stride: 1),
        UnicodeRange(lo: 126521, hi: 126523, stride: 2), UnicodeRange(lo: 126530, hi: 126535, stride: 5), UnicodeRange(lo: 126537, hi: 126541, stride: 2), UnicodeRange(lo: 126542, hi: 126543, stride: 1), UnicodeRange(lo: 126545, hi: 126546, stride: 1), UnicodeRange(lo: 126548, hi: 126551, stride: 3),
        UnicodeRange(lo: 126553, hi: 126561, stride: 2), UnicodeRange(lo: 126562, hi: 126564, stride: 2), UnicodeRange(lo: 126567, hi: 126570, stride: 1), UnicodeRange(lo: 126572, hi: 126578, stride: 1), UnicodeRange(lo: 126580, hi: 126583, stride: 1), UnicodeRange(lo: 126585, hi: 126588, stride: 1),
        UnicodeRange(lo: 126590, hi: 126592, stride: 2), UnicodeRange(lo: 126593, hi: 126601, stride: 1), UnicodeRange(lo: 126603, hi: 126619, stride: 1), UnicodeRange(lo: 126625, hi: 126627, stride: 1), UnicodeRange(lo: 126629, hi: 126633, stride: 1), UnicodeRange(lo: 126635, hi: 126651, stride: 1),
        UnicodeRange(lo: 131072, hi: 173791, stride: 1), UnicodeRange(lo: 173824, hi: 178205, stride: 1), UnicodeRange(lo: 178208, hi: 183981, stride: 1), UnicodeRange(lo: 183984, hi: 191456, stride: 1), UnicodeRange(lo: 191472, hi: 192093, stride: 1), UnicodeRange(lo: 194560, hi: 195101, stride: 1),
        UnicodeRange(lo: 196608, hi: 201546, stride: 1), UnicodeRange(lo: 201552, hi: 210041, stride: 1),
    ]
    return UnicodeRangeTable(name: "L", latin_offset: 6, r16: r16, r32: r32)
}

function unicode_tables_lc() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 65, hi: 90, stride: 1), UnicodeRange(lo: 97, hi: 122, stride: 1), UnicodeRange(lo: 181, hi: 192, stride: 11), UnicodeRange(lo: 193, hi: 214, stride: 1), UnicodeRange(lo: 216, hi: 246, stride: 1), UnicodeRange(lo: 248, hi: 442, stride: 1),
        UnicodeRange(lo: 444, hi: 447, stride: 1), UnicodeRange(lo: 452, hi: 659, stride: 1), UnicodeRange(lo: 662, hi: 687, stride: 1), UnicodeRange(lo: 880, hi: 883, stride: 1), UnicodeRange(lo: 886, hi: 887, stride: 1), UnicodeRange(lo: 891, hi: 893, stride: 1),
        UnicodeRange(lo: 895, hi: 902, stride: 7), UnicodeRange(lo: 904, hi: 906, stride: 1), UnicodeRange(lo: 908, hi: 910, stride: 2), UnicodeRange(lo: 911, hi: 929, stride: 1), UnicodeRange(lo: 931, hi: 1013, stride: 1), UnicodeRange(lo: 1015, hi: 1153, stride: 1),
        UnicodeRange(lo: 1162, hi: 1327, stride: 1), UnicodeRange(lo: 1329, hi: 1366, stride: 1), UnicodeRange(lo: 1376, hi: 1416, stride: 1), UnicodeRange(lo: 4256, hi: 4293, stride: 1), UnicodeRange(lo: 4295, hi: 4301, stride: 6), UnicodeRange(lo: 4304, hi: 4346, stride: 1),
        UnicodeRange(lo: 4349, hi: 4351, stride: 1), UnicodeRange(lo: 5024, hi: 5109, stride: 1), UnicodeRange(lo: 5112, hi: 5117, stride: 1), UnicodeRange(lo: 7296, hi: 7306, stride: 1), UnicodeRange(lo: 7312, hi: 7354, stride: 1), UnicodeRange(lo: 7357, hi: 7359, stride: 1),
        UnicodeRange(lo: 7424, hi: 7467, stride: 1), UnicodeRange(lo: 7531, hi: 7543, stride: 1), UnicodeRange(lo: 7545, hi: 7578, stride: 1), UnicodeRange(lo: 7680, hi: 7957, stride: 1), UnicodeRange(lo: 7960, hi: 7965, stride: 1), UnicodeRange(lo: 7968, hi: 8005, stride: 1),
        UnicodeRange(lo: 8008, hi: 8013, stride: 1), UnicodeRange(lo: 8016, hi: 8023, stride: 1), UnicodeRange(lo: 8025, hi: 8031, stride: 2), UnicodeRange(lo: 8032, hi: 8061, stride: 1), UnicodeRange(lo: 8064, hi: 8116, stride: 1), UnicodeRange(lo: 8118, hi: 8124, stride: 1),
        UnicodeRange(lo: 8126, hi: 8130, stride: 4), UnicodeRange(lo: 8131, hi: 8132, stride: 1), UnicodeRange(lo: 8134, hi: 8140, stride: 1), UnicodeRange(lo: 8144, hi: 8147, stride: 1), UnicodeRange(lo: 8150, hi: 8155, stride: 1), UnicodeRange(lo: 8160, hi: 8172, stride: 1),
        UnicodeRange(lo: 8178, hi: 8180, stride: 1), UnicodeRange(lo: 8182, hi: 8188, stride: 1), UnicodeRange(lo: 8450, hi: 8455, stride: 5), UnicodeRange(lo: 8458, hi: 8467, stride: 1), UnicodeRange(lo: 8469, hi: 8473, stride: 4), UnicodeRange(lo: 8474, hi: 8477, stride: 1),
        UnicodeRange(lo: 8484, hi: 8490, stride: 2), UnicodeRange(lo: 8491, hi: 8493, stride: 1), UnicodeRange(lo: 8495, hi: 8500, stride: 1), UnicodeRange(lo: 8505, hi: 8508, stride: 3), UnicodeRange(lo: 8509, hi: 8511, stride: 1), UnicodeRange(lo: 8517, hi: 8521, stride: 1),
        UnicodeRange(lo: 8526, hi: 8579, stride: 53), UnicodeRange(lo: 8580, hi: 11264, stride: 2684), UnicodeRange(lo: 11265, hi: 11387, stride: 1), UnicodeRange(lo: 11390, hi: 11492, stride: 1), UnicodeRange(lo: 11499, hi: 11502, stride: 1), UnicodeRange(lo: 11506, hi: 11507, stride: 1),
        UnicodeRange(lo: 11520, hi: 11557, stride: 1), UnicodeRange(lo: 11559, hi: 11565, stride: 6), UnicodeRange(lo: 42560, hi: 42605, stride: 1), UnicodeRange(lo: 42624, hi: 42651, stride: 1), UnicodeRange(lo: 42786, hi: 42863, stride: 1), UnicodeRange(lo: 42865, hi: 42887, stride: 1),
        UnicodeRange(lo: 42891, hi: 42894, stride: 1), UnicodeRange(lo: 42896, hi: 42972, stride: 1), UnicodeRange(lo: 42997, hi: 42998, stride: 1), UnicodeRange(lo: 43002, hi: 43824, stride: 822), UnicodeRange(lo: 43825, hi: 43866, stride: 1), UnicodeRange(lo: 43872, hi: 43880, stride: 1),
        UnicodeRange(lo: 43888, hi: 43967, stride: 1), UnicodeRange(lo: 64256, hi: 64262, stride: 1), UnicodeRange(lo: 64275, hi: 64279, stride: 1), UnicodeRange(lo: 65313, hi: 65338, stride: 1), UnicodeRange(lo: 65345, hi: 65370, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66560, hi: 66639, stride: 1), UnicodeRange(lo: 66736, hi: 66771, stride: 1), UnicodeRange(lo: 66776, hi: 66811, stride: 1), UnicodeRange(lo: 66928, hi: 66938, stride: 1), UnicodeRange(lo: 66940, hi: 66954, stride: 1), UnicodeRange(lo: 66956, hi: 66962, stride: 1),
        UnicodeRange(lo: 66964, hi: 66965, stride: 1), UnicodeRange(lo: 66967, hi: 66977, stride: 1), UnicodeRange(lo: 66979, hi: 66993, stride: 1), UnicodeRange(lo: 66995, hi: 67001, stride: 1), UnicodeRange(lo: 67003, hi: 67004, stride: 1), UnicodeRange(lo: 68736, hi: 68786, stride: 1),
        UnicodeRange(lo: 68800, hi: 68850, stride: 1), UnicodeRange(lo: 68944, hi: 68965, stride: 1), UnicodeRange(lo: 68976, hi: 68997, stride: 1), UnicodeRange(lo: 71840, hi: 71903, stride: 1), UnicodeRange(lo: 93760, hi: 93823, stride: 1), UnicodeRange(lo: 93856, hi: 93880, stride: 1),
        UnicodeRange(lo: 93883, hi: 93907, stride: 1), UnicodeRange(lo: 119808, hi: 119892, stride: 1), UnicodeRange(lo: 119894, hi: 119964, stride: 1), UnicodeRange(lo: 119966, hi: 119967, stride: 1), UnicodeRange(lo: 119970, hi: 119973, stride: 3), UnicodeRange(lo: 119974, hi: 119977, stride: 3),
        UnicodeRange(lo: 119978, hi: 119980, stride: 1), UnicodeRange(lo: 119982, hi: 119993, stride: 1), UnicodeRange(lo: 119995, hi: 119997, stride: 2), UnicodeRange(lo: 119998, hi: 120003, stride: 1), UnicodeRange(lo: 120005, hi: 120069, stride: 1), UnicodeRange(lo: 120071, hi: 120074, stride: 1),
        UnicodeRange(lo: 120077, hi: 120084, stride: 1), UnicodeRange(lo: 120086, hi: 120092, stride: 1), UnicodeRange(lo: 120094, hi: 120121, stride: 1), UnicodeRange(lo: 120123, hi: 120126, stride: 1), UnicodeRange(lo: 120128, hi: 120132, stride: 1), UnicodeRange(lo: 120134, hi: 120138, stride: 4),
        UnicodeRange(lo: 120139, hi: 120144, stride: 1), UnicodeRange(lo: 120146, hi: 120485, stride: 1), UnicodeRange(lo: 120488, hi: 120512, stride: 1), UnicodeRange(lo: 120514, hi: 120538, stride: 1), UnicodeRange(lo: 120540, hi: 120570, stride: 1), UnicodeRange(lo: 120572, hi: 120596, stride: 1),
        UnicodeRange(lo: 120598, hi: 120628, stride: 1), UnicodeRange(lo: 120630, hi: 120654, stride: 1), UnicodeRange(lo: 120656, hi: 120686, stride: 1), UnicodeRange(lo: 120688, hi: 120712, stride: 1), UnicodeRange(lo: 120714, hi: 120744, stride: 1), UnicodeRange(lo: 120746, hi: 120770, stride: 1),
        UnicodeRange(lo: 120772, hi: 120779, stride: 1), UnicodeRange(lo: 122624, hi: 122633, stride: 1), UnicodeRange(lo: 122635, hi: 122654, stride: 1), UnicodeRange(lo: 122661, hi: 122666, stride: 1), UnicodeRange(lo: 125184, hi: 125251, stride: 1),
    ]
    return UnicodeRangeTable(name: "LC", latin_offset: 5, r16: r16, r32: r32)
}

function unicode_tables_lao() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 3713, hi: 3714, stride: 1), UnicodeRange(lo: 3716, hi: 3718, stride: 2), UnicodeRange(lo: 3719, hi: 3722, stride: 1), UnicodeRange(lo: 3724, hi: 3747, stride: 1), UnicodeRange(lo: 3749, hi: 3751, stride: 2), UnicodeRange(lo: 3752, hi: 3773, stride: 1),
        UnicodeRange(lo: 3776, hi: 3780, stride: 1), UnicodeRange(lo: 3782, hi: 3784, stride: 2), UnicodeRange(lo: 3785, hi: 3790, stride: 1), UnicodeRange(lo: 3792, hi: 3801, stride: 1), UnicodeRange(lo: 3804, hi: 3807, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Lao", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_latin() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 65, hi: 90, stride: 1), UnicodeRange(lo: 97, hi: 122, stride: 1), UnicodeRange(lo: 170, hi: 186, stride: 16), UnicodeRange(lo: 192, hi: 214, stride: 1), UnicodeRange(lo: 216, hi: 246, stride: 1), UnicodeRange(lo: 248, hi: 696, stride: 1),
        UnicodeRange(lo: 736, hi: 740, stride: 1), UnicodeRange(lo: 7424, hi: 7461, stride: 1), UnicodeRange(lo: 7468, hi: 7516, stride: 1), UnicodeRange(lo: 7522, hi: 7525, stride: 1), UnicodeRange(lo: 7531, hi: 7543, stride: 1), UnicodeRange(lo: 7545, hi: 7614, stride: 1),
        UnicodeRange(lo: 7680, hi: 7935, stride: 1), UnicodeRange(lo: 8305, hi: 8319, stride: 14), UnicodeRange(lo: 8336, hi: 8348, stride: 1), UnicodeRange(lo: 8490, hi: 8491, stride: 1), UnicodeRange(lo: 8498, hi: 8526, stride: 28), UnicodeRange(lo: 8544, hi: 8584, stride: 1),
        UnicodeRange(lo: 11360, hi: 11391, stride: 1), UnicodeRange(lo: 42786, hi: 42887, stride: 1), UnicodeRange(lo: 42891, hi: 42972, stride: 1), UnicodeRange(lo: 42993, hi: 43007, stride: 1), UnicodeRange(lo: 43824, hi: 43866, stride: 1), UnicodeRange(lo: 43868, hi: 43876, stride: 1),
        UnicodeRange(lo: 43878, hi: 43881, stride: 1), UnicodeRange(lo: 64256, hi: 64262, stride: 1), UnicodeRange(lo: 65313, hi: 65338, stride: 1), UnicodeRange(lo: 65345, hi: 65370, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 67456, hi: 67461, stride: 1), UnicodeRange(lo: 67463, hi: 67504, stride: 1), UnicodeRange(lo: 67506, hi: 67514, stride: 1), UnicodeRange(lo: 122624, hi: 122654, stride: 1), UnicodeRange(lo: 122661, hi: 122666, stride: 1),
    ]
    return UnicodeRangeTable(name: "Latin", latin_offset: 5, r16: r16, r32: r32)
}

function unicode_tables_lepcha() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 7168, hi: 7223, stride: 1), UnicodeRange(lo: 7227, hi: 7241, stride: 1), UnicodeRange(lo: 7245, hi: 7247, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Lepcha", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_limbu() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 6400, hi: 6430, stride: 1), UnicodeRange(lo: 6432, hi: 6443, stride: 1), UnicodeRange(lo: 6448, hi: 6459, stride: 1), UnicodeRange(lo: 6464, hi: 6468, stride: 4), UnicodeRange(lo: 6469, hi: 6479, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Limbu", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_linear_a() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 67072, hi: 67382, stride: 1), UnicodeRange(lo: 67392, hi: 67413, stride: 1), UnicodeRange(lo: 67424, hi: 67431, stride: 1),
    ]
    return UnicodeRangeTable(name: "Linear_A", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_linear_b() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 65536, hi: 65547, stride: 1), UnicodeRange(lo: 65549, hi: 65574, stride: 1), UnicodeRange(lo: 65576, hi: 65594, stride: 1), UnicodeRange(lo: 65596, hi: 65597, stride: 1), UnicodeRange(lo: 65599, hi: 65613, stride: 1), UnicodeRange(lo: 65616, hi: 65629, stride: 1),
        UnicodeRange(lo: 65664, hi: 65786, stride: 1),
    ]
    return UnicodeRangeTable(name: "Linear_B", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_lisu() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 42192, hi: 42239, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 73648, hi: 73648, stride: 1),
    ]
    return UnicodeRangeTable(name: "Lisu", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_ll() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 97, hi: 122, stride: 1), UnicodeRange(lo: 181, hi: 223, stride: 42), UnicodeRange(lo: 224, hi: 246, stride: 1), UnicodeRange(lo: 248, hi: 255, stride: 1), UnicodeRange(lo: 257, hi: 311, stride: 2), UnicodeRange(lo: 312, hi: 328, stride: 2),
        UnicodeRange(lo: 329, hi: 375, stride: 2), UnicodeRange(lo: 378, hi: 382, stride: 2), UnicodeRange(lo: 383, hi: 384, stride: 1), UnicodeRange(lo: 387, hi: 389, stride: 2), UnicodeRange(lo: 392, hi: 396, stride: 4), UnicodeRange(lo: 397, hi: 402, stride: 5),
        UnicodeRange(lo: 405, hi: 409, stride: 4), UnicodeRange(lo: 410, hi: 411, stride: 1), UnicodeRange(lo: 414, hi: 417, stride: 3), UnicodeRange(lo: 419, hi: 421, stride: 2), UnicodeRange(lo: 424, hi: 426, stride: 2), UnicodeRange(lo: 427, hi: 429, stride: 2),
        UnicodeRange(lo: 432, hi: 436, stride: 4), UnicodeRange(lo: 438, hi: 441, stride: 3), UnicodeRange(lo: 442, hi: 445, stride: 3), UnicodeRange(lo: 446, hi: 447, stride: 1), UnicodeRange(lo: 454, hi: 460, stride: 3), UnicodeRange(lo: 462, hi: 476, stride: 2),
        UnicodeRange(lo: 477, hi: 495, stride: 2), UnicodeRange(lo: 496, hi: 499, stride: 3), UnicodeRange(lo: 501, hi: 505, stride: 4), UnicodeRange(lo: 507, hi: 563, stride: 2), UnicodeRange(lo: 564, hi: 569, stride: 1), UnicodeRange(lo: 572, hi: 575, stride: 3),
        UnicodeRange(lo: 576, hi: 578, stride: 2), UnicodeRange(lo: 583, hi: 591, stride: 2), UnicodeRange(lo: 592, hi: 659, stride: 1), UnicodeRange(lo: 662, hi: 687, stride: 1), UnicodeRange(lo: 881, hi: 883, stride: 2), UnicodeRange(lo: 887, hi: 891, stride: 4),
        UnicodeRange(lo: 892, hi: 893, stride: 1), UnicodeRange(lo: 912, hi: 940, stride: 28), UnicodeRange(lo: 941, hi: 974, stride: 1), UnicodeRange(lo: 976, hi: 977, stride: 1), UnicodeRange(lo: 981, hi: 983, stride: 1), UnicodeRange(lo: 985, hi: 1007, stride: 2),
        UnicodeRange(lo: 1008, hi: 1011, stride: 1), UnicodeRange(lo: 1013, hi: 1019, stride: 3), UnicodeRange(lo: 1020, hi: 1072, stride: 52), UnicodeRange(lo: 1073, hi: 1119, stride: 1), UnicodeRange(lo: 1121, hi: 1153, stride: 2), UnicodeRange(lo: 1163, hi: 1215, stride: 2),
        UnicodeRange(lo: 1218, hi: 1230, stride: 2), UnicodeRange(lo: 1231, hi: 1327, stride: 2), UnicodeRange(lo: 1376, hi: 1416, stride: 1), UnicodeRange(lo: 4304, hi: 4346, stride: 1), UnicodeRange(lo: 4349, hi: 4351, stride: 1), UnicodeRange(lo: 5112, hi: 5117, stride: 1),
        UnicodeRange(lo: 7296, hi: 7304, stride: 1), UnicodeRange(lo: 7306, hi: 7424, stride: 118), UnicodeRange(lo: 7425, hi: 7467, stride: 1), UnicodeRange(lo: 7531, hi: 7543, stride: 1), UnicodeRange(lo: 7545, hi: 7578, stride: 1), UnicodeRange(lo: 7681, hi: 7829, stride: 2),
        UnicodeRange(lo: 7830, hi: 7837, stride: 1), UnicodeRange(lo: 7839, hi: 7935, stride: 2), UnicodeRange(lo: 7936, hi: 7943, stride: 1), UnicodeRange(lo: 7952, hi: 7957, stride: 1), UnicodeRange(lo: 7968, hi: 7975, stride: 1), UnicodeRange(lo: 7984, hi: 7991, stride: 1),
        UnicodeRange(lo: 8000, hi: 8005, stride: 1), UnicodeRange(lo: 8016, hi: 8023, stride: 1), UnicodeRange(lo: 8032, hi: 8039, stride: 1), UnicodeRange(lo: 8048, hi: 8061, stride: 1), UnicodeRange(lo: 8064, hi: 8071, stride: 1), UnicodeRange(lo: 8080, hi: 8087, stride: 1),
        UnicodeRange(lo: 8096, hi: 8103, stride: 1), UnicodeRange(lo: 8112, hi: 8116, stride: 1), UnicodeRange(lo: 8118, hi: 8119, stride: 1), UnicodeRange(lo: 8126, hi: 8130, stride: 4), UnicodeRange(lo: 8131, hi: 8132, stride: 1), UnicodeRange(lo: 8134, hi: 8135, stride: 1),
        UnicodeRange(lo: 8144, hi: 8147, stride: 1), UnicodeRange(lo: 8150, hi: 8151, stride: 1), UnicodeRange(lo: 8160, hi: 8167, stride: 1), UnicodeRange(lo: 8178, hi: 8180, stride: 1), UnicodeRange(lo: 8182, hi: 8183, stride: 1), UnicodeRange(lo: 8458, hi: 8462, stride: 4),
        UnicodeRange(lo: 8463, hi: 8467, stride: 4), UnicodeRange(lo: 8495, hi: 8505, stride: 5), UnicodeRange(lo: 8508, hi: 8509, stride: 1), UnicodeRange(lo: 8518, hi: 8521, stride: 1), UnicodeRange(lo: 8526, hi: 8580, stride: 54), UnicodeRange(lo: 11312, hi: 11359, stride: 1),
        UnicodeRange(lo: 11361, hi: 11365, stride: 4), UnicodeRange(lo: 11366, hi: 11372, stride: 2), UnicodeRange(lo: 11377, hi: 11379, stride: 2), UnicodeRange(lo: 11380, hi: 11382, stride: 2), UnicodeRange(lo: 11383, hi: 11387, stride: 1), UnicodeRange(lo: 11393, hi: 11491, stride: 2),
        UnicodeRange(lo: 11492, hi: 11500, stride: 8), UnicodeRange(lo: 11502, hi: 11507, stride: 5), UnicodeRange(lo: 11520, hi: 11557, stride: 1), UnicodeRange(lo: 11559, hi: 11565, stride: 6), UnicodeRange(lo: 42561, hi: 42605, stride: 2), UnicodeRange(lo: 42625, hi: 42651, stride: 2),
        UnicodeRange(lo: 42787, hi: 42799, stride: 2), UnicodeRange(lo: 42800, hi: 42801, stride: 1), UnicodeRange(lo: 42803, hi: 42865, stride: 2), UnicodeRange(lo: 42866, hi: 42872, stride: 1), UnicodeRange(lo: 42874, hi: 42876, stride: 2), UnicodeRange(lo: 42879, hi: 42887, stride: 2),
        UnicodeRange(lo: 42892, hi: 42894, stride: 2), UnicodeRange(lo: 42897, hi: 42899, stride: 2), UnicodeRange(lo: 42900, hi: 42901, stride: 1), UnicodeRange(lo: 42903, hi: 42921, stride: 2), UnicodeRange(lo: 42927, hi: 42933, stride: 6), UnicodeRange(lo: 42935, hi: 42947, stride: 2),
        UnicodeRange(lo: 42952, hi: 42954, stride: 2), UnicodeRange(lo: 42957, hi: 42971, stride: 2), UnicodeRange(lo: 42998, hi: 43002, stride: 4), UnicodeRange(lo: 43824, hi: 43866, stride: 1), UnicodeRange(lo: 43872, hi: 43880, stride: 1), UnicodeRange(lo: 43888, hi: 43967, stride: 1),
        UnicodeRange(lo: 64256, hi: 64262, stride: 1), UnicodeRange(lo: 64275, hi: 64279, stride: 1), UnicodeRange(lo: 65345, hi: 65370, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66600, hi: 66639, stride: 1), UnicodeRange(lo: 66776, hi: 66811, stride: 1), UnicodeRange(lo: 66967, hi: 66977, stride: 1), UnicodeRange(lo: 66979, hi: 66993, stride: 1), UnicodeRange(lo: 66995, hi: 67001, stride: 1), UnicodeRange(lo: 67003, hi: 67004, stride: 1),
        UnicodeRange(lo: 68800, hi: 68850, stride: 1), UnicodeRange(lo: 68976, hi: 68997, stride: 1), UnicodeRange(lo: 71872, hi: 71903, stride: 1), UnicodeRange(lo: 93792, hi: 93823, stride: 1), UnicodeRange(lo: 93883, hi: 93907, stride: 1), UnicodeRange(lo: 119834, hi: 119859, stride: 1),
        UnicodeRange(lo: 119886, hi: 119892, stride: 1), UnicodeRange(lo: 119894, hi: 119911, stride: 1), UnicodeRange(lo: 119938, hi: 119963, stride: 1), UnicodeRange(lo: 119990, hi: 119993, stride: 1), UnicodeRange(lo: 119995, hi: 119997, stride: 2), UnicodeRange(lo: 119998, hi: 120003, stride: 1),
        UnicodeRange(lo: 120005, hi: 120015, stride: 1), UnicodeRange(lo: 120042, hi: 120067, stride: 1), UnicodeRange(lo: 120094, hi: 120119, stride: 1), UnicodeRange(lo: 120146, hi: 120171, stride: 1), UnicodeRange(lo: 120198, hi: 120223, stride: 1), UnicodeRange(lo: 120250, hi: 120275, stride: 1),
        UnicodeRange(lo: 120302, hi: 120327, stride: 1), UnicodeRange(lo: 120354, hi: 120379, stride: 1), UnicodeRange(lo: 120406, hi: 120431, stride: 1), UnicodeRange(lo: 120458, hi: 120485, stride: 1), UnicodeRange(lo: 120514, hi: 120538, stride: 1), UnicodeRange(lo: 120540, hi: 120545, stride: 1),
        UnicodeRange(lo: 120572, hi: 120596, stride: 1), UnicodeRange(lo: 120598, hi: 120603, stride: 1), UnicodeRange(lo: 120630, hi: 120654, stride: 1), UnicodeRange(lo: 120656, hi: 120661, stride: 1), UnicodeRange(lo: 120688, hi: 120712, stride: 1), UnicodeRange(lo: 120714, hi: 120719, stride: 1),
        UnicodeRange(lo: 120746, hi: 120770, stride: 1), UnicodeRange(lo: 120772, hi: 120777, stride: 1), UnicodeRange(lo: 120779, hi: 122624, stride: 1845), UnicodeRange(lo: 122625, hi: 122633, stride: 1), UnicodeRange(lo: 122635, hi: 122654, stride: 1), UnicodeRange(lo: 122661, hi: 122666, stride: 1),
        UnicodeRange(lo: 125218, hi: 125251, stride: 1),
    ]
    return UnicodeRangeTable(name: "Ll", latin_offset: 4, r16: r16, r32: r32)
}

function unicode_tables_lm() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 688, hi: 705, stride: 1), UnicodeRange(lo: 710, hi: 721, stride: 1), UnicodeRange(lo: 736, hi: 740, stride: 1), UnicodeRange(lo: 748, hi: 750, stride: 2), UnicodeRange(lo: 884, hi: 890, stride: 6), UnicodeRange(lo: 1369, hi: 1600, stride: 231),
        UnicodeRange(lo: 1765, hi: 1766, stride: 1), UnicodeRange(lo: 2036, hi: 2037, stride: 1), UnicodeRange(lo: 2042, hi: 2074, stride: 32), UnicodeRange(lo: 2084, hi: 2088, stride: 4), UnicodeRange(lo: 2249, hi: 2417, stride: 168), UnicodeRange(lo: 3654, hi: 3782, stride: 128),
        UnicodeRange(lo: 4348, hi: 6103, stride: 1755), UnicodeRange(lo: 6211, hi: 6823, stride: 612), UnicodeRange(lo: 7288, hi: 7293, stride: 1), UnicodeRange(lo: 7468, hi: 7530, stride: 1), UnicodeRange(lo: 7544, hi: 7579, stride: 35), UnicodeRange(lo: 7580, hi: 7615, stride: 1),
        UnicodeRange(lo: 8305, hi: 8319, stride: 14), UnicodeRange(lo: 8336, hi: 8348, stride: 1), UnicodeRange(lo: 11388, hi: 11389, stride: 1), UnicodeRange(lo: 11631, hi: 11823, stride: 192), UnicodeRange(lo: 12293, hi: 12337, stride: 44), UnicodeRange(lo: 12338, hi: 12341, stride: 1),
        UnicodeRange(lo: 12347, hi: 12445, stride: 98), UnicodeRange(lo: 12446, hi: 12540, stride: 94), UnicodeRange(lo: 12541, hi: 12542, stride: 1), UnicodeRange(lo: 40981, hi: 42232, stride: 1251), UnicodeRange(lo: 42233, hi: 42237, stride: 1), UnicodeRange(lo: 42508, hi: 42623, stride: 115),
        UnicodeRange(lo: 42652, hi: 42653, stride: 1), UnicodeRange(lo: 42775, hi: 42783, stride: 1), UnicodeRange(lo: 42864, hi: 42888, stride: 24), UnicodeRange(lo: 42993, hi: 42996, stride: 1), UnicodeRange(lo: 43000, hi: 43001, stride: 1), UnicodeRange(lo: 43471, hi: 43494, stride: 23),
        UnicodeRange(lo: 43632, hi: 43741, stride: 109), UnicodeRange(lo: 43763, hi: 43764, stride: 1), UnicodeRange(lo: 43868, hi: 43871, stride: 1), UnicodeRange(lo: 43881, hi: 65392, stride: 21511), UnicodeRange(lo: 65438, hi: 65439, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 67456, hi: 67461, stride: 1), UnicodeRange(lo: 67463, hi: 67504, stride: 1), UnicodeRange(lo: 67506, hi: 67514, stride: 1), UnicodeRange(lo: 68942, hi: 68975, stride: 33), UnicodeRange(lo: 69317, hi: 73177, stride: 3860), UnicodeRange(lo: 92992, hi: 92995, stride: 1),
        UnicodeRange(lo: 93504, hi: 93506, stride: 1), UnicodeRange(lo: 93547, hi: 93548, stride: 1), UnicodeRange(lo: 94099, hi: 94111, stride: 1), UnicodeRange(lo: 94176, hi: 94177, stride: 1), UnicodeRange(lo: 94179, hi: 94194, stride: 15), UnicodeRange(lo: 94195, hi: 110576, stride: 16381),
        UnicodeRange(lo: 110577, hi: 110579, stride: 1), UnicodeRange(lo: 110581, hi: 110587, stride: 1), UnicodeRange(lo: 110589, hi: 110590, stride: 1), UnicodeRange(lo: 122928, hi: 122989, stride: 1), UnicodeRange(lo: 123191, hi: 123197, stride: 1), UnicodeRange(lo: 124139, hi: 124671, stride: 532),
        UnicodeRange(lo: 125259, hi: 125259, stride: 1),
    ]
    return UnicodeRangeTable(name: "Lm", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_lo() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 170, hi: 186, stride: 16), UnicodeRange(lo: 443, hi: 448, stride: 5), UnicodeRange(lo: 449, hi: 451, stride: 1), UnicodeRange(lo: 660, hi: 661, stride: 1), UnicodeRange(lo: 1488, hi: 1514, stride: 1), UnicodeRange(lo: 1519, hi: 1522, stride: 1),
        UnicodeRange(lo: 1568, hi: 1599, stride: 1), UnicodeRange(lo: 1601, hi: 1610, stride: 1), UnicodeRange(lo: 1646, hi: 1647, stride: 1), UnicodeRange(lo: 1649, hi: 1747, stride: 1), UnicodeRange(lo: 1749, hi: 1774, stride: 25), UnicodeRange(lo: 1775, hi: 1786, stride: 11),
        UnicodeRange(lo: 1787, hi: 1788, stride: 1), UnicodeRange(lo: 1791, hi: 1808, stride: 17), UnicodeRange(lo: 1810, hi: 1839, stride: 1), UnicodeRange(lo: 1869, hi: 1957, stride: 1), UnicodeRange(lo: 1969, hi: 1994, stride: 25), UnicodeRange(lo: 1995, hi: 2026, stride: 1),
        UnicodeRange(lo: 2048, hi: 2069, stride: 1), UnicodeRange(lo: 2112, hi: 2136, stride: 1), UnicodeRange(lo: 2144, hi: 2154, stride: 1), UnicodeRange(lo: 2160, hi: 2183, stride: 1), UnicodeRange(lo: 2185, hi: 2191, stride: 1), UnicodeRange(lo: 2208, hi: 2248, stride: 1),
        UnicodeRange(lo: 2308, hi: 2361, stride: 1), UnicodeRange(lo: 2365, hi: 2384, stride: 19), UnicodeRange(lo: 2392, hi: 2401, stride: 1), UnicodeRange(lo: 2418, hi: 2432, stride: 1), UnicodeRange(lo: 2437, hi: 2444, stride: 1), UnicodeRange(lo: 2447, hi: 2448, stride: 1),
        UnicodeRange(lo: 2451, hi: 2472, stride: 1), UnicodeRange(lo: 2474, hi: 2480, stride: 1), UnicodeRange(lo: 2482, hi: 2486, stride: 4), UnicodeRange(lo: 2487, hi: 2489, stride: 1), UnicodeRange(lo: 2493, hi: 2510, stride: 17), UnicodeRange(lo: 2524, hi: 2525, stride: 1),
        UnicodeRange(lo: 2527, hi: 2529, stride: 1), UnicodeRange(lo: 2544, hi: 2545, stride: 1), UnicodeRange(lo: 2556, hi: 2565, stride: 9), UnicodeRange(lo: 2566, hi: 2570, stride: 1), UnicodeRange(lo: 2575, hi: 2576, stride: 1), UnicodeRange(lo: 2579, hi: 2600, stride: 1),
        UnicodeRange(lo: 2602, hi: 2608, stride: 1), UnicodeRange(lo: 2610, hi: 2611, stride: 1), UnicodeRange(lo: 2613, hi: 2614, stride: 1), UnicodeRange(lo: 2616, hi: 2617, stride: 1), UnicodeRange(lo: 2649, hi: 2652, stride: 1), UnicodeRange(lo: 2654, hi: 2674, stride: 20),
        UnicodeRange(lo: 2675, hi: 2676, stride: 1), UnicodeRange(lo: 2693, hi: 2701, stride: 1), UnicodeRange(lo: 2703, hi: 2705, stride: 1), UnicodeRange(lo: 2707, hi: 2728, stride: 1), UnicodeRange(lo: 2730, hi: 2736, stride: 1), UnicodeRange(lo: 2738, hi: 2739, stride: 1),
        UnicodeRange(lo: 2741, hi: 2745, stride: 1), UnicodeRange(lo: 2749, hi: 2768, stride: 19), UnicodeRange(lo: 2784, hi: 2785, stride: 1), UnicodeRange(lo: 2809, hi: 2821, stride: 12), UnicodeRange(lo: 2822, hi: 2828, stride: 1), UnicodeRange(lo: 2831, hi: 2832, stride: 1),
        UnicodeRange(lo: 2835, hi: 2856, stride: 1), UnicodeRange(lo: 2858, hi: 2864, stride: 1), UnicodeRange(lo: 2866, hi: 2867, stride: 1), UnicodeRange(lo: 2869, hi: 2873, stride: 1), UnicodeRange(lo: 2877, hi: 2908, stride: 31), UnicodeRange(lo: 2909, hi: 2911, stride: 2),
        UnicodeRange(lo: 2912, hi: 2913, stride: 1), UnicodeRange(lo: 2929, hi: 2947, stride: 18), UnicodeRange(lo: 2949, hi: 2954, stride: 1), UnicodeRange(lo: 2958, hi: 2960, stride: 1), UnicodeRange(lo: 2962, hi: 2965, stride: 1), UnicodeRange(lo: 2969, hi: 2970, stride: 1),
        UnicodeRange(lo: 2972, hi: 2974, stride: 2), UnicodeRange(lo: 2975, hi: 2979, stride: 4), UnicodeRange(lo: 2980, hi: 2984, stride: 4), UnicodeRange(lo: 2985, hi: 2986, stride: 1), UnicodeRange(lo: 2990, hi: 3001, stride: 1), UnicodeRange(lo: 3024, hi: 3077, stride: 53),
        UnicodeRange(lo: 3078, hi: 3084, stride: 1), UnicodeRange(lo: 3086, hi: 3088, stride: 1), UnicodeRange(lo: 3090, hi: 3112, stride: 1), UnicodeRange(lo: 3114, hi: 3129, stride: 1), UnicodeRange(lo: 3133, hi: 3160, stride: 27), UnicodeRange(lo: 3161, hi: 3162, stride: 1),
        UnicodeRange(lo: 3164, hi: 3165, stride: 1), UnicodeRange(lo: 3168, hi: 3169, stride: 1), UnicodeRange(lo: 3200, hi: 3205, stride: 5), UnicodeRange(lo: 3206, hi: 3212, stride: 1), UnicodeRange(lo: 3214, hi: 3216, stride: 1), UnicodeRange(lo: 3218, hi: 3240, stride: 1),
        UnicodeRange(lo: 3242, hi: 3251, stride: 1), UnicodeRange(lo: 3253, hi: 3257, stride: 1), UnicodeRange(lo: 3261, hi: 3292, stride: 31), UnicodeRange(lo: 3293, hi: 3294, stride: 1), UnicodeRange(lo: 3296, hi: 3297, stride: 1), UnicodeRange(lo: 3313, hi: 3314, stride: 1),
        UnicodeRange(lo: 3332, hi: 3340, stride: 1), UnicodeRange(lo: 3342, hi: 3344, stride: 1), UnicodeRange(lo: 3346, hi: 3386, stride: 1), UnicodeRange(lo: 3389, hi: 3406, stride: 17), UnicodeRange(lo: 3412, hi: 3414, stride: 1), UnicodeRange(lo: 3423, hi: 3425, stride: 1),
        UnicodeRange(lo: 3450, hi: 3455, stride: 1), UnicodeRange(lo: 3461, hi: 3478, stride: 1), UnicodeRange(lo: 3482, hi: 3505, stride: 1), UnicodeRange(lo: 3507, hi: 3515, stride: 1), UnicodeRange(lo: 3517, hi: 3520, stride: 3), UnicodeRange(lo: 3521, hi: 3526, stride: 1),
        UnicodeRange(lo: 3585, hi: 3632, stride: 1), UnicodeRange(lo: 3634, hi: 3635, stride: 1), UnicodeRange(lo: 3648, hi: 3653, stride: 1), UnicodeRange(lo: 3713, hi: 3714, stride: 1), UnicodeRange(lo: 3716, hi: 3718, stride: 2), UnicodeRange(lo: 3719, hi: 3722, stride: 1),
        UnicodeRange(lo: 3724, hi: 3747, stride: 1), UnicodeRange(lo: 3749, hi: 3751, stride: 2), UnicodeRange(lo: 3752, hi: 3760, stride: 1), UnicodeRange(lo: 3762, hi: 3763, stride: 1), UnicodeRange(lo: 3773, hi: 3776, stride: 3), UnicodeRange(lo: 3777, hi: 3780, stride: 1),
        UnicodeRange(lo: 3804, hi: 3807, stride: 1), UnicodeRange(lo: 3840, hi: 3904, stride: 64), UnicodeRange(lo: 3905, hi: 3911, stride: 1), UnicodeRange(lo: 3913, hi: 3948, stride: 1), UnicodeRange(lo: 3976, hi: 3980, stride: 1), UnicodeRange(lo: 4096, hi: 4138, stride: 1),
        UnicodeRange(lo: 4159, hi: 4176, stride: 17), UnicodeRange(lo: 4177, hi: 4181, stride: 1), UnicodeRange(lo: 4186, hi: 4189, stride: 1), UnicodeRange(lo: 4193, hi: 4197, stride: 4), UnicodeRange(lo: 4198, hi: 4206, stride: 8), UnicodeRange(lo: 4207, hi: 4208, stride: 1),
        UnicodeRange(lo: 4213, hi: 4225, stride: 1), UnicodeRange(lo: 4238, hi: 4352, stride: 114), UnicodeRange(lo: 4353, hi: 4680, stride: 1), UnicodeRange(lo: 4682, hi: 4685, stride: 1), UnicodeRange(lo: 4688, hi: 4694, stride: 1), UnicodeRange(lo: 4696, hi: 4698, stride: 2),
        UnicodeRange(lo: 4699, hi: 4701, stride: 1), UnicodeRange(lo: 4704, hi: 4744, stride: 1), UnicodeRange(lo: 4746, hi: 4749, stride: 1), UnicodeRange(lo: 4752, hi: 4784, stride: 1), UnicodeRange(lo: 4786, hi: 4789, stride: 1), UnicodeRange(lo: 4792, hi: 4798, stride: 1),
        UnicodeRange(lo: 4800, hi: 4802, stride: 2), UnicodeRange(lo: 4803, hi: 4805, stride: 1), UnicodeRange(lo: 4808, hi: 4822, stride: 1), UnicodeRange(lo: 4824, hi: 4880, stride: 1), UnicodeRange(lo: 4882, hi: 4885, stride: 1), UnicodeRange(lo: 4888, hi: 4954, stride: 1),
        UnicodeRange(lo: 4992, hi: 5007, stride: 1), UnicodeRange(lo: 5121, hi: 5740, stride: 1), UnicodeRange(lo: 5743, hi: 5759, stride: 1), UnicodeRange(lo: 5761, hi: 5786, stride: 1), UnicodeRange(lo: 5792, hi: 5866, stride: 1), UnicodeRange(lo: 5873, hi: 5880, stride: 1),
        UnicodeRange(lo: 5888, hi: 5905, stride: 1), UnicodeRange(lo: 5919, hi: 5937, stride: 1), UnicodeRange(lo: 5952, hi: 5969, stride: 1), UnicodeRange(lo: 5984, hi: 5996, stride: 1), UnicodeRange(lo: 5998, hi: 6000, stride: 1), UnicodeRange(lo: 6016, hi: 6067, stride: 1),
        UnicodeRange(lo: 6108, hi: 6176, stride: 68), UnicodeRange(lo: 6177, hi: 6210, stride: 1), UnicodeRange(lo: 6212, hi: 6264, stride: 1), UnicodeRange(lo: 6272, hi: 6276, stride: 1), UnicodeRange(lo: 6279, hi: 6312, stride: 1), UnicodeRange(lo: 6314, hi: 6320, stride: 6),
        UnicodeRange(lo: 6321, hi: 6389, stride: 1), UnicodeRange(lo: 6400, hi: 6430, stride: 1), UnicodeRange(lo: 6480, hi: 6509, stride: 1), UnicodeRange(lo: 6512, hi: 6516, stride: 1), UnicodeRange(lo: 6528, hi: 6571, stride: 1), UnicodeRange(lo: 6576, hi: 6601, stride: 1),
        UnicodeRange(lo: 6656, hi: 6678, stride: 1), UnicodeRange(lo: 6688, hi: 6740, stride: 1), UnicodeRange(lo: 6917, hi: 6963, stride: 1), UnicodeRange(lo: 6981, hi: 6988, stride: 1), UnicodeRange(lo: 7043, hi: 7072, stride: 1), UnicodeRange(lo: 7086, hi: 7087, stride: 1),
        UnicodeRange(lo: 7098, hi: 7141, stride: 1), UnicodeRange(lo: 7168, hi: 7203, stride: 1), UnicodeRange(lo: 7245, hi: 7247, stride: 1), UnicodeRange(lo: 7258, hi: 7287, stride: 1), UnicodeRange(lo: 7401, hi: 7404, stride: 1), UnicodeRange(lo: 7406, hi: 7411, stride: 1),
        UnicodeRange(lo: 7413, hi: 7414, stride: 1), UnicodeRange(lo: 7418, hi: 8501, stride: 1083), UnicodeRange(lo: 8502, hi: 8504, stride: 1), UnicodeRange(lo: 11568, hi: 11623, stride: 1), UnicodeRange(lo: 11648, hi: 11670, stride: 1), UnicodeRange(lo: 11680, hi: 11686, stride: 1),
        UnicodeRange(lo: 11688, hi: 11694, stride: 1), UnicodeRange(lo: 11696, hi: 11702, stride: 1), UnicodeRange(lo: 11704, hi: 11710, stride: 1), UnicodeRange(lo: 11712, hi: 11718, stride: 1), UnicodeRange(lo: 11720, hi: 11726, stride: 1), UnicodeRange(lo: 11728, hi: 11734, stride: 1),
        UnicodeRange(lo: 11736, hi: 11742, stride: 1), UnicodeRange(lo: 12294, hi: 12348, stride: 54), UnicodeRange(lo: 12353, hi: 12438, stride: 1), UnicodeRange(lo: 12447, hi: 12449, stride: 2), UnicodeRange(lo: 12450, hi: 12538, stride: 1), UnicodeRange(lo: 12543, hi: 12549, stride: 6),
        UnicodeRange(lo: 12550, hi: 12591, stride: 1), UnicodeRange(lo: 12593, hi: 12686, stride: 1), UnicodeRange(lo: 12704, hi: 12735, stride: 1), UnicodeRange(lo: 12784, hi: 12799, stride: 1), UnicodeRange(lo: 13312, hi: 19903, stride: 1), UnicodeRange(lo: 19968, hi: 40980, stride: 1),
        UnicodeRange(lo: 40982, hi: 42124, stride: 1), UnicodeRange(lo: 42192, hi: 42231, stride: 1), UnicodeRange(lo: 42240, hi: 42507, stride: 1), UnicodeRange(lo: 42512, hi: 42527, stride: 1), UnicodeRange(lo: 42538, hi: 42539, stride: 1), UnicodeRange(lo: 42606, hi: 42656, stride: 50),
        UnicodeRange(lo: 42657, hi: 42725, stride: 1), UnicodeRange(lo: 42895, hi: 42999, stride: 104), UnicodeRange(lo: 43003, hi: 43009, stride: 1), UnicodeRange(lo: 43011, hi: 43013, stride: 1), UnicodeRange(lo: 43015, hi: 43018, stride: 1), UnicodeRange(lo: 43020, hi: 43042, stride: 1),
        UnicodeRange(lo: 43072, hi: 43123, stride: 1), UnicodeRange(lo: 43138, hi: 43187, stride: 1), UnicodeRange(lo: 43250, hi: 43255, stride: 1), UnicodeRange(lo: 43259, hi: 43261, stride: 2), UnicodeRange(lo: 43262, hi: 43274, stride: 12), UnicodeRange(lo: 43275, hi: 43301, stride: 1),
        UnicodeRange(lo: 43312, hi: 43334, stride: 1), UnicodeRange(lo: 43360, hi: 43388, stride: 1), UnicodeRange(lo: 43396, hi: 43442, stride: 1), UnicodeRange(lo: 43488, hi: 43492, stride: 1), UnicodeRange(lo: 43495, hi: 43503, stride: 1), UnicodeRange(lo: 43514, hi: 43518, stride: 1),
        UnicodeRange(lo: 43520, hi: 43560, stride: 1), UnicodeRange(lo: 43584, hi: 43586, stride: 1), UnicodeRange(lo: 43588, hi: 43595, stride: 1), UnicodeRange(lo: 43616, hi: 43631, stride: 1), UnicodeRange(lo: 43633, hi: 43638, stride: 1), UnicodeRange(lo: 43642, hi: 43646, stride: 4),
        UnicodeRange(lo: 43647, hi: 43695, stride: 1), UnicodeRange(lo: 43697, hi: 43701, stride: 4), UnicodeRange(lo: 43702, hi: 43705, stride: 3), UnicodeRange(lo: 43706, hi: 43709, stride: 1), UnicodeRange(lo: 43712, hi: 43714, stride: 2), UnicodeRange(lo: 43739, hi: 43740, stride: 1),
        UnicodeRange(lo: 43744, hi: 43754, stride: 1), UnicodeRange(lo: 43762, hi: 43777, stride: 15), UnicodeRange(lo: 43778, hi: 43782, stride: 1), UnicodeRange(lo: 43785, hi: 43790, stride: 1), UnicodeRange(lo: 43793, hi: 43798, stride: 1), UnicodeRange(lo: 43808, hi: 43814, stride: 1),
        UnicodeRange(lo: 43816, hi: 43822, stride: 1), UnicodeRange(lo: 43968, hi: 44002, stride: 1), UnicodeRange(lo: 44032, hi: 55203, stride: 1), UnicodeRange(lo: 55216, hi: 55238, stride: 1), UnicodeRange(lo: 55243, hi: 55291, stride: 1), UnicodeRange(lo: 63744, hi: 64109, stride: 1),
        UnicodeRange(lo: 64112, hi: 64217, stride: 1), UnicodeRange(lo: 64285, hi: 64287, stride: 2), UnicodeRange(lo: 64288, hi: 64296, stride: 1), UnicodeRange(lo: 64298, hi: 64310, stride: 1), UnicodeRange(lo: 64312, hi: 64316, stride: 1), UnicodeRange(lo: 64318, hi: 64320, stride: 2),
        UnicodeRange(lo: 64321, hi: 64323, stride: 2), UnicodeRange(lo: 64324, hi: 64326, stride: 2), UnicodeRange(lo: 64327, hi: 64433, stride: 1), UnicodeRange(lo: 64467, hi: 64829, stride: 1), UnicodeRange(lo: 64848, hi: 64911, stride: 1), UnicodeRange(lo: 64914, hi: 64967, stride: 1),
        UnicodeRange(lo: 65008, hi: 65019, stride: 1), UnicodeRange(lo: 65136, hi: 65140, stride: 1), UnicodeRange(lo: 65142, hi: 65276, stride: 1), UnicodeRange(lo: 65382, hi: 65391, stride: 1), UnicodeRange(lo: 65393, hi: 65437, stride: 1), UnicodeRange(lo: 65440, hi: 65470, stride: 1),
        UnicodeRange(lo: 65474, hi: 65479, stride: 1), UnicodeRange(lo: 65482, hi: 65487, stride: 1), UnicodeRange(lo: 65490, hi: 65495, stride: 1), UnicodeRange(lo: 65498, hi: 65500, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 65536, hi: 65547, stride: 1), UnicodeRange(lo: 65549, hi: 65574, stride: 1), UnicodeRange(lo: 65576, hi: 65594, stride: 1), UnicodeRange(lo: 65596, hi: 65597, stride: 1), UnicodeRange(lo: 65599, hi: 65613, stride: 1), UnicodeRange(lo: 65616, hi: 65629, stride: 1),
        UnicodeRange(lo: 65664, hi: 65786, stride: 1), UnicodeRange(lo: 66176, hi: 66204, stride: 1), UnicodeRange(lo: 66208, hi: 66256, stride: 1), UnicodeRange(lo: 66304, hi: 66335, stride: 1), UnicodeRange(lo: 66349, hi: 66368, stride: 1), UnicodeRange(lo: 66370, hi: 66377, stride: 1),
        UnicodeRange(lo: 66384, hi: 66421, stride: 1), UnicodeRange(lo: 66432, hi: 66461, stride: 1), UnicodeRange(lo: 66464, hi: 66499, stride: 1), UnicodeRange(lo: 66504, hi: 66511, stride: 1), UnicodeRange(lo: 66640, hi: 66717, stride: 1), UnicodeRange(lo: 66816, hi: 66855, stride: 1),
        UnicodeRange(lo: 66864, hi: 66915, stride: 1), UnicodeRange(lo: 67008, hi: 67059, stride: 1), UnicodeRange(lo: 67072, hi: 67382, stride: 1), UnicodeRange(lo: 67392, hi: 67413, stride: 1), UnicodeRange(lo: 67424, hi: 67431, stride: 1), UnicodeRange(lo: 67584, hi: 67589, stride: 1),
        UnicodeRange(lo: 67592, hi: 67594, stride: 2), UnicodeRange(lo: 67595, hi: 67637, stride: 1), UnicodeRange(lo: 67639, hi: 67640, stride: 1), UnicodeRange(lo: 67644, hi: 67647, stride: 3), UnicodeRange(lo: 67648, hi: 67669, stride: 1), UnicodeRange(lo: 67680, hi: 67702, stride: 1),
        UnicodeRange(lo: 67712, hi: 67742, stride: 1), UnicodeRange(lo: 67808, hi: 67826, stride: 1), UnicodeRange(lo: 67828, hi: 67829, stride: 1), UnicodeRange(lo: 67840, hi: 67861, stride: 1), UnicodeRange(lo: 67872, hi: 67897, stride: 1), UnicodeRange(lo: 67904, hi: 67929, stride: 1),
        UnicodeRange(lo: 67968, hi: 68023, stride: 1), UnicodeRange(lo: 68030, hi: 68031, stride: 1), UnicodeRange(lo: 68096, hi: 68112, stride: 16), UnicodeRange(lo: 68113, hi: 68115, stride: 1), UnicodeRange(lo: 68117, hi: 68119, stride: 1), UnicodeRange(lo: 68121, hi: 68149, stride: 1),
        UnicodeRange(lo: 68192, hi: 68220, stride: 1), UnicodeRange(lo: 68224, hi: 68252, stride: 1), UnicodeRange(lo: 68288, hi: 68295, stride: 1), UnicodeRange(lo: 68297, hi: 68324, stride: 1), UnicodeRange(lo: 68352, hi: 68405, stride: 1), UnicodeRange(lo: 68416, hi: 68437, stride: 1),
        UnicodeRange(lo: 68448, hi: 68466, stride: 1), UnicodeRange(lo: 68480, hi: 68497, stride: 1), UnicodeRange(lo: 68608, hi: 68680, stride: 1), UnicodeRange(lo: 68864, hi: 68899, stride: 1), UnicodeRange(lo: 68938, hi: 68941, stride: 1), UnicodeRange(lo: 68943, hi: 69248, stride: 305),
        UnicodeRange(lo: 69249, hi: 69289, stride: 1), UnicodeRange(lo: 69296, hi: 69297, stride: 1), UnicodeRange(lo: 69314, hi: 69316, stride: 1), UnicodeRange(lo: 69318, hi: 69319, stride: 1), UnicodeRange(lo: 69376, hi: 69404, stride: 1), UnicodeRange(lo: 69415, hi: 69424, stride: 9),
        UnicodeRange(lo: 69425, hi: 69445, stride: 1), UnicodeRange(lo: 69488, hi: 69505, stride: 1), UnicodeRange(lo: 69552, hi: 69572, stride: 1), UnicodeRange(lo: 69600, hi: 69622, stride: 1), UnicodeRange(lo: 69635, hi: 69687, stride: 1), UnicodeRange(lo: 69745, hi: 69746, stride: 1),
        UnicodeRange(lo: 69749, hi: 69763, stride: 14), UnicodeRange(lo: 69764, hi: 69807, stride: 1), UnicodeRange(lo: 69840, hi: 69864, stride: 1), UnicodeRange(lo: 69891, hi: 69926, stride: 1), UnicodeRange(lo: 69956, hi: 69959, stride: 3), UnicodeRange(lo: 69968, hi: 70002, stride: 1),
        UnicodeRange(lo: 70006, hi: 70019, stride: 13), UnicodeRange(lo: 70020, hi: 70066, stride: 1), UnicodeRange(lo: 70081, hi: 70084, stride: 1), UnicodeRange(lo: 70106, hi: 70108, stride: 2), UnicodeRange(lo: 70144, hi: 70161, stride: 1), UnicodeRange(lo: 70163, hi: 70187, stride: 1),
        UnicodeRange(lo: 70207, hi: 70208, stride: 1), UnicodeRange(lo: 70272, hi: 70278, stride: 1), UnicodeRange(lo: 70280, hi: 70282, stride: 2), UnicodeRange(lo: 70283, hi: 70285, stride: 1), UnicodeRange(lo: 70287, hi: 70301, stride: 1), UnicodeRange(lo: 70303, hi: 70312, stride: 1),
        UnicodeRange(lo: 70320, hi: 70366, stride: 1), UnicodeRange(lo: 70405, hi: 70412, stride: 1), UnicodeRange(lo: 70415, hi: 70416, stride: 1), UnicodeRange(lo: 70419, hi: 70440, stride: 1), UnicodeRange(lo: 70442, hi: 70448, stride: 1), UnicodeRange(lo: 70450, hi: 70451, stride: 1),
        UnicodeRange(lo: 70453, hi: 70457, stride: 1), UnicodeRange(lo: 70461, hi: 70480, stride: 19), UnicodeRange(lo: 70493, hi: 70497, stride: 1), UnicodeRange(lo: 70528, hi: 70537, stride: 1), UnicodeRange(lo: 70539, hi: 70542, stride: 3), UnicodeRange(lo: 70544, hi: 70581, stride: 1),
        UnicodeRange(lo: 70583, hi: 70609, stride: 26), UnicodeRange(lo: 70611, hi: 70656, stride: 45), UnicodeRange(lo: 70657, hi: 70708, stride: 1), UnicodeRange(lo: 70727, hi: 70730, stride: 1), UnicodeRange(lo: 70751, hi: 70753, stride: 1), UnicodeRange(lo: 70784, hi: 70831, stride: 1),
        UnicodeRange(lo: 70852, hi: 70853, stride: 1), UnicodeRange(lo: 70855, hi: 71040, stride: 185), UnicodeRange(lo: 71041, hi: 71086, stride: 1), UnicodeRange(lo: 71128, hi: 71131, stride: 1), UnicodeRange(lo: 71168, hi: 71215, stride: 1), UnicodeRange(lo: 71236, hi: 71296, stride: 60),
        UnicodeRange(lo: 71297, hi: 71338, stride: 1), UnicodeRange(lo: 71352, hi: 71424, stride: 72), UnicodeRange(lo: 71425, hi: 71450, stride: 1), UnicodeRange(lo: 71488, hi: 71494, stride: 1), UnicodeRange(lo: 71680, hi: 71723, stride: 1), UnicodeRange(lo: 71935, hi: 71942, stride: 1),
        UnicodeRange(lo: 71945, hi: 71948, stride: 3), UnicodeRange(lo: 71949, hi: 71955, stride: 1), UnicodeRange(lo: 71957, hi: 71958, stride: 1), UnicodeRange(lo: 71960, hi: 71983, stride: 1), UnicodeRange(lo: 71999, hi: 72001, stride: 2), UnicodeRange(lo: 72096, hi: 72103, stride: 1),
        UnicodeRange(lo: 72106, hi: 72144, stride: 1), UnicodeRange(lo: 72161, hi: 72163, stride: 2), UnicodeRange(lo: 72192, hi: 72203, stride: 11), UnicodeRange(lo: 72204, hi: 72242, stride: 1), UnicodeRange(lo: 72250, hi: 72272, stride: 22), UnicodeRange(lo: 72284, hi: 72329, stride: 1),
        UnicodeRange(lo: 72349, hi: 72368, stride: 19), UnicodeRange(lo: 72369, hi: 72440, stride: 1), UnicodeRange(lo: 72640, hi: 72672, stride: 1), UnicodeRange(lo: 72704, hi: 72712, stride: 1), UnicodeRange(lo: 72714, hi: 72750, stride: 1), UnicodeRange(lo: 72768, hi: 72818, stride: 50),
        UnicodeRange(lo: 72819, hi: 72847, stride: 1), UnicodeRange(lo: 72960, hi: 72966, stride: 1), UnicodeRange(lo: 72968, hi: 72969, stride: 1), UnicodeRange(lo: 72971, hi: 73008, stride: 1), UnicodeRange(lo: 73030, hi: 73056, stride: 26), UnicodeRange(lo: 73057, hi: 73061, stride: 1),
        UnicodeRange(lo: 73063, hi: 73064, stride: 1), UnicodeRange(lo: 73066, hi: 73097, stride: 1), UnicodeRange(lo: 73112, hi: 73136, stride: 24), UnicodeRange(lo: 73137, hi: 73176, stride: 1), UnicodeRange(lo: 73178, hi: 73179, stride: 1), UnicodeRange(lo: 73440, hi: 73458, stride: 1),
        UnicodeRange(lo: 73474, hi: 73476, stride: 2), UnicodeRange(lo: 73477, hi: 73488, stride: 1), UnicodeRange(lo: 73490, hi: 73523, stride: 1), UnicodeRange(lo: 73648, hi: 73728, stride: 80), UnicodeRange(lo: 73729, hi: 74649, stride: 1), UnicodeRange(lo: 74880, hi: 75075, stride: 1),
        UnicodeRange(lo: 77712, hi: 77808, stride: 1), UnicodeRange(lo: 77824, hi: 78895, stride: 1), UnicodeRange(lo: 78913, hi: 78918, stride: 1), UnicodeRange(lo: 78944, hi: 82938, stride: 1), UnicodeRange(lo: 82944, hi: 83526, stride: 1), UnicodeRange(lo: 90368, hi: 90397, stride: 1),
        UnicodeRange(lo: 92160, hi: 92728, stride: 1), UnicodeRange(lo: 92736, hi: 92766, stride: 1), UnicodeRange(lo: 92784, hi: 92862, stride: 1), UnicodeRange(lo: 92880, hi: 92909, stride: 1), UnicodeRange(lo: 92928, hi: 92975, stride: 1), UnicodeRange(lo: 93027, hi: 93047, stride: 1),
        UnicodeRange(lo: 93053, hi: 93071, stride: 1), UnicodeRange(lo: 93507, hi: 93546, stride: 1), UnicodeRange(lo: 93952, hi: 94026, stride: 1), UnicodeRange(lo: 94032, hi: 94208, stride: 176), UnicodeRange(lo: 94209, hi: 101589, stride: 1), UnicodeRange(lo: 101631, hi: 101662, stride: 1),
        UnicodeRange(lo: 101760, hi: 101874, stride: 1), UnicodeRange(lo: 110592, hi: 110882, stride: 1), UnicodeRange(lo: 110898, hi: 110928, stride: 30), UnicodeRange(lo: 110929, hi: 110930, stride: 1), UnicodeRange(lo: 110933, hi: 110948, stride: 15), UnicodeRange(lo: 110949, hi: 110951, stride: 1),
        UnicodeRange(lo: 110960, hi: 111355, stride: 1), UnicodeRange(lo: 113664, hi: 113770, stride: 1), UnicodeRange(lo: 113776, hi: 113788, stride: 1), UnicodeRange(lo: 113792, hi: 113800, stride: 1), UnicodeRange(lo: 113808, hi: 113817, stride: 1), UnicodeRange(lo: 122634, hi: 123136, stride: 502),
        UnicodeRange(lo: 123137, hi: 123180, stride: 1), UnicodeRange(lo: 123214, hi: 123536, stride: 322), UnicodeRange(lo: 123537, hi: 123565, stride: 1), UnicodeRange(lo: 123584, hi: 123627, stride: 1), UnicodeRange(lo: 124112, hi: 124138, stride: 1), UnicodeRange(lo: 124368, hi: 124397, stride: 1),
        UnicodeRange(lo: 124400, hi: 124608, stride: 208), UnicodeRange(lo: 124609, hi: 124638, stride: 1), UnicodeRange(lo: 124640, hi: 124642, stride: 1), UnicodeRange(lo: 124644, hi: 124645, stride: 1), UnicodeRange(lo: 124647, hi: 124653, stride: 1), UnicodeRange(lo: 124656, hi: 124660, stride: 1),
        UnicodeRange(lo: 124670, hi: 124896, stride: 226), UnicodeRange(lo: 124897, hi: 124902, stride: 1), UnicodeRange(lo: 124904, hi: 124907, stride: 1), UnicodeRange(lo: 124909, hi: 124910, stride: 1), UnicodeRange(lo: 124912, hi: 124926, stride: 1), UnicodeRange(lo: 124928, hi: 125124, stride: 1),
        UnicodeRange(lo: 126464, hi: 126467, stride: 1), UnicodeRange(lo: 126469, hi: 126495, stride: 1), UnicodeRange(lo: 126497, hi: 126498, stride: 1), UnicodeRange(lo: 126500, hi: 126503, stride: 3), UnicodeRange(lo: 126505, hi: 126514, stride: 1), UnicodeRange(lo: 126516, hi: 126519, stride: 1),
        UnicodeRange(lo: 126521, hi: 126523, stride: 2), UnicodeRange(lo: 126530, hi: 126535, stride: 5), UnicodeRange(lo: 126537, hi: 126541, stride: 2), UnicodeRange(lo: 126542, hi: 126543, stride: 1), UnicodeRange(lo: 126545, hi: 126546, stride: 1), UnicodeRange(lo: 126548, hi: 126551, stride: 3),
        UnicodeRange(lo: 126553, hi: 126561, stride: 2), UnicodeRange(lo: 126562, hi: 126564, stride: 2), UnicodeRange(lo: 126567, hi: 126570, stride: 1), UnicodeRange(lo: 126572, hi: 126578, stride: 1), UnicodeRange(lo: 126580, hi: 126583, stride: 1), UnicodeRange(lo: 126585, hi: 126588, stride: 1),
        UnicodeRange(lo: 126590, hi: 126592, stride: 2), UnicodeRange(lo: 126593, hi: 126601, stride: 1), UnicodeRange(lo: 126603, hi: 126619, stride: 1), UnicodeRange(lo: 126625, hi: 126627, stride: 1), UnicodeRange(lo: 126629, hi: 126633, stride: 1), UnicodeRange(lo: 126635, hi: 126651, stride: 1),
        UnicodeRange(lo: 131072, hi: 173791, stride: 1), UnicodeRange(lo: 173824, hi: 178205, stride: 1), UnicodeRange(lo: 178208, hi: 183981, stride: 1), UnicodeRange(lo: 183984, hi: 191456, stride: 1), UnicodeRange(lo: 191472, hi: 192093, stride: 1), UnicodeRange(lo: 194560, hi: 195101, stride: 1),
        UnicodeRange(lo: 196608, hi: 201546, stride: 1), UnicodeRange(lo: 201552, hi: 210041, stride: 1),
    ]
    return UnicodeRangeTable(name: "Lo", latin_offset: 1, r16: r16, r32: r32)
}

function unicode_tables_logical_order_exception() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 3648, hi: 3652, stride: 1), UnicodeRange(lo: 3776, hi: 3780, stride: 1), UnicodeRange(lo: 6581, hi: 6583, stride: 1), UnicodeRange(lo: 6586, hi: 43701, stride: 37115), UnicodeRange(lo: 43702, hi: 43705, stride: 3), UnicodeRange(lo: 43707, hi: 43708, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Logical_Order_Exception", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_lt() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 453, hi: 459, stride: 3), UnicodeRange(lo: 498, hi: 8072, stride: 7574), UnicodeRange(lo: 8073, hi: 8079, stride: 1), UnicodeRange(lo: 8088, hi: 8095, stride: 1), UnicodeRange(lo: 8104, hi: 8111, stride: 1), UnicodeRange(lo: 8124, hi: 8140, stride: 16),
        UnicodeRange(lo: 8188, hi: 8188, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Lt", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_lu() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 65, hi: 90, stride: 1), UnicodeRange(lo: 192, hi: 214, stride: 1), UnicodeRange(lo: 216, hi: 222, stride: 1), UnicodeRange(lo: 256, hi: 310, stride: 2), UnicodeRange(lo: 313, hi: 327, stride: 2), UnicodeRange(lo: 330, hi: 376, stride: 2),
        UnicodeRange(lo: 377, hi: 381, stride: 2), UnicodeRange(lo: 385, hi: 386, stride: 1), UnicodeRange(lo: 388, hi: 390, stride: 2), UnicodeRange(lo: 391, hi: 393, stride: 2), UnicodeRange(lo: 394, hi: 395, stride: 1), UnicodeRange(lo: 398, hi: 401, stride: 1),
        UnicodeRange(lo: 403, hi: 404, stride: 1), UnicodeRange(lo: 406, hi: 408, stride: 1), UnicodeRange(lo: 412, hi: 413, stride: 1), UnicodeRange(lo: 415, hi: 416, stride: 1), UnicodeRange(lo: 418, hi: 422, stride: 2), UnicodeRange(lo: 423, hi: 425, stride: 2),
        UnicodeRange(lo: 428, hi: 430, stride: 2), UnicodeRange(lo: 431, hi: 433, stride: 2), UnicodeRange(lo: 434, hi: 435, stride: 1), UnicodeRange(lo: 437, hi: 439, stride: 2), UnicodeRange(lo: 440, hi: 444, stride: 4), UnicodeRange(lo: 452, hi: 461, stride: 3),
        UnicodeRange(lo: 463, hi: 475, stride: 2), UnicodeRange(lo: 478, hi: 494, stride: 2), UnicodeRange(lo: 497, hi: 500, stride: 3), UnicodeRange(lo: 502, hi: 504, stride: 1), UnicodeRange(lo: 506, hi: 562, stride: 2), UnicodeRange(lo: 570, hi: 571, stride: 1),
        UnicodeRange(lo: 573, hi: 574, stride: 1), UnicodeRange(lo: 577, hi: 579, stride: 2), UnicodeRange(lo: 580, hi: 582, stride: 1), UnicodeRange(lo: 584, hi: 590, stride: 2), UnicodeRange(lo: 880, hi: 882, stride: 2), UnicodeRange(lo: 886, hi: 895, stride: 9),
        UnicodeRange(lo: 902, hi: 904, stride: 2), UnicodeRange(lo: 905, hi: 906, stride: 1), UnicodeRange(lo: 908, hi: 910, stride: 2), UnicodeRange(lo: 911, hi: 913, stride: 2), UnicodeRange(lo: 914, hi: 929, stride: 1), UnicodeRange(lo: 931, hi: 939, stride: 1),
        UnicodeRange(lo: 975, hi: 978, stride: 3), UnicodeRange(lo: 979, hi: 980, stride: 1), UnicodeRange(lo: 984, hi: 1006, stride: 2), UnicodeRange(lo: 1012, hi: 1015, stride: 3), UnicodeRange(lo: 1017, hi: 1018, stride: 1), UnicodeRange(lo: 1021, hi: 1071, stride: 1),
        UnicodeRange(lo: 1120, hi: 1152, stride: 2), UnicodeRange(lo: 1162, hi: 1216, stride: 2), UnicodeRange(lo: 1217, hi: 1229, stride: 2), UnicodeRange(lo: 1232, hi: 1326, stride: 2), UnicodeRange(lo: 1329, hi: 1366, stride: 1), UnicodeRange(lo: 4256, hi: 4293, stride: 1),
        UnicodeRange(lo: 4295, hi: 4301, stride: 6), UnicodeRange(lo: 5024, hi: 5109, stride: 1), UnicodeRange(lo: 7305, hi: 7312, stride: 7), UnicodeRange(lo: 7313, hi: 7354, stride: 1), UnicodeRange(lo: 7357, hi: 7359, stride: 1), UnicodeRange(lo: 7680, hi: 7828, stride: 2),
        UnicodeRange(lo: 7838, hi: 7934, stride: 2), UnicodeRange(lo: 7944, hi: 7951, stride: 1), UnicodeRange(lo: 7960, hi: 7965, stride: 1), UnicodeRange(lo: 7976, hi: 7983, stride: 1), UnicodeRange(lo: 7992, hi: 7999, stride: 1), UnicodeRange(lo: 8008, hi: 8013, stride: 1),
        UnicodeRange(lo: 8025, hi: 8031, stride: 2), UnicodeRange(lo: 8040, hi: 8047, stride: 1), UnicodeRange(lo: 8120, hi: 8123, stride: 1), UnicodeRange(lo: 8136, hi: 8139, stride: 1), UnicodeRange(lo: 8152, hi: 8155, stride: 1), UnicodeRange(lo: 8168, hi: 8172, stride: 1),
        UnicodeRange(lo: 8184, hi: 8187, stride: 1), UnicodeRange(lo: 8450, hi: 8455, stride: 5), UnicodeRange(lo: 8459, hi: 8461, stride: 1), UnicodeRange(lo: 8464, hi: 8466, stride: 1), UnicodeRange(lo: 8469, hi: 8473, stride: 4), UnicodeRange(lo: 8474, hi: 8477, stride: 1),
        UnicodeRange(lo: 8484, hi: 8490, stride: 2), UnicodeRange(lo: 8491, hi: 8493, stride: 1), UnicodeRange(lo: 8496, hi: 8499, stride: 1), UnicodeRange(lo: 8510, hi: 8511, stride: 1), UnicodeRange(lo: 8517, hi: 8579, stride: 62), UnicodeRange(lo: 11264, hi: 11311, stride: 1),
        UnicodeRange(lo: 11360, hi: 11362, stride: 2), UnicodeRange(lo: 11363, hi: 11364, stride: 1), UnicodeRange(lo: 11367, hi: 11373, stride: 2), UnicodeRange(lo: 11374, hi: 11376, stride: 1), UnicodeRange(lo: 11378, hi: 11381, stride: 3), UnicodeRange(lo: 11390, hi: 11392, stride: 1),
        UnicodeRange(lo: 11394, hi: 11490, stride: 2), UnicodeRange(lo: 11499, hi: 11501, stride: 2), UnicodeRange(lo: 11506, hi: 42560, stride: 31054), UnicodeRange(lo: 42562, hi: 42604, stride: 2), UnicodeRange(lo: 42624, hi: 42650, stride: 2), UnicodeRange(lo: 42786, hi: 42798, stride: 2),
        UnicodeRange(lo: 42802, hi: 42862, stride: 2), UnicodeRange(lo: 42873, hi: 42877, stride: 2), UnicodeRange(lo: 42878, hi: 42886, stride: 2), UnicodeRange(lo: 42891, hi: 42893, stride: 2), UnicodeRange(lo: 42896, hi: 42898, stride: 2), UnicodeRange(lo: 42902, hi: 42922, stride: 2),
        UnicodeRange(lo: 42923, hi: 42926, stride: 1), UnicodeRange(lo: 42928, hi: 42932, stride: 1), UnicodeRange(lo: 42934, hi: 42948, stride: 2), UnicodeRange(lo: 42949, hi: 42951, stride: 1), UnicodeRange(lo: 42953, hi: 42955, stride: 2), UnicodeRange(lo: 42956, hi: 42972, stride: 2),
        UnicodeRange(lo: 42997, hi: 65313, stride: 22316), UnicodeRange(lo: 65314, hi: 65338, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66560, hi: 66599, stride: 1), UnicodeRange(lo: 66736, hi: 66771, stride: 1), UnicodeRange(lo: 66928, hi: 66938, stride: 1), UnicodeRange(lo: 66940, hi: 66954, stride: 1), UnicodeRange(lo: 66956, hi: 66962, stride: 1), UnicodeRange(lo: 66964, hi: 66965, stride: 1),
        UnicodeRange(lo: 68736, hi: 68786, stride: 1), UnicodeRange(lo: 68944, hi: 68965, stride: 1), UnicodeRange(lo: 71840, hi: 71871, stride: 1), UnicodeRange(lo: 93760, hi: 93791, stride: 1), UnicodeRange(lo: 93856, hi: 93880, stride: 1), UnicodeRange(lo: 119808, hi: 119833, stride: 1),
        UnicodeRange(lo: 119860, hi: 119885, stride: 1), UnicodeRange(lo: 119912, hi: 119937, stride: 1), UnicodeRange(lo: 119964, hi: 119966, stride: 2), UnicodeRange(lo: 119967, hi: 119973, stride: 3), UnicodeRange(lo: 119974, hi: 119977, stride: 3), UnicodeRange(lo: 119978, hi: 119980, stride: 1),
        UnicodeRange(lo: 119982, hi: 119989, stride: 1), UnicodeRange(lo: 120016, hi: 120041, stride: 1), UnicodeRange(lo: 120068, hi: 120069, stride: 1), UnicodeRange(lo: 120071, hi: 120074, stride: 1), UnicodeRange(lo: 120077, hi: 120084, stride: 1), UnicodeRange(lo: 120086, hi: 120092, stride: 1),
        UnicodeRange(lo: 120120, hi: 120121, stride: 1), UnicodeRange(lo: 120123, hi: 120126, stride: 1), UnicodeRange(lo: 120128, hi: 120132, stride: 1), UnicodeRange(lo: 120134, hi: 120138, stride: 4), UnicodeRange(lo: 120139, hi: 120144, stride: 1), UnicodeRange(lo: 120172, hi: 120197, stride: 1),
        UnicodeRange(lo: 120224, hi: 120249, stride: 1), UnicodeRange(lo: 120276, hi: 120301, stride: 1), UnicodeRange(lo: 120328, hi: 120353, stride: 1), UnicodeRange(lo: 120380, hi: 120405, stride: 1), UnicodeRange(lo: 120432, hi: 120457, stride: 1), UnicodeRange(lo: 120488, hi: 120512, stride: 1),
        UnicodeRange(lo: 120546, hi: 120570, stride: 1), UnicodeRange(lo: 120604, hi: 120628, stride: 1), UnicodeRange(lo: 120662, hi: 120686, stride: 1), UnicodeRange(lo: 120720, hi: 120744, stride: 1), UnicodeRange(lo: 120778, hi: 125184, stride: 4406), UnicodeRange(lo: 125185, hi: 125217, stride: 1),
    ]
    return UnicodeRangeTable(name: "Lu", latin_offset: 3, r16: r16, r32: r32)
}

function unicode_tables_lycian() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66176, hi: 66204, stride: 1),
    ]
    return UnicodeRangeTable(name: "Lycian", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_lydian() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 67872, hi: 67897, stride: 1), UnicodeRange(lo: 67903, hi: 67903, stride: 1),
    ]
    return UnicodeRangeTable(name: "Lydian", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_m() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 768, hi: 879, stride: 1), UnicodeRange(lo: 1155, hi: 1161, stride: 1), UnicodeRange(lo: 1425, hi: 1469, stride: 1), UnicodeRange(lo: 1471, hi: 1473, stride: 2), UnicodeRange(lo: 1474, hi: 1476, stride: 2), UnicodeRange(lo: 1477, hi: 1479, stride: 2),
        UnicodeRange(lo: 1552, hi: 1562, stride: 1), UnicodeRange(lo: 1611, hi: 1631, stride: 1), UnicodeRange(lo: 1648, hi: 1750, stride: 102), UnicodeRange(lo: 1751, hi: 1756, stride: 1), UnicodeRange(lo: 1759, hi: 1764, stride: 1), UnicodeRange(lo: 1767, hi: 1768, stride: 1),
        UnicodeRange(lo: 1770, hi: 1773, stride: 1), UnicodeRange(lo: 1809, hi: 1840, stride: 31), UnicodeRange(lo: 1841, hi: 1866, stride: 1), UnicodeRange(lo: 1958, hi: 1968, stride: 1), UnicodeRange(lo: 2027, hi: 2035, stride: 1), UnicodeRange(lo: 2045, hi: 2070, stride: 25),
        UnicodeRange(lo: 2071, hi: 2073, stride: 1), UnicodeRange(lo: 2075, hi: 2083, stride: 1), UnicodeRange(lo: 2085, hi: 2087, stride: 1), UnicodeRange(lo: 2089, hi: 2093, stride: 1), UnicodeRange(lo: 2137, hi: 2139, stride: 1), UnicodeRange(lo: 2199, hi: 2207, stride: 1),
        UnicodeRange(lo: 2250, hi: 2273, stride: 1), UnicodeRange(lo: 2275, hi: 2307, stride: 1), UnicodeRange(lo: 2362, hi: 2364, stride: 1), UnicodeRange(lo: 2366, hi: 2383, stride: 1), UnicodeRange(lo: 2385, hi: 2391, stride: 1), UnicodeRange(lo: 2402, hi: 2403, stride: 1),
        UnicodeRange(lo: 2433, hi: 2435, stride: 1), UnicodeRange(lo: 2492, hi: 2494, stride: 2), UnicodeRange(lo: 2495, hi: 2500, stride: 1), UnicodeRange(lo: 2503, hi: 2504, stride: 1), UnicodeRange(lo: 2507, hi: 2509, stride: 1), UnicodeRange(lo: 2519, hi: 2530, stride: 11),
        UnicodeRange(lo: 2531, hi: 2558, stride: 27), UnicodeRange(lo: 2561, hi: 2563, stride: 1), UnicodeRange(lo: 2620, hi: 2622, stride: 2), UnicodeRange(lo: 2623, hi: 2626, stride: 1), UnicodeRange(lo: 2631, hi: 2632, stride: 1), UnicodeRange(lo: 2635, hi: 2637, stride: 1),
        UnicodeRange(lo: 2641, hi: 2672, stride: 31), UnicodeRange(lo: 2673, hi: 2677, stride: 4), UnicodeRange(lo: 2689, hi: 2691, stride: 1), UnicodeRange(lo: 2748, hi: 2750, stride: 2), UnicodeRange(lo: 2751, hi: 2757, stride: 1), UnicodeRange(lo: 2759, hi: 2761, stride: 1),
        UnicodeRange(lo: 2763, hi: 2765, stride: 1), UnicodeRange(lo: 2786, hi: 2787, stride: 1), UnicodeRange(lo: 2810, hi: 2815, stride: 1), UnicodeRange(lo: 2817, hi: 2819, stride: 1), UnicodeRange(lo: 2876, hi: 2878, stride: 2), UnicodeRange(lo: 2879, hi: 2884, stride: 1),
        UnicodeRange(lo: 2887, hi: 2888, stride: 1), UnicodeRange(lo: 2891, hi: 2893, stride: 1), UnicodeRange(lo: 2901, hi: 2903, stride: 1), UnicodeRange(lo: 2914, hi: 2915, stride: 1), UnicodeRange(lo: 2946, hi: 3006, stride: 60), UnicodeRange(lo: 3007, hi: 3010, stride: 1),
        UnicodeRange(lo: 3014, hi: 3016, stride: 1), UnicodeRange(lo: 3018, hi: 3021, stride: 1), UnicodeRange(lo: 3031, hi: 3072, stride: 41), UnicodeRange(lo: 3073, hi: 3076, stride: 1), UnicodeRange(lo: 3132, hi: 3134, stride: 2), UnicodeRange(lo: 3135, hi: 3140, stride: 1),
        UnicodeRange(lo: 3142, hi: 3144, stride: 1), UnicodeRange(lo: 3146, hi: 3149, stride: 1), UnicodeRange(lo: 3157, hi: 3158, stride: 1), UnicodeRange(lo: 3170, hi: 3171, stride: 1), UnicodeRange(lo: 3201, hi: 3203, stride: 1), UnicodeRange(lo: 3260, hi: 3262, stride: 2),
        UnicodeRange(lo: 3263, hi: 3268, stride: 1), UnicodeRange(lo: 3270, hi: 3272, stride: 1), UnicodeRange(lo: 3274, hi: 3277, stride: 1), UnicodeRange(lo: 3285, hi: 3286, stride: 1), UnicodeRange(lo: 3298, hi: 3299, stride: 1), UnicodeRange(lo: 3315, hi: 3328, stride: 13),
        UnicodeRange(lo: 3329, hi: 3331, stride: 1), UnicodeRange(lo: 3387, hi: 3388, stride: 1), UnicodeRange(lo: 3390, hi: 3396, stride: 1), UnicodeRange(lo: 3398, hi: 3400, stride: 1), UnicodeRange(lo: 3402, hi: 3405, stride: 1), UnicodeRange(lo: 3415, hi: 3426, stride: 11),
        UnicodeRange(lo: 3427, hi: 3457, stride: 30), UnicodeRange(lo: 3458, hi: 3459, stride: 1), UnicodeRange(lo: 3530, hi: 3535, stride: 5), UnicodeRange(lo: 3536, hi: 3540, stride: 1), UnicodeRange(lo: 3542, hi: 3544, stride: 2), UnicodeRange(lo: 3545, hi: 3551, stride: 1),
        UnicodeRange(lo: 3570, hi: 3571, stride: 1), UnicodeRange(lo: 3633, hi: 3636, stride: 3), UnicodeRange(lo: 3637, hi: 3642, stride: 1), UnicodeRange(lo: 3655, hi: 3662, stride: 1), UnicodeRange(lo: 3761, hi: 3764, stride: 3), UnicodeRange(lo: 3765, hi: 3772, stride: 1),
        UnicodeRange(lo: 3784, hi: 3790, stride: 1), UnicodeRange(lo: 3864, hi: 3865, stride: 1), UnicodeRange(lo: 3893, hi: 3897, stride: 2), UnicodeRange(lo: 3902, hi: 3903, stride: 1), UnicodeRange(lo: 3953, hi: 3972, stride: 1), UnicodeRange(lo: 3974, hi: 3975, stride: 1),
        UnicodeRange(lo: 3981, hi: 3991, stride: 1), UnicodeRange(lo: 3993, hi: 4028, stride: 1), UnicodeRange(lo: 4038, hi: 4139, stride: 101), UnicodeRange(lo: 4140, hi: 4158, stride: 1), UnicodeRange(lo: 4182, hi: 4185, stride: 1), UnicodeRange(lo: 4190, hi: 4192, stride: 1),
        UnicodeRange(lo: 4194, hi: 4196, stride: 1), UnicodeRange(lo: 4199, hi: 4205, stride: 1), UnicodeRange(lo: 4209, hi: 4212, stride: 1), UnicodeRange(lo: 4226, hi: 4237, stride: 1), UnicodeRange(lo: 4239, hi: 4250, stride: 11), UnicodeRange(lo: 4251, hi: 4253, stride: 1),
        UnicodeRange(lo: 4957, hi: 4959, stride: 1), UnicodeRange(lo: 5906, hi: 5909, stride: 1), UnicodeRange(lo: 5938, hi: 5940, stride: 1), UnicodeRange(lo: 5970, hi: 5971, stride: 1), UnicodeRange(lo: 6002, hi: 6003, stride: 1), UnicodeRange(lo: 6068, hi: 6099, stride: 1),
        UnicodeRange(lo: 6109, hi: 6155, stride: 46), UnicodeRange(lo: 6156, hi: 6157, stride: 1), UnicodeRange(lo: 6159, hi: 6277, stride: 118), UnicodeRange(lo: 6278, hi: 6313, stride: 35), UnicodeRange(lo: 6432, hi: 6443, stride: 1), UnicodeRange(lo: 6448, hi: 6459, stride: 1),
        UnicodeRange(lo: 6679, hi: 6683, stride: 1), UnicodeRange(lo: 6741, hi: 6750, stride: 1), UnicodeRange(lo: 6752, hi: 6780, stride: 1), UnicodeRange(lo: 6783, hi: 6832, stride: 49), UnicodeRange(lo: 6833, hi: 6877, stride: 1), UnicodeRange(lo: 6880, hi: 6891, stride: 1),
        UnicodeRange(lo: 6912, hi: 6916, stride: 1), UnicodeRange(lo: 6964, hi: 6980, stride: 1), UnicodeRange(lo: 7019, hi: 7027, stride: 1), UnicodeRange(lo: 7040, hi: 7042, stride: 1), UnicodeRange(lo: 7073, hi: 7085, stride: 1), UnicodeRange(lo: 7142, hi: 7155, stride: 1),
        UnicodeRange(lo: 7204, hi: 7223, stride: 1), UnicodeRange(lo: 7376, hi: 7378, stride: 1), UnicodeRange(lo: 7380, hi: 7400, stride: 1), UnicodeRange(lo: 7405, hi: 7412, stride: 7), UnicodeRange(lo: 7415, hi: 7417, stride: 1), UnicodeRange(lo: 7616, hi: 7679, stride: 1),
        UnicodeRange(lo: 8400, hi: 8432, stride: 1), UnicodeRange(lo: 11503, hi: 11505, stride: 1), UnicodeRange(lo: 11647, hi: 11744, stride: 97), UnicodeRange(lo: 11745, hi: 11775, stride: 1), UnicodeRange(lo: 12330, hi: 12335, stride: 1), UnicodeRange(lo: 12441, hi: 12442, stride: 1),
        UnicodeRange(lo: 42607, hi: 42610, stride: 1), UnicodeRange(lo: 42612, hi: 42621, stride: 1), UnicodeRange(lo: 42654, hi: 42655, stride: 1), UnicodeRange(lo: 42736, hi: 42737, stride: 1), UnicodeRange(lo: 43010, hi: 43014, stride: 4), UnicodeRange(lo: 43019, hi: 43043, stride: 24),
        UnicodeRange(lo: 43044, hi: 43047, stride: 1), UnicodeRange(lo: 43052, hi: 43136, stride: 84), UnicodeRange(lo: 43137, hi: 43188, stride: 51), UnicodeRange(lo: 43189, hi: 43205, stride: 1), UnicodeRange(lo: 43232, hi: 43249, stride: 1), UnicodeRange(lo: 43263, hi: 43302, stride: 39),
        UnicodeRange(lo: 43303, hi: 43309, stride: 1), UnicodeRange(lo: 43335, hi: 43347, stride: 1), UnicodeRange(lo: 43392, hi: 43395, stride: 1), UnicodeRange(lo: 43443, hi: 43456, stride: 1), UnicodeRange(lo: 43493, hi: 43561, stride: 68), UnicodeRange(lo: 43562, hi: 43574, stride: 1),
        UnicodeRange(lo: 43587, hi: 43596, stride: 9), UnicodeRange(lo: 43597, hi: 43643, stride: 46), UnicodeRange(lo: 43644, hi: 43645, stride: 1), UnicodeRange(lo: 43696, hi: 43698, stride: 2), UnicodeRange(lo: 43699, hi: 43700, stride: 1), UnicodeRange(lo: 43703, hi: 43704, stride: 1),
        UnicodeRange(lo: 43710, hi: 43711, stride: 1), UnicodeRange(lo: 43713, hi: 43755, stride: 42), UnicodeRange(lo: 43756, hi: 43759, stride: 1), UnicodeRange(lo: 43765, hi: 43766, stride: 1), UnicodeRange(lo: 44003, hi: 44010, stride: 1), UnicodeRange(lo: 44012, hi: 44013, stride: 1),
        UnicodeRange(lo: 64286, hi: 65024, stride: 738), UnicodeRange(lo: 65025, hi: 65039, stride: 1), UnicodeRange(lo: 65056, hi: 65071, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66045, hi: 66272, stride: 227), UnicodeRange(lo: 66422, hi: 66426, stride: 1), UnicodeRange(lo: 68097, hi: 68099, stride: 1), UnicodeRange(lo: 68101, hi: 68102, stride: 1), UnicodeRange(lo: 68108, hi: 68111, stride: 1), UnicodeRange(lo: 68152, hi: 68154, stride: 1),
        UnicodeRange(lo: 68159, hi: 68325, stride: 166), UnicodeRange(lo: 68326, hi: 68900, stride: 574), UnicodeRange(lo: 68901, hi: 68903, stride: 1), UnicodeRange(lo: 68969, hi: 68973, stride: 1), UnicodeRange(lo: 69291, hi: 69292, stride: 1), UnicodeRange(lo: 69370, hi: 69375, stride: 1),
        UnicodeRange(lo: 69446, hi: 69456, stride: 1), UnicodeRange(lo: 69506, hi: 69509, stride: 1), UnicodeRange(lo: 69632, hi: 69634, stride: 1), UnicodeRange(lo: 69688, hi: 69702, stride: 1), UnicodeRange(lo: 69744, hi: 69747, stride: 3), UnicodeRange(lo: 69748, hi: 69759, stride: 11),
        UnicodeRange(lo: 69760, hi: 69762, stride: 1), UnicodeRange(lo: 69808, hi: 69818, stride: 1), UnicodeRange(lo: 69826, hi: 69888, stride: 62), UnicodeRange(lo: 69889, hi: 69890, stride: 1), UnicodeRange(lo: 69927, hi: 69940, stride: 1), UnicodeRange(lo: 69957, hi: 69958, stride: 1),
        UnicodeRange(lo: 70003, hi: 70016, stride: 13), UnicodeRange(lo: 70017, hi: 70018, stride: 1), UnicodeRange(lo: 70067, hi: 70080, stride: 1), UnicodeRange(lo: 70089, hi: 70092, stride: 1), UnicodeRange(lo: 70094, hi: 70095, stride: 1), UnicodeRange(lo: 70188, hi: 70199, stride: 1),
        UnicodeRange(lo: 70206, hi: 70209, stride: 3), UnicodeRange(lo: 70367, hi: 70378, stride: 1), UnicodeRange(lo: 70400, hi: 70403, stride: 1), UnicodeRange(lo: 70459, hi: 70460, stride: 1), UnicodeRange(lo: 70462, hi: 70468, stride: 1), UnicodeRange(lo: 70471, hi: 70472, stride: 1),
        UnicodeRange(lo: 70475, hi: 70477, stride: 1), UnicodeRange(lo: 70487, hi: 70498, stride: 11), UnicodeRange(lo: 70499, hi: 70502, stride: 3), UnicodeRange(lo: 70503, hi: 70508, stride: 1), UnicodeRange(lo: 70512, hi: 70516, stride: 1), UnicodeRange(lo: 70584, hi: 70592, stride: 1),
        UnicodeRange(lo: 70594, hi: 70597, stride: 3), UnicodeRange(lo: 70599, hi: 70602, stride: 1), UnicodeRange(lo: 70604, hi: 70608, stride: 1), UnicodeRange(lo: 70610, hi: 70625, stride: 15), UnicodeRange(lo: 70626, hi: 70709, stride: 83), UnicodeRange(lo: 70710, hi: 70726, stride: 1),
        UnicodeRange(lo: 70750, hi: 70832, stride: 82), UnicodeRange(lo: 70833, hi: 70851, stride: 1), UnicodeRange(lo: 71087, hi: 71093, stride: 1), UnicodeRange(lo: 71096, hi: 71104, stride: 1), UnicodeRange(lo: 71132, hi: 71133, stride: 1), UnicodeRange(lo: 71216, hi: 71232, stride: 1),
        UnicodeRange(lo: 71339, hi: 71351, stride: 1), UnicodeRange(lo: 71453, hi: 71467, stride: 1), UnicodeRange(lo: 71724, hi: 71738, stride: 1), UnicodeRange(lo: 71984, hi: 71989, stride: 1), UnicodeRange(lo: 71991, hi: 71992, stride: 1), UnicodeRange(lo: 71995, hi: 71998, stride: 1),
        UnicodeRange(lo: 72000, hi: 72002, stride: 2), UnicodeRange(lo: 72003, hi: 72145, stride: 142), UnicodeRange(lo: 72146, hi: 72151, stride: 1), UnicodeRange(lo: 72154, hi: 72160, stride: 1), UnicodeRange(lo: 72164, hi: 72193, stride: 29), UnicodeRange(lo: 72194, hi: 72202, stride: 1),
        UnicodeRange(lo: 72243, hi: 72249, stride: 1), UnicodeRange(lo: 72251, hi: 72254, stride: 1), UnicodeRange(lo: 72263, hi: 72273, stride: 10), UnicodeRange(lo: 72274, hi: 72283, stride: 1), UnicodeRange(lo: 72330, hi: 72345, stride: 1), UnicodeRange(lo: 72544, hi: 72551, stride: 1),
        UnicodeRange(lo: 72751, hi: 72758, stride: 1), UnicodeRange(lo: 72760, hi: 72767, stride: 1), UnicodeRange(lo: 72850, hi: 72871, stride: 1), UnicodeRange(lo: 72873, hi: 72886, stride: 1), UnicodeRange(lo: 73009, hi: 73014, stride: 1), UnicodeRange(lo: 73018, hi: 73020, stride: 2),
        UnicodeRange(lo: 73021, hi: 73023, stride: 2), UnicodeRange(lo: 73024, hi: 73029, stride: 1), UnicodeRange(lo: 73031, hi: 73098, stride: 67), UnicodeRange(lo: 73099, hi: 73102, stride: 1), UnicodeRange(lo: 73104, hi: 73105, stride: 1), UnicodeRange(lo: 73107, hi: 73111, stride: 1),
        UnicodeRange(lo: 73459, hi: 73462, stride: 1), UnicodeRange(lo: 73472, hi: 73473, stride: 1), UnicodeRange(lo: 73475, hi: 73524, stride: 49), UnicodeRange(lo: 73525, hi: 73530, stride: 1), UnicodeRange(lo: 73534, hi: 73538, stride: 1), UnicodeRange(lo: 73562, hi: 78912, stride: 5350),
        UnicodeRange(lo: 78919, hi: 78933, stride: 1), UnicodeRange(lo: 90398, hi: 90415, stride: 1), UnicodeRange(lo: 92912, hi: 92916, stride: 1), UnicodeRange(lo: 92976, hi: 92982, stride: 1), UnicodeRange(lo: 94031, hi: 94033, stride: 2), UnicodeRange(lo: 94034, hi: 94087, stride: 1),
        UnicodeRange(lo: 94095, hi: 94098, stride: 1), UnicodeRange(lo: 94180, hi: 94192, stride: 12), UnicodeRange(lo: 94193, hi: 113821, stride: 19628), UnicodeRange(lo: 113822, hi: 118528, stride: 4706), UnicodeRange(lo: 118529, hi: 118573, stride: 1), UnicodeRange(lo: 118576, hi: 118598, stride: 1),
        UnicodeRange(lo: 119141, hi: 119145, stride: 1), UnicodeRange(lo: 119149, hi: 119154, stride: 1), UnicodeRange(lo: 119163, hi: 119170, stride: 1), UnicodeRange(lo: 119173, hi: 119179, stride: 1), UnicodeRange(lo: 119210, hi: 119213, stride: 1), UnicodeRange(lo: 119362, hi: 119364, stride: 1),
        UnicodeRange(lo: 121344, hi: 121398, stride: 1), UnicodeRange(lo: 121403, hi: 121452, stride: 1), UnicodeRange(lo: 121461, hi: 121476, stride: 15), UnicodeRange(lo: 121499, hi: 121503, stride: 1), UnicodeRange(lo: 121505, hi: 121519, stride: 1), UnicodeRange(lo: 122880, hi: 122886, stride: 1),
        UnicodeRange(lo: 122888, hi: 122904, stride: 1), UnicodeRange(lo: 122907, hi: 122913, stride: 1), UnicodeRange(lo: 122915, hi: 122916, stride: 1), UnicodeRange(lo: 122918, hi: 122922, stride: 1), UnicodeRange(lo: 123023, hi: 123184, stride: 161), UnicodeRange(lo: 123185, hi: 123190, stride: 1),
        UnicodeRange(lo: 123566, hi: 123628, stride: 62), UnicodeRange(lo: 123629, hi: 123631, stride: 1), UnicodeRange(lo: 124140, hi: 124143, stride: 1), UnicodeRange(lo: 124398, hi: 124399, stride: 1), UnicodeRange(lo: 124643, hi: 124646, stride: 3), UnicodeRange(lo: 124654, hi: 124655, stride: 1),
        UnicodeRange(lo: 124661, hi: 125136, stride: 475), UnicodeRange(lo: 125137, hi: 125142, stride: 1), UnicodeRange(lo: 125252, hi: 125258, stride: 1), UnicodeRange(lo: 917760, hi: 917999, stride: 1),
    ]
    return UnicodeRangeTable(name: "M", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_mahajani() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 69968, hi: 70006, stride: 1),
    ]
    return UnicodeRangeTable(name: "Mahajani", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_makasar() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 73440, hi: 73464, stride: 1),
    ]
    return UnicodeRangeTable(name: "Makasar", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_malayalam() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 3328, hi: 3340, stride: 1), UnicodeRange(lo: 3342, hi: 3344, stride: 1), UnicodeRange(lo: 3346, hi: 3396, stride: 1), UnicodeRange(lo: 3398, hi: 3400, stride: 1), UnicodeRange(lo: 3402, hi: 3407, stride: 1), UnicodeRange(lo: 3412, hi: 3427, stride: 1),
        UnicodeRange(lo: 3430, hi: 3455, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Malayalam", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_mandaic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 2112, hi: 2139, stride: 1), UnicodeRange(lo: 2142, hi: 2142, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Mandaic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_manichaean() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 68288, hi: 68326, stride: 1), UnicodeRange(lo: 68331, hi: 68342, stride: 1),
    ]
    return UnicodeRangeTable(name: "Manichaean", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_marchen() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 72816, hi: 72847, stride: 1), UnicodeRange(lo: 72850, hi: 72871, stride: 1), UnicodeRange(lo: 72873, hi: 72886, stride: 1),
    ]
    return UnicodeRangeTable(name: "Marchen", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_masaram_gondi() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 72960, hi: 72966, stride: 1), UnicodeRange(lo: 72968, hi: 72969, stride: 1), UnicodeRange(lo: 72971, hi: 73014, stride: 1), UnicodeRange(lo: 73018, hi: 73020, stride: 2), UnicodeRange(lo: 73021, hi: 73023, stride: 2), UnicodeRange(lo: 73024, hi: 73031, stride: 1),
        UnicodeRange(lo: 73040, hi: 73049, stride: 1),
    ]
    return UnicodeRangeTable(name: "Masaram_Gondi", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_mc() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 2307, hi: 2363, stride: 56), UnicodeRange(lo: 2366, hi: 2368, stride: 1), UnicodeRange(lo: 2377, hi: 2380, stride: 1), UnicodeRange(lo: 2382, hi: 2383, stride: 1), UnicodeRange(lo: 2434, hi: 2435, stride: 1), UnicodeRange(lo: 2494, hi: 2496, stride: 1),
        UnicodeRange(lo: 2503, hi: 2504, stride: 1), UnicodeRange(lo: 2507, hi: 2508, stride: 1), UnicodeRange(lo: 2519, hi: 2563, stride: 44), UnicodeRange(lo: 2622, hi: 2624, stride: 1), UnicodeRange(lo: 2691, hi: 2750, stride: 59), UnicodeRange(lo: 2751, hi: 2752, stride: 1),
        UnicodeRange(lo: 2761, hi: 2763, stride: 2), UnicodeRange(lo: 2764, hi: 2818, stride: 54), UnicodeRange(lo: 2819, hi: 2878, stride: 59), UnicodeRange(lo: 2880, hi: 2887, stride: 7), UnicodeRange(lo: 2888, hi: 2891, stride: 3), UnicodeRange(lo: 2892, hi: 2903, stride: 11),
        UnicodeRange(lo: 3006, hi: 3007, stride: 1), UnicodeRange(lo: 3009, hi: 3010, stride: 1), UnicodeRange(lo: 3014, hi: 3016, stride: 1), UnicodeRange(lo: 3018, hi: 3020, stride: 1), UnicodeRange(lo: 3031, hi: 3073, stride: 42), UnicodeRange(lo: 3074, hi: 3075, stride: 1),
        UnicodeRange(lo: 3137, hi: 3140, stride: 1), UnicodeRange(lo: 3202, hi: 3203, stride: 1), UnicodeRange(lo: 3262, hi: 3264, stride: 2), UnicodeRange(lo: 3265, hi: 3268, stride: 1), UnicodeRange(lo: 3271, hi: 3272, stride: 1), UnicodeRange(lo: 3274, hi: 3275, stride: 1),
        UnicodeRange(lo: 3285, hi: 3286, stride: 1), UnicodeRange(lo: 3315, hi: 3330, stride: 15), UnicodeRange(lo: 3331, hi: 3390, stride: 59), UnicodeRange(lo: 3391, hi: 3392, stride: 1), UnicodeRange(lo: 3398, hi: 3400, stride: 1), UnicodeRange(lo: 3402, hi: 3404, stride: 1),
        UnicodeRange(lo: 3415, hi: 3458, stride: 43), UnicodeRange(lo: 3459, hi: 3535, stride: 76), UnicodeRange(lo: 3536, hi: 3537, stride: 1), UnicodeRange(lo: 3544, hi: 3551, stride: 1), UnicodeRange(lo: 3570, hi: 3571, stride: 1), UnicodeRange(lo: 3902, hi: 3903, stride: 1),
        UnicodeRange(lo: 3967, hi: 4139, stride: 172), UnicodeRange(lo: 4140, hi: 4145, stride: 5), UnicodeRange(lo: 4152, hi: 4155, stride: 3), UnicodeRange(lo: 4156, hi: 4182, stride: 26), UnicodeRange(lo: 4183, hi: 4194, stride: 11), UnicodeRange(lo: 4195, hi: 4196, stride: 1),
        UnicodeRange(lo: 4199, hi: 4205, stride: 1), UnicodeRange(lo: 4227, hi: 4228, stride: 1), UnicodeRange(lo: 4231, hi: 4236, stride: 1), UnicodeRange(lo: 4239, hi: 4250, stride: 11), UnicodeRange(lo: 4251, hi: 4252, stride: 1), UnicodeRange(lo: 5909, hi: 5940, stride: 31),
        UnicodeRange(lo: 6070, hi: 6078, stride: 8), UnicodeRange(lo: 6079, hi: 6085, stride: 1), UnicodeRange(lo: 6087, hi: 6088, stride: 1), UnicodeRange(lo: 6435, hi: 6438, stride: 1), UnicodeRange(lo: 6441, hi: 6443, stride: 1), UnicodeRange(lo: 6448, hi: 6449, stride: 1),
        UnicodeRange(lo: 6451, hi: 6456, stride: 1), UnicodeRange(lo: 6681, hi: 6682, stride: 1), UnicodeRange(lo: 6741, hi: 6743, stride: 2), UnicodeRange(lo: 6753, hi: 6755, stride: 2), UnicodeRange(lo: 6756, hi: 6765, stride: 9), UnicodeRange(lo: 6766, hi: 6770, stride: 1),
        UnicodeRange(lo: 6916, hi: 6965, stride: 49), UnicodeRange(lo: 6971, hi: 6973, stride: 2), UnicodeRange(lo: 6974, hi: 6977, stride: 1), UnicodeRange(lo: 6979, hi: 6980, stride: 1), UnicodeRange(lo: 7042, hi: 7073, stride: 31), UnicodeRange(lo: 7078, hi: 7079, stride: 1),
        UnicodeRange(lo: 7082, hi: 7143, stride: 61), UnicodeRange(lo: 7146, hi: 7148, stride: 1), UnicodeRange(lo: 7150, hi: 7154, stride: 4), UnicodeRange(lo: 7155, hi: 7204, stride: 49), UnicodeRange(lo: 7205, hi: 7211, stride: 1), UnicodeRange(lo: 7220, hi: 7221, stride: 1),
        UnicodeRange(lo: 7393, hi: 7415, stride: 22), UnicodeRange(lo: 12334, hi: 12335, stride: 1), UnicodeRange(lo: 43043, hi: 43044, stride: 1), UnicodeRange(lo: 43047, hi: 43136, stride: 89), UnicodeRange(lo: 43137, hi: 43188, stride: 51), UnicodeRange(lo: 43189, hi: 43203, stride: 1),
        UnicodeRange(lo: 43346, hi: 43347, stride: 1), UnicodeRange(lo: 43395, hi: 43444, stride: 49), UnicodeRange(lo: 43445, hi: 43450, stride: 5), UnicodeRange(lo: 43451, hi: 43454, stride: 3), UnicodeRange(lo: 43455, hi: 43456, stride: 1), UnicodeRange(lo: 43567, hi: 43568, stride: 1),
        UnicodeRange(lo: 43571, hi: 43572, stride: 1), UnicodeRange(lo: 43597, hi: 43643, stride: 46), UnicodeRange(lo: 43645, hi: 43755, stride: 110), UnicodeRange(lo: 43758, hi: 43759, stride: 1), UnicodeRange(lo: 43765, hi: 44003, stride: 238), UnicodeRange(lo: 44004, hi: 44006, stride: 2),
        UnicodeRange(lo: 44007, hi: 44009, stride: 2), UnicodeRange(lo: 44010, hi: 44012, stride: 2),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 69632, hi: 69634, stride: 2), UnicodeRange(lo: 69762, hi: 69808, stride: 46), UnicodeRange(lo: 69809, hi: 69810, stride: 1), UnicodeRange(lo: 69815, hi: 69816, stride: 1), UnicodeRange(lo: 69932, hi: 69957, stride: 25), UnicodeRange(lo: 69958, hi: 70018, stride: 60),
        UnicodeRange(lo: 70067, hi: 70069, stride: 1), UnicodeRange(lo: 70079, hi: 70080, stride: 1), UnicodeRange(lo: 70094, hi: 70188, stride: 94), UnicodeRange(lo: 70189, hi: 70190, stride: 1), UnicodeRange(lo: 70194, hi: 70195, stride: 1), UnicodeRange(lo: 70197, hi: 70368, stride: 171),
        UnicodeRange(lo: 70369, hi: 70370, stride: 1), UnicodeRange(lo: 70402, hi: 70403, stride: 1), UnicodeRange(lo: 70462, hi: 70463, stride: 1), UnicodeRange(lo: 70465, hi: 70468, stride: 1), UnicodeRange(lo: 70471, hi: 70472, stride: 1), UnicodeRange(lo: 70475, hi: 70477, stride: 1),
        UnicodeRange(lo: 70487, hi: 70498, stride: 11), UnicodeRange(lo: 70499, hi: 70584, stride: 85), UnicodeRange(lo: 70585, hi: 70586, stride: 1), UnicodeRange(lo: 70594, hi: 70597, stride: 3), UnicodeRange(lo: 70599, hi: 70602, stride: 1), UnicodeRange(lo: 70604, hi: 70605, stride: 1),
        UnicodeRange(lo: 70607, hi: 70709, stride: 102), UnicodeRange(lo: 70710, hi: 70711, stride: 1), UnicodeRange(lo: 70720, hi: 70721, stride: 1), UnicodeRange(lo: 70725, hi: 70832, stride: 107), UnicodeRange(lo: 70833, hi: 70834, stride: 1), UnicodeRange(lo: 70841, hi: 70843, stride: 2),
        UnicodeRange(lo: 70844, hi: 70846, stride: 1), UnicodeRange(lo: 70849, hi: 71087, stride: 238), UnicodeRange(lo: 71088, hi: 71089, stride: 1), UnicodeRange(lo: 71096, hi: 71099, stride: 1), UnicodeRange(lo: 71102, hi: 71216, stride: 114), UnicodeRange(lo: 71217, hi: 71218, stride: 1),
        UnicodeRange(lo: 71227, hi: 71228, stride: 1), UnicodeRange(lo: 71230, hi: 71340, stride: 110), UnicodeRange(lo: 71342, hi: 71343, stride: 1), UnicodeRange(lo: 71350, hi: 71454, stride: 104), UnicodeRange(lo: 71456, hi: 71457, stride: 1), UnicodeRange(lo: 71462, hi: 71724, stride: 262),
        UnicodeRange(lo: 71725, hi: 71726, stride: 1), UnicodeRange(lo: 71736, hi: 71984, stride: 248), UnicodeRange(lo: 71985, hi: 71989, stride: 1), UnicodeRange(lo: 71991, hi: 71992, stride: 1), UnicodeRange(lo: 71997, hi: 72000, stride: 3), UnicodeRange(lo: 72002, hi: 72145, stride: 143),
        UnicodeRange(lo: 72146, hi: 72147, stride: 1), UnicodeRange(lo: 72156, hi: 72159, stride: 1), UnicodeRange(lo: 72164, hi: 72249, stride: 85), UnicodeRange(lo: 72279, hi: 72280, stride: 1), UnicodeRange(lo: 72343, hi: 72545, stride: 202), UnicodeRange(lo: 72549, hi: 72551, stride: 2),
        UnicodeRange(lo: 72751, hi: 72766, stride: 15), UnicodeRange(lo: 72873, hi: 72881, stride: 8), UnicodeRange(lo: 72884, hi: 73098, stride: 214), UnicodeRange(lo: 73099, hi: 73102, stride: 1), UnicodeRange(lo: 73107, hi: 73108, stride: 1), UnicodeRange(lo: 73110, hi: 73461, stride: 351),
        UnicodeRange(lo: 73462, hi: 73475, stride: 13), UnicodeRange(lo: 73524, hi: 73525, stride: 1), UnicodeRange(lo: 73534, hi: 73535, stride: 1), UnicodeRange(lo: 73537, hi: 90410, stride: 16873), UnicodeRange(lo: 90411, hi: 90412, stride: 1), UnicodeRange(lo: 94033, hi: 94087, stride: 1),
        UnicodeRange(lo: 94192, hi: 94193, stride: 1), UnicodeRange(lo: 119141, hi: 119142, stride: 1), UnicodeRange(lo: 119149, hi: 119154, stride: 1),
    ]
    return UnicodeRangeTable(name: "Mc", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_me() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 1160, hi: 1161, stride: 1), UnicodeRange(lo: 6846, hi: 8413, stride: 1567), UnicodeRange(lo: 8414, hi: 8416, stride: 1), UnicodeRange(lo: 8418, hi: 8420, stride: 1), UnicodeRange(lo: 42608, hi: 42610, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Me", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_medefaidrin() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 93760, hi: 93850, stride: 1),
    ]
    return UnicodeRangeTable(name: "Medefaidrin", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_meetei_mayek() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 43744, hi: 43766, stride: 1), UnicodeRange(lo: 43968, hi: 44013, stride: 1), UnicodeRange(lo: 44016, hi: 44025, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Meetei_Mayek", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_mende_kikakui() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 124928, hi: 125124, stride: 1), UnicodeRange(lo: 125127, hi: 125142, stride: 1),
    ]
    return UnicodeRangeTable(name: "Mende_Kikakui", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_meroitic_cursive() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 68000, hi: 68023, stride: 1), UnicodeRange(lo: 68028, hi: 68047, stride: 1), UnicodeRange(lo: 68050, hi: 68095, stride: 1),
    ]
    return UnicodeRangeTable(name: "Meroitic_Cursive", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_meroitic_hieroglyphs() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 67968, hi: 67999, stride: 1),
    ]
    return UnicodeRangeTable(name: "Meroitic_Hieroglyphs", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_miao() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 93952, hi: 94026, stride: 1), UnicodeRange(lo: 94031, hi: 94087, stride: 1), UnicodeRange(lo: 94095, hi: 94111, stride: 1),
    ]
    return UnicodeRangeTable(name: "Miao", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_mn() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 768, hi: 879, stride: 1), UnicodeRange(lo: 1155, hi: 1159, stride: 1), UnicodeRange(lo: 1425, hi: 1469, stride: 1), UnicodeRange(lo: 1471, hi: 1473, stride: 2), UnicodeRange(lo: 1474, hi: 1476, stride: 2), UnicodeRange(lo: 1477, hi: 1479, stride: 2),
        UnicodeRange(lo: 1552, hi: 1562, stride: 1), UnicodeRange(lo: 1611, hi: 1631, stride: 1), UnicodeRange(lo: 1648, hi: 1750, stride: 102), UnicodeRange(lo: 1751, hi: 1756, stride: 1), UnicodeRange(lo: 1759, hi: 1764, stride: 1), UnicodeRange(lo: 1767, hi: 1768, stride: 1),
        UnicodeRange(lo: 1770, hi: 1773, stride: 1), UnicodeRange(lo: 1809, hi: 1840, stride: 31), UnicodeRange(lo: 1841, hi: 1866, stride: 1), UnicodeRange(lo: 1958, hi: 1968, stride: 1), UnicodeRange(lo: 2027, hi: 2035, stride: 1), UnicodeRange(lo: 2045, hi: 2070, stride: 25),
        UnicodeRange(lo: 2071, hi: 2073, stride: 1), UnicodeRange(lo: 2075, hi: 2083, stride: 1), UnicodeRange(lo: 2085, hi: 2087, stride: 1), UnicodeRange(lo: 2089, hi: 2093, stride: 1), UnicodeRange(lo: 2137, hi: 2139, stride: 1), UnicodeRange(lo: 2199, hi: 2207, stride: 1),
        UnicodeRange(lo: 2250, hi: 2273, stride: 1), UnicodeRange(lo: 2275, hi: 2306, stride: 1), UnicodeRange(lo: 2362, hi: 2364, stride: 2), UnicodeRange(lo: 2369, hi: 2376, stride: 1), UnicodeRange(lo: 2381, hi: 2385, stride: 4), UnicodeRange(lo: 2386, hi: 2391, stride: 1),
        UnicodeRange(lo: 2402, hi: 2403, stride: 1), UnicodeRange(lo: 2433, hi: 2492, stride: 59), UnicodeRange(lo: 2497, hi: 2500, stride: 1), UnicodeRange(lo: 2509, hi: 2530, stride: 21), UnicodeRange(lo: 2531, hi: 2558, stride: 27), UnicodeRange(lo: 2561, hi: 2562, stride: 1),
        UnicodeRange(lo: 2620, hi: 2625, stride: 5), UnicodeRange(lo: 2626, hi: 2631, stride: 5), UnicodeRange(lo: 2632, hi: 2635, stride: 3), UnicodeRange(lo: 2636, hi: 2637, stride: 1), UnicodeRange(lo: 2641, hi: 2672, stride: 31), UnicodeRange(lo: 2673, hi: 2677, stride: 4),
        UnicodeRange(lo: 2689, hi: 2690, stride: 1), UnicodeRange(lo: 2748, hi: 2753, stride: 5), UnicodeRange(lo: 2754, hi: 2757, stride: 1), UnicodeRange(lo: 2759, hi: 2760, stride: 1), UnicodeRange(lo: 2765, hi: 2786, stride: 21), UnicodeRange(lo: 2787, hi: 2810, stride: 23),
        UnicodeRange(lo: 2811, hi: 2815, stride: 1), UnicodeRange(lo: 2817, hi: 2876, stride: 59), UnicodeRange(lo: 2879, hi: 2881, stride: 2), UnicodeRange(lo: 2882, hi: 2884, stride: 1), UnicodeRange(lo: 2893, hi: 2901, stride: 8), UnicodeRange(lo: 2902, hi: 2914, stride: 12),
        UnicodeRange(lo: 2915, hi: 2946, stride: 31), UnicodeRange(lo: 3008, hi: 3021, stride: 13), UnicodeRange(lo: 3072, hi: 3076, stride: 4), UnicodeRange(lo: 3132, hi: 3134, stride: 2), UnicodeRange(lo: 3135, hi: 3136, stride: 1), UnicodeRange(lo: 3142, hi: 3144, stride: 1),
        UnicodeRange(lo: 3146, hi: 3149, stride: 1), UnicodeRange(lo: 3157, hi: 3158, stride: 1), UnicodeRange(lo: 3170, hi: 3171, stride: 1), UnicodeRange(lo: 3201, hi: 3260, stride: 59), UnicodeRange(lo: 3263, hi: 3270, stride: 7), UnicodeRange(lo: 3276, hi: 3277, stride: 1),
        UnicodeRange(lo: 3298, hi: 3299, stride: 1), UnicodeRange(lo: 3328, hi: 3329, stride: 1), UnicodeRange(lo: 3387, hi: 3388, stride: 1), UnicodeRange(lo: 3393, hi: 3396, stride: 1), UnicodeRange(lo: 3405, hi: 3426, stride: 21), UnicodeRange(lo: 3427, hi: 3457, stride: 30),
        UnicodeRange(lo: 3530, hi: 3538, stride: 8), UnicodeRange(lo: 3539, hi: 3540, stride: 1), UnicodeRange(lo: 3542, hi: 3633, stride: 91), UnicodeRange(lo: 3636, hi: 3642, stride: 1), UnicodeRange(lo: 3655, hi: 3662, stride: 1), UnicodeRange(lo: 3761, hi: 3764, stride: 3),
        UnicodeRange(lo: 3765, hi: 3772, stride: 1), UnicodeRange(lo: 3784, hi: 3790, stride: 1), UnicodeRange(lo: 3864, hi: 3865, stride: 1), UnicodeRange(lo: 3893, hi: 3897, stride: 2), UnicodeRange(lo: 3953, hi: 3966, stride: 1), UnicodeRange(lo: 3968, hi: 3972, stride: 1),
        UnicodeRange(lo: 3974, hi: 3975, stride: 1), UnicodeRange(lo: 3981, hi: 3991, stride: 1), UnicodeRange(lo: 3993, hi: 4028, stride: 1), UnicodeRange(lo: 4038, hi: 4141, stride: 103), UnicodeRange(lo: 4142, hi: 4144, stride: 1), UnicodeRange(lo: 4146, hi: 4151, stride: 1),
        UnicodeRange(lo: 4153, hi: 4154, stride: 1), UnicodeRange(lo: 4157, hi: 4158, stride: 1), UnicodeRange(lo: 4184, hi: 4185, stride: 1), UnicodeRange(lo: 4190, hi: 4192, stride: 1), UnicodeRange(lo: 4209, hi: 4212, stride: 1), UnicodeRange(lo: 4226, hi: 4229, stride: 3),
        UnicodeRange(lo: 4230, hi: 4237, stride: 7), UnicodeRange(lo: 4253, hi: 4957, stride: 704), UnicodeRange(lo: 4958, hi: 4959, stride: 1), UnicodeRange(lo: 5906, hi: 5908, stride: 1), UnicodeRange(lo: 5938, hi: 5939, stride: 1), UnicodeRange(lo: 5970, hi: 5971, stride: 1),
        UnicodeRange(lo: 6002, hi: 6003, stride: 1), UnicodeRange(lo: 6068, hi: 6069, stride: 1), UnicodeRange(lo: 6071, hi: 6077, stride: 1), UnicodeRange(lo: 6086, hi: 6089, stride: 3), UnicodeRange(lo: 6090, hi: 6099, stride: 1), UnicodeRange(lo: 6109, hi: 6155, stride: 46),
        UnicodeRange(lo: 6156, hi: 6157, stride: 1), UnicodeRange(lo: 6159, hi: 6277, stride: 118), UnicodeRange(lo: 6278, hi: 6313, stride: 35), UnicodeRange(lo: 6432, hi: 6434, stride: 1), UnicodeRange(lo: 6439, hi: 6440, stride: 1), UnicodeRange(lo: 6450, hi: 6457, stride: 7),
        UnicodeRange(lo: 6458, hi: 6459, stride: 1), UnicodeRange(lo: 6679, hi: 6680, stride: 1), UnicodeRange(lo: 6683, hi: 6742, stride: 59), UnicodeRange(lo: 6744, hi: 6750, stride: 1), UnicodeRange(lo: 6752, hi: 6754, stride: 2), UnicodeRange(lo: 6757, hi: 6764, stride: 1),
        UnicodeRange(lo: 6771, hi: 6780, stride: 1), UnicodeRange(lo: 6783, hi: 6832, stride: 49), UnicodeRange(lo: 6833, hi: 6845, stride: 1), UnicodeRange(lo: 6847, hi: 6877, stride: 1), UnicodeRange(lo: 6880, hi: 6891, stride: 1), UnicodeRange(lo: 6912, hi: 6915, stride: 1),
        UnicodeRange(lo: 6964, hi: 6966, stride: 2), UnicodeRange(lo: 6967, hi: 6970, stride: 1), UnicodeRange(lo: 6972, hi: 6978, stride: 6), UnicodeRange(lo: 7019, hi: 7027, stride: 1), UnicodeRange(lo: 7040, hi: 7041, stride: 1), UnicodeRange(lo: 7074, hi: 7077, stride: 1),
        UnicodeRange(lo: 7080, hi: 7081, stride: 1), UnicodeRange(lo: 7083, hi: 7085, stride: 1), UnicodeRange(lo: 7142, hi: 7144, stride: 2), UnicodeRange(lo: 7145, hi: 7149, stride: 4), UnicodeRange(lo: 7151, hi: 7153, stride: 1), UnicodeRange(lo: 7212, hi: 7219, stride: 1),
        UnicodeRange(lo: 7222, hi: 7223, stride: 1), UnicodeRange(lo: 7376, hi: 7378, stride: 1), UnicodeRange(lo: 7380, hi: 7392, stride: 1), UnicodeRange(lo: 7394, hi: 7400, stride: 1), UnicodeRange(lo: 7405, hi: 7412, stride: 7), UnicodeRange(lo: 7416, hi: 7417, stride: 1),
        UnicodeRange(lo: 7616, hi: 7679, stride: 1), UnicodeRange(lo: 8400, hi: 8412, stride: 1), UnicodeRange(lo: 8417, hi: 8421, stride: 4), UnicodeRange(lo: 8422, hi: 8432, stride: 1), UnicodeRange(lo: 11503, hi: 11505, stride: 1), UnicodeRange(lo: 11647, hi: 11744, stride: 97),
        UnicodeRange(lo: 11745, hi: 11775, stride: 1), UnicodeRange(lo: 12330, hi: 12333, stride: 1), UnicodeRange(lo: 12441, hi: 12442, stride: 1), UnicodeRange(lo: 42607, hi: 42612, stride: 5), UnicodeRange(lo: 42613, hi: 42621, stride: 1), UnicodeRange(lo: 42654, hi: 42655, stride: 1),
        UnicodeRange(lo: 42736, hi: 42737, stride: 1), UnicodeRange(lo: 43010, hi: 43014, stride: 4), UnicodeRange(lo: 43019, hi: 43045, stride: 26), UnicodeRange(lo: 43046, hi: 43052, stride: 6), UnicodeRange(lo: 43204, hi: 43205, stride: 1), UnicodeRange(lo: 43232, hi: 43249, stride: 1),
        UnicodeRange(lo: 43263, hi: 43302, stride: 39), UnicodeRange(lo: 43303, hi: 43309, stride: 1), UnicodeRange(lo: 43335, hi: 43345, stride: 1), UnicodeRange(lo: 43392, hi: 43394, stride: 1), UnicodeRange(lo: 43443, hi: 43446, stride: 3), UnicodeRange(lo: 43447, hi: 43449, stride: 1),
        UnicodeRange(lo: 43452, hi: 43453, stride: 1), UnicodeRange(lo: 43493, hi: 43561, stride: 68), UnicodeRange(lo: 43562, hi: 43566, stride: 1), UnicodeRange(lo: 43569, hi: 43570, stride: 1), UnicodeRange(lo: 43573, hi: 43574, stride: 1), UnicodeRange(lo: 43587, hi: 43596, stride: 9),
        UnicodeRange(lo: 43644, hi: 43696, stride: 52), UnicodeRange(lo: 43698, hi: 43700, stride: 1), UnicodeRange(lo: 43703, hi: 43704, stride: 1), UnicodeRange(lo: 43710, hi: 43711, stride: 1), UnicodeRange(lo: 43713, hi: 43756, stride: 43), UnicodeRange(lo: 43757, hi: 43766, stride: 9),
        UnicodeRange(lo: 44005, hi: 44008, stride: 3), UnicodeRange(lo: 44013, hi: 64286, stride: 20273), UnicodeRange(lo: 65024, hi: 65039, stride: 1), UnicodeRange(lo: 65056, hi: 65071, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66045, hi: 66272, stride: 227), UnicodeRange(lo: 66422, hi: 66426, stride: 1), UnicodeRange(lo: 68097, hi: 68099, stride: 1), UnicodeRange(lo: 68101, hi: 68102, stride: 1), UnicodeRange(lo: 68108, hi: 68111, stride: 1), UnicodeRange(lo: 68152, hi: 68154, stride: 1),
        UnicodeRange(lo: 68159, hi: 68325, stride: 166), UnicodeRange(lo: 68326, hi: 68900, stride: 574), UnicodeRange(lo: 68901, hi: 68903, stride: 1), UnicodeRange(lo: 68969, hi: 68973, stride: 1), UnicodeRange(lo: 69291, hi: 69292, stride: 1), UnicodeRange(lo: 69370, hi: 69375, stride: 1),
        UnicodeRange(lo: 69446, hi: 69456, stride: 1), UnicodeRange(lo: 69506, hi: 69509, stride: 1), UnicodeRange(lo: 69633, hi: 69688, stride: 55), UnicodeRange(lo: 69689, hi: 69702, stride: 1), UnicodeRange(lo: 69744, hi: 69747, stride: 3), UnicodeRange(lo: 69748, hi: 69759, stride: 11),
        UnicodeRange(lo: 69760, hi: 69761, stride: 1), UnicodeRange(lo: 69811, hi: 69814, stride: 1), UnicodeRange(lo: 69817, hi: 69818, stride: 1), UnicodeRange(lo: 69826, hi: 69888, stride: 62), UnicodeRange(lo: 69889, hi: 69890, stride: 1), UnicodeRange(lo: 69927, hi: 69931, stride: 1),
        UnicodeRange(lo: 69933, hi: 69940, stride: 1), UnicodeRange(lo: 70003, hi: 70016, stride: 13), UnicodeRange(lo: 70017, hi: 70070, stride: 53), UnicodeRange(lo: 70071, hi: 70078, stride: 1), UnicodeRange(lo: 70089, hi: 70092, stride: 1), UnicodeRange(lo: 70095, hi: 70191, stride: 96),
        UnicodeRange(lo: 70192, hi: 70193, stride: 1), UnicodeRange(lo: 70196, hi: 70198, stride: 2), UnicodeRange(lo: 70199, hi: 70206, stride: 7), UnicodeRange(lo: 70209, hi: 70367, stride: 158), UnicodeRange(lo: 70371, hi: 70378, stride: 1), UnicodeRange(lo: 70400, hi: 70401, stride: 1),
        UnicodeRange(lo: 70459, hi: 70460, stride: 1), UnicodeRange(lo: 70464, hi: 70502, stride: 38), UnicodeRange(lo: 70503, hi: 70508, stride: 1), UnicodeRange(lo: 70512, hi: 70516, stride: 1), UnicodeRange(lo: 70587, hi: 70592, stride: 1), UnicodeRange(lo: 70606, hi: 70610, stride: 2),
        UnicodeRange(lo: 70625, hi: 70626, stride: 1), UnicodeRange(lo: 70712, hi: 70719, stride: 1), UnicodeRange(lo: 70722, hi: 70724, stride: 1), UnicodeRange(lo: 70726, hi: 70750, stride: 24), UnicodeRange(lo: 70835, hi: 70840, stride: 1), UnicodeRange(lo: 70842, hi: 70847, stride: 5),
        UnicodeRange(lo: 70848, hi: 70850, stride: 2), UnicodeRange(lo: 70851, hi: 71090, stride: 239), UnicodeRange(lo: 71091, hi: 71093, stride: 1), UnicodeRange(lo: 71100, hi: 71101, stride: 1), UnicodeRange(lo: 71103, hi: 71104, stride: 1), UnicodeRange(lo: 71132, hi: 71133, stride: 1),
        UnicodeRange(lo: 71219, hi: 71226, stride: 1), UnicodeRange(lo: 71229, hi: 71231, stride: 2), UnicodeRange(lo: 71232, hi: 71339, stride: 107), UnicodeRange(lo: 71341, hi: 71344, stride: 3), UnicodeRange(lo: 71345, hi: 71349, stride: 1), UnicodeRange(lo: 71351, hi: 71453, stride: 102),
        UnicodeRange(lo: 71455, hi: 71458, stride: 3), UnicodeRange(lo: 71459, hi: 71461, stride: 1), UnicodeRange(lo: 71463, hi: 71467, stride: 1), UnicodeRange(lo: 71727, hi: 71735, stride: 1), UnicodeRange(lo: 71737, hi: 71738, stride: 1), UnicodeRange(lo: 71995, hi: 71996, stride: 1),
        UnicodeRange(lo: 71998, hi: 72003, stride: 5), UnicodeRange(lo: 72148, hi: 72151, stride: 1), UnicodeRange(lo: 72154, hi: 72155, stride: 1), UnicodeRange(lo: 72160, hi: 72193, stride: 33), UnicodeRange(lo: 72194, hi: 72202, stride: 1), UnicodeRange(lo: 72243, hi: 72248, stride: 1),
        UnicodeRange(lo: 72251, hi: 72254, stride: 1), UnicodeRange(lo: 72263, hi: 72273, stride: 10), UnicodeRange(lo: 72274, hi: 72278, stride: 1), UnicodeRange(lo: 72281, hi: 72283, stride: 1), UnicodeRange(lo: 72330, hi: 72342, stride: 1), UnicodeRange(lo: 72344, hi: 72345, stride: 1),
        UnicodeRange(lo: 72544, hi: 72546, stride: 2), UnicodeRange(lo: 72547, hi: 72548, stride: 1), UnicodeRange(lo: 72550, hi: 72752, stride: 202), UnicodeRange(lo: 72753, hi: 72758, stride: 1), UnicodeRange(lo: 72760, hi: 72765, stride: 1), UnicodeRange(lo: 72767, hi: 72850, stride: 83),
        UnicodeRange(lo: 72851, hi: 72871, stride: 1), UnicodeRange(lo: 72874, hi: 72880, stride: 1), UnicodeRange(lo: 72882, hi: 72883, stride: 1), UnicodeRange(lo: 72885, hi: 72886, stride: 1), UnicodeRange(lo: 73009, hi: 73014, stride: 1), UnicodeRange(lo: 73018, hi: 73020, stride: 2),
        UnicodeRange(lo: 73021, hi: 73023, stride: 2), UnicodeRange(lo: 73024, hi: 73029, stride: 1), UnicodeRange(lo: 73031, hi: 73104, stride: 73), UnicodeRange(lo: 73105, hi: 73109, stride: 4), UnicodeRange(lo: 73111, hi: 73459, stride: 348), UnicodeRange(lo: 73460, hi: 73472, stride: 12),
        UnicodeRange(lo: 73473, hi: 73526, stride: 53), UnicodeRange(lo: 73527, hi: 73530, stride: 1), UnicodeRange(lo: 73536, hi: 73538, stride: 2), UnicodeRange(lo: 73562, hi: 78912, stride: 5350), UnicodeRange(lo: 78919, hi: 78933, stride: 1), UnicodeRange(lo: 90398, hi: 90409, stride: 1),
        UnicodeRange(lo: 90413, hi: 90415, stride: 1), UnicodeRange(lo: 92912, hi: 92916, stride: 1), UnicodeRange(lo: 92976, hi: 92982, stride: 1), UnicodeRange(lo: 94031, hi: 94095, stride: 64), UnicodeRange(lo: 94096, hi: 94098, stride: 1), UnicodeRange(lo: 94180, hi: 113821, stride: 19641),
        UnicodeRange(lo: 113822, hi: 118528, stride: 4706), UnicodeRange(lo: 118529, hi: 118573, stride: 1), UnicodeRange(lo: 118576, hi: 118598, stride: 1), UnicodeRange(lo: 119143, hi: 119145, stride: 1), UnicodeRange(lo: 119163, hi: 119170, stride: 1), UnicodeRange(lo: 119173, hi: 119179, stride: 1),
        UnicodeRange(lo: 119210, hi: 119213, stride: 1), UnicodeRange(lo: 119362, hi: 119364, stride: 1), UnicodeRange(lo: 121344, hi: 121398, stride: 1), UnicodeRange(lo: 121403, hi: 121452, stride: 1), UnicodeRange(lo: 121461, hi: 121476, stride: 15), UnicodeRange(lo: 121499, hi: 121503, stride: 1),
        UnicodeRange(lo: 121505, hi: 121519, stride: 1), UnicodeRange(lo: 122880, hi: 122886, stride: 1), UnicodeRange(lo: 122888, hi: 122904, stride: 1), UnicodeRange(lo: 122907, hi: 122913, stride: 1), UnicodeRange(lo: 122915, hi: 122916, stride: 1), UnicodeRange(lo: 122918, hi: 122922, stride: 1),
        UnicodeRange(lo: 123023, hi: 123184, stride: 161), UnicodeRange(lo: 123185, hi: 123190, stride: 1), UnicodeRange(lo: 123566, hi: 123628, stride: 62), UnicodeRange(lo: 123629, hi: 123631, stride: 1), UnicodeRange(lo: 124140, hi: 124143, stride: 1), UnicodeRange(lo: 124398, hi: 124399, stride: 1),
        UnicodeRange(lo: 124643, hi: 124646, stride: 3), UnicodeRange(lo: 124654, hi: 124655, stride: 1), UnicodeRange(lo: 124661, hi: 125136, stride: 475), UnicodeRange(lo: 125137, hi: 125142, stride: 1), UnicodeRange(lo: 125252, hi: 125258, stride: 1), UnicodeRange(lo: 917760, hi: 917999, stride: 1),
    ]
    return UnicodeRangeTable(name: "Mn", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_modi() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 71168, hi: 71236, stride: 1), UnicodeRange(lo: 71248, hi: 71257, stride: 1),
    ]
    return UnicodeRangeTable(name: "Modi", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_modifier_combining_mark() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 1620, hi: 1621, stride: 1), UnicodeRange(lo: 1624, hi: 1756, stride: 132), UnicodeRange(lo: 1763, hi: 1767, stride: 4), UnicodeRange(lo: 1768, hi: 2250, stride: 482), UnicodeRange(lo: 2251, hi: 2253, stride: 2), UnicodeRange(lo: 2254, hi: 2255, stride: 1),
        UnicodeRange(lo: 2259, hi: 2291, stride: 32),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Modifier_Combining_Mark", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_mongolian() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 6144, hi: 6145, stride: 1), UnicodeRange(lo: 6148, hi: 6150, stride: 2), UnicodeRange(lo: 6151, hi: 6169, stride: 1), UnicodeRange(lo: 6176, hi: 6264, stride: 1), UnicodeRange(lo: 6272, hi: 6314, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 71264, hi: 71276, stride: 1),
    ]
    return UnicodeRangeTable(name: "Mongolian", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_mro() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 92736, hi: 92766, stride: 1), UnicodeRange(lo: 92768, hi: 92777, stride: 1), UnicodeRange(lo: 92782, hi: 92783, stride: 1),
    ]
    return UnicodeRangeTable(name: "Mro", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_multani() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 70272, hi: 70278, stride: 1), UnicodeRange(lo: 70280, hi: 70282, stride: 2), UnicodeRange(lo: 70283, hi: 70285, stride: 1), UnicodeRange(lo: 70287, hi: 70301, stride: 1), UnicodeRange(lo: 70303, hi: 70313, stride: 1),
    ]
    return UnicodeRangeTable(name: "Multani", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_myanmar() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 4096, hi: 4255, stride: 1), UnicodeRange(lo: 43488, hi: 43518, stride: 1), UnicodeRange(lo: 43616, hi: 43647, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 71376, hi: 71395, stride: 1),
    ]
    return UnicodeRangeTable(name: "Myanmar", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_n() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 48, hi: 57, stride: 1), UnicodeRange(lo: 178, hi: 179, stride: 1), UnicodeRange(lo: 185, hi: 188, stride: 3), UnicodeRange(lo: 189, hi: 190, stride: 1), UnicodeRange(lo: 1632, hi: 1641, stride: 1), UnicodeRange(lo: 1776, hi: 1785, stride: 1),
        UnicodeRange(lo: 1984, hi: 1993, stride: 1), UnicodeRange(lo: 2406, hi: 2415, stride: 1), UnicodeRange(lo: 2534, hi: 2543, stride: 1), UnicodeRange(lo: 2548, hi: 2553, stride: 1), UnicodeRange(lo: 2662, hi: 2671, stride: 1), UnicodeRange(lo: 2790, hi: 2799, stride: 1),
        UnicodeRange(lo: 2918, hi: 2927, stride: 1), UnicodeRange(lo: 2930, hi: 2935, stride: 1), UnicodeRange(lo: 3046, hi: 3058, stride: 1), UnicodeRange(lo: 3174, hi: 3183, stride: 1), UnicodeRange(lo: 3192, hi: 3198, stride: 1), UnicodeRange(lo: 3302, hi: 3311, stride: 1),
        UnicodeRange(lo: 3416, hi: 3422, stride: 1), UnicodeRange(lo: 3430, hi: 3448, stride: 1), UnicodeRange(lo: 3558, hi: 3567, stride: 1), UnicodeRange(lo: 3664, hi: 3673, stride: 1), UnicodeRange(lo: 3792, hi: 3801, stride: 1), UnicodeRange(lo: 3872, hi: 3891, stride: 1),
        UnicodeRange(lo: 4160, hi: 4169, stride: 1), UnicodeRange(lo: 4240, hi: 4249, stride: 1), UnicodeRange(lo: 4969, hi: 4988, stride: 1), UnicodeRange(lo: 5870, hi: 5872, stride: 1), UnicodeRange(lo: 6112, hi: 6121, stride: 1), UnicodeRange(lo: 6128, hi: 6137, stride: 1),
        UnicodeRange(lo: 6160, hi: 6169, stride: 1), UnicodeRange(lo: 6470, hi: 6479, stride: 1), UnicodeRange(lo: 6608, hi: 6618, stride: 1), UnicodeRange(lo: 6784, hi: 6793, stride: 1), UnicodeRange(lo: 6800, hi: 6809, stride: 1), UnicodeRange(lo: 6992, hi: 7001, stride: 1),
        UnicodeRange(lo: 7088, hi: 7097, stride: 1), UnicodeRange(lo: 7232, hi: 7241, stride: 1), UnicodeRange(lo: 7248, hi: 7257, stride: 1), UnicodeRange(lo: 8304, hi: 8308, stride: 4), UnicodeRange(lo: 8309, hi: 8313, stride: 1), UnicodeRange(lo: 8320, hi: 8329, stride: 1),
        UnicodeRange(lo: 8528, hi: 8578, stride: 1), UnicodeRange(lo: 8581, hi: 8585, stride: 1), UnicodeRange(lo: 9312, hi: 9371, stride: 1), UnicodeRange(lo: 9450, hi: 9471, stride: 1), UnicodeRange(lo: 10102, hi: 10131, stride: 1), UnicodeRange(lo: 11517, hi: 12295, stride: 778),
        UnicodeRange(lo: 12321, hi: 12329, stride: 1), UnicodeRange(lo: 12344, hi: 12346, stride: 1), UnicodeRange(lo: 12690, hi: 12693, stride: 1), UnicodeRange(lo: 12832, hi: 12841, stride: 1), UnicodeRange(lo: 12872, hi: 12879, stride: 1), UnicodeRange(lo: 12881, hi: 12895, stride: 1),
        UnicodeRange(lo: 12928, hi: 12937, stride: 1), UnicodeRange(lo: 12977, hi: 12991, stride: 1), UnicodeRange(lo: 42528, hi: 42537, stride: 1), UnicodeRange(lo: 42726, hi: 42735, stride: 1), UnicodeRange(lo: 43056, hi: 43061, stride: 1), UnicodeRange(lo: 43216, hi: 43225, stride: 1),
        UnicodeRange(lo: 43264, hi: 43273, stride: 1), UnicodeRange(lo: 43472, hi: 43481, stride: 1), UnicodeRange(lo: 43504, hi: 43513, stride: 1), UnicodeRange(lo: 43600, hi: 43609, stride: 1), UnicodeRange(lo: 44016, hi: 44025, stride: 1), UnicodeRange(lo: 65296, hi: 65305, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 65799, hi: 65843, stride: 1), UnicodeRange(lo: 65856, hi: 65912, stride: 1), UnicodeRange(lo: 65930, hi: 65931, stride: 1), UnicodeRange(lo: 66273, hi: 66299, stride: 1), UnicodeRange(lo: 66336, hi: 66339, stride: 1), UnicodeRange(lo: 66369, hi: 66378, stride: 9),
        UnicodeRange(lo: 66513, hi: 66517, stride: 1), UnicodeRange(lo: 66720, hi: 66729, stride: 1), UnicodeRange(lo: 67672, hi: 67679, stride: 1), UnicodeRange(lo: 67705, hi: 67711, stride: 1), UnicodeRange(lo: 67751, hi: 67759, stride: 1), UnicodeRange(lo: 67835, hi: 67839, stride: 1),
        UnicodeRange(lo: 67862, hi: 67867, stride: 1), UnicodeRange(lo: 68028, hi: 68029, stride: 1), UnicodeRange(lo: 68032, hi: 68047, stride: 1), UnicodeRange(lo: 68050, hi: 68095, stride: 1), UnicodeRange(lo: 68160, hi: 68168, stride: 1), UnicodeRange(lo: 68221, hi: 68222, stride: 1),
        UnicodeRange(lo: 68253, hi: 68255, stride: 1), UnicodeRange(lo: 68331, hi: 68335, stride: 1), UnicodeRange(lo: 68440, hi: 68447, stride: 1), UnicodeRange(lo: 68472, hi: 68479, stride: 1), UnicodeRange(lo: 68521, hi: 68527, stride: 1), UnicodeRange(lo: 68858, hi: 68863, stride: 1),
        UnicodeRange(lo: 68912, hi: 68921, stride: 1), UnicodeRange(lo: 68928, hi: 68937, stride: 1), UnicodeRange(lo: 69216, hi: 69246, stride: 1), UnicodeRange(lo: 69405, hi: 69414, stride: 1), UnicodeRange(lo: 69457, hi: 69460, stride: 1), UnicodeRange(lo: 69573, hi: 69579, stride: 1),
        UnicodeRange(lo: 69714, hi: 69743, stride: 1), UnicodeRange(lo: 69872, hi: 69881, stride: 1), UnicodeRange(lo: 69942, hi: 69951, stride: 1), UnicodeRange(lo: 70096, hi: 70105, stride: 1), UnicodeRange(lo: 70113, hi: 70132, stride: 1), UnicodeRange(lo: 70384, hi: 70393, stride: 1),
        UnicodeRange(lo: 70736, hi: 70745, stride: 1), UnicodeRange(lo: 70864, hi: 70873, stride: 1), UnicodeRange(lo: 71248, hi: 71257, stride: 1), UnicodeRange(lo: 71360, hi: 71369, stride: 1), UnicodeRange(lo: 71376, hi: 71395, stride: 1), UnicodeRange(lo: 71472, hi: 71483, stride: 1),
        UnicodeRange(lo: 71904, hi: 71922, stride: 1), UnicodeRange(lo: 72016, hi: 72025, stride: 1), UnicodeRange(lo: 72688, hi: 72697, stride: 1), UnicodeRange(lo: 72784, hi: 72812, stride: 1), UnicodeRange(lo: 73040, hi: 73049, stride: 1), UnicodeRange(lo: 73120, hi: 73129, stride: 1),
        UnicodeRange(lo: 73184, hi: 73193, stride: 1), UnicodeRange(lo: 73552, hi: 73561, stride: 1), UnicodeRange(lo: 73664, hi: 73684, stride: 1), UnicodeRange(lo: 74752, hi: 74862, stride: 1), UnicodeRange(lo: 90416, hi: 90425, stride: 1), UnicodeRange(lo: 92768, hi: 92777, stride: 1),
        UnicodeRange(lo: 92864, hi: 92873, stride: 1), UnicodeRange(lo: 93008, hi: 93017, stride: 1), UnicodeRange(lo: 93019, hi: 93025, stride: 1), UnicodeRange(lo: 93552, hi: 93561, stride: 1), UnicodeRange(lo: 93824, hi: 93846, stride: 1), UnicodeRange(lo: 94196, hi: 94198, stride: 1),
        UnicodeRange(lo: 118000, hi: 118009, stride: 1), UnicodeRange(lo: 119488, hi: 119507, stride: 1), UnicodeRange(lo: 119520, hi: 119539, stride: 1), UnicodeRange(lo: 119648, hi: 119672, stride: 1), UnicodeRange(lo: 120782, hi: 120831, stride: 1), UnicodeRange(lo: 123200, hi: 123209, stride: 1),
        UnicodeRange(lo: 123632, hi: 123641, stride: 1), UnicodeRange(lo: 124144, hi: 124153, stride: 1), UnicodeRange(lo: 124401, hi: 124410, stride: 1), UnicodeRange(lo: 125127, hi: 125135, stride: 1), UnicodeRange(lo: 125264, hi: 125273, stride: 1), UnicodeRange(lo: 126065, hi: 126123, stride: 1),
        UnicodeRange(lo: 126125, hi: 126127, stride: 1), UnicodeRange(lo: 126129, hi: 126132, stride: 1), UnicodeRange(lo: 126209, hi: 126253, stride: 1), UnicodeRange(lo: 126255, hi: 126269, stride: 1), UnicodeRange(lo: 127232, hi: 127244, stride: 1), UnicodeRange(lo: 130032, hi: 130041, stride: 1),
    ]
    return UnicodeRangeTable(name: "N", latin_offset: 4, r16: r16, r32: r32)
}

function unicode_tables_nabataean() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 67712, hi: 67742, stride: 1), UnicodeRange(lo: 67751, hi: 67759, stride: 1),
    ]
    return UnicodeRangeTable(name: "Nabataean", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_nag_mundari() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 124112, hi: 124153, stride: 1),
    ]
    return UnicodeRangeTable(name: "Nag_Mundari", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_nandinagari() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 72096, hi: 72103, stride: 1), UnicodeRange(lo: 72106, hi: 72151, stride: 1), UnicodeRange(lo: 72154, hi: 72164, stride: 1),
    ]
    return UnicodeRangeTable(name: "Nandinagari", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_nd() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 48, hi: 57, stride: 1), UnicodeRange(lo: 1632, hi: 1641, stride: 1), UnicodeRange(lo: 1776, hi: 1785, stride: 1), UnicodeRange(lo: 1984, hi: 1993, stride: 1), UnicodeRange(lo: 2406, hi: 2415, stride: 1), UnicodeRange(lo: 2534, hi: 2543, stride: 1),
        UnicodeRange(lo: 2662, hi: 2671, stride: 1), UnicodeRange(lo: 2790, hi: 2799, stride: 1), UnicodeRange(lo: 2918, hi: 2927, stride: 1), UnicodeRange(lo: 3046, hi: 3055, stride: 1), UnicodeRange(lo: 3174, hi: 3183, stride: 1), UnicodeRange(lo: 3302, hi: 3311, stride: 1),
        UnicodeRange(lo: 3430, hi: 3439, stride: 1), UnicodeRange(lo: 3558, hi: 3567, stride: 1), UnicodeRange(lo: 3664, hi: 3673, stride: 1), UnicodeRange(lo: 3792, hi: 3801, stride: 1), UnicodeRange(lo: 3872, hi: 3881, stride: 1), UnicodeRange(lo: 4160, hi: 4169, stride: 1),
        UnicodeRange(lo: 4240, hi: 4249, stride: 1), UnicodeRange(lo: 6112, hi: 6121, stride: 1), UnicodeRange(lo: 6160, hi: 6169, stride: 1), UnicodeRange(lo: 6470, hi: 6479, stride: 1), UnicodeRange(lo: 6608, hi: 6617, stride: 1), UnicodeRange(lo: 6784, hi: 6793, stride: 1),
        UnicodeRange(lo: 6800, hi: 6809, stride: 1), UnicodeRange(lo: 6992, hi: 7001, stride: 1), UnicodeRange(lo: 7088, hi: 7097, stride: 1), UnicodeRange(lo: 7232, hi: 7241, stride: 1), UnicodeRange(lo: 7248, hi: 7257, stride: 1), UnicodeRange(lo: 42528, hi: 42537, stride: 1),
        UnicodeRange(lo: 43216, hi: 43225, stride: 1), UnicodeRange(lo: 43264, hi: 43273, stride: 1), UnicodeRange(lo: 43472, hi: 43481, stride: 1), UnicodeRange(lo: 43504, hi: 43513, stride: 1), UnicodeRange(lo: 43600, hi: 43609, stride: 1), UnicodeRange(lo: 44016, hi: 44025, stride: 1),
        UnicodeRange(lo: 65296, hi: 65305, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66720, hi: 66729, stride: 1), UnicodeRange(lo: 68912, hi: 68921, stride: 1), UnicodeRange(lo: 68928, hi: 68937, stride: 1), UnicodeRange(lo: 69734, hi: 69743, stride: 1), UnicodeRange(lo: 69872, hi: 69881, stride: 1), UnicodeRange(lo: 69942, hi: 69951, stride: 1),
        UnicodeRange(lo: 70096, hi: 70105, stride: 1), UnicodeRange(lo: 70384, hi: 70393, stride: 1), UnicodeRange(lo: 70736, hi: 70745, stride: 1), UnicodeRange(lo: 70864, hi: 70873, stride: 1), UnicodeRange(lo: 71248, hi: 71257, stride: 1), UnicodeRange(lo: 71360, hi: 71369, stride: 1),
        UnicodeRange(lo: 71376, hi: 71395, stride: 1), UnicodeRange(lo: 71472, hi: 71481, stride: 1), UnicodeRange(lo: 71904, hi: 71913, stride: 1), UnicodeRange(lo: 72016, hi: 72025, stride: 1), UnicodeRange(lo: 72688, hi: 72697, stride: 1), UnicodeRange(lo: 72784, hi: 72793, stride: 1),
        UnicodeRange(lo: 73040, hi: 73049, stride: 1), UnicodeRange(lo: 73120, hi: 73129, stride: 1), UnicodeRange(lo: 73184, hi: 73193, stride: 1), UnicodeRange(lo: 73552, hi: 73561, stride: 1), UnicodeRange(lo: 90416, hi: 90425, stride: 1), UnicodeRange(lo: 92768, hi: 92777, stride: 1),
        UnicodeRange(lo: 92864, hi: 92873, stride: 1), UnicodeRange(lo: 93008, hi: 93017, stride: 1), UnicodeRange(lo: 93552, hi: 93561, stride: 1), UnicodeRange(lo: 118000, hi: 118009, stride: 1), UnicodeRange(lo: 120782, hi: 120831, stride: 1), UnicodeRange(lo: 123200, hi: 123209, stride: 1),
        UnicodeRange(lo: 123632, hi: 123641, stride: 1), UnicodeRange(lo: 124144, hi: 124153, stride: 1), UnicodeRange(lo: 124401, hi: 124410, stride: 1), UnicodeRange(lo: 125264, hi: 125273, stride: 1), UnicodeRange(lo: 130032, hi: 130041, stride: 1),
    ]
    return UnicodeRangeTable(name: "Nd", latin_offset: 1, r16: r16, r32: r32)
}

function unicode_tables_new_tai_lue() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 6528, hi: 6571, stride: 1), UnicodeRange(lo: 6576, hi: 6601, stride: 1), UnicodeRange(lo: 6608, hi: 6618, stride: 1), UnicodeRange(lo: 6622, hi: 6623, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "New_Tai_Lue", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_newa() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 70656, hi: 70747, stride: 1), UnicodeRange(lo: 70749, hi: 70753, stride: 1),
    ]
    return UnicodeRangeTable(name: "Newa", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_nko() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 1984, hi: 2042, stride: 1), UnicodeRange(lo: 2045, hi: 2047, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Nko", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_nl() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 5870, hi: 5872, stride: 1), UnicodeRange(lo: 8544, hi: 8578, stride: 1), UnicodeRange(lo: 8581, hi: 8584, stride: 1), UnicodeRange(lo: 12295, hi: 12321, stride: 26), UnicodeRange(lo: 12322, hi: 12329, stride: 1), UnicodeRange(lo: 12344, hi: 12346, stride: 1),
        UnicodeRange(lo: 42726, hi: 42735, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 65856, hi: 65908, stride: 1), UnicodeRange(lo: 66369, hi: 66378, stride: 9), UnicodeRange(lo: 66513, hi: 66517, stride: 1), UnicodeRange(lo: 74752, hi: 74862, stride: 1), UnicodeRange(lo: 94196, hi: 94198, stride: 1),
    ]
    return UnicodeRangeTable(name: "Nl", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_no() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 178, hi: 179, stride: 1), UnicodeRange(lo: 185, hi: 188, stride: 3), UnicodeRange(lo: 189, hi: 190, stride: 1), UnicodeRange(lo: 2548, hi: 2553, stride: 1), UnicodeRange(lo: 2930, hi: 2935, stride: 1), UnicodeRange(lo: 3056, hi: 3058, stride: 1),
        UnicodeRange(lo: 3192, hi: 3198, stride: 1), UnicodeRange(lo: 3416, hi: 3422, stride: 1), UnicodeRange(lo: 3440, hi: 3448, stride: 1), UnicodeRange(lo: 3882, hi: 3891, stride: 1), UnicodeRange(lo: 4969, hi: 4988, stride: 1), UnicodeRange(lo: 6128, hi: 6137, stride: 1),
        UnicodeRange(lo: 6618, hi: 8304, stride: 1686), UnicodeRange(lo: 8308, hi: 8313, stride: 1), UnicodeRange(lo: 8320, hi: 8329, stride: 1), UnicodeRange(lo: 8528, hi: 8543, stride: 1), UnicodeRange(lo: 8585, hi: 9312, stride: 727), UnicodeRange(lo: 9313, hi: 9371, stride: 1),
        UnicodeRange(lo: 9450, hi: 9471, stride: 1), UnicodeRange(lo: 10102, hi: 10131, stride: 1), UnicodeRange(lo: 11517, hi: 12690, stride: 1173), UnicodeRange(lo: 12691, hi: 12693, stride: 1), UnicodeRange(lo: 12832, hi: 12841, stride: 1), UnicodeRange(lo: 12872, hi: 12879, stride: 1),
        UnicodeRange(lo: 12881, hi: 12895, stride: 1), UnicodeRange(lo: 12928, hi: 12937, stride: 1), UnicodeRange(lo: 12977, hi: 12991, stride: 1), UnicodeRange(lo: 43056, hi: 43061, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 65799, hi: 65843, stride: 1), UnicodeRange(lo: 65909, hi: 65912, stride: 1), UnicodeRange(lo: 65930, hi: 65931, stride: 1), UnicodeRange(lo: 66273, hi: 66299, stride: 1), UnicodeRange(lo: 66336, hi: 66339, stride: 1), UnicodeRange(lo: 67672, hi: 67679, stride: 1),
        UnicodeRange(lo: 67705, hi: 67711, stride: 1), UnicodeRange(lo: 67751, hi: 67759, stride: 1), UnicodeRange(lo: 67835, hi: 67839, stride: 1), UnicodeRange(lo: 67862, hi: 67867, stride: 1), UnicodeRange(lo: 68028, hi: 68029, stride: 1), UnicodeRange(lo: 68032, hi: 68047, stride: 1),
        UnicodeRange(lo: 68050, hi: 68095, stride: 1), UnicodeRange(lo: 68160, hi: 68168, stride: 1), UnicodeRange(lo: 68221, hi: 68222, stride: 1), UnicodeRange(lo: 68253, hi: 68255, stride: 1), UnicodeRange(lo: 68331, hi: 68335, stride: 1), UnicodeRange(lo: 68440, hi: 68447, stride: 1),
        UnicodeRange(lo: 68472, hi: 68479, stride: 1), UnicodeRange(lo: 68521, hi: 68527, stride: 1), UnicodeRange(lo: 68858, hi: 68863, stride: 1), UnicodeRange(lo: 69216, hi: 69246, stride: 1), UnicodeRange(lo: 69405, hi: 69414, stride: 1), UnicodeRange(lo: 69457, hi: 69460, stride: 1),
        UnicodeRange(lo: 69573, hi: 69579, stride: 1), UnicodeRange(lo: 69714, hi: 69733, stride: 1), UnicodeRange(lo: 70113, hi: 70132, stride: 1), UnicodeRange(lo: 71482, hi: 71483, stride: 1), UnicodeRange(lo: 71914, hi: 71922, stride: 1), UnicodeRange(lo: 72794, hi: 72812, stride: 1),
        UnicodeRange(lo: 73664, hi: 73684, stride: 1), UnicodeRange(lo: 93019, hi: 93025, stride: 1), UnicodeRange(lo: 93824, hi: 93846, stride: 1), UnicodeRange(lo: 119488, hi: 119507, stride: 1), UnicodeRange(lo: 119520, hi: 119539, stride: 1), UnicodeRange(lo: 119648, hi: 119672, stride: 1),
        UnicodeRange(lo: 125127, hi: 125135, stride: 1), UnicodeRange(lo: 126065, hi: 126123, stride: 1), UnicodeRange(lo: 126125, hi: 126127, stride: 1), UnicodeRange(lo: 126129, hi: 126132, stride: 1), UnicodeRange(lo: 126209, hi: 126253, stride: 1), UnicodeRange(lo: 126255, hi: 126269, stride: 1),
        UnicodeRange(lo: 127232, hi: 127244, stride: 1),
    ]
    return UnicodeRangeTable(name: "No", latin_offset: 3, r16: r16, r32: r32)
}

function unicode_tables_noncharacter_code_point() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 64976, hi: 65007, stride: 1), UnicodeRange(lo: 65534, hi: 65535, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 131070, hi: 131071, stride: 1), UnicodeRange(lo: 196606, hi: 196607, stride: 1), UnicodeRange(lo: 262142, hi: 262143, stride: 1), UnicodeRange(lo: 327678, hi: 327679, stride: 1), UnicodeRange(lo: 393214, hi: 393215, stride: 1), UnicodeRange(lo: 458750, hi: 458751, stride: 1),
        UnicodeRange(lo: 524286, hi: 524287, stride: 1), UnicodeRange(lo: 589822, hi: 589823, stride: 1), UnicodeRange(lo: 655358, hi: 655359, stride: 1), UnicodeRange(lo: 720894, hi: 720895, stride: 1), UnicodeRange(lo: 786430, hi: 786431, stride: 1), UnicodeRange(lo: 851966, hi: 851967, stride: 1),
        UnicodeRange(lo: 917502, hi: 917503, stride: 1), UnicodeRange(lo: 983038, hi: 983039, stride: 1), UnicodeRange(lo: 1048574, hi: 1048575, stride: 1), UnicodeRange(lo: 1114110, hi: 1114111, stride: 1),
    ]
    return UnicodeRangeTable(name: "Noncharacter_Code_Point", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_nushu() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 94177, hi: 110960, stride: 16783), UnicodeRange(lo: 110961, hi: 111355, stride: 1),
    ]
    return UnicodeRangeTable(name: "Nushu", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_nyiakeng_puachue_hmong() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 123136, hi: 123180, stride: 1), UnicodeRange(lo: 123184, hi: 123197, stride: 1), UnicodeRange(lo: 123200, hi: 123209, stride: 1), UnicodeRange(lo: 123214, hi: 123215, stride: 1),
    ]
    return UnicodeRangeTable(name: "Nyiakeng_Puachue_Hmong", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_ogham() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 5760, hi: 5788, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Ogham", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_ol_chiki() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 7248, hi: 7295, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Ol_Chiki", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_ol_onal() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 124368, hi: 124410, stride: 1), UnicodeRange(lo: 124415, hi: 124415, stride: 1),
    ]
    return UnicodeRangeTable(name: "Ol_Onal", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_old_hungarian() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 68736, hi: 68786, stride: 1), UnicodeRange(lo: 68800, hi: 68850, stride: 1), UnicodeRange(lo: 68858, hi: 68863, stride: 1),
    ]
    return UnicodeRangeTable(name: "Old_Hungarian", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_old_italic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66304, hi: 66339, stride: 1), UnicodeRange(lo: 66349, hi: 66351, stride: 1),
    ]
    return UnicodeRangeTable(name: "Old_Italic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_old_north_arabian() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 68224, hi: 68255, stride: 1),
    ]
    return UnicodeRangeTable(name: "Old_North_Arabian", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_old_permic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66384, hi: 66426, stride: 1),
    ]
    return UnicodeRangeTable(name: "Old_Permic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_old_persian() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66464, hi: 66499, stride: 1), UnicodeRange(lo: 66504, hi: 66517, stride: 1),
    ]
    return UnicodeRangeTable(name: "Old_Persian", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_old_sogdian() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 69376, hi: 69415, stride: 1),
    ]
    return UnicodeRangeTable(name: "Old_Sogdian", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_old_south_arabian() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 68192, hi: 68223, stride: 1),
    ]
    return UnicodeRangeTable(name: "Old_South_Arabian", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_old_turkic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 68608, hi: 68680, stride: 1),
    ]
    return UnicodeRangeTable(name: "Old_Turkic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_old_uyghur() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 69488, hi: 69513, stride: 1),
    ]
    return UnicodeRangeTable(name: "Old_Uyghur", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_oriya() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 2817, hi: 2819, stride: 1), UnicodeRange(lo: 2821, hi: 2828, stride: 1), UnicodeRange(lo: 2831, hi: 2832, stride: 1), UnicodeRange(lo: 2835, hi: 2856, stride: 1), UnicodeRange(lo: 2858, hi: 2864, stride: 1), UnicodeRange(lo: 2866, hi: 2867, stride: 1),
        UnicodeRange(lo: 2869, hi: 2873, stride: 1), UnicodeRange(lo: 2876, hi: 2884, stride: 1), UnicodeRange(lo: 2887, hi: 2888, stride: 1), UnicodeRange(lo: 2891, hi: 2893, stride: 1), UnicodeRange(lo: 2901, hi: 2903, stride: 1), UnicodeRange(lo: 2908, hi: 2909, stride: 1),
        UnicodeRange(lo: 2911, hi: 2915, stride: 1), UnicodeRange(lo: 2918, hi: 2935, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Oriya", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_osage() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66736, hi: 66771, stride: 1), UnicodeRange(lo: 66776, hi: 66811, stride: 1),
    ]
    return UnicodeRangeTable(name: "Osage", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_osmanya() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66688, hi: 66717, stride: 1), UnicodeRange(lo: 66720, hi: 66729, stride: 1),
    ]
    return UnicodeRangeTable(name: "Osmanya", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_other_alphabetic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 837, hi: 867, stride: 30), UnicodeRange(lo: 868, hi: 879, stride: 1), UnicodeRange(lo: 1456, hi: 1469, stride: 1), UnicodeRange(lo: 1471, hi: 1473, stride: 2), UnicodeRange(lo: 1474, hi: 1476, stride: 2), UnicodeRange(lo: 1477, hi: 1479, stride: 2),
        UnicodeRange(lo: 1552, hi: 1562, stride: 1), UnicodeRange(lo: 1611, hi: 1623, stride: 1), UnicodeRange(lo: 1625, hi: 1631, stride: 1), UnicodeRange(lo: 1648, hi: 1750, stride: 102), UnicodeRange(lo: 1751, hi: 1756, stride: 1), UnicodeRange(lo: 1761, hi: 1764, stride: 1),
        UnicodeRange(lo: 1767, hi: 1768, stride: 1), UnicodeRange(lo: 1773, hi: 1809, stride: 36), UnicodeRange(lo: 1840, hi: 1855, stride: 1), UnicodeRange(lo: 1958, hi: 1968, stride: 1), UnicodeRange(lo: 2070, hi: 2071, stride: 1), UnicodeRange(lo: 2075, hi: 2083, stride: 1),
        UnicodeRange(lo: 2085, hi: 2087, stride: 1), UnicodeRange(lo: 2089, hi: 2092, stride: 1), UnicodeRange(lo: 2199, hi: 2260, stride: 61), UnicodeRange(lo: 2261, hi: 2271, stride: 1), UnicodeRange(lo: 2275, hi: 2281, stride: 1), UnicodeRange(lo: 2288, hi: 2307, stride: 1),
        UnicodeRange(lo: 2362, hi: 2363, stride: 1), UnicodeRange(lo: 2366, hi: 2380, stride: 1), UnicodeRange(lo: 2382, hi: 2383, stride: 1), UnicodeRange(lo: 2389, hi: 2391, stride: 1), UnicodeRange(lo: 2402, hi: 2403, stride: 1), UnicodeRange(lo: 2433, hi: 2435, stride: 1),
        UnicodeRange(lo: 2494, hi: 2500, stride: 1), UnicodeRange(lo: 2503, hi: 2504, stride: 1), UnicodeRange(lo: 2507, hi: 2508, stride: 1), UnicodeRange(lo: 2519, hi: 2530, stride: 11), UnicodeRange(lo: 2531, hi: 2561, stride: 30), UnicodeRange(lo: 2562, hi: 2563, stride: 1),
        UnicodeRange(lo: 2622, hi: 2626, stride: 1), UnicodeRange(lo: 2631, hi: 2632, stride: 1), UnicodeRange(lo: 2635, hi: 2636, stride: 1), UnicodeRange(lo: 2641, hi: 2672, stride: 31), UnicodeRange(lo: 2673, hi: 2677, stride: 4), UnicodeRange(lo: 2689, hi: 2691, stride: 1),
        UnicodeRange(lo: 2750, hi: 2757, stride: 1), UnicodeRange(lo: 2759, hi: 2761, stride: 1), UnicodeRange(lo: 2763, hi: 2764, stride: 1), UnicodeRange(lo: 2786, hi: 2787, stride: 1), UnicodeRange(lo: 2810, hi: 2812, stride: 1), UnicodeRange(lo: 2817, hi: 2819, stride: 1),
        UnicodeRange(lo: 2878, hi: 2884, stride: 1), UnicodeRange(lo: 2887, hi: 2888, stride: 1), UnicodeRange(lo: 2891, hi: 2892, stride: 1), UnicodeRange(lo: 2902, hi: 2903, stride: 1), UnicodeRange(lo: 2914, hi: 2915, stride: 1), UnicodeRange(lo: 2946, hi: 3006, stride: 60),
        UnicodeRange(lo: 3007, hi: 3010, stride: 1), UnicodeRange(lo: 3014, hi: 3016, stride: 1), UnicodeRange(lo: 3018, hi: 3020, stride: 1), UnicodeRange(lo: 3031, hi: 3072, stride: 41), UnicodeRange(lo: 3073, hi: 3076, stride: 1), UnicodeRange(lo: 3134, hi: 3140, stride: 1),
        UnicodeRange(lo: 3142, hi: 3144, stride: 1), UnicodeRange(lo: 3146, hi: 3148, stride: 1), UnicodeRange(lo: 3157, hi: 3158, stride: 1), UnicodeRange(lo: 3170, hi: 3171, stride: 1), UnicodeRange(lo: 3201, hi: 3203, stride: 1), UnicodeRange(lo: 3262, hi: 3268, stride: 1),
        UnicodeRange(lo: 3270, hi: 3272, stride: 1), UnicodeRange(lo: 3274, hi: 3276, stride: 1), UnicodeRange(lo: 3285, hi: 3286, stride: 1), UnicodeRange(lo: 3298, hi: 3299, stride: 1), UnicodeRange(lo: 3315, hi: 3328, stride: 13), UnicodeRange(lo: 3329, hi: 3331, stride: 1),
        UnicodeRange(lo: 3390, hi: 3396, stride: 1), UnicodeRange(lo: 3398, hi: 3400, stride: 1), UnicodeRange(lo: 3402, hi: 3404, stride: 1), UnicodeRange(lo: 3415, hi: 3426, stride: 11), UnicodeRange(lo: 3427, hi: 3457, stride: 30), UnicodeRange(lo: 3458, hi: 3459, stride: 1),
        UnicodeRange(lo: 3535, hi: 3540, stride: 1), UnicodeRange(lo: 3542, hi: 3544, stride: 2), UnicodeRange(lo: 3545, hi: 3551, stride: 1), UnicodeRange(lo: 3570, hi: 3571, stride: 1), UnicodeRange(lo: 3633, hi: 3636, stride: 3), UnicodeRange(lo: 3637, hi: 3642, stride: 1),
        UnicodeRange(lo: 3661, hi: 3761, stride: 100), UnicodeRange(lo: 3764, hi: 3769, stride: 1), UnicodeRange(lo: 3771, hi: 3772, stride: 1), UnicodeRange(lo: 3789, hi: 3953, stride: 164), UnicodeRange(lo: 3954, hi: 3971, stride: 1), UnicodeRange(lo: 3981, hi: 3991, stride: 1),
        UnicodeRange(lo: 3993, hi: 4028, stride: 1), UnicodeRange(lo: 4139, hi: 4150, stride: 1), UnicodeRange(lo: 4152, hi: 4155, stride: 3), UnicodeRange(lo: 4156, hi: 4158, stride: 1), UnicodeRange(lo: 4182, hi: 4185, stride: 1), UnicodeRange(lo: 4190, hi: 4192, stride: 1),
        UnicodeRange(lo: 4194, hi: 4196, stride: 1), UnicodeRange(lo: 4199, hi: 4205, stride: 1), UnicodeRange(lo: 4209, hi: 4212, stride: 1), UnicodeRange(lo: 4226, hi: 4237, stride: 1), UnicodeRange(lo: 4239, hi: 4250, stride: 11), UnicodeRange(lo: 4251, hi: 4253, stride: 1),
        UnicodeRange(lo: 5906, hi: 5907, stride: 1), UnicodeRange(lo: 5938, hi: 5939, stride: 1), UnicodeRange(lo: 5970, hi: 5971, stride: 1), UnicodeRange(lo: 6002, hi: 6003, stride: 1), UnicodeRange(lo: 6070, hi: 6088, stride: 1), UnicodeRange(lo: 6277, hi: 6278, stride: 1),
        UnicodeRange(lo: 6313, hi: 6432, stride: 119), UnicodeRange(lo: 6433, hi: 6443, stride: 1), UnicodeRange(lo: 6448, hi: 6456, stride: 1), UnicodeRange(lo: 6679, hi: 6683, stride: 1), UnicodeRange(lo: 6741, hi: 6750, stride: 1), UnicodeRange(lo: 6753, hi: 6772, stride: 1),
        UnicodeRange(lo: 6847, hi: 6848, stride: 1), UnicodeRange(lo: 6860, hi: 6862, stride: 1), UnicodeRange(lo: 6912, hi: 6916, stride: 1), UnicodeRange(lo: 6965, hi: 6979, stride: 1), UnicodeRange(lo: 7040, hi: 7042, stride: 1), UnicodeRange(lo: 7073, hi: 7081, stride: 1),
        UnicodeRange(lo: 7084, hi: 7085, stride: 1), UnicodeRange(lo: 7143, hi: 7153, stride: 1), UnicodeRange(lo: 7204, hi: 7222, stride: 1), UnicodeRange(lo: 7635, hi: 7668, stride: 1), UnicodeRange(lo: 9398, hi: 9449, stride: 1), UnicodeRange(lo: 11744, hi: 11775, stride: 1),
        UnicodeRange(lo: 42612, hi: 42619, stride: 1), UnicodeRange(lo: 42654, hi: 42655, stride: 1), UnicodeRange(lo: 43010, hi: 43019, stride: 9), UnicodeRange(lo: 43043, hi: 43047, stride: 1), UnicodeRange(lo: 43136, hi: 43137, stride: 1), UnicodeRange(lo: 43188, hi: 43203, stride: 1),
        UnicodeRange(lo: 43205, hi: 43263, stride: 58), UnicodeRange(lo: 43302, hi: 43306, stride: 1), UnicodeRange(lo: 43335, hi: 43346, stride: 1), UnicodeRange(lo: 43392, hi: 43395, stride: 1), UnicodeRange(lo: 43444, hi: 43455, stride: 1), UnicodeRange(lo: 43493, hi: 43561, stride: 68),
        UnicodeRange(lo: 43562, hi: 43574, stride: 1), UnicodeRange(lo: 43587, hi: 43596, stride: 9), UnicodeRange(lo: 43597, hi: 43643, stride: 46), UnicodeRange(lo: 43644, hi: 43645, stride: 1), UnicodeRange(lo: 43696, hi: 43698, stride: 2), UnicodeRange(lo: 43699, hi: 43700, stride: 1),
        UnicodeRange(lo: 43703, hi: 43704, stride: 1), UnicodeRange(lo: 43710, hi: 43755, stride: 45), UnicodeRange(lo: 43756, hi: 43759, stride: 1), UnicodeRange(lo: 43765, hi: 44003, stride: 238), UnicodeRange(lo: 44004, hi: 44010, stride: 1), UnicodeRange(lo: 64286, hi: 64286, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66422, hi: 66426, stride: 1), UnicodeRange(lo: 68097, hi: 68099, stride: 1), UnicodeRange(lo: 68101, hi: 68102, stride: 1), UnicodeRange(lo: 68108, hi: 68111, stride: 1), UnicodeRange(lo: 68900, hi: 68903, stride: 1), UnicodeRange(lo: 68969, hi: 69291, stride: 322),
        UnicodeRange(lo: 69292, hi: 69370, stride: 78), UnicodeRange(lo: 69371, hi: 69372, stride: 1), UnicodeRange(lo: 69632, hi: 69634, stride: 1), UnicodeRange(lo: 69688, hi: 69701, stride: 1), UnicodeRange(lo: 69747, hi: 69748, stride: 1), UnicodeRange(lo: 69760, hi: 69762, stride: 1),
        UnicodeRange(lo: 69808, hi: 69816, stride: 1), UnicodeRange(lo: 69826, hi: 69888, stride: 62), UnicodeRange(lo: 69889, hi: 69890, stride: 1), UnicodeRange(lo: 69927, hi: 69938, stride: 1), UnicodeRange(lo: 69957, hi: 69958, stride: 1), UnicodeRange(lo: 70016, hi: 70018, stride: 1),
        UnicodeRange(lo: 70067, hi: 70079, stride: 1), UnicodeRange(lo: 70094, hi: 70095, stride: 1), UnicodeRange(lo: 70188, hi: 70196, stride: 1), UnicodeRange(lo: 70199, hi: 70206, stride: 7), UnicodeRange(lo: 70209, hi: 70367, stride: 158), UnicodeRange(lo: 70368, hi: 70376, stride: 1),
        UnicodeRange(lo: 70400, hi: 70403, stride: 1), UnicodeRange(lo: 70462, hi: 70468, stride: 1), UnicodeRange(lo: 70471, hi: 70472, stride: 1), UnicodeRange(lo: 70475, hi: 70476, stride: 1), UnicodeRange(lo: 70487, hi: 70498, stride: 11), UnicodeRange(lo: 70499, hi: 70584, stride: 85),
        UnicodeRange(lo: 70585, hi: 70592, stride: 1), UnicodeRange(lo: 70594, hi: 70597, stride: 3), UnicodeRange(lo: 70599, hi: 70602, stride: 1), UnicodeRange(lo: 70604, hi: 70605, stride: 1), UnicodeRange(lo: 70709, hi: 70721, stride: 1), UnicodeRange(lo: 70723, hi: 70725, stride: 1),
        UnicodeRange(lo: 70832, hi: 70849, stride: 1), UnicodeRange(lo: 71087, hi: 71093, stride: 1), UnicodeRange(lo: 71096, hi: 71102, stride: 1), UnicodeRange(lo: 71132, hi: 71133, stride: 1), UnicodeRange(lo: 71216, hi: 71230, stride: 1), UnicodeRange(lo: 71232, hi: 71339, stride: 107),
        UnicodeRange(lo: 71340, hi: 71349, stride: 1), UnicodeRange(lo: 71453, hi: 71466, stride: 1), UnicodeRange(lo: 71724, hi: 71736, stride: 1), UnicodeRange(lo: 71984, hi: 71989, stride: 1), UnicodeRange(lo: 71991, hi: 71992, stride: 1), UnicodeRange(lo: 71995, hi: 71996, stride: 1),
        UnicodeRange(lo: 72000, hi: 72002, stride: 2), UnicodeRange(lo: 72145, hi: 72151, stride: 1), UnicodeRange(lo: 72154, hi: 72159, stride: 1), UnicodeRange(lo: 72164, hi: 72193, stride: 29), UnicodeRange(lo: 72194, hi: 72202, stride: 1), UnicodeRange(lo: 72245, hi: 72249, stride: 1),
        UnicodeRange(lo: 72251, hi: 72254, stride: 1), UnicodeRange(lo: 72273, hi: 72283, stride: 1), UnicodeRange(lo: 72330, hi: 72343, stride: 1), UnicodeRange(lo: 72544, hi: 72551, stride: 1), UnicodeRange(lo: 72751, hi: 72758, stride: 1), UnicodeRange(lo: 72760, hi: 72766, stride: 1),
        UnicodeRange(lo: 72850, hi: 72871, stride: 1), UnicodeRange(lo: 72873, hi: 72886, stride: 1), UnicodeRange(lo: 73009, hi: 73014, stride: 1), UnicodeRange(lo: 73018, hi: 73020, stride: 2), UnicodeRange(lo: 73021, hi: 73023, stride: 2), UnicodeRange(lo: 73024, hi: 73025, stride: 1),
        UnicodeRange(lo: 73027, hi: 73031, stride: 4), UnicodeRange(lo: 73098, hi: 73102, stride: 1), UnicodeRange(lo: 73104, hi: 73105, stride: 1), UnicodeRange(lo: 73107, hi: 73110, stride: 1), UnicodeRange(lo: 73459, hi: 73462, stride: 1), UnicodeRange(lo: 73472, hi: 73473, stride: 1),
        UnicodeRange(lo: 73475, hi: 73524, stride: 49), UnicodeRange(lo: 73525, hi: 73530, stride: 1), UnicodeRange(lo: 73534, hi: 73536, stride: 1), UnicodeRange(lo: 90398, hi: 90414, stride: 1), UnicodeRange(lo: 94031, hi: 94033, stride: 2), UnicodeRange(lo: 94034, hi: 94087, stride: 1),
        UnicodeRange(lo: 94095, hi: 94098, stride: 1), UnicodeRange(lo: 94192, hi: 94193, stride: 1), UnicodeRange(lo: 113822, hi: 122880, stride: 9058), UnicodeRange(lo: 122881, hi: 122886, stride: 1), UnicodeRange(lo: 122888, hi: 122904, stride: 1), UnicodeRange(lo: 122907, hi: 122913, stride: 1),
        UnicodeRange(lo: 122915, hi: 122916, stride: 1), UnicodeRange(lo: 122918, hi: 122922, stride: 1), UnicodeRange(lo: 123023, hi: 124643, stride: 1620), UnicodeRange(lo: 124646, hi: 124654, stride: 8), UnicodeRange(lo: 124655, hi: 124661, stride: 6), UnicodeRange(lo: 125255, hi: 127280, stride: 2025),
        UnicodeRange(lo: 127281, hi: 127305, stride: 1), UnicodeRange(lo: 127312, hi: 127337, stride: 1), UnicodeRange(lo: 127344, hi: 127369, stride: 1),
    ]
    return UnicodeRangeTable(name: "Other_Alphabetic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_other_default_ignorable_code_point() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 847, hi: 4447, stride: 3600), UnicodeRange(lo: 4448, hi: 6068, stride: 1620), UnicodeRange(lo: 6069, hi: 8293, stride: 2224), UnicodeRange(lo: 12644, hi: 65440, stride: 52796), UnicodeRange(lo: 65520, hi: 65528, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 917504, hi: 917506, stride: 2), UnicodeRange(lo: 917507, hi: 917535, stride: 1), UnicodeRange(lo: 917632, hi: 917759, stride: 1), UnicodeRange(lo: 918000, hi: 921599, stride: 1),
    ]
    return UnicodeRangeTable(name: "Other_Default_Ignorable_Code_Point", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_other_grapheme_extend() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 2494, hi: 2519, stride: 25), UnicodeRange(lo: 2878, hi: 2903, stride: 25), UnicodeRange(lo: 3006, hi: 3031, stride: 25), UnicodeRange(lo: 3264, hi: 3266, stride: 2), UnicodeRange(lo: 3271, hi: 3272, stride: 1), UnicodeRange(lo: 3274, hi: 3275, stride: 1),
        UnicodeRange(lo: 3285, hi: 3286, stride: 1), UnicodeRange(lo: 3390, hi: 3415, stride: 25), UnicodeRange(lo: 3535, hi: 3551, stride: 16), UnicodeRange(lo: 5909, hi: 5940, stride: 31), UnicodeRange(lo: 6965, hi: 6971, stride: 6), UnicodeRange(lo: 6973, hi: 6979, stride: 6),
        UnicodeRange(lo: 6980, hi: 7082, stride: 102), UnicodeRange(lo: 7154, hi: 7155, stride: 1), UnicodeRange(lo: 8204, hi: 12334, stride: 4130), UnicodeRange(lo: 12335, hi: 43347, stride: 31012), UnicodeRange(lo: 43456, hi: 65438, stride: 21982), UnicodeRange(lo: 65439, hi: 65439, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 70080, hi: 70197, stride: 117), UnicodeRange(lo: 70462, hi: 70477, stride: 15), UnicodeRange(lo: 70487, hi: 70584, stride: 97), UnicodeRange(lo: 70594, hi: 70597, stride: 3), UnicodeRange(lo: 70599, hi: 70601, stride: 1), UnicodeRange(lo: 70607, hi: 70832, stride: 225),
        UnicodeRange(lo: 70845, hi: 71087, stride: 242), UnicodeRange(lo: 71350, hi: 71984, stride: 634), UnicodeRange(lo: 71997, hi: 73537, stride: 1540), UnicodeRange(lo: 94192, hi: 94193, stride: 1), UnicodeRange(lo: 119141, hi: 119142, stride: 1), UnicodeRange(lo: 119149, hi: 119154, stride: 1),
        UnicodeRange(lo: 917536, hi: 917631, stride: 1),
    ]
    return UnicodeRangeTable(name: "Other_Grapheme_Extend", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_other_id_continue() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 183, hi: 903, stride: 720), UnicodeRange(lo: 4969, hi: 4977, stride: 1), UnicodeRange(lo: 6618, hi: 8204, stride: 1586), UnicodeRange(lo: 8205, hi: 12539, stride: 4334), UnicodeRange(lo: 65381, hi: 65381, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Other_ID_Continue", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_other_id_start() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 6277, hi: 6278, stride: 1), UnicodeRange(lo: 8472, hi: 8494, stride: 22), UnicodeRange(lo: 12443, hi: 12444, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Other_ID_Start", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_other_lowercase() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 170, hi: 186, stride: 16), UnicodeRange(lo: 688, hi: 696, stride: 1), UnicodeRange(lo: 704, hi: 705, stride: 1), UnicodeRange(lo: 736, hi: 740, stride: 1), UnicodeRange(lo: 837, hi: 890, stride: 53), UnicodeRange(lo: 4348, hi: 7468, stride: 3120),
        UnicodeRange(lo: 7469, hi: 7530, stride: 1), UnicodeRange(lo: 7544, hi: 7579, stride: 35), UnicodeRange(lo: 7580, hi: 7615, stride: 1), UnicodeRange(lo: 8305, hi: 8319, stride: 14), UnicodeRange(lo: 8336, hi: 8348, stride: 1), UnicodeRange(lo: 8560, hi: 8575, stride: 1),
        UnicodeRange(lo: 9424, hi: 9449, stride: 1), UnicodeRange(lo: 11388, hi: 11389, stride: 1), UnicodeRange(lo: 42652, hi: 42653, stride: 1), UnicodeRange(lo: 42864, hi: 42993, stride: 129), UnicodeRange(lo: 42994, hi: 42996, stride: 1), UnicodeRange(lo: 43000, hi: 43001, stride: 1),
        UnicodeRange(lo: 43868, hi: 43871, stride: 1), UnicodeRange(lo: 43881, hi: 43881, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 67456, hi: 67459, stride: 3), UnicodeRange(lo: 67460, hi: 67461, stride: 1), UnicodeRange(lo: 67463, hi: 67504, stride: 1), UnicodeRange(lo: 67506, hi: 67514, stride: 1), UnicodeRange(lo: 122928, hi: 122989, stride: 1),
    ]
    return UnicodeRangeTable(name: "Other_Lowercase", latin_offset: 1, r16: r16, r32: r32)
}

function unicode_tables_other_math() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 94, hi: 976, stride: 882), UnicodeRange(lo: 977, hi: 978, stride: 1), UnicodeRange(lo: 981, hi: 1008, stride: 27), UnicodeRange(lo: 1009, hi: 1012, stride: 3), UnicodeRange(lo: 1013, hi: 8214, stride: 7201), UnicodeRange(lo: 8242, hi: 8244, stride: 1),
        UnicodeRange(lo: 8256, hi: 8289, stride: 33), UnicodeRange(lo: 8290, hi: 8292, stride: 1), UnicodeRange(lo: 8317, hi: 8318, stride: 1), UnicodeRange(lo: 8333, hi: 8334, stride: 1), UnicodeRange(lo: 8400, hi: 8412, stride: 1), UnicodeRange(lo: 8417, hi: 8421, stride: 4),
        UnicodeRange(lo: 8422, hi: 8427, stride: 5), UnicodeRange(lo: 8428, hi: 8431, stride: 1), UnicodeRange(lo: 8450, hi: 8455, stride: 5), UnicodeRange(lo: 8458, hi: 8467, stride: 1), UnicodeRange(lo: 8469, hi: 8473, stride: 4), UnicodeRange(lo: 8474, hi: 8477, stride: 1),
        UnicodeRange(lo: 8484, hi: 8488, stride: 4), UnicodeRange(lo: 8489, hi: 8492, stride: 3), UnicodeRange(lo: 8493, hi: 8495, stride: 2), UnicodeRange(lo: 8496, hi: 8497, stride: 1), UnicodeRange(lo: 8499, hi: 8504, stride: 1), UnicodeRange(lo: 8508, hi: 8511, stride: 1),
        UnicodeRange(lo: 8517, hi: 8521, stride: 1), UnicodeRange(lo: 8597, hi: 8601, stride: 1), UnicodeRange(lo: 8604, hi: 8607, stride: 1), UnicodeRange(lo: 8609, hi: 8610, stride: 1), UnicodeRange(lo: 8612, hi: 8613, stride: 1), UnicodeRange(lo: 8615, hi: 8617, stride: 2),
        UnicodeRange(lo: 8618, hi: 8621, stride: 1), UnicodeRange(lo: 8624, hi: 8625, stride: 1), UnicodeRange(lo: 8630, hi: 8631, stride: 1), UnicodeRange(lo: 8636, hi: 8653, stride: 1), UnicodeRange(lo: 8656, hi: 8657, stride: 1), UnicodeRange(lo: 8659, hi: 8661, stride: 2),
        UnicodeRange(lo: 8662, hi: 8667, stride: 1), UnicodeRange(lo: 8669, hi: 8676, stride: 7), UnicodeRange(lo: 8677, hi: 8968, stride: 291), UnicodeRange(lo: 8969, hi: 8971, stride: 1), UnicodeRange(lo: 9140, hi: 9141, stride: 1), UnicodeRange(lo: 9143, hi: 9168, stride: 25),
        UnicodeRange(lo: 9186, hi: 9632, stride: 446), UnicodeRange(lo: 9633, hi: 9646, stride: 13), UnicodeRange(lo: 9647, hi: 9654, stride: 1), UnicodeRange(lo: 9660, hi: 9664, stride: 1), UnicodeRange(lo: 9670, hi: 9671, stride: 1), UnicodeRange(lo: 9674, hi: 9675, stride: 1),
        UnicodeRange(lo: 9679, hi: 9683, stride: 1), UnicodeRange(lo: 9698, hi: 9700, stride: 2), UnicodeRange(lo: 9703, hi: 9708, stride: 1), UnicodeRange(lo: 9733, hi: 9734, stride: 1), UnicodeRange(lo: 9792, hi: 9794, stride: 2), UnicodeRange(lo: 9824, hi: 9827, stride: 1),
        UnicodeRange(lo: 9837, hi: 9838, stride: 1), UnicodeRange(lo: 10181, hi: 10182, stride: 1), UnicodeRange(lo: 10214, hi: 10223, stride: 1), UnicodeRange(lo: 10627, hi: 10648, stride: 1), UnicodeRange(lo: 10712, hi: 10715, stride: 1), UnicodeRange(lo: 10748, hi: 10749, stride: 1),
        UnicodeRange(lo: 65121, hi: 65123, stride: 2), UnicodeRange(lo: 65128, hi: 65340, stride: 212), UnicodeRange(lo: 65342, hi: 65342, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 119808, hi: 119892, stride: 1), UnicodeRange(lo: 119894, hi: 119964, stride: 1), UnicodeRange(lo: 119966, hi: 119967, stride: 1), UnicodeRange(lo: 119970, hi: 119973, stride: 3), UnicodeRange(lo: 119974, hi: 119977, stride: 3), UnicodeRange(lo: 119978, hi: 119980, stride: 1),
        UnicodeRange(lo: 119982, hi: 119993, stride: 1), UnicodeRange(lo: 119995, hi: 119997, stride: 2), UnicodeRange(lo: 119998, hi: 120003, stride: 1), UnicodeRange(lo: 120005, hi: 120069, stride: 1), UnicodeRange(lo: 120071, hi: 120074, stride: 1), UnicodeRange(lo: 120077, hi: 120084, stride: 1),
        UnicodeRange(lo: 120086, hi: 120092, stride: 1), UnicodeRange(lo: 120094, hi: 120121, stride: 1), UnicodeRange(lo: 120123, hi: 120126, stride: 1), UnicodeRange(lo: 120128, hi: 120132, stride: 1), UnicodeRange(lo: 120134, hi: 120138, stride: 4), UnicodeRange(lo: 120139, hi: 120144, stride: 1),
        UnicodeRange(lo: 120146, hi: 120485, stride: 1), UnicodeRange(lo: 120488, hi: 120512, stride: 1), UnicodeRange(lo: 120514, hi: 120538, stride: 1), UnicodeRange(lo: 120540, hi: 120570, stride: 1), UnicodeRange(lo: 120572, hi: 120596, stride: 1), UnicodeRange(lo: 120598, hi: 120628, stride: 1),
        UnicodeRange(lo: 120630, hi: 120654, stride: 1), UnicodeRange(lo: 120656, hi: 120686, stride: 1), UnicodeRange(lo: 120688, hi: 120712, stride: 1), UnicodeRange(lo: 120714, hi: 120744, stride: 1), UnicodeRange(lo: 120746, hi: 120770, stride: 1), UnicodeRange(lo: 120772, hi: 120779, stride: 1),
        UnicodeRange(lo: 120782, hi: 120831, stride: 1), UnicodeRange(lo: 126464, hi: 126467, stride: 1), UnicodeRange(lo: 126469, hi: 126495, stride: 1), UnicodeRange(lo: 126497, hi: 126498, stride: 1), UnicodeRange(lo: 126500, hi: 126503, stride: 3), UnicodeRange(lo: 126505, hi: 126514, stride: 1),
        UnicodeRange(lo: 126516, hi: 126519, stride: 1), UnicodeRange(lo: 126521, hi: 126523, stride: 2), UnicodeRange(lo: 126530, hi: 126535, stride: 5), UnicodeRange(lo: 126537, hi: 126541, stride: 2), UnicodeRange(lo: 126542, hi: 126543, stride: 1), UnicodeRange(lo: 126545, hi: 126546, stride: 1),
        UnicodeRange(lo: 126548, hi: 126551, stride: 3), UnicodeRange(lo: 126553, hi: 126561, stride: 2), UnicodeRange(lo: 126562, hi: 126564, stride: 2), UnicodeRange(lo: 126567, hi: 126570, stride: 1), UnicodeRange(lo: 126572, hi: 126578, stride: 1), UnicodeRange(lo: 126580, hi: 126583, stride: 1),
        UnicodeRange(lo: 126585, hi: 126588, stride: 1), UnicodeRange(lo: 126590, hi: 126592, stride: 2), UnicodeRange(lo: 126593, hi: 126601, stride: 1), UnicodeRange(lo: 126603, hi: 126619, stride: 1), UnicodeRange(lo: 126625, hi: 126627, stride: 1), UnicodeRange(lo: 126629, hi: 126633, stride: 1),
        UnicodeRange(lo: 126635, hi: 126651, stride: 1),
    ]
    return UnicodeRangeTable(name: "Other_Math", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_other_uppercase() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 8544, hi: 8559, stride: 1), UnicodeRange(lo: 9398, hi: 9423, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 127280, hi: 127305, stride: 1), UnicodeRange(lo: 127312, hi: 127337, stride: 1), UnicodeRange(lo: 127344, hi: 127369, stride: 1),
    ]
    return UnicodeRangeTable(name: "Other_Uppercase", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_p() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 33, hi: 35, stride: 1), UnicodeRange(lo: 37, hi: 42, stride: 1), UnicodeRange(lo: 44, hi: 47, stride: 1), UnicodeRange(lo: 58, hi: 59, stride: 1), UnicodeRange(lo: 63, hi: 64, stride: 1), UnicodeRange(lo: 91, hi: 93, stride: 1),
        UnicodeRange(lo: 95, hi: 123, stride: 28), UnicodeRange(lo: 125, hi: 161, stride: 36), UnicodeRange(lo: 167, hi: 171, stride: 4), UnicodeRange(lo: 182, hi: 183, stride: 1), UnicodeRange(lo: 187, hi: 191, stride: 4), UnicodeRange(lo: 894, hi: 903, stride: 9),
        UnicodeRange(lo: 1370, hi: 1375, stride: 1), UnicodeRange(lo: 1417, hi: 1418, stride: 1), UnicodeRange(lo: 1470, hi: 1472, stride: 2), UnicodeRange(lo: 1475, hi: 1478, stride: 3), UnicodeRange(lo: 1523, hi: 1524, stride: 1), UnicodeRange(lo: 1545, hi: 1546, stride: 1),
        UnicodeRange(lo: 1548, hi: 1549, stride: 1), UnicodeRange(lo: 1563, hi: 1565, stride: 2), UnicodeRange(lo: 1566, hi: 1567, stride: 1), UnicodeRange(lo: 1642, hi: 1645, stride: 1), UnicodeRange(lo: 1748, hi: 1792, stride: 44), UnicodeRange(lo: 1793, hi: 1805, stride: 1),
        UnicodeRange(lo: 2039, hi: 2041, stride: 1), UnicodeRange(lo: 2096, hi: 2110, stride: 1), UnicodeRange(lo: 2142, hi: 2404, stride: 262), UnicodeRange(lo: 2405, hi: 2416, stride: 11), UnicodeRange(lo: 2557, hi: 2678, stride: 121), UnicodeRange(lo: 2800, hi: 3191, stride: 391),
        UnicodeRange(lo: 3204, hi: 3572, stride: 368), UnicodeRange(lo: 3663, hi: 3674, stride: 11), UnicodeRange(lo: 3675, hi: 3844, stride: 169), UnicodeRange(lo: 3845, hi: 3858, stride: 1), UnicodeRange(lo: 3860, hi: 3898, stride: 38), UnicodeRange(lo: 3899, hi: 3901, stride: 1),
        UnicodeRange(lo: 3973, hi: 4048, stride: 75), UnicodeRange(lo: 4049, hi: 4052, stride: 1), UnicodeRange(lo: 4057, hi: 4058, stride: 1), UnicodeRange(lo: 4170, hi: 4175, stride: 1), UnicodeRange(lo: 4347, hi: 4960, stride: 613), UnicodeRange(lo: 4961, hi: 4968, stride: 1),
        UnicodeRange(lo: 5120, hi: 5742, stride: 622), UnicodeRange(lo: 5787, hi: 5788, stride: 1), UnicodeRange(lo: 5867, hi: 5869, stride: 1), UnicodeRange(lo: 5941, hi: 5942, stride: 1), UnicodeRange(lo: 6100, hi: 6102, stride: 1), UnicodeRange(lo: 6104, hi: 6106, stride: 1),
        UnicodeRange(lo: 6144, hi: 6154, stride: 1), UnicodeRange(lo: 6468, hi: 6469, stride: 1), UnicodeRange(lo: 6686, hi: 6687, stride: 1), UnicodeRange(lo: 6816, hi: 6822, stride: 1), UnicodeRange(lo: 6824, hi: 6829, stride: 1), UnicodeRange(lo: 6990, hi: 6991, stride: 1),
        UnicodeRange(lo: 7002, hi: 7008, stride: 1), UnicodeRange(lo: 7037, hi: 7039, stride: 1), UnicodeRange(lo: 7164, hi: 7167, stride: 1), UnicodeRange(lo: 7227, hi: 7231, stride: 1), UnicodeRange(lo: 7294, hi: 7295, stride: 1), UnicodeRange(lo: 7360, hi: 7367, stride: 1),
        UnicodeRange(lo: 7379, hi: 8208, stride: 829), UnicodeRange(lo: 8209, hi: 8231, stride: 1), UnicodeRange(lo: 8240, hi: 8259, stride: 1), UnicodeRange(lo: 8261, hi: 8273, stride: 1), UnicodeRange(lo: 8275, hi: 8286, stride: 1), UnicodeRange(lo: 8317, hi: 8318, stride: 1),
        UnicodeRange(lo: 8333, hi: 8334, stride: 1), UnicodeRange(lo: 8968, hi: 8971, stride: 1), UnicodeRange(lo: 9001, hi: 9002, stride: 1), UnicodeRange(lo: 10088, hi: 10101, stride: 1), UnicodeRange(lo: 10181, hi: 10182, stride: 1), UnicodeRange(lo: 10214, hi: 10223, stride: 1),
        UnicodeRange(lo: 10627, hi: 10648, stride: 1), UnicodeRange(lo: 10712, hi: 10715, stride: 1), UnicodeRange(lo: 10748, hi: 10749, stride: 1), UnicodeRange(lo: 11513, hi: 11516, stride: 1), UnicodeRange(lo: 11518, hi: 11519, stride: 1), UnicodeRange(lo: 11632, hi: 11776, stride: 144),
        UnicodeRange(lo: 11777, hi: 11822, stride: 1), UnicodeRange(lo: 11824, hi: 11855, stride: 1), UnicodeRange(lo: 11858, hi: 11869, stride: 1), UnicodeRange(lo: 12289, hi: 12291, stride: 1), UnicodeRange(lo: 12296, hi: 12305, stride: 1), UnicodeRange(lo: 12308, hi: 12319, stride: 1),
        UnicodeRange(lo: 12336, hi: 12349, stride: 13), UnicodeRange(lo: 12448, hi: 12539, stride: 91), UnicodeRange(lo: 42238, hi: 42239, stride: 1), UnicodeRange(lo: 42509, hi: 42511, stride: 1), UnicodeRange(lo: 42611, hi: 42622, stride: 11), UnicodeRange(lo: 42738, hi: 42743, stride: 1),
        UnicodeRange(lo: 43124, hi: 43127, stride: 1), UnicodeRange(lo: 43214, hi: 43215, stride: 1), UnicodeRange(lo: 43256, hi: 43258, stride: 1), UnicodeRange(lo: 43260, hi: 43310, stride: 50), UnicodeRange(lo: 43311, hi: 43359, stride: 48), UnicodeRange(lo: 43457, hi: 43469, stride: 1),
        UnicodeRange(lo: 43486, hi: 43487, stride: 1), UnicodeRange(lo: 43612, hi: 43615, stride: 1), UnicodeRange(lo: 43742, hi: 43743, stride: 1), UnicodeRange(lo: 43760, hi: 43761, stride: 1), UnicodeRange(lo: 44011, hi: 64830, stride: 20819), UnicodeRange(lo: 64831, hi: 65040, stride: 209),
        UnicodeRange(lo: 65041, hi: 65049, stride: 1), UnicodeRange(lo: 65072, hi: 65106, stride: 1), UnicodeRange(lo: 65108, hi: 65121, stride: 1), UnicodeRange(lo: 65123, hi: 65128, stride: 5), UnicodeRange(lo: 65130, hi: 65131, stride: 1), UnicodeRange(lo: 65281, hi: 65283, stride: 1),
        UnicodeRange(lo: 65285, hi: 65290, stride: 1), UnicodeRange(lo: 65292, hi: 65295, stride: 1), UnicodeRange(lo: 65306, hi: 65307, stride: 1), UnicodeRange(lo: 65311, hi: 65312, stride: 1), UnicodeRange(lo: 65339, hi: 65341, stride: 1), UnicodeRange(lo: 65343, hi: 65371, stride: 28),
        UnicodeRange(lo: 65373, hi: 65375, stride: 2), UnicodeRange(lo: 65376, hi: 65381, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 65792, hi: 65794, stride: 1), UnicodeRange(lo: 66463, hi: 66512, stride: 49), UnicodeRange(lo: 66927, hi: 67671, stride: 744), UnicodeRange(lo: 67871, hi: 67903, stride: 32), UnicodeRange(lo: 68176, hi: 68184, stride: 1), UnicodeRange(lo: 68223, hi: 68336, stride: 113),
        UnicodeRange(lo: 68337, hi: 68342, stride: 1), UnicodeRange(lo: 68409, hi: 68415, stride: 1), UnicodeRange(lo: 68505, hi: 68508, stride: 1), UnicodeRange(lo: 68974, hi: 69293, stride: 319), UnicodeRange(lo: 69328, hi: 69461, stride: 133), UnicodeRange(lo: 69462, hi: 69465, stride: 1),
        UnicodeRange(lo: 69510, hi: 69513, stride: 1), UnicodeRange(lo: 69703, hi: 69709, stride: 1), UnicodeRange(lo: 69819, hi: 69820, stride: 1), UnicodeRange(lo: 69822, hi: 69825, stride: 1), UnicodeRange(lo: 69952, hi: 69955, stride: 1), UnicodeRange(lo: 70004, hi: 70005, stride: 1),
        UnicodeRange(lo: 70085, hi: 70088, stride: 1), UnicodeRange(lo: 70093, hi: 70107, stride: 14), UnicodeRange(lo: 70109, hi: 70111, stride: 1), UnicodeRange(lo: 70200, hi: 70205, stride: 1), UnicodeRange(lo: 70313, hi: 70612, stride: 299), UnicodeRange(lo: 70613, hi: 70615, stride: 2),
        UnicodeRange(lo: 70616, hi: 70731, stride: 115), UnicodeRange(lo: 70732, hi: 70735, stride: 1), UnicodeRange(lo: 70746, hi: 70747, stride: 1), UnicodeRange(lo: 70749, hi: 70854, stride: 105), UnicodeRange(lo: 71105, hi: 71127, stride: 1), UnicodeRange(lo: 71233, hi: 71235, stride: 1),
        UnicodeRange(lo: 71264, hi: 71276, stride: 1), UnicodeRange(lo: 71353, hi: 71484, stride: 131), UnicodeRange(lo: 71485, hi: 71486, stride: 1), UnicodeRange(lo: 71739, hi: 72004, stride: 265), UnicodeRange(lo: 72005, hi: 72006, stride: 1), UnicodeRange(lo: 72162, hi: 72255, stride: 93),
        UnicodeRange(lo: 72256, hi: 72262, stride: 1), UnicodeRange(lo: 72346, hi: 72348, stride: 1), UnicodeRange(lo: 72350, hi: 72354, stride: 1), UnicodeRange(lo: 72448, hi: 72457, stride: 1), UnicodeRange(lo: 72673, hi: 72769, stride: 96), UnicodeRange(lo: 72770, hi: 72773, stride: 1),
        UnicodeRange(lo: 72816, hi: 72817, stride: 1), UnicodeRange(lo: 73463, hi: 73464, stride: 1), UnicodeRange(lo: 73539, hi: 73551, stride: 1), UnicodeRange(lo: 73727, hi: 74864, stride: 1137), UnicodeRange(lo: 74865, hi: 74868, stride: 1), UnicodeRange(lo: 77809, hi: 77810, stride: 1),
        UnicodeRange(lo: 92782, hi: 92783, stride: 1), UnicodeRange(lo: 92917, hi: 92983, stride: 66), UnicodeRange(lo: 92984, hi: 92987, stride: 1), UnicodeRange(lo: 92996, hi: 93549, stride: 553), UnicodeRange(lo: 93550, hi: 93551, stride: 1), UnicodeRange(lo: 93847, hi: 93850, stride: 1),
        UnicodeRange(lo: 94178, hi: 113823, stride: 19645), UnicodeRange(lo: 121479, hi: 121483, stride: 1), UnicodeRange(lo: 124415, hi: 125278, stride: 863), UnicodeRange(lo: 125279, hi: 125279, stride: 1),
    ]
    return UnicodeRangeTable(name: "P", latin_offset: 11, r16: r16, r32: r32)
}

function unicode_tables_pahawh_hmong() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 92928, hi: 92997, stride: 1), UnicodeRange(lo: 93008, hi: 93017, stride: 1), UnicodeRange(lo: 93019, hi: 93025, stride: 1), UnicodeRange(lo: 93027, hi: 93047, stride: 1), UnicodeRange(lo: 93053, hi: 93071, stride: 1),
    ]
    return UnicodeRangeTable(name: "Pahawh_Hmong", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_palmyrene() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 67680, hi: 67711, stride: 1),
    ]
    return UnicodeRangeTable(name: "Palmyrene", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_pattern_syntax() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 33, hi: 47, stride: 1), UnicodeRange(lo: 58, hi: 64, stride: 1), UnicodeRange(lo: 91, hi: 94, stride: 1), UnicodeRange(lo: 96, hi: 123, stride: 27), UnicodeRange(lo: 124, hi: 126, stride: 1), UnicodeRange(lo: 161, hi: 167, stride: 1),
        UnicodeRange(lo: 169, hi: 171, stride: 2), UnicodeRange(lo: 172, hi: 176, stride: 2), UnicodeRange(lo: 177, hi: 187, stride: 5), UnicodeRange(lo: 191, hi: 215, stride: 24), UnicodeRange(lo: 247, hi: 8208, stride: 7961), UnicodeRange(lo: 8209, hi: 8231, stride: 1),
        UnicodeRange(lo: 8240, hi: 8254, stride: 1), UnicodeRange(lo: 8257, hi: 8275, stride: 1), UnicodeRange(lo: 8277, hi: 8286, stride: 1), UnicodeRange(lo: 8592, hi: 9311, stride: 1), UnicodeRange(lo: 9472, hi: 10101, stride: 1), UnicodeRange(lo: 10132, hi: 11263, stride: 1),
        UnicodeRange(lo: 11776, hi: 11903, stride: 1), UnicodeRange(lo: 12289, hi: 12291, stride: 1), UnicodeRange(lo: 12296, hi: 12320, stride: 1), UnicodeRange(lo: 12336, hi: 64830, stride: 52494), UnicodeRange(lo: 64831, hi: 65093, stride: 262), UnicodeRange(lo: 65094, hi: 65094, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Pattern_Syntax", latin_offset: 10, r16: r16, r32: r32)
}

function unicode_tables_pattern_white_space() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 9, hi: 13, stride: 1), UnicodeRange(lo: 32, hi: 133, stride: 101), UnicodeRange(lo: 8206, hi: 8207, stride: 1), UnicodeRange(lo: 8232, hi: 8233, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Pattern_White_Space", latin_offset: 2, r16: r16, r32: r32)
}

function unicode_tables_pau_cin_hau() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 72384, hi: 72440, stride: 1),
    ]
    return UnicodeRangeTable(name: "Pau_Cin_Hau", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_pc() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 95, hi: 8255, stride: 8160), UnicodeRange(lo: 8256, hi: 8276, stride: 20), UnicodeRange(lo: 65075, hi: 65076, stride: 1), UnicodeRange(lo: 65101, hi: 65103, stride: 1), UnicodeRange(lo: 65343, hi: 65343, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Pc", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_pd() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 45, hi: 1418, stride: 1373), UnicodeRange(lo: 1470, hi: 5120, stride: 3650), UnicodeRange(lo: 6150, hi: 8208, stride: 2058), UnicodeRange(lo: 8209, hi: 8213, stride: 1), UnicodeRange(lo: 11799, hi: 11802, stride: 3), UnicodeRange(lo: 11834, hi: 11835, stride: 1),
        UnicodeRange(lo: 11840, hi: 11869, stride: 29), UnicodeRange(lo: 12316, hi: 12336, stride: 20), UnicodeRange(lo: 12448, hi: 65073, stride: 52625), UnicodeRange(lo: 65074, hi: 65112, stride: 38), UnicodeRange(lo: 65123, hi: 65293, stride: 170),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 68974, hi: 69293, stride: 319),
    ]
    return UnicodeRangeTable(name: "Pd", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_pe() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 41, hi: 93, stride: 52), UnicodeRange(lo: 125, hi: 3899, stride: 3774), UnicodeRange(lo: 3901, hi: 5788, stride: 1887), UnicodeRange(lo: 8262, hi: 8318, stride: 56), UnicodeRange(lo: 8334, hi: 8969, stride: 635), UnicodeRange(lo: 8971, hi: 9002, stride: 31),
        UnicodeRange(lo: 10089, hi: 10101, stride: 2), UnicodeRange(lo: 10182, hi: 10215, stride: 33), UnicodeRange(lo: 10217, hi: 10223, stride: 2), UnicodeRange(lo: 10628, hi: 10648, stride: 2), UnicodeRange(lo: 10713, hi: 10715, stride: 2), UnicodeRange(lo: 10749, hi: 11811, stride: 1062),
        UnicodeRange(lo: 11813, hi: 11817, stride: 2), UnicodeRange(lo: 11862, hi: 11868, stride: 2), UnicodeRange(lo: 12297, hi: 12305, stride: 2), UnicodeRange(lo: 12309, hi: 12315, stride: 2), UnicodeRange(lo: 12318, hi: 12319, stride: 1), UnicodeRange(lo: 64830, hi: 65048, stride: 218),
        UnicodeRange(lo: 65078, hi: 65092, stride: 2), UnicodeRange(lo: 65096, hi: 65114, stride: 18), UnicodeRange(lo: 65116, hi: 65118, stride: 2), UnicodeRange(lo: 65289, hi: 65341, stride: 52), UnicodeRange(lo: 65373, hi: 65379, stride: 3),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Pe", latin_offset: 1, r16: r16, r32: r32)
}

function unicode_tables_pf() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 187, hi: 8217, stride: 8030), UnicodeRange(lo: 8221, hi: 8250, stride: 29), UnicodeRange(lo: 11779, hi: 11781, stride: 2), UnicodeRange(lo: 11786, hi: 11789, stride: 3), UnicodeRange(lo: 11805, hi: 11809, stride: 4),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Pf", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_phags_pa() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 43072, hi: 43127, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Phags_Pa", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_phoenician() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 67840, hi: 67867, stride: 1), UnicodeRange(lo: 67871, hi: 67871, stride: 1),
    ]
    return UnicodeRangeTable(name: "Phoenician", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_pi() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 171, hi: 8216, stride: 8045), UnicodeRange(lo: 8219, hi: 8220, stride: 1), UnicodeRange(lo: 8223, hi: 8249, stride: 26), UnicodeRange(lo: 11778, hi: 11780, stride: 2), UnicodeRange(lo: 11785, hi: 11788, stride: 3), UnicodeRange(lo: 11804, hi: 11808, stride: 4),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Pi", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_po() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 33, hi: 35, stride: 1), UnicodeRange(lo: 37, hi: 39, stride: 1), UnicodeRange(lo: 42, hi: 46, stride: 2), UnicodeRange(lo: 47, hi: 58, stride: 11), UnicodeRange(lo: 59, hi: 63, stride: 4), UnicodeRange(lo: 64, hi: 92, stride: 28),
        UnicodeRange(lo: 161, hi: 167, stride: 6), UnicodeRange(lo: 182, hi: 183, stride: 1), UnicodeRange(lo: 191, hi: 894, stride: 703), UnicodeRange(lo: 903, hi: 1370, stride: 467), UnicodeRange(lo: 1371, hi: 1375, stride: 1), UnicodeRange(lo: 1417, hi: 1472, stride: 55),
        UnicodeRange(lo: 1475, hi: 1478, stride: 3), UnicodeRange(lo: 1523, hi: 1524, stride: 1), UnicodeRange(lo: 1545, hi: 1546, stride: 1), UnicodeRange(lo: 1548, hi: 1549, stride: 1), UnicodeRange(lo: 1563, hi: 1565, stride: 2), UnicodeRange(lo: 1566, hi: 1567, stride: 1),
        UnicodeRange(lo: 1642, hi: 1645, stride: 1), UnicodeRange(lo: 1748, hi: 1792, stride: 44), UnicodeRange(lo: 1793, hi: 1805, stride: 1), UnicodeRange(lo: 2039, hi: 2041, stride: 1), UnicodeRange(lo: 2096, hi: 2110, stride: 1), UnicodeRange(lo: 2142, hi: 2404, stride: 262),
        UnicodeRange(lo: 2405, hi: 2416, stride: 11), UnicodeRange(lo: 2557, hi: 2678, stride: 121), UnicodeRange(lo: 2800, hi: 3191, stride: 391), UnicodeRange(lo: 3204, hi: 3572, stride: 368), UnicodeRange(lo: 3663, hi: 3674, stride: 11), UnicodeRange(lo: 3675, hi: 3844, stride: 169),
        UnicodeRange(lo: 3845, hi: 3858, stride: 1), UnicodeRange(lo: 3860, hi: 3973, stride: 113), UnicodeRange(lo: 4048, hi: 4052, stride: 1), UnicodeRange(lo: 4057, hi: 4058, stride: 1), UnicodeRange(lo: 4170, hi: 4175, stride: 1), UnicodeRange(lo: 4347, hi: 4960, stride: 613),
        UnicodeRange(lo: 4961, hi: 4968, stride: 1), UnicodeRange(lo: 5742, hi: 5867, stride: 125), UnicodeRange(lo: 5868, hi: 5869, stride: 1), UnicodeRange(lo: 5941, hi: 5942, stride: 1), UnicodeRange(lo: 6100, hi: 6102, stride: 1), UnicodeRange(lo: 6104, hi: 6106, stride: 1),
        UnicodeRange(lo: 6144, hi: 6149, stride: 1), UnicodeRange(lo: 6151, hi: 6154, stride: 1), UnicodeRange(lo: 6468, hi: 6469, stride: 1), UnicodeRange(lo: 6686, hi: 6687, stride: 1), UnicodeRange(lo: 6816, hi: 6822, stride: 1), UnicodeRange(lo: 6824, hi: 6829, stride: 1),
        UnicodeRange(lo: 6990, hi: 6991, stride: 1), UnicodeRange(lo: 7002, hi: 7008, stride: 1), UnicodeRange(lo: 7037, hi: 7039, stride: 1), UnicodeRange(lo: 7164, hi: 7167, stride: 1), UnicodeRange(lo: 7227, hi: 7231, stride: 1), UnicodeRange(lo: 7294, hi: 7295, stride: 1),
        UnicodeRange(lo: 7360, hi: 7367, stride: 1), UnicodeRange(lo: 7379, hi: 8214, stride: 835), UnicodeRange(lo: 8215, hi: 8224, stride: 9), UnicodeRange(lo: 8225, hi: 8231, stride: 1), UnicodeRange(lo: 8240, hi: 8248, stride: 1), UnicodeRange(lo: 8251, hi: 8254, stride: 1),
        UnicodeRange(lo: 8257, hi: 8259, stride: 1), UnicodeRange(lo: 8263, hi: 8273, stride: 1), UnicodeRange(lo: 8275, hi: 8277, stride: 2), UnicodeRange(lo: 8278, hi: 8286, stride: 1), UnicodeRange(lo: 11513, hi: 11516, stride: 1), UnicodeRange(lo: 11518, hi: 11519, stride: 1),
        UnicodeRange(lo: 11632, hi: 11776, stride: 144), UnicodeRange(lo: 11777, hi: 11782, stride: 5), UnicodeRange(lo: 11783, hi: 11784, stride: 1), UnicodeRange(lo: 11787, hi: 11790, stride: 3), UnicodeRange(lo: 11791, hi: 11798, stride: 1), UnicodeRange(lo: 11800, hi: 11801, stride: 1),
        UnicodeRange(lo: 11803, hi: 11806, stride: 3), UnicodeRange(lo: 11807, hi: 11818, stride: 11), UnicodeRange(lo: 11819, hi: 11822, stride: 1), UnicodeRange(lo: 11824, hi: 11833, stride: 1), UnicodeRange(lo: 11836, hi: 11839, stride: 1), UnicodeRange(lo: 11841, hi: 11843, stride: 2),
        UnicodeRange(lo: 11844, hi: 11855, stride: 1), UnicodeRange(lo: 11858, hi: 11860, stride: 1), UnicodeRange(lo: 12289, hi: 12291, stride: 1), UnicodeRange(lo: 12349, hi: 12539, stride: 190), UnicodeRange(lo: 42238, hi: 42239, stride: 1), UnicodeRange(lo: 42509, hi: 42511, stride: 1),
        UnicodeRange(lo: 42611, hi: 42622, stride: 11), UnicodeRange(lo: 42738, hi: 42743, stride: 1), UnicodeRange(lo: 43124, hi: 43127, stride: 1), UnicodeRange(lo: 43214, hi: 43215, stride: 1), UnicodeRange(lo: 43256, hi: 43258, stride: 1), UnicodeRange(lo: 43260, hi: 43310, stride: 50),
        UnicodeRange(lo: 43311, hi: 43359, stride: 48), UnicodeRange(lo: 43457, hi: 43469, stride: 1), UnicodeRange(lo: 43486, hi: 43487, stride: 1), UnicodeRange(lo: 43612, hi: 43615, stride: 1), UnicodeRange(lo: 43742, hi: 43743, stride: 1), UnicodeRange(lo: 43760, hi: 43761, stride: 1),
        UnicodeRange(lo: 44011, hi: 65040, stride: 21029), UnicodeRange(lo: 65041, hi: 65046, stride: 1), UnicodeRange(lo: 65049, hi: 65072, stride: 23), UnicodeRange(lo: 65093, hi: 65094, stride: 1), UnicodeRange(lo: 65097, hi: 65100, stride: 1), UnicodeRange(lo: 65104, hi: 65106, stride: 1),
        UnicodeRange(lo: 65108, hi: 65111, stride: 1), UnicodeRange(lo: 65119, hi: 65121, stride: 1), UnicodeRange(lo: 65128, hi: 65130, stride: 2), UnicodeRange(lo: 65131, hi: 65281, stride: 150), UnicodeRange(lo: 65282, hi: 65283, stride: 1), UnicodeRange(lo: 65285, hi: 65287, stride: 1),
        UnicodeRange(lo: 65290, hi: 65294, stride: 2), UnicodeRange(lo: 65295, hi: 65306, stride: 11), UnicodeRange(lo: 65307, hi: 65311, stride: 4), UnicodeRange(lo: 65312, hi: 65340, stride: 28), UnicodeRange(lo: 65377, hi: 65380, stride: 3), UnicodeRange(lo: 65381, hi: 65381, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 65792, hi: 65794, stride: 1), UnicodeRange(lo: 66463, hi: 66512, stride: 49), UnicodeRange(lo: 66927, hi: 67671, stride: 744), UnicodeRange(lo: 67871, hi: 67903, stride: 32), UnicodeRange(lo: 68176, hi: 68184, stride: 1), UnicodeRange(lo: 68223, hi: 68336, stride: 113),
        UnicodeRange(lo: 68337, hi: 68342, stride: 1), UnicodeRange(lo: 68409, hi: 68415, stride: 1), UnicodeRange(lo: 68505, hi: 68508, stride: 1), UnicodeRange(lo: 69328, hi: 69461, stride: 133), UnicodeRange(lo: 69462, hi: 69465, stride: 1), UnicodeRange(lo: 69510, hi: 69513, stride: 1),
        UnicodeRange(lo: 69703, hi: 69709, stride: 1), UnicodeRange(lo: 69819, hi: 69820, stride: 1), UnicodeRange(lo: 69822, hi: 69825, stride: 1), UnicodeRange(lo: 69952, hi: 69955, stride: 1), UnicodeRange(lo: 70004, hi: 70005, stride: 1), UnicodeRange(lo: 70085, hi: 70088, stride: 1),
        UnicodeRange(lo: 70093, hi: 70107, stride: 14), UnicodeRange(lo: 70109, hi: 70111, stride: 1), UnicodeRange(lo: 70200, hi: 70205, stride: 1), UnicodeRange(lo: 70313, hi: 70612, stride: 299), UnicodeRange(lo: 70613, hi: 70615, stride: 2), UnicodeRange(lo: 70616, hi: 70731, stride: 115),
        UnicodeRange(lo: 70732, hi: 70735, stride: 1), UnicodeRange(lo: 70746, hi: 70747, stride: 1), UnicodeRange(lo: 70749, hi: 70854, stride: 105), UnicodeRange(lo: 71105, hi: 71127, stride: 1), UnicodeRange(lo: 71233, hi: 71235, stride: 1), UnicodeRange(lo: 71264, hi: 71276, stride: 1),
        UnicodeRange(lo: 71353, hi: 71484, stride: 131), UnicodeRange(lo: 71485, hi: 71486, stride: 1), UnicodeRange(lo: 71739, hi: 72004, stride: 265), UnicodeRange(lo: 72005, hi: 72006, stride: 1), UnicodeRange(lo: 72162, hi: 72255, stride: 93), UnicodeRange(lo: 72256, hi: 72262, stride: 1),
        UnicodeRange(lo: 72346, hi: 72348, stride: 1), UnicodeRange(lo: 72350, hi: 72354, stride: 1), UnicodeRange(lo: 72448, hi: 72457, stride: 1), UnicodeRange(lo: 72673, hi: 72769, stride: 96), UnicodeRange(lo: 72770, hi: 72773, stride: 1), UnicodeRange(lo: 72816, hi: 72817, stride: 1),
        UnicodeRange(lo: 73463, hi: 73464, stride: 1), UnicodeRange(lo: 73539, hi: 73551, stride: 1), UnicodeRange(lo: 73727, hi: 74864, stride: 1137), UnicodeRange(lo: 74865, hi: 74868, stride: 1), UnicodeRange(lo: 77809, hi: 77810, stride: 1), UnicodeRange(lo: 92782, hi: 92783, stride: 1),
        UnicodeRange(lo: 92917, hi: 92983, stride: 66), UnicodeRange(lo: 92984, hi: 92987, stride: 1), UnicodeRange(lo: 92996, hi: 93549, stride: 553), UnicodeRange(lo: 93550, hi: 93551, stride: 1), UnicodeRange(lo: 93847, hi: 93850, stride: 1), UnicodeRange(lo: 94178, hi: 113823, stride: 19645),
        UnicodeRange(lo: 121479, hi: 121483, stride: 1), UnicodeRange(lo: 124415, hi: 125278, stride: 863), UnicodeRange(lo: 125279, hi: 125279, stride: 1),
    ]
    return UnicodeRangeTable(name: "Po", latin_offset: 8, r16: r16, r32: r32)
}

function unicode_tables_prepended_concatenation_mark() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 1536, hi: 1541, stride: 1), UnicodeRange(lo: 1757, hi: 1807, stride: 50), UnicodeRange(lo: 2192, hi: 2193, stride: 1), UnicodeRange(lo: 2274, hi: 2274, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 69821, hi: 69837, stride: 16),
    ]
    return UnicodeRangeTable(name: "Prepended_Concatenation_Mark", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_ps() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 40, hi: 91, stride: 51), UnicodeRange(lo: 123, hi: 3898, stride: 3775), UnicodeRange(lo: 3900, hi: 5787, stride: 1887), UnicodeRange(lo: 8218, hi: 8222, stride: 4), UnicodeRange(lo: 8261, hi: 8317, stride: 56), UnicodeRange(lo: 8333, hi: 8968, stride: 635),
        UnicodeRange(lo: 8970, hi: 9001, stride: 31), UnicodeRange(lo: 10088, hi: 10100, stride: 2), UnicodeRange(lo: 10181, hi: 10214, stride: 33), UnicodeRange(lo: 10216, hi: 10222, stride: 2), UnicodeRange(lo: 10627, hi: 10647, stride: 2), UnicodeRange(lo: 10712, hi: 10714, stride: 2),
        UnicodeRange(lo: 10748, hi: 11810, stride: 1062), UnicodeRange(lo: 11812, hi: 11816, stride: 2), UnicodeRange(lo: 11842, hi: 11861, stride: 19), UnicodeRange(lo: 11863, hi: 11867, stride: 2), UnicodeRange(lo: 12296, hi: 12304, stride: 2), UnicodeRange(lo: 12308, hi: 12314, stride: 2),
        UnicodeRange(lo: 12317, hi: 64831, stride: 52514), UnicodeRange(lo: 65047, hi: 65077, stride: 30), UnicodeRange(lo: 65079, hi: 65091, stride: 2), UnicodeRange(lo: 65095, hi: 65113, stride: 18), UnicodeRange(lo: 65115, hi: 65117, stride: 2), UnicodeRange(lo: 65288, hi: 65339, stride: 51),
        UnicodeRange(lo: 65371, hi: 65375, stride: 4), UnicodeRange(lo: 65378, hi: 65378, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Ps", latin_offset: 1, r16: r16, r32: r32)
}

function unicode_tables_psalter_pahlavi() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 68480, hi: 68497, stride: 1), UnicodeRange(lo: 68505, hi: 68508, stride: 1), UnicodeRange(lo: 68521, hi: 68527, stride: 1),
    ]
    return UnicodeRangeTable(name: "Psalter_Pahlavi", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_quotation_mark() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 34, hi: 39, stride: 5), UnicodeRange(lo: 171, hi: 187, stride: 16), UnicodeRange(lo: 8216, hi: 8223, stride: 1), UnicodeRange(lo: 8249, hi: 8250, stride: 1), UnicodeRange(lo: 11842, hi: 12300, stride: 458), UnicodeRange(lo: 12301, hi: 12303, stride: 1),
        UnicodeRange(lo: 12317, hi: 12319, stride: 1), UnicodeRange(lo: 65089, hi: 65092, stride: 1), UnicodeRange(lo: 65282, hi: 65287, stride: 5), UnicodeRange(lo: 65378, hi: 65379, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Quotation_Mark", latin_offset: 2, r16: r16, r32: r32)
}

function unicode_tables_radical() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 11904, hi: 11929, stride: 1), UnicodeRange(lo: 11931, hi: 12019, stride: 1), UnicodeRange(lo: 12032, hi: 12245, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Radical", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_regional_indicator() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 127462, hi: 127487, stride: 1),
    ]
    return UnicodeRangeTable(name: "Regional_Indicator", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_rejang() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 43312, hi: 43347, stride: 1), UnicodeRange(lo: 43359, hi: 43359, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Rejang", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_runic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 5792, hi: 5866, stride: 1), UnicodeRange(lo: 5870, hi: 5880, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Runic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_s() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 36, hi: 43, stride: 7), UnicodeRange(lo: 60, hi: 62, stride: 1), UnicodeRange(lo: 94, hi: 96, stride: 2), UnicodeRange(lo: 124, hi: 126, stride: 2), UnicodeRange(lo: 162, hi: 166, stride: 1), UnicodeRange(lo: 168, hi: 169, stride: 1),
        UnicodeRange(lo: 172, hi: 174, stride: 2), UnicodeRange(lo: 175, hi: 177, stride: 1), UnicodeRange(lo: 180, hi: 184, stride: 4), UnicodeRange(lo: 215, hi: 247, stride: 32), UnicodeRange(lo: 706, hi: 709, stride: 1), UnicodeRange(lo: 722, hi: 735, stride: 1),
        UnicodeRange(lo: 741, hi: 747, stride: 1), UnicodeRange(lo: 749, hi: 751, stride: 2), UnicodeRange(lo: 752, hi: 767, stride: 1), UnicodeRange(lo: 885, hi: 900, stride: 15), UnicodeRange(lo: 901, hi: 1014, stride: 113), UnicodeRange(lo: 1154, hi: 1421, stride: 267),
        UnicodeRange(lo: 1422, hi: 1423, stride: 1), UnicodeRange(lo: 1542, hi: 1544, stride: 1), UnicodeRange(lo: 1547, hi: 1550, stride: 3), UnicodeRange(lo: 1551, hi: 1758, stride: 207), UnicodeRange(lo: 1769, hi: 1789, stride: 20), UnicodeRange(lo: 1790, hi: 2038, stride: 248),
        UnicodeRange(lo: 2046, hi: 2047, stride: 1), UnicodeRange(lo: 2184, hi: 2546, stride: 362), UnicodeRange(lo: 2547, hi: 2554, stride: 7), UnicodeRange(lo: 2555, hi: 2801, stride: 246), UnicodeRange(lo: 2928, hi: 3059, stride: 131), UnicodeRange(lo: 3060, hi: 3066, stride: 1),
        UnicodeRange(lo: 3199, hi: 3407, stride: 208), UnicodeRange(lo: 3449, hi: 3647, stride: 198), UnicodeRange(lo: 3841, hi: 3843, stride: 1), UnicodeRange(lo: 3859, hi: 3861, stride: 2), UnicodeRange(lo: 3862, hi: 3863, stride: 1), UnicodeRange(lo: 3866, hi: 3871, stride: 1),
        UnicodeRange(lo: 3892, hi: 3896, stride: 2), UnicodeRange(lo: 4030, hi: 4037, stride: 1), UnicodeRange(lo: 4039, hi: 4044, stride: 1), UnicodeRange(lo: 4046, hi: 4047, stride: 1), UnicodeRange(lo: 4053, hi: 4056, stride: 1), UnicodeRange(lo: 4254, hi: 4255, stride: 1),
        UnicodeRange(lo: 5008, hi: 5017, stride: 1), UnicodeRange(lo: 5741, hi: 6107, stride: 366), UnicodeRange(lo: 6464, hi: 6622, stride: 158), UnicodeRange(lo: 6623, hi: 6655, stride: 1), UnicodeRange(lo: 7009, hi: 7018, stride: 1), UnicodeRange(lo: 7028, hi: 7036, stride: 1),
        UnicodeRange(lo: 8125, hi: 8127, stride: 2), UnicodeRange(lo: 8128, hi: 8129, stride: 1), UnicodeRange(lo: 8141, hi: 8143, stride: 1), UnicodeRange(lo: 8157, hi: 8159, stride: 1), UnicodeRange(lo: 8173, hi: 8175, stride: 1), UnicodeRange(lo: 8189, hi: 8190, stride: 1),
        UnicodeRange(lo: 8260, hi: 8274, stride: 14), UnicodeRange(lo: 8314, hi: 8316, stride: 1), UnicodeRange(lo: 8330, hi: 8332, stride: 1), UnicodeRange(lo: 8352, hi: 8385, stride: 1), UnicodeRange(lo: 8448, hi: 8449, stride: 1), UnicodeRange(lo: 8451, hi: 8454, stride: 1),
        UnicodeRange(lo: 8456, hi: 8457, stride: 1), UnicodeRange(lo: 8468, hi: 8470, stride: 2), UnicodeRange(lo: 8471, hi: 8472, stride: 1), UnicodeRange(lo: 8478, hi: 8483, stride: 1), UnicodeRange(lo: 8485, hi: 8489, stride: 2), UnicodeRange(lo: 8494, hi: 8506, stride: 12),
        UnicodeRange(lo: 8507, hi: 8512, stride: 5), UnicodeRange(lo: 8513, hi: 8516, stride: 1), UnicodeRange(lo: 8522, hi: 8525, stride: 1), UnicodeRange(lo: 8527, hi: 8586, stride: 59), UnicodeRange(lo: 8587, hi: 8592, stride: 5), UnicodeRange(lo: 8593, hi: 8967, stride: 1),
        UnicodeRange(lo: 8972, hi: 9000, stride: 1), UnicodeRange(lo: 9003, hi: 9257, stride: 1), UnicodeRange(lo: 9280, hi: 9290, stride: 1), UnicodeRange(lo: 9372, hi: 9449, stride: 1), UnicodeRange(lo: 9472, hi: 10087, stride: 1), UnicodeRange(lo: 10132, hi: 10180, stride: 1),
        UnicodeRange(lo: 10183, hi: 10213, stride: 1), UnicodeRange(lo: 10224, hi: 10626, stride: 1), UnicodeRange(lo: 10649, hi: 10711, stride: 1), UnicodeRange(lo: 10716, hi: 10747, stride: 1), UnicodeRange(lo: 10750, hi: 11123, stride: 1), UnicodeRange(lo: 11126, hi: 11263, stride: 1),
        UnicodeRange(lo: 11493, hi: 11498, stride: 1), UnicodeRange(lo: 11856, hi: 11857, stride: 1), UnicodeRange(lo: 11904, hi: 11929, stride: 1), UnicodeRange(lo: 11931, hi: 12019, stride: 1), UnicodeRange(lo: 12032, hi: 12245, stride: 1), UnicodeRange(lo: 12272, hi: 12287, stride: 1),
        UnicodeRange(lo: 12292, hi: 12306, stride: 14), UnicodeRange(lo: 12307, hi: 12320, stride: 13), UnicodeRange(lo: 12342, hi: 12343, stride: 1), UnicodeRange(lo: 12350, hi: 12351, stride: 1), UnicodeRange(lo: 12443, hi: 12444, stride: 1), UnicodeRange(lo: 12688, hi: 12689, stride: 1),
        UnicodeRange(lo: 12694, hi: 12703, stride: 1), UnicodeRange(lo: 12736, hi: 12773, stride: 1), UnicodeRange(lo: 12783, hi: 12800, stride: 17), UnicodeRange(lo: 12801, hi: 12830, stride: 1), UnicodeRange(lo: 12842, hi: 12871, stride: 1), UnicodeRange(lo: 12880, hi: 12896, stride: 16),
        UnicodeRange(lo: 12897, hi: 12927, stride: 1), UnicodeRange(lo: 12938, hi: 12976, stride: 1), UnicodeRange(lo: 12992, hi: 13311, stride: 1), UnicodeRange(lo: 19904, hi: 19967, stride: 1), UnicodeRange(lo: 42128, hi: 42182, stride: 1), UnicodeRange(lo: 42752, hi: 42774, stride: 1),
        UnicodeRange(lo: 42784, hi: 42785, stride: 1), UnicodeRange(lo: 42889, hi: 42890, stride: 1), UnicodeRange(lo: 43048, hi: 43051, stride: 1), UnicodeRange(lo: 43062, hi: 43065, stride: 1), UnicodeRange(lo: 43639, hi: 43641, stride: 1), UnicodeRange(lo: 43867, hi: 43882, stride: 15),
        UnicodeRange(lo: 43883, hi: 64297, stride: 20414), UnicodeRange(lo: 64434, hi: 64466, stride: 1), UnicodeRange(lo: 64832, hi: 64847, stride: 1), UnicodeRange(lo: 64912, hi: 64913, stride: 1), UnicodeRange(lo: 64968, hi: 64975, stride: 1), UnicodeRange(lo: 65020, hi: 65023, stride: 1),
        UnicodeRange(lo: 65122, hi: 65124, stride: 2), UnicodeRange(lo: 65125, hi: 65126, stride: 1), UnicodeRange(lo: 65129, hi: 65284, stride: 155), UnicodeRange(lo: 65291, hi: 65308, stride: 17), UnicodeRange(lo: 65309, hi: 65310, stride: 1), UnicodeRange(lo: 65342, hi: 65344, stride: 2),
        UnicodeRange(lo: 65372, hi: 65374, stride: 2), UnicodeRange(lo: 65504, hi: 65510, stride: 1), UnicodeRange(lo: 65512, hi: 65518, stride: 1), UnicodeRange(lo: 65532, hi: 65533, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 65847, hi: 65855, stride: 1), UnicodeRange(lo: 65913, hi: 65929, stride: 1), UnicodeRange(lo: 65932, hi: 65934, stride: 1), UnicodeRange(lo: 65936, hi: 65948, stride: 1), UnicodeRange(lo: 65952, hi: 66000, stride: 48), UnicodeRange(lo: 66001, hi: 66044, stride: 1),
        UnicodeRange(lo: 67703, hi: 67704, stride: 1), UnicodeRange(lo: 68296, hi: 69006, stride: 710), UnicodeRange(lo: 69007, hi: 69329, stride: 322), UnicodeRange(lo: 69330, hi: 69336, stride: 1), UnicodeRange(lo: 71487, hi: 73685, stride: 2198), UnicodeRange(lo: 73686, hi: 73713, stride: 1),
        UnicodeRange(lo: 92988, hi: 92991, stride: 1), UnicodeRange(lo: 92997, hi: 113820, stride: 20823), UnicodeRange(lo: 117760, hi: 117999, stride: 1), UnicodeRange(lo: 118010, hi: 118012, stride: 1), UnicodeRange(lo: 118016, hi: 118451, stride: 1), UnicodeRange(lo: 118458, hi: 118480, stride: 1),
        UnicodeRange(lo: 118496, hi: 118512, stride: 1), UnicodeRange(lo: 118608, hi: 118723, stride: 1), UnicodeRange(lo: 118784, hi: 119029, stride: 1), UnicodeRange(lo: 119040, hi: 119078, stride: 1), UnicodeRange(lo: 119081, hi: 119140, stride: 1), UnicodeRange(lo: 119146, hi: 119148, stride: 1),
        UnicodeRange(lo: 119171, hi: 119172, stride: 1), UnicodeRange(lo: 119180, hi: 119209, stride: 1), UnicodeRange(lo: 119214, hi: 119274, stride: 1), UnicodeRange(lo: 119296, hi: 119361, stride: 1), UnicodeRange(lo: 119365, hi: 119552, stride: 187), UnicodeRange(lo: 119553, hi: 119638, stride: 1),
        UnicodeRange(lo: 120513, hi: 120539, stride: 26), UnicodeRange(lo: 120571, hi: 120597, stride: 26), UnicodeRange(lo: 120629, hi: 120655, stride: 26), UnicodeRange(lo: 120687, hi: 120713, stride: 26), UnicodeRange(lo: 120745, hi: 120771, stride: 26), UnicodeRange(lo: 120832, hi: 121343, stride: 1),
        UnicodeRange(lo: 121399, hi: 121402, stride: 1), UnicodeRange(lo: 121453, hi: 121460, stride: 1), UnicodeRange(lo: 121462, hi: 121475, stride: 1), UnicodeRange(lo: 121477, hi: 121478, stride: 1), UnicodeRange(lo: 123215, hi: 123647, stride: 432), UnicodeRange(lo: 126124, hi: 126128, stride: 4),
        UnicodeRange(lo: 126254, hi: 126704, stride: 450), UnicodeRange(lo: 126705, hi: 126976, stride: 271), UnicodeRange(lo: 126977, hi: 127019, stride: 1), UnicodeRange(lo: 127024, hi: 127123, stride: 1), UnicodeRange(lo: 127136, hi: 127150, stride: 1), UnicodeRange(lo: 127153, hi: 127167, stride: 1),
        UnicodeRange(lo: 127169, hi: 127183, stride: 1), UnicodeRange(lo: 127185, hi: 127221, stride: 1), UnicodeRange(lo: 127245, hi: 127405, stride: 1), UnicodeRange(lo: 127462, hi: 127490, stride: 1), UnicodeRange(lo: 127504, hi: 127547, stride: 1), UnicodeRange(lo: 127552, hi: 127560, stride: 1),
        UnicodeRange(lo: 127568, hi: 127569, stride: 1), UnicodeRange(lo: 127584, hi: 127589, stride: 1), UnicodeRange(lo: 127744, hi: 128728, stride: 1), UnicodeRange(lo: 128732, hi: 128748, stride: 1), UnicodeRange(lo: 128752, hi: 128764, stride: 1), UnicodeRange(lo: 128768, hi: 128985, stride: 1),
        UnicodeRange(lo: 128992, hi: 129003, stride: 1), UnicodeRange(lo: 129008, hi: 129024, stride: 16), UnicodeRange(lo: 129025, hi: 129035, stride: 1), UnicodeRange(lo: 129040, hi: 129095, stride: 1), UnicodeRange(lo: 129104, hi: 129113, stride: 1), UnicodeRange(lo: 129120, hi: 129159, stride: 1),
        UnicodeRange(lo: 129168, hi: 129197, stride: 1), UnicodeRange(lo: 129200, hi: 129211, stride: 1), UnicodeRange(lo: 129216, hi: 129217, stride: 1), UnicodeRange(lo: 129232, hi: 129240, stride: 1), UnicodeRange(lo: 129280, hi: 129623, stride: 1), UnicodeRange(lo: 129632, hi: 129645, stride: 1),
        UnicodeRange(lo: 129648, hi: 129660, stride: 1), UnicodeRange(lo: 129664, hi: 129674, stride: 1), UnicodeRange(lo: 129678, hi: 129734, stride: 1), UnicodeRange(lo: 129736, hi: 129741, stride: 5), UnicodeRange(lo: 129742, hi: 129756, stride: 1), UnicodeRange(lo: 129759, hi: 129770, stride: 1),
        UnicodeRange(lo: 129775, hi: 129784, stride: 1), UnicodeRange(lo: 129792, hi: 129938, stride: 1), UnicodeRange(lo: 129940, hi: 130031, stride: 1), UnicodeRange(lo: 130042, hi: 130042, stride: 1),
    ]
    return UnicodeRangeTable(name: "S", latin_offset: 10, r16: r16, r32: r32)
}

function unicode_tables_samaritan() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 2048, hi: 2093, stride: 1), UnicodeRange(lo: 2096, hi: 2110, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Samaritan", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_saurashtra() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 43136, hi: 43205, stride: 1), UnicodeRange(lo: 43214, hi: 43225, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Saurashtra", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_sc() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 36, hi: 162, stride: 126), UnicodeRange(lo: 163, hi: 165, stride: 1), UnicodeRange(lo: 1423, hi: 1547, stride: 124), UnicodeRange(lo: 2046, hi: 2047, stride: 1), UnicodeRange(lo: 2546, hi: 2547, stride: 1), UnicodeRange(lo: 2555, hi: 2801, stride: 246),
        UnicodeRange(lo: 3065, hi: 3647, stride: 582), UnicodeRange(lo: 6107, hi: 8352, stride: 2245), UnicodeRange(lo: 8353, hi: 8385, stride: 1), UnicodeRange(lo: 43064, hi: 65020, stride: 21956), UnicodeRange(lo: 65129, hi: 65284, stride: 155), UnicodeRange(lo: 65504, hi: 65505, stride: 1),
        UnicodeRange(lo: 65509, hi: 65510, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 73693, hi: 73696, stride: 1), UnicodeRange(lo: 123647, hi: 126128, stride: 2481),
    ]
    return UnicodeRangeTable(name: "Sc", latin_offset: 2, r16: r16, r32: r32)
}

function unicode_tables_sentence_terminal() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 33, hi: 46, stride: 13), UnicodeRange(lo: 63, hi: 1417, stride: 1354), UnicodeRange(lo: 1565, hi: 1567, stride: 1), UnicodeRange(lo: 1748, hi: 1792, stride: 44), UnicodeRange(lo: 1793, hi: 1794, stride: 1), UnicodeRange(lo: 2041, hi: 2103, stride: 62),
        UnicodeRange(lo: 2105, hi: 2109, stride: 4), UnicodeRange(lo: 2110, hi: 2404, stride: 294), UnicodeRange(lo: 2405, hi: 4170, stride: 1765), UnicodeRange(lo: 4171, hi: 4962, stride: 791), UnicodeRange(lo: 4967, hi: 4968, stride: 1), UnicodeRange(lo: 5742, hi: 5941, stride: 199),
        UnicodeRange(lo: 5942, hi: 6100, stride: 158), UnicodeRange(lo: 6101, hi: 6147, stride: 46), UnicodeRange(lo: 6153, hi: 6468, stride: 315), UnicodeRange(lo: 6469, hi: 6824, stride: 355), UnicodeRange(lo: 6825, hi: 6827, stride: 1), UnicodeRange(lo: 6990, hi: 6991, stride: 1),
        UnicodeRange(lo: 7002, hi: 7003, stride: 1), UnicodeRange(lo: 7006, hi: 7007, stride: 1), UnicodeRange(lo: 7037, hi: 7039, stride: 1), UnicodeRange(lo: 7227, hi: 7228, stride: 1), UnicodeRange(lo: 7294, hi: 7295, stride: 1), UnicodeRange(lo: 8228, hi: 8252, stride: 24),
        UnicodeRange(lo: 8253, hi: 8263, stride: 10), UnicodeRange(lo: 8264, hi: 8265, stride: 1), UnicodeRange(lo: 11513, hi: 11515, stride: 1), UnicodeRange(lo: 11822, hi: 11836, stride: 14), UnicodeRange(lo: 11859, hi: 11860, stride: 1), UnicodeRange(lo: 12290, hi: 42239, stride: 29949),
        UnicodeRange(lo: 42510, hi: 42511, stride: 1), UnicodeRange(lo: 42739, hi: 42743, stride: 4), UnicodeRange(lo: 43126, hi: 43127, stride: 1), UnicodeRange(lo: 43214, hi: 43215, stride: 1), UnicodeRange(lo: 43311, hi: 43464, stride: 153), UnicodeRange(lo: 43465, hi: 43613, stride: 148),
        UnicodeRange(lo: 43614, hi: 43615, stride: 1), UnicodeRange(lo: 43760, hi: 43761, stride: 1), UnicodeRange(lo: 44011, hi: 65042, stride: 21031), UnicodeRange(lo: 65045, hi: 65046, stride: 1), UnicodeRange(lo: 65106, hi: 65110, stride: 4), UnicodeRange(lo: 65111, hi: 65281, stride: 170),
        UnicodeRange(lo: 65294, hi: 65311, stride: 17), UnicodeRange(lo: 65377, hi: 65377, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 68182, hi: 68183, stride: 1), UnicodeRange(lo: 69461, hi: 69465, stride: 1), UnicodeRange(lo: 69510, hi: 69513, stride: 1), UnicodeRange(lo: 69703, hi: 69704, stride: 1), UnicodeRange(lo: 69822, hi: 69825, stride: 1), UnicodeRange(lo: 69953, hi: 69955, stride: 1),
        UnicodeRange(lo: 70085, hi: 70086, stride: 1), UnicodeRange(lo: 70093, hi: 70110, stride: 17), UnicodeRange(lo: 70111, hi: 70200, stride: 89), UnicodeRange(lo: 70201, hi: 70203, stride: 2), UnicodeRange(lo: 70204, hi: 70313, stride: 109), UnicodeRange(lo: 70612, hi: 70613, stride: 1),
        UnicodeRange(lo: 70731, hi: 70732, stride: 1), UnicodeRange(lo: 71106, hi: 71107, stride: 1), UnicodeRange(lo: 71113, hi: 71127, stride: 1), UnicodeRange(lo: 71233, hi: 71234, stride: 1), UnicodeRange(lo: 71484, hi: 71486, stride: 1), UnicodeRange(lo: 72004, hi: 72006, stride: 2),
        UnicodeRange(lo: 72258, hi: 72259, stride: 1), UnicodeRange(lo: 72347, hi: 72348, stride: 1), UnicodeRange(lo: 72769, hi: 72770, stride: 1), UnicodeRange(lo: 73463, hi: 73464, stride: 1), UnicodeRange(lo: 73539, hi: 73540, stride: 1), UnicodeRange(lo: 92782, hi: 92783, stride: 1),
        UnicodeRange(lo: 92917, hi: 92983, stride: 66), UnicodeRange(lo: 92984, hi: 92996, stride: 12), UnicodeRange(lo: 93550, hi: 93551, stride: 1), UnicodeRange(lo: 93848, hi: 113823, stride: 19975), UnicodeRange(lo: 121480, hi: 121480, stride: 1),
    ]
    return UnicodeRangeTable(name: "Sentence_Terminal", latin_offset: 1, r16: r16, r32: r32)
}

function unicode_tables_sharada() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 70016, hi: 70111, stride: 1), UnicodeRange(lo: 72544, hi: 72551, stride: 1),
    ]
    return UnicodeRangeTable(name: "Sharada", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_shavian() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66640, hi: 66687, stride: 1),
    ]
    return UnicodeRangeTable(name: "Shavian", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_siddham() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 71040, hi: 71093, stride: 1), UnicodeRange(lo: 71096, hi: 71133, stride: 1),
    ]
    return UnicodeRangeTable(name: "Siddham", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_sidetic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 67904, hi: 67929, stride: 1),
    ]
    return UnicodeRangeTable(name: "Sidetic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_signwriting() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 120832, hi: 121483, stride: 1), UnicodeRange(lo: 121499, hi: 121503, stride: 1), UnicodeRange(lo: 121505, hi: 121519, stride: 1),
    ]
    return UnicodeRangeTable(name: "SignWriting", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_sinhala() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 3457, hi: 3459, stride: 1), UnicodeRange(lo: 3461, hi: 3478, stride: 1), UnicodeRange(lo: 3482, hi: 3505, stride: 1), UnicodeRange(lo: 3507, hi: 3515, stride: 1), UnicodeRange(lo: 3517, hi: 3520, stride: 3), UnicodeRange(lo: 3521, hi: 3526, stride: 1),
        UnicodeRange(lo: 3530, hi: 3535, stride: 5), UnicodeRange(lo: 3536, hi: 3540, stride: 1), UnicodeRange(lo: 3542, hi: 3544, stride: 2), UnicodeRange(lo: 3545, hi: 3551, stride: 1), UnicodeRange(lo: 3558, hi: 3567, stride: 1), UnicodeRange(lo: 3570, hi: 3572, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 70113, hi: 70132, stride: 1),
    ]
    return UnicodeRangeTable(name: "Sinhala", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_sk() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 94, hi: 96, stride: 2), UnicodeRange(lo: 168, hi: 175, stride: 7), UnicodeRange(lo: 180, hi: 184, stride: 4), UnicodeRange(lo: 706, hi: 709, stride: 1), UnicodeRange(lo: 722, hi: 735, stride: 1), UnicodeRange(lo: 741, hi: 747, stride: 1),
        UnicodeRange(lo: 749, hi: 751, stride: 2), UnicodeRange(lo: 752, hi: 767, stride: 1), UnicodeRange(lo: 885, hi: 900, stride: 15), UnicodeRange(lo: 901, hi: 2184, stride: 1283), UnicodeRange(lo: 8125, hi: 8127, stride: 2), UnicodeRange(lo: 8128, hi: 8129, stride: 1),
        UnicodeRange(lo: 8141, hi: 8143, stride: 1), UnicodeRange(lo: 8157, hi: 8159, stride: 1), UnicodeRange(lo: 8173, hi: 8175, stride: 1), UnicodeRange(lo: 8189, hi: 8190, stride: 1), UnicodeRange(lo: 12443, hi: 12444, stride: 1), UnicodeRange(lo: 42752, hi: 42774, stride: 1),
        UnicodeRange(lo: 42784, hi: 42785, stride: 1), UnicodeRange(lo: 42889, hi: 42890, stride: 1), UnicodeRange(lo: 43867, hi: 43882, stride: 15), UnicodeRange(lo: 43883, hi: 64434, stride: 20551), UnicodeRange(lo: 64435, hi: 64450, stride: 1), UnicodeRange(lo: 65342, hi: 65344, stride: 2),
        UnicodeRange(lo: 65507, hi: 65507, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 127995, hi: 127999, stride: 1),
    ]
    return UnicodeRangeTable(name: "Sk", latin_offset: 3, r16: r16, r32: r32)
}

function unicode_tables_sm() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 43, hi: 60, stride: 17), UnicodeRange(lo: 61, hi: 62, stride: 1), UnicodeRange(lo: 124, hi: 126, stride: 2), UnicodeRange(lo: 172, hi: 177, stride: 5), UnicodeRange(lo: 215, hi: 247, stride: 32), UnicodeRange(lo: 1014, hi: 1542, stride: 528),
        UnicodeRange(lo: 1543, hi: 1544, stride: 1), UnicodeRange(lo: 8260, hi: 8274, stride: 14), UnicodeRange(lo: 8314, hi: 8316, stride: 1), UnicodeRange(lo: 8330, hi: 8332, stride: 1), UnicodeRange(lo: 8472, hi: 8512, stride: 40), UnicodeRange(lo: 8513, hi: 8516, stride: 1),
        UnicodeRange(lo: 8523, hi: 8592, stride: 69), UnicodeRange(lo: 8593, hi: 8596, stride: 1), UnicodeRange(lo: 8602, hi: 8603, stride: 1), UnicodeRange(lo: 8608, hi: 8614, stride: 3), UnicodeRange(lo: 8622, hi: 8654, stride: 32), UnicodeRange(lo: 8655, hi: 8658, stride: 3),
        UnicodeRange(lo: 8660, hi: 8692, stride: 32), UnicodeRange(lo: 8693, hi: 8959, stride: 1), UnicodeRange(lo: 8992, hi: 8993, stride: 1), UnicodeRange(lo: 9084, hi: 9115, stride: 31), UnicodeRange(lo: 9116, hi: 9139, stride: 1), UnicodeRange(lo: 9180, hi: 9185, stride: 1),
        UnicodeRange(lo: 9655, hi: 9665, stride: 10), UnicodeRange(lo: 9720, hi: 9727, stride: 1), UnicodeRange(lo: 9839, hi: 10176, stride: 337), UnicodeRange(lo: 10177, hi: 10180, stride: 1), UnicodeRange(lo: 10183, hi: 10213, stride: 1), UnicodeRange(lo: 10224, hi: 10239, stride: 1),
        UnicodeRange(lo: 10496, hi: 10626, stride: 1), UnicodeRange(lo: 10649, hi: 10711, stride: 1), UnicodeRange(lo: 10716, hi: 10747, stride: 1), UnicodeRange(lo: 10750, hi: 11007, stride: 1), UnicodeRange(lo: 11056, hi: 11076, stride: 1), UnicodeRange(lo: 11079, hi: 11084, stride: 1),
        UnicodeRange(lo: 64297, hi: 65122, stride: 825), UnicodeRange(lo: 65124, hi: 65126, stride: 1), UnicodeRange(lo: 65291, hi: 65308, stride: 17), UnicodeRange(lo: 65309, hi: 65310, stride: 1), UnicodeRange(lo: 65372, hi: 65374, stride: 2), UnicodeRange(lo: 65506, hi: 65513, stride: 7),
        UnicodeRange(lo: 65514, hi: 65516, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 69006, hi: 69007, stride: 1), UnicodeRange(lo: 118512, hi: 120513, stride: 2001), UnicodeRange(lo: 120539, hi: 120571, stride: 32), UnicodeRange(lo: 120597, hi: 120629, stride: 32), UnicodeRange(lo: 120655, hi: 120687, stride: 32), UnicodeRange(lo: 120713, hi: 120745, stride: 32),
        UnicodeRange(lo: 120771, hi: 126704, stride: 5933), UnicodeRange(lo: 126705, hi: 129232, stride: 2527), UnicodeRange(lo: 129233, hi: 129240, stride: 1),
    ]
    return UnicodeRangeTable(name: "Sm", latin_offset: 5, r16: r16, r32: r32)
}

function unicode_tables_so() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 166, hi: 169, stride: 3), UnicodeRange(lo: 174, hi: 176, stride: 2), UnicodeRange(lo: 1154, hi: 1421, stride: 267), UnicodeRange(lo: 1422, hi: 1550, stride: 128), UnicodeRange(lo: 1551, hi: 1758, stride: 207), UnicodeRange(lo: 1769, hi: 1789, stride: 20),
        UnicodeRange(lo: 1790, hi: 2038, stride: 248), UnicodeRange(lo: 2554, hi: 2928, stride: 374), UnicodeRange(lo: 3059, hi: 3064, stride: 1), UnicodeRange(lo: 3066, hi: 3199, stride: 133), UnicodeRange(lo: 3407, hi: 3449, stride: 42), UnicodeRange(lo: 3841, hi: 3843, stride: 1),
        UnicodeRange(lo: 3859, hi: 3861, stride: 2), UnicodeRange(lo: 3862, hi: 3863, stride: 1), UnicodeRange(lo: 3866, hi: 3871, stride: 1), UnicodeRange(lo: 3892, hi: 3896, stride: 2), UnicodeRange(lo: 4030, hi: 4037, stride: 1), UnicodeRange(lo: 4039, hi: 4044, stride: 1),
        UnicodeRange(lo: 4046, hi: 4047, stride: 1), UnicodeRange(lo: 4053, hi: 4056, stride: 1), UnicodeRange(lo: 4254, hi: 4255, stride: 1), UnicodeRange(lo: 5008, hi: 5017, stride: 1), UnicodeRange(lo: 5741, hi: 6464, stride: 723), UnicodeRange(lo: 6622, hi: 6655, stride: 1),
        UnicodeRange(lo: 7009, hi: 7018, stride: 1), UnicodeRange(lo: 7028, hi: 7036, stride: 1), UnicodeRange(lo: 8448, hi: 8449, stride: 1), UnicodeRange(lo: 8451, hi: 8454, stride: 1), UnicodeRange(lo: 8456, hi: 8457, stride: 1), UnicodeRange(lo: 8468, hi: 8470, stride: 2),
        UnicodeRange(lo: 8471, hi: 8478, stride: 7), UnicodeRange(lo: 8479, hi: 8483, stride: 1), UnicodeRange(lo: 8485, hi: 8489, stride: 2), UnicodeRange(lo: 8494, hi: 8506, stride: 12), UnicodeRange(lo: 8507, hi: 8522, stride: 15), UnicodeRange(lo: 8524, hi: 8525, stride: 1),
        UnicodeRange(lo: 8527, hi: 8586, stride: 59), UnicodeRange(lo: 8587, hi: 8597, stride: 10), UnicodeRange(lo: 8598, hi: 8601, stride: 1), UnicodeRange(lo: 8604, hi: 8607, stride: 1), UnicodeRange(lo: 8609, hi: 8610, stride: 1), UnicodeRange(lo: 8612, hi: 8613, stride: 1),
        UnicodeRange(lo: 8615, hi: 8621, stride: 1), UnicodeRange(lo: 8623, hi: 8653, stride: 1), UnicodeRange(lo: 8656, hi: 8657, stride: 1), UnicodeRange(lo: 8659, hi: 8661, stride: 2), UnicodeRange(lo: 8662, hi: 8691, stride: 1), UnicodeRange(lo: 8960, hi: 8967, stride: 1),
        UnicodeRange(lo: 8972, hi: 8991, stride: 1), UnicodeRange(lo: 8994, hi: 9000, stride: 1), UnicodeRange(lo: 9003, hi: 9083, stride: 1), UnicodeRange(lo: 9085, hi: 9114, stride: 1), UnicodeRange(lo: 9140, hi: 9179, stride: 1), UnicodeRange(lo: 9186, hi: 9257, stride: 1),
        UnicodeRange(lo: 9280, hi: 9290, stride: 1), UnicodeRange(lo: 9372, hi: 9449, stride: 1), UnicodeRange(lo: 9472, hi: 9654, stride: 1), UnicodeRange(lo: 9656, hi: 9664, stride: 1), UnicodeRange(lo: 9666, hi: 9719, stride: 1), UnicodeRange(lo: 9728, hi: 9838, stride: 1),
        UnicodeRange(lo: 9840, hi: 10087, stride: 1), UnicodeRange(lo: 10132, hi: 10175, stride: 1), UnicodeRange(lo: 10240, hi: 10495, stride: 1), UnicodeRange(lo: 11008, hi: 11055, stride: 1), UnicodeRange(lo: 11077, hi: 11078, stride: 1), UnicodeRange(lo: 11085, hi: 11123, stride: 1),
        UnicodeRange(lo: 11126, hi: 11263, stride: 1), UnicodeRange(lo: 11493, hi: 11498, stride: 1), UnicodeRange(lo: 11856, hi: 11857, stride: 1), UnicodeRange(lo: 11904, hi: 11929, stride: 1), UnicodeRange(lo: 11931, hi: 12019, stride: 1), UnicodeRange(lo: 12032, hi: 12245, stride: 1),
        UnicodeRange(lo: 12272, hi: 12287, stride: 1), UnicodeRange(lo: 12292, hi: 12306, stride: 14), UnicodeRange(lo: 12307, hi: 12320, stride: 13), UnicodeRange(lo: 12342, hi: 12343, stride: 1), UnicodeRange(lo: 12350, hi: 12351, stride: 1), UnicodeRange(lo: 12688, hi: 12689, stride: 1),
        UnicodeRange(lo: 12694, hi: 12703, stride: 1), UnicodeRange(lo: 12736, hi: 12773, stride: 1), UnicodeRange(lo: 12783, hi: 12800, stride: 17), UnicodeRange(lo: 12801, hi: 12830, stride: 1), UnicodeRange(lo: 12842, hi: 12871, stride: 1), UnicodeRange(lo: 12880, hi: 12896, stride: 16),
        UnicodeRange(lo: 12897, hi: 12927, stride: 1), UnicodeRange(lo: 12938, hi: 12976, stride: 1), UnicodeRange(lo: 12992, hi: 13311, stride: 1), UnicodeRange(lo: 19904, hi: 19967, stride: 1), UnicodeRange(lo: 42128, hi: 42182, stride: 1), UnicodeRange(lo: 43048, hi: 43051, stride: 1),
        UnicodeRange(lo: 43062, hi: 43063, stride: 1), UnicodeRange(lo: 43065, hi: 43639, stride: 574), UnicodeRange(lo: 43640, hi: 43641, stride: 1), UnicodeRange(lo: 64451, hi: 64466, stride: 1), UnicodeRange(lo: 64832, hi: 64847, stride: 1), UnicodeRange(lo: 64912, hi: 64913, stride: 1),
        UnicodeRange(lo: 64968, hi: 64975, stride: 1), UnicodeRange(lo: 65021, hi: 65023, stride: 1), UnicodeRange(lo: 65508, hi: 65512, stride: 4), UnicodeRange(lo: 65517, hi: 65518, stride: 1), UnicodeRange(lo: 65532, hi: 65533, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 65847, hi: 65855, stride: 1), UnicodeRange(lo: 65913, hi: 65929, stride: 1), UnicodeRange(lo: 65932, hi: 65934, stride: 1), UnicodeRange(lo: 65936, hi: 65948, stride: 1), UnicodeRange(lo: 65952, hi: 66000, stride: 48), UnicodeRange(lo: 66001, hi: 66044, stride: 1),
        UnicodeRange(lo: 67703, hi: 67704, stride: 1), UnicodeRange(lo: 68296, hi: 69329, stride: 1033), UnicodeRange(lo: 69330, hi: 69336, stride: 1), UnicodeRange(lo: 71487, hi: 73685, stride: 2198), UnicodeRange(lo: 73686, hi: 73692, stride: 1), UnicodeRange(lo: 73697, hi: 73713, stride: 1),
        UnicodeRange(lo: 92988, hi: 92991, stride: 1), UnicodeRange(lo: 92997, hi: 113820, stride: 20823), UnicodeRange(lo: 117760, hi: 117999, stride: 1), UnicodeRange(lo: 118010, hi: 118012, stride: 1), UnicodeRange(lo: 118016, hi: 118451, stride: 1), UnicodeRange(lo: 118458, hi: 118480, stride: 1),
        UnicodeRange(lo: 118496, hi: 118511, stride: 1), UnicodeRange(lo: 118608, hi: 118723, stride: 1), UnicodeRange(lo: 118784, hi: 119029, stride: 1), UnicodeRange(lo: 119040, hi: 119078, stride: 1), UnicodeRange(lo: 119081, hi: 119140, stride: 1), UnicodeRange(lo: 119146, hi: 119148, stride: 1),
        UnicodeRange(lo: 119171, hi: 119172, stride: 1), UnicodeRange(lo: 119180, hi: 119209, stride: 1), UnicodeRange(lo: 119214, hi: 119274, stride: 1), UnicodeRange(lo: 119296, hi: 119361, stride: 1), UnicodeRange(lo: 119365, hi: 119552, stride: 187), UnicodeRange(lo: 119553, hi: 119638, stride: 1),
        UnicodeRange(lo: 120832, hi: 121343, stride: 1), UnicodeRange(lo: 121399, hi: 121402, stride: 1), UnicodeRange(lo: 121453, hi: 121460, stride: 1), UnicodeRange(lo: 121462, hi: 121475, stride: 1), UnicodeRange(lo: 121477, hi: 121478, stride: 1), UnicodeRange(lo: 123215, hi: 126124, stride: 2909),
        UnicodeRange(lo: 126254, hi: 126976, stride: 722), UnicodeRange(lo: 126977, hi: 127019, stride: 1), UnicodeRange(lo: 127024, hi: 127123, stride: 1), UnicodeRange(lo: 127136, hi: 127150, stride: 1), UnicodeRange(lo: 127153, hi: 127167, stride: 1), UnicodeRange(lo: 127169, hi: 127183, stride: 1),
        UnicodeRange(lo: 127185, hi: 127221, stride: 1), UnicodeRange(lo: 127245, hi: 127405, stride: 1), UnicodeRange(lo: 127462, hi: 127490, stride: 1), UnicodeRange(lo: 127504, hi: 127547, stride: 1), UnicodeRange(lo: 127552, hi: 127560, stride: 1), UnicodeRange(lo: 127568, hi: 127569, stride: 1),
        UnicodeRange(lo: 127584, hi: 127589, stride: 1), UnicodeRange(lo: 127744, hi: 127994, stride: 1), UnicodeRange(lo: 128000, hi: 128728, stride: 1), UnicodeRange(lo: 128732, hi: 128748, stride: 1), UnicodeRange(lo: 128752, hi: 128764, stride: 1), UnicodeRange(lo: 128768, hi: 128985, stride: 1),
        UnicodeRange(lo: 128992, hi: 129003, stride: 1), UnicodeRange(lo: 129008, hi: 129024, stride: 16), UnicodeRange(lo: 129025, hi: 129035, stride: 1), UnicodeRange(lo: 129040, hi: 129095, stride: 1), UnicodeRange(lo: 129104, hi: 129113, stride: 1), UnicodeRange(lo: 129120, hi: 129159, stride: 1),
        UnicodeRange(lo: 129168, hi: 129197, stride: 1), UnicodeRange(lo: 129200, hi: 129211, stride: 1), UnicodeRange(lo: 129216, hi: 129217, stride: 1), UnicodeRange(lo: 129280, hi: 129623, stride: 1), UnicodeRange(lo: 129632, hi: 129645, stride: 1), UnicodeRange(lo: 129648, hi: 129660, stride: 1),
        UnicodeRange(lo: 129664, hi: 129674, stride: 1), UnicodeRange(lo: 129678, hi: 129734, stride: 1), UnicodeRange(lo: 129736, hi: 129741, stride: 5), UnicodeRange(lo: 129742, hi: 129756, stride: 1), UnicodeRange(lo: 129759, hi: 129770, stride: 1), UnicodeRange(lo: 129775, hi: 129784, stride: 1),
        UnicodeRange(lo: 129792, hi: 129938, stride: 1), UnicodeRange(lo: 129940, hi: 130031, stride: 1), UnicodeRange(lo: 130042, hi: 130042, stride: 1),
    ]
    return UnicodeRangeTable(name: "So", latin_offset: 2, r16: r16, r32: r32)
}

function unicode_tables_soft_dotted() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 105, hi: 106, stride: 1), UnicodeRange(lo: 303, hi: 585, stride: 282), UnicodeRange(lo: 616, hi: 669, stride: 53), UnicodeRange(lo: 690, hi: 1011, stride: 321), UnicodeRange(lo: 1110, hi: 1112, stride: 2), UnicodeRange(lo: 7522, hi: 7574, stride: 52),
        UnicodeRange(lo: 7588, hi: 7592, stride: 4), UnicodeRange(lo: 7725, hi: 7883, stride: 158), UnicodeRange(lo: 8305, hi: 8520, stride: 215), UnicodeRange(lo: 8521, hi: 11388, stride: 2867),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 119842, hi: 119843, stride: 1), UnicodeRange(lo: 119894, hi: 119895, stride: 1), UnicodeRange(lo: 119946, hi: 119947, stride: 1), UnicodeRange(lo: 119998, hi: 119999, stride: 1), UnicodeRange(lo: 120050, hi: 120051, stride: 1), UnicodeRange(lo: 120102, hi: 120103, stride: 1),
        UnicodeRange(lo: 120154, hi: 120155, stride: 1), UnicodeRange(lo: 120206, hi: 120207, stride: 1), UnicodeRange(lo: 120258, hi: 120259, stride: 1), UnicodeRange(lo: 120310, hi: 120311, stride: 1), UnicodeRange(lo: 120362, hi: 120363, stride: 1), UnicodeRange(lo: 120414, hi: 120415, stride: 1),
        UnicodeRange(lo: 120466, hi: 120467, stride: 1), UnicodeRange(lo: 122650, hi: 122956, stride: 306), UnicodeRange(lo: 122957, hi: 122984, stride: 27),
    ]
    return UnicodeRangeTable(name: "Soft_Dotted", latin_offset: 1, r16: r16, r32: r32)
}

function unicode_tables_sogdian() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 69424, hi: 69465, stride: 1),
    ]
    return UnicodeRangeTable(name: "Sogdian", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_sora_sompeng() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 69840, hi: 69864, stride: 1), UnicodeRange(lo: 69872, hi: 69881, stride: 1),
    ]
    return UnicodeRangeTable(name: "Sora_Sompeng", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_soyombo() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 72272, hi: 72354, stride: 1),
    ]
    return UnicodeRangeTable(name: "Soyombo", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_sundanese() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 7040, hi: 7103, stride: 1), UnicodeRange(lo: 7360, hi: 7367, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Sundanese", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_sunuwar() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 72640, hi: 72673, stride: 1), UnicodeRange(lo: 72688, hi: 72697, stride: 1),
    ]
    return UnicodeRangeTable(name: "Sunuwar", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_syloti_nagri() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 43008, hi: 43052, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Syloti_Nagri", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_syriac() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 1792, hi: 1805, stride: 1), UnicodeRange(lo: 1807, hi: 1866, stride: 1), UnicodeRange(lo: 1869, hi: 1871, stride: 1), UnicodeRange(lo: 2144, hi: 2154, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Syriac", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_tagalog() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 5888, hi: 5909, stride: 1), UnicodeRange(lo: 5919, hi: 5919, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Tagalog", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_tagbanwa() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 5984, hi: 5996, stride: 1), UnicodeRange(lo: 5998, hi: 6000, stride: 1), UnicodeRange(lo: 6002, hi: 6003, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Tagbanwa", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_tai_le() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 6480, hi: 6509, stride: 1), UnicodeRange(lo: 6512, hi: 6516, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Tai_Le", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_tai_tham() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 6688, hi: 6750, stride: 1), UnicodeRange(lo: 6752, hi: 6780, stride: 1), UnicodeRange(lo: 6783, hi: 6793, stride: 1), UnicodeRange(lo: 6800, hi: 6809, stride: 1), UnicodeRange(lo: 6816, hi: 6829, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Tai_Tham", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_tai_viet() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 43648, hi: 43714, stride: 1), UnicodeRange(lo: 43739, hi: 43743, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Tai_Viet", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_tai_yo() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 124608, hi: 124638, stride: 1), UnicodeRange(lo: 124640, hi: 124661, stride: 1), UnicodeRange(lo: 124670, hi: 124671, stride: 1),
    ]
    return UnicodeRangeTable(name: "Tai_Yo", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_takri() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 71296, hi: 71353, stride: 1), UnicodeRange(lo: 71360, hi: 71369, stride: 1),
    ]
    return UnicodeRangeTable(name: "Takri", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_tamil() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 2946, hi: 2947, stride: 1), UnicodeRange(lo: 2949, hi: 2954, stride: 1), UnicodeRange(lo: 2958, hi: 2960, stride: 1), UnicodeRange(lo: 2962, hi: 2965, stride: 1), UnicodeRange(lo: 2969, hi: 2970, stride: 1), UnicodeRange(lo: 2972, hi: 2974, stride: 2),
        UnicodeRange(lo: 2975, hi: 2979, stride: 4), UnicodeRange(lo: 2980, hi: 2984, stride: 4), UnicodeRange(lo: 2985, hi: 2986, stride: 1), UnicodeRange(lo: 2990, hi: 3001, stride: 1), UnicodeRange(lo: 3006, hi: 3010, stride: 1), UnicodeRange(lo: 3014, hi: 3016, stride: 1),
        UnicodeRange(lo: 3018, hi: 3021, stride: 1), UnicodeRange(lo: 3024, hi: 3031, stride: 7), UnicodeRange(lo: 3046, hi: 3066, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 73664, hi: 73713, stride: 1), UnicodeRange(lo: 73727, hi: 73727, stride: 1),
    ]
    return UnicodeRangeTable(name: "Tamil", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_tangsa() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 92784, hi: 92862, stride: 1), UnicodeRange(lo: 92864, hi: 92873, stride: 1),
    ]
    return UnicodeRangeTable(name: "Tangsa", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_tangut() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 94176, hi: 94208, stride: 32), UnicodeRange(lo: 94209, hi: 101119, stride: 1), UnicodeRange(lo: 101632, hi: 101662, stride: 1), UnicodeRange(lo: 101760, hi: 101874, stride: 1),
    ]
    return UnicodeRangeTable(name: "Tangut", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_telugu() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 3072, hi: 3084, stride: 1), UnicodeRange(lo: 3086, hi: 3088, stride: 1), UnicodeRange(lo: 3090, hi: 3112, stride: 1), UnicodeRange(lo: 3114, hi: 3129, stride: 1), UnicodeRange(lo: 3132, hi: 3140, stride: 1), UnicodeRange(lo: 3142, hi: 3144, stride: 1),
        UnicodeRange(lo: 3146, hi: 3149, stride: 1), UnicodeRange(lo: 3157, hi: 3158, stride: 1), UnicodeRange(lo: 3160, hi: 3162, stride: 1), UnicodeRange(lo: 3164, hi: 3165, stride: 1), UnicodeRange(lo: 3168, hi: 3171, stride: 1), UnicodeRange(lo: 3174, hi: 3183, stride: 1),
        UnicodeRange(lo: 3191, hi: 3199, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Telugu", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_terminal_punctuation() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 33, hi: 44, stride: 11), UnicodeRange(lo: 46, hi: 58, stride: 12), UnicodeRange(lo: 59, hi: 63, stride: 4), UnicodeRange(lo: 894, hi: 903, stride: 9), UnicodeRange(lo: 1417, hi: 1475, stride: 58), UnicodeRange(lo: 1548, hi: 1563, stride: 15),
        UnicodeRange(lo: 1565, hi: 1567, stride: 1), UnicodeRange(lo: 1748, hi: 1792, stride: 44), UnicodeRange(lo: 1793, hi: 1802, stride: 1), UnicodeRange(lo: 1804, hi: 2040, stride: 236), UnicodeRange(lo: 2041, hi: 2096, stride: 55), UnicodeRange(lo: 2097, hi: 2101, stride: 1),
        UnicodeRange(lo: 2103, hi: 2110, stride: 1), UnicodeRange(lo: 2142, hi: 2404, stride: 262), UnicodeRange(lo: 2405, hi: 3674, stride: 1269), UnicodeRange(lo: 3675, hi: 3848, stride: 173), UnicodeRange(lo: 3853, hi: 3858, stride: 1), UnicodeRange(lo: 4170, hi: 4171, stride: 1),
        UnicodeRange(lo: 4961, hi: 4968, stride: 1), UnicodeRange(lo: 5742, hi: 5867, stride: 125), UnicodeRange(lo: 5868, hi: 5869, stride: 1), UnicodeRange(lo: 5941, hi: 5942, stride: 1), UnicodeRange(lo: 6100, hi: 6102, stride: 1), UnicodeRange(lo: 6106, hi: 6146, stride: 40),
        UnicodeRange(lo: 6147, hi: 6149, stride: 1), UnicodeRange(lo: 6152, hi: 6153, stride: 1), UnicodeRange(lo: 6468, hi: 6469, stride: 1), UnicodeRange(lo: 6824, hi: 6827, stride: 1), UnicodeRange(lo: 6990, hi: 6991, stride: 1), UnicodeRange(lo: 7002, hi: 7003, stride: 1),
        UnicodeRange(lo: 7005, hi: 7007, stride: 1), UnicodeRange(lo: 7037, hi: 7039, stride: 1), UnicodeRange(lo: 7227, hi: 7231, stride: 1), UnicodeRange(lo: 7294, hi: 7295, stride: 1), UnicodeRange(lo: 8228, hi: 8252, stride: 24), UnicodeRange(lo: 8253, hi: 8263, stride: 10),
        UnicodeRange(lo: 8264, hi: 8265, stride: 1), UnicodeRange(lo: 11513, hi: 11515, stride: 1), UnicodeRange(lo: 11822, hi: 11836, stride: 14), UnicodeRange(lo: 11841, hi: 11852, stride: 11), UnicodeRange(lo: 11854, hi: 11855, stride: 1), UnicodeRange(lo: 11859, hi: 11860, stride: 1),
        UnicodeRange(lo: 12289, hi: 12290, stride: 1), UnicodeRange(lo: 42238, hi: 42239, stride: 1), UnicodeRange(lo: 42509, hi: 42511, stride: 1), UnicodeRange(lo: 42739, hi: 42743, stride: 1), UnicodeRange(lo: 43126, hi: 43127, stride: 1), UnicodeRange(lo: 43214, hi: 43215, stride: 1),
        UnicodeRange(lo: 43311, hi: 43463, stride: 152), UnicodeRange(lo: 43464, hi: 43465, stride: 1), UnicodeRange(lo: 43613, hi: 43615, stride: 1), UnicodeRange(lo: 43743, hi: 43760, stride: 17), UnicodeRange(lo: 43761, hi: 44011, stride: 250), UnicodeRange(lo: 65042, hi: 65045, stride: 3),
        UnicodeRange(lo: 65046, hi: 65104, stride: 58), UnicodeRange(lo: 65105, hi: 65106, stride: 1), UnicodeRange(lo: 65108, hi: 65111, stride: 1), UnicodeRange(lo: 65281, hi: 65292, stride: 11), UnicodeRange(lo: 65294, hi: 65306, stride: 12), UnicodeRange(lo: 65307, hi: 65311, stride: 4),
        UnicodeRange(lo: 65377, hi: 65380, stride: 3),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66463, hi: 66512, stride: 49), UnicodeRange(lo: 67671, hi: 67871, stride: 200), UnicodeRange(lo: 68182, hi: 68183, stride: 1), UnicodeRange(lo: 68336, hi: 68341, stride: 1), UnicodeRange(lo: 68410, hi: 68415, stride: 1), UnicodeRange(lo: 68505, hi: 68508, stride: 1),
        UnicodeRange(lo: 69461, hi: 69465, stride: 1), UnicodeRange(lo: 69510, hi: 69513, stride: 1), UnicodeRange(lo: 69703, hi: 69709, stride: 1), UnicodeRange(lo: 69822, hi: 69825, stride: 1), UnicodeRange(lo: 69953, hi: 69955, stride: 1), UnicodeRange(lo: 70085, hi: 70086, stride: 1),
        UnicodeRange(lo: 70093, hi: 70110, stride: 17), UnicodeRange(lo: 70111, hi: 70200, stride: 89), UnicodeRange(lo: 70201, hi: 70204, stride: 1), UnicodeRange(lo: 70313, hi: 70612, stride: 299), UnicodeRange(lo: 70613, hi: 70731, stride: 118), UnicodeRange(lo: 70732, hi: 70733, stride: 1),
        UnicodeRange(lo: 70746, hi: 70747, stride: 1), UnicodeRange(lo: 71106, hi: 71109, stride: 1), UnicodeRange(lo: 71113, hi: 71127, stride: 1), UnicodeRange(lo: 71233, hi: 71234, stride: 1), UnicodeRange(lo: 71484, hi: 71486, stride: 1), UnicodeRange(lo: 72004, hi: 72006, stride: 2),
        UnicodeRange(lo: 72258, hi: 72259, stride: 1), UnicodeRange(lo: 72347, hi: 72348, stride: 1), UnicodeRange(lo: 72353, hi: 72354, stride: 1), UnicodeRange(lo: 72769, hi: 72771, stride: 1), UnicodeRange(lo: 72817, hi: 73463, stride: 646), UnicodeRange(lo: 73464, hi: 73539, stride: 75),
        UnicodeRange(lo: 73540, hi: 74864, stride: 1324), UnicodeRange(lo: 74865, hi: 74868, stride: 1), UnicodeRange(lo: 92782, hi: 92783, stride: 1), UnicodeRange(lo: 92917, hi: 92983, stride: 66), UnicodeRange(lo: 92984, hi: 92985, stride: 1), UnicodeRange(lo: 92996, hi: 93550, stride: 554),
        UnicodeRange(lo: 93551, hi: 93847, stride: 296), UnicodeRange(lo: 93848, hi: 113823, stride: 19975), UnicodeRange(lo: 121479, hi: 121482, stride: 1),
    ]
    return UnicodeRangeTable(name: "Terminal_Punctuation", latin_offset: 3, r16: r16, r32: r32)
}

function unicode_tables_thaana() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 1920, hi: 1969, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Thaana", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_thai() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 3585, hi: 3642, stride: 1), UnicodeRange(lo: 3648, hi: 3675, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Thai", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_tibetan() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 3840, hi: 3911, stride: 1), UnicodeRange(lo: 3913, hi: 3948, stride: 1), UnicodeRange(lo: 3953, hi: 3991, stride: 1), UnicodeRange(lo: 3993, hi: 4028, stride: 1), UnicodeRange(lo: 4030, hi: 4044, stride: 1), UnicodeRange(lo: 4046, hi: 4052, stride: 1),
        UnicodeRange(lo: 4057, hi: 4058, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Tibetan", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_tifinagh() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 11568, hi: 11623, stride: 1), UnicodeRange(lo: 11631, hi: 11632, stride: 1), UnicodeRange(lo: 11647, hi: 11647, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Tifinagh", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_tirhuta() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 70784, hi: 70855, stride: 1), UnicodeRange(lo: 70864, hi: 70873, stride: 1),
    ]
    return UnicodeRangeTable(name: "Tirhuta", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_todhri() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 67008, hi: 67059, stride: 1),
    ]
    return UnicodeRangeTable(name: "Todhri", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_tolong_siki() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 73136, hi: 73179, stride: 1), UnicodeRange(lo: 73184, hi: 73193, stride: 1),
    ]
    return UnicodeRangeTable(name: "Tolong_Siki", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_toto() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 123536, hi: 123566, stride: 1),
    ]
    return UnicodeRangeTable(name: "Toto", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_tulu_tigalari() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 70528, hi: 70537, stride: 1), UnicodeRange(lo: 70539, hi: 70542, stride: 3), UnicodeRange(lo: 70544, hi: 70581, stride: 1), UnicodeRange(lo: 70583, hi: 70592, stride: 1), UnicodeRange(lo: 70594, hi: 70597, stride: 3), UnicodeRange(lo: 70599, hi: 70602, stride: 1),
        UnicodeRange(lo: 70604, hi: 70613, stride: 1), UnicodeRange(lo: 70615, hi: 70616, stride: 1), UnicodeRange(lo: 70625, hi: 70626, stride: 1),
    ]
    return UnicodeRangeTable(name: "Tulu_Tigalari", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_ugaritic() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66432, hi: 66461, stride: 1), UnicodeRange(lo: 66463, hi: 66463, stride: 1),
    ]
    return UnicodeRangeTable(name: "Ugaritic", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_unified_ideograph() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 13312, hi: 19903, stride: 1), UnicodeRange(lo: 19968, hi: 40959, stride: 1), UnicodeRange(lo: 64014, hi: 64015, stride: 1), UnicodeRange(lo: 64017, hi: 64019, stride: 2), UnicodeRange(lo: 64020, hi: 64031, stride: 11), UnicodeRange(lo: 64033, hi: 64035, stride: 2),
        UnicodeRange(lo: 64036, hi: 64039, stride: 3), UnicodeRange(lo: 64040, hi: 64041, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 131072, hi: 173791, stride: 1), UnicodeRange(lo: 173824, hi: 178205, stride: 1), UnicodeRange(lo: 178208, hi: 183981, stride: 1), UnicodeRange(lo: 183984, hi: 191456, stride: 1), UnicodeRange(lo: 191472, hi: 192093, stride: 1), UnicodeRange(lo: 196608, hi: 201546, stride: 1),
        UnicodeRange(lo: 201552, hi: 210041, stride: 1),
    ]
    return UnicodeRangeTable(name: "Unified_Ideograph", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_vai() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 42240, hi: 42539, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Vai", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_variation_selector() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 6155, hi: 6157, stride: 1), UnicodeRange(lo: 6159, hi: 65024, stride: 58865), UnicodeRange(lo: 65025, hi: 65039, stride: 1),
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 917760, hi: 917999, stride: 1),
    ]
    return UnicodeRangeTable(name: "Variation_Selector", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_vithkuqi() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 66928, hi: 66938, stride: 1), UnicodeRange(lo: 66940, hi: 66954, stride: 1), UnicodeRange(lo: 66956, hi: 66962, stride: 1), UnicodeRange(lo: 66964, hi: 66965, stride: 1), UnicodeRange(lo: 66967, hi: 66977, stride: 1), UnicodeRange(lo: 66979, hi: 66993, stride: 1),
        UnicodeRange(lo: 66995, hi: 67001, stride: 1), UnicodeRange(lo: 67003, hi: 67004, stride: 1),
    ]
    return UnicodeRangeTable(name: "Vithkuqi", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_wancho() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 123584, hi: 123641, stride: 1), UnicodeRange(lo: 123647, hi: 123647, stride: 1),
    ]
    return UnicodeRangeTable(name: "Wancho", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_warang_citi() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 71840, hi: 71922, stride: 1), UnicodeRange(lo: 71935, hi: 71935, stride: 1),
    ]
    return UnicodeRangeTable(name: "Warang_Citi", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_white_space() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 9, hi: 13, stride: 1), UnicodeRange(lo: 32, hi: 133, stride: 101), UnicodeRange(lo: 160, hi: 5760, stride: 5600), UnicodeRange(lo: 8192, hi: 8202, stride: 1), UnicodeRange(lo: 8232, hi: 8233, stride: 1), UnicodeRange(lo: 8239, hi: 8287, stride: 48),
        UnicodeRange(lo: 12288, hi: 12288, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "White_Space", latin_offset: 2, r16: r16, r32: r32)
}

function unicode_tables_yezidi() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 69248, hi: 69289, stride: 1), UnicodeRange(lo: 69291, hi: 69293, stride: 1), UnicodeRange(lo: 69296, hi: 69297, stride: 1),
    ]
    return UnicodeRangeTable(name: "Yezidi", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_yi() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 40960, hi: 42124, stride: 1), UnicodeRange(lo: 42128, hi: 42182, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Yi", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_z() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 32, hi: 160, stride: 128), UnicodeRange(lo: 5760, hi: 8192, stride: 2432), UnicodeRange(lo: 8193, hi: 8202, stride: 1), UnicodeRange(lo: 8232, hi: 8233, stride: 1), UnicodeRange(lo: 8239, hi: 8287, stride: 48), UnicodeRange(lo: 12288, hi: 12288, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Z", latin_offset: 1, r16: r16, r32: r32)
}

function unicode_tables_zanabazar_square() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
    ]
    let r32: [UnicodeRange] = [
        UnicodeRange(lo: 72192, hi: 72263, stride: 1),
    ]
    return UnicodeRangeTable(name: "Zanabazar_Square", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_zl() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 8232, hi: 8232, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Zl", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_zp() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 8233, hi: 8233, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Zp", latin_offset: 0, r16: r16, r32: r32)
}

function unicode_tables_zs() -> UnicodeRangeTable {
    let r16: [UnicodeRange] = [
        UnicodeRange(lo: 32, hi: 160, stride: 128), UnicodeRange(lo: 5760, hi: 8192, stride: 2432), UnicodeRange(lo: 8193, hi: 8202, stride: 1), UnicodeRange(lo: 8239, hi: 8287, stride: 48), UnicodeRange(lo: 12288, hi: 12288, stride: 1),
    ]
    let r32: [UnicodeRange] = [
    ]
    return UnicodeRangeTable(name: "Zs", latin_offset: 1, r16: r16, r32: r32)
}

function unicode_tables_names() -> [string] {
    return [
        "ASCII_Hex_Digit", "Adlam", "Ahom", "Anatolian_Hieroglyphs", "Arabic", "Armenian", "Avestan", "Balinese",
        "Bamum", "Bassa_Vah", "Batak", "Bengali", "Beria_Erfe", "Bhaiksuki", "Bidi_Control", "Bopomofo",
        "Brahmi", "Braille", "Buginese", "Buhid", "C", "Canadian_Aboriginal", "Carian", "Caucasian_Albanian",
        "Cc", "Cf", "Chakma", "Cham", "Cherokee", "Chorasmian", "Cn", "Co",
        "Common", "Coptic", "Cs", "Cuneiform", "Cypriot", "Cypro_Minoan", "Cyrillic", "Dash",
        "Deprecated", "Deseret", "Devanagari", "Diacritic", "Dives_Akuru", "Dogra", "Duployan", "Egyptian_Hieroglyphs",
        "Elbasan", "Elymaic", "Ethiopic", "Extender", "Garay", "Georgian", "Glagolitic", "Gothic",
        "Grantha", "Greek", "Gujarati", "Gunjala_Gondi", "Gurmukhi", "Gurung_Khema", "Han", "Hangul",
        "Hanifi_Rohingya", "Hanunoo", "Hatran", "Hebrew", "Hex_Digit", "Hiragana", "Hyphen", "IDS_Binary_Operator",
        "IDS_Trinary_Operator", "IDS_Unary_Operator", "ID_Compat_Math_Continue", "ID_Compat_Math_Start", "Ideographic", "Imperial_Aramaic", "Inherited", "Inscriptional_Pahlavi",
        "Inscriptional_Parthian", "Javanese", "Join_Control", "Kaithi", "Kannada", "Katakana", "Kawi", "Kayah_Li",
        "Kharoshthi", "Khitan_Small_Script", "Khmer", "Khojki", "Khudawadi", "Kirat_Rai", "L", "LC",
        "Lao", "Latin", "Lepcha", "Limbu", "Linear_A", "Linear_B", "Lisu", "Ll",
        "Lm", "Lo", "Logical_Order_Exception", "Lt", "Lu", "Lycian", "Lydian", "M",
        "Mahajani", "Makasar", "Malayalam", "Mandaic", "Manichaean", "Marchen", "Masaram_Gondi", "Mc",
        "Me", "Medefaidrin", "Meetei_Mayek", "Mende_Kikakui", "Meroitic_Cursive", "Meroitic_Hieroglyphs", "Miao", "Mn",
        "Modi", "Modifier_Combining_Mark", "Mongolian", "Mro", "Multani", "Myanmar", "N", "Nabataean",
        "Nag_Mundari", "Nandinagari", "Nd", "New_Tai_Lue", "Newa", "Nko", "Nl", "No",
        "Noncharacter_Code_Point", "Nushu", "Nyiakeng_Puachue_Hmong", "Ogham", "Ol_Chiki", "Ol_Onal", "Old_Hungarian", "Old_Italic",
        "Old_North_Arabian", "Old_Permic", "Old_Persian", "Old_Sogdian", "Old_South_Arabian", "Old_Turkic", "Old_Uyghur", "Oriya",
        "Osage", "Osmanya", "Other_Alphabetic", "Other_Default_Ignorable_Code_Point", "Other_Grapheme_Extend", "Other_ID_Continue", "Other_ID_Start", "Other_Lowercase",
        "Other_Math", "Other_Uppercase", "P", "Pahawh_Hmong", "Palmyrene", "Pattern_Syntax", "Pattern_White_Space", "Pau_Cin_Hau",
        "Pc", "Pd", "Pe", "Pf", "Phags_Pa", "Phoenician", "Pi", "Po",
        "Prepended_Concatenation_Mark", "Ps", "Psalter_Pahlavi", "Quotation_Mark", "Radical", "Regional_Indicator", "Rejang", "Runic",
        "S", "Samaritan", "Saurashtra", "Sc", "Sentence_Terminal", "Sharada", "Shavian", "Siddham",
        "Sidetic", "SignWriting", "Sinhala", "Sk", "Sm", "So", "Soft_Dotted", "Sogdian",
        "Sora_Sompeng", "Soyombo", "Sundanese", "Sunuwar", "Syloti_Nagri", "Syriac", "Tagalog", "Tagbanwa",
        "Tai_Le", "Tai_Tham", "Tai_Viet", "Tai_Yo", "Takri", "Tamil", "Tangsa", "Tangut",
        "Telugu", "Terminal_Punctuation", "Thaana", "Thai", "Tibetan", "Tifinagh", "Tirhuta", "Todhri",
        "Tolong_Siki", "Toto", "Tulu_Tigalari", "Ugaritic", "Unified_Ideograph", "Vai", "Variation_Selector", "Vithkuqi",
        "Wancho", "Warang_Citi", "White_Space", "Yezidi", "Yi", "Z", "Zanabazar_Square", "Zl",
        "Zp", "Zs",
    ]
}

function unicode_tables_find(name: string) -> Option<UnicodeRangeTable> {
    if name == "ASCII_Hex_Digit" then { return Option.some(value: unicode_tables_ascii_hex_digit()) }
    if name == "Adlam" then { return Option.some(value: unicode_tables_adlam()) }
    if name == "Ahom" then { return Option.some(value: unicode_tables_ahom()) }
    if name == "Anatolian_Hieroglyphs" then { return Option.some(value: unicode_tables_anatolian_hieroglyphs()) }
    if name == "Arabic" then { return Option.some(value: unicode_tables_arabic()) }
    if name == "Armenian" then { return Option.some(value: unicode_tables_armenian()) }
    if name == "Avestan" then { return Option.some(value: unicode_tables_avestan()) }
    if name == "Balinese" then { return Option.some(value: unicode_tables_balinese()) }
    if name == "Bamum" then { return Option.some(value: unicode_tables_bamum()) }
    if name == "Bassa_Vah" then { return Option.some(value: unicode_tables_bassa_vah()) }
    if name == "Batak" then { return Option.some(value: unicode_tables_batak()) }
    if name == "Bengali" then { return Option.some(value: unicode_tables_bengali()) }
    if name == "Beria_Erfe" then { return Option.some(value: unicode_tables_beria_erfe()) }
    if name == "Bhaiksuki" then { return Option.some(value: unicode_tables_bhaiksuki()) }
    if name == "Bidi_Control" then { return Option.some(value: unicode_tables_bidi_control()) }
    if name == "Bopomofo" then { return Option.some(value: unicode_tables_bopomofo()) }
    if name == "Brahmi" then { return Option.some(value: unicode_tables_brahmi()) }
    if name == "Braille" then { return Option.some(value: unicode_tables_braille()) }
    if name == "Buginese" then { return Option.some(value: unicode_tables_buginese()) }
    if name == "Buhid" then { return Option.some(value: unicode_tables_buhid()) }
    if name == "C" then { return Option.some(value: unicode_tables_c()) }
    if name == "Canadian_Aboriginal" then { return Option.some(value: unicode_tables_canadian_aboriginal()) }
    if name == "Carian" then { return Option.some(value: unicode_tables_carian()) }
    if name == "Caucasian_Albanian" then { return Option.some(value: unicode_tables_caucasian_albanian()) }
    if name == "Cc" then { return Option.some(value: unicode_tables_cc()) }
    if name == "Cf" then { return Option.some(value: unicode_tables_cf()) }
    if name == "Chakma" then { return Option.some(value: unicode_tables_chakma()) }
    if name == "Cham" then { return Option.some(value: unicode_tables_cham()) }
    if name == "Cherokee" then { return Option.some(value: unicode_tables_cherokee()) }
    if name == "Chorasmian" then { return Option.some(value: unicode_tables_chorasmian()) }
    if name == "Cn" then { return Option.some(value: unicode_tables_cn()) }
    if name == "Co" then { return Option.some(value: unicode_tables_co()) }
    if name == "Common" then { return Option.some(value: unicode_tables_common()) }
    if name == "Coptic" then { return Option.some(value: unicode_tables_coptic()) }
    if name == "Cs" then { return Option.some(value: unicode_tables_cs()) }
    if name == "Cuneiform" then { return Option.some(value: unicode_tables_cuneiform()) }
    if name == "Cypriot" then { return Option.some(value: unicode_tables_cypriot()) }
    if name == "Cypro_Minoan" then { return Option.some(value: unicode_tables_cypro_minoan()) }
    if name == "Cyrillic" then { return Option.some(value: unicode_tables_cyrillic()) }
    if name == "Dash" then { return Option.some(value: unicode_tables_dash()) }
    if name == "Deprecated" then { return Option.some(value: unicode_tables_deprecated()) }
    if name == "Deseret" then { return Option.some(value: unicode_tables_deseret()) }
    if name == "Devanagari" then { return Option.some(value: unicode_tables_devanagari()) }
    if name == "Diacritic" then { return Option.some(value: unicode_tables_diacritic()) }
    if name == "Dives_Akuru" then { return Option.some(value: unicode_tables_dives_akuru()) }
    if name == "Dogra" then { return Option.some(value: unicode_tables_dogra()) }
    if name == "Duployan" then { return Option.some(value: unicode_tables_duployan()) }
    if name == "Egyptian_Hieroglyphs" then { return Option.some(value: unicode_tables_egyptian_hieroglyphs()) }
    if name == "Elbasan" then { return Option.some(value: unicode_tables_elbasan()) }
    if name == "Elymaic" then { return Option.some(value: unicode_tables_elymaic()) }
    if name == "Ethiopic" then { return Option.some(value: unicode_tables_ethiopic()) }
    if name == "Extender" then { return Option.some(value: unicode_tables_extender()) }
    if name == "Garay" then { return Option.some(value: unicode_tables_garay()) }
    if name == "Georgian" then { return Option.some(value: unicode_tables_georgian()) }
    if name == "Glagolitic" then { return Option.some(value: unicode_tables_glagolitic()) }
    if name == "Gothic" then { return Option.some(value: unicode_tables_gothic()) }
    if name == "Grantha" then { return Option.some(value: unicode_tables_grantha()) }
    if name == "Greek" then { return Option.some(value: unicode_tables_greek()) }
    if name == "Gujarati" then { return Option.some(value: unicode_tables_gujarati()) }
    if name == "Gunjala_Gondi" then { return Option.some(value: unicode_tables_gunjala_gondi()) }
    if name == "Gurmukhi" then { return Option.some(value: unicode_tables_gurmukhi()) }
    if name == "Gurung_Khema" then { return Option.some(value: unicode_tables_gurung_khema()) }
    if name == "Han" then { return Option.some(value: unicode_tables_han()) }
    if name == "Hangul" then { return Option.some(value: unicode_tables_hangul()) }
    if name == "Hanifi_Rohingya" then { return Option.some(value: unicode_tables_hanifi_rohingya()) }
    if name == "Hanunoo" then { return Option.some(value: unicode_tables_hanunoo()) }
    if name == "Hatran" then { return Option.some(value: unicode_tables_hatran()) }
    if name == "Hebrew" then { return Option.some(value: unicode_tables_hebrew()) }
    if name == "Hex_Digit" then { return Option.some(value: unicode_tables_hex_digit()) }
    if name == "Hiragana" then { return Option.some(value: unicode_tables_hiragana()) }
    if name == "Hyphen" then { return Option.some(value: unicode_tables_hyphen()) }
    if name == "IDS_Binary_Operator" then { return Option.some(value: unicode_tables_ids_binary_operator()) }
    if name == "IDS_Trinary_Operator" then { return Option.some(value: unicode_tables_ids_trinary_operator()) }
    if name == "IDS_Unary_Operator" then { return Option.some(value: unicode_tables_ids_unary_operator()) }
    if name == "ID_Compat_Math_Continue" then { return Option.some(value: unicode_tables_id_compat_math_continue()) }
    if name == "ID_Compat_Math_Start" then { return Option.some(value: unicode_tables_id_compat_math_start()) }
    if name == "Ideographic" then { return Option.some(value: unicode_tables_ideographic()) }
    if name == "Imperial_Aramaic" then { return Option.some(value: unicode_tables_imperial_aramaic()) }
    if name == "Inherited" then { return Option.some(value: unicode_tables_inherited()) }
    if name == "Inscriptional_Pahlavi" then { return Option.some(value: unicode_tables_inscriptional_pahlavi()) }
    if name == "Inscriptional_Parthian" then { return Option.some(value: unicode_tables_inscriptional_parthian()) }
    if name == "Javanese" then { return Option.some(value: unicode_tables_javanese()) }
    if name == "Join_Control" then { return Option.some(value: unicode_tables_join_control()) }
    if name == "Kaithi" then { return Option.some(value: unicode_tables_kaithi()) }
    if name == "Kannada" then { return Option.some(value: unicode_tables_kannada()) }
    if name == "Katakana" then { return Option.some(value: unicode_tables_katakana()) }
    if name == "Kawi" then { return Option.some(value: unicode_tables_kawi()) }
    if name == "Kayah_Li" then { return Option.some(value: unicode_tables_kayah_li()) }
    if name == "Kharoshthi" then { return Option.some(value: unicode_tables_kharoshthi()) }
    if name == "Khitan_Small_Script" then { return Option.some(value: unicode_tables_khitan_small_script()) }
    if name == "Khmer" then { return Option.some(value: unicode_tables_khmer()) }
    if name == "Khojki" then { return Option.some(value: unicode_tables_khojki()) }
    if name == "Khudawadi" then { return Option.some(value: unicode_tables_khudawadi()) }
    if name == "Kirat_Rai" then { return Option.some(value: unicode_tables_kirat_rai()) }
    if name == "L" then { return Option.some(value: unicode_tables_l()) }
    if name == "LC" then { return Option.some(value: unicode_tables_lc()) }
    if name == "Lao" then { return Option.some(value: unicode_tables_lao()) }
    if name == "Latin" then { return Option.some(value: unicode_tables_latin()) }
    if name == "Lepcha" then { return Option.some(value: unicode_tables_lepcha()) }
    if name == "Limbu" then { return Option.some(value: unicode_tables_limbu()) }
    if name == "Linear_A" then { return Option.some(value: unicode_tables_linear_a()) }
    if name == "Linear_B" then { return Option.some(value: unicode_tables_linear_b()) }
    if name == "Lisu" then { return Option.some(value: unicode_tables_lisu()) }
    if name == "Ll" then { return Option.some(value: unicode_tables_ll()) }
    if name == "Lm" then { return Option.some(value: unicode_tables_lm()) }
    if name == "Lo" then { return Option.some(value: unicode_tables_lo()) }
    if name == "Logical_Order_Exception" then { return Option.some(value: unicode_tables_logical_order_exception()) }
    if name == "Lt" then { return Option.some(value: unicode_tables_lt()) }
    if name == "Lu" then { return Option.some(value: unicode_tables_lu()) }
    if name == "Lycian" then { return Option.some(value: unicode_tables_lycian()) }
    if name == "Lydian" then { return Option.some(value: unicode_tables_lydian()) }
    if name == "M" then { return Option.some(value: unicode_tables_m()) }
    if name == "Mahajani" then { return Option.some(value: unicode_tables_mahajani()) }
    if name == "Makasar" then { return Option.some(value: unicode_tables_makasar()) }
    if name == "Malayalam" then { return Option.some(value: unicode_tables_malayalam()) }
    if name == "Mandaic" then { return Option.some(value: unicode_tables_mandaic()) }
    if name == "Manichaean" then { return Option.some(value: unicode_tables_manichaean()) }
    if name == "Marchen" then { return Option.some(value: unicode_tables_marchen()) }
    if name == "Masaram_Gondi" then { return Option.some(value: unicode_tables_masaram_gondi()) }
    if name == "Mc" then { return Option.some(value: unicode_tables_mc()) }
    if name == "Me" then { return Option.some(value: unicode_tables_me()) }
    if name == "Medefaidrin" then { return Option.some(value: unicode_tables_medefaidrin()) }
    if name == "Meetei_Mayek" then { return Option.some(value: unicode_tables_meetei_mayek()) }
    if name == "Mende_Kikakui" then { return Option.some(value: unicode_tables_mende_kikakui()) }
    if name == "Meroitic_Cursive" then { return Option.some(value: unicode_tables_meroitic_cursive()) }
    if name == "Meroitic_Hieroglyphs" then { return Option.some(value: unicode_tables_meroitic_hieroglyphs()) }
    if name == "Miao" then { return Option.some(value: unicode_tables_miao()) }
    if name == "Mn" then { return Option.some(value: unicode_tables_mn()) }
    if name == "Modi" then { return Option.some(value: unicode_tables_modi()) }
    if name == "Modifier_Combining_Mark" then { return Option.some(value: unicode_tables_modifier_combining_mark()) }
    if name == "Mongolian" then { return Option.some(value: unicode_tables_mongolian()) }
    if name == "Mro" then { return Option.some(value: unicode_tables_mro()) }
    if name == "Multani" then { return Option.some(value: unicode_tables_multani()) }
    if name == "Myanmar" then { return Option.some(value: unicode_tables_myanmar()) }
    if name == "N" then { return Option.some(value: unicode_tables_n()) }
    if name == "Nabataean" then { return Option.some(value: unicode_tables_nabataean()) }
    if name == "Nag_Mundari" then { return Option.some(value: unicode_tables_nag_mundari()) }
    if name == "Nandinagari" then { return Option.some(value: unicode_tables_nandinagari()) }
    if name == "Nd" then { return Option.some(value: unicode_tables_nd()) }
    if name == "New_Tai_Lue" then { return Option.some(value: unicode_tables_new_tai_lue()) }
    if name == "Newa" then { return Option.some(value: unicode_tables_newa()) }
    if name == "Nko" then { return Option.some(value: unicode_tables_nko()) }
    if name == "Nl" then { return Option.some(value: unicode_tables_nl()) }
    if name == "No" then { return Option.some(value: unicode_tables_no()) }
    if name == "Noncharacter_Code_Point" then { return Option.some(value: unicode_tables_noncharacter_code_point()) }
    if name == "Nushu" then { return Option.some(value: unicode_tables_nushu()) }
    if name == "Nyiakeng_Puachue_Hmong" then { return Option.some(value: unicode_tables_nyiakeng_puachue_hmong()) }
    if name == "Ogham" then { return Option.some(value: unicode_tables_ogham()) }
    if name == "Ol_Chiki" then { return Option.some(value: unicode_tables_ol_chiki()) }
    if name == "Ol_Onal" then { return Option.some(value: unicode_tables_ol_onal()) }
    if name == "Old_Hungarian" then { return Option.some(value: unicode_tables_old_hungarian()) }
    if name == "Old_Italic" then { return Option.some(value: unicode_tables_old_italic()) }
    if name == "Old_North_Arabian" then { return Option.some(value: unicode_tables_old_north_arabian()) }
    if name == "Old_Permic" then { return Option.some(value: unicode_tables_old_permic()) }
    if name == "Old_Persian" then { return Option.some(value: unicode_tables_old_persian()) }
    if name == "Old_Sogdian" then { return Option.some(value: unicode_tables_old_sogdian()) }
    if name == "Old_South_Arabian" then { return Option.some(value: unicode_tables_old_south_arabian()) }
    if name == "Old_Turkic" then { return Option.some(value: unicode_tables_old_turkic()) }
    if name == "Old_Uyghur" then { return Option.some(value: unicode_tables_old_uyghur()) }
    if name == "Oriya" then { return Option.some(value: unicode_tables_oriya()) }
    if name == "Osage" then { return Option.some(value: unicode_tables_osage()) }
    if name == "Osmanya" then { return Option.some(value: unicode_tables_osmanya()) }
    if name == "Other_Alphabetic" then { return Option.some(value: unicode_tables_other_alphabetic()) }
    if name == "Other_Default_Ignorable_Code_Point" then { return Option.some(value: unicode_tables_other_default_ignorable_code_point()) }
    if name == "Other_Grapheme_Extend" then { return Option.some(value: unicode_tables_other_grapheme_extend()) }
    if name == "Other_ID_Continue" then { return Option.some(value: unicode_tables_other_id_continue()) }
    if name == "Other_ID_Start" then { return Option.some(value: unicode_tables_other_id_start()) }
    if name == "Other_Lowercase" then { return Option.some(value: unicode_tables_other_lowercase()) }
    if name == "Other_Math" then { return Option.some(value: unicode_tables_other_math()) }
    if name == "Other_Uppercase" then { return Option.some(value: unicode_tables_other_uppercase()) }
    if name == "P" then { return Option.some(value: unicode_tables_p()) }
    if name == "Pahawh_Hmong" then { return Option.some(value: unicode_tables_pahawh_hmong()) }
    if name == "Palmyrene" then { return Option.some(value: unicode_tables_palmyrene()) }
    if name == "Pattern_Syntax" then { return Option.some(value: unicode_tables_pattern_syntax()) }
    if name == "Pattern_White_Space" then { return Option.some(value: unicode_tables_pattern_white_space()) }
    if name == "Pau_Cin_Hau" then { return Option.some(value: unicode_tables_pau_cin_hau()) }
    if name == "Pc" then { return Option.some(value: unicode_tables_pc()) }
    if name == "Pd" then { return Option.some(value: unicode_tables_pd()) }
    if name == "Pe" then { return Option.some(value: unicode_tables_pe()) }
    if name == "Pf" then { return Option.some(value: unicode_tables_pf()) }
    if name == "Phags_Pa" then { return Option.some(value: unicode_tables_phags_pa()) }
    if name == "Phoenician" then { return Option.some(value: unicode_tables_phoenician()) }
    if name == "Pi" then { return Option.some(value: unicode_tables_pi()) }
    if name == "Po" then { return Option.some(value: unicode_tables_po()) }
    if name == "Prepended_Concatenation_Mark" then { return Option.some(value: unicode_tables_prepended_concatenation_mark()) }
    if name == "Ps" then { return Option.some(value: unicode_tables_ps()) }
    if name == "Psalter_Pahlavi" then { return Option.some(value: unicode_tables_psalter_pahlavi()) }
    if name == "Quotation_Mark" then { return Option.some(value: unicode_tables_quotation_mark()) }
    if name == "Radical" then { return Option.some(value: unicode_tables_radical()) }
    if name == "Regional_Indicator" then { return Option.some(value: unicode_tables_regional_indicator()) }
    if name == "Rejang" then { return Option.some(value: unicode_tables_rejang()) }
    if name == "Runic" then { return Option.some(value: unicode_tables_runic()) }
    if name == "S" then { return Option.some(value: unicode_tables_s()) }
    if name == "Samaritan" then { return Option.some(value: unicode_tables_samaritan()) }
    if name == "Saurashtra" then { return Option.some(value: unicode_tables_saurashtra()) }
    if name == "Sc" then { return Option.some(value: unicode_tables_sc()) }
    if name == "Sentence_Terminal" then { return Option.some(value: unicode_tables_sentence_terminal()) }
    if name == "Sharada" then { return Option.some(value: unicode_tables_sharada()) }
    if name == "Shavian" then { return Option.some(value: unicode_tables_shavian()) }
    if name == "Siddham" then { return Option.some(value: unicode_tables_siddham()) }
    if name == "Sidetic" then { return Option.some(value: unicode_tables_sidetic()) }
    if name == "SignWriting" then { return Option.some(value: unicode_tables_signwriting()) }
    if name == "Sinhala" then { return Option.some(value: unicode_tables_sinhala()) }
    if name == "Sk" then { return Option.some(value: unicode_tables_sk()) }
    if name == "Sm" then { return Option.some(value: unicode_tables_sm()) }
    if name == "So" then { return Option.some(value: unicode_tables_so()) }
    if name == "Soft_Dotted" then { return Option.some(value: unicode_tables_soft_dotted()) }
    if name == "Sogdian" then { return Option.some(value: unicode_tables_sogdian()) }
    if name == "Sora_Sompeng" then { return Option.some(value: unicode_tables_sora_sompeng()) }
    if name == "Soyombo" then { return Option.some(value: unicode_tables_soyombo()) }
    if name == "Sundanese" then { return Option.some(value: unicode_tables_sundanese()) }
    if name == "Sunuwar" then { return Option.some(value: unicode_tables_sunuwar()) }
    if name == "Syloti_Nagri" then { return Option.some(value: unicode_tables_syloti_nagri()) }
    if name == "Syriac" then { return Option.some(value: unicode_tables_syriac()) }
    if name == "Tagalog" then { return Option.some(value: unicode_tables_tagalog()) }
    if name == "Tagbanwa" then { return Option.some(value: unicode_tables_tagbanwa()) }
    if name == "Tai_Le" then { return Option.some(value: unicode_tables_tai_le()) }
    if name == "Tai_Tham" then { return Option.some(value: unicode_tables_tai_tham()) }
    if name == "Tai_Viet" then { return Option.some(value: unicode_tables_tai_viet()) }
    if name == "Tai_Yo" then { return Option.some(value: unicode_tables_tai_yo()) }
    if name == "Takri" then { return Option.some(value: unicode_tables_takri()) }
    if name == "Tamil" then { return Option.some(value: unicode_tables_tamil()) }
    if name == "Tangsa" then { return Option.some(value: unicode_tables_tangsa()) }
    if name == "Tangut" then { return Option.some(value: unicode_tables_tangut()) }
    if name == "Telugu" then { return Option.some(value: unicode_tables_telugu()) }
    if name == "Terminal_Punctuation" then { return Option.some(value: unicode_tables_terminal_punctuation()) }
    if name == "Thaana" then { return Option.some(value: unicode_tables_thaana()) }
    if name == "Thai" then { return Option.some(value: unicode_tables_thai()) }
    if name == "Tibetan" then { return Option.some(value: unicode_tables_tibetan()) }
    if name == "Tifinagh" then { return Option.some(value: unicode_tables_tifinagh()) }
    if name == "Tirhuta" then { return Option.some(value: unicode_tables_tirhuta()) }
    if name == "Todhri" then { return Option.some(value: unicode_tables_todhri()) }
    if name == "Tolong_Siki" then { return Option.some(value: unicode_tables_tolong_siki()) }
    if name == "Toto" then { return Option.some(value: unicode_tables_toto()) }
    if name == "Tulu_Tigalari" then { return Option.some(value: unicode_tables_tulu_tigalari()) }
    if name == "Ugaritic" then { return Option.some(value: unicode_tables_ugaritic()) }
    if name == "Unified_Ideograph" then { return Option.some(value: unicode_tables_unified_ideograph()) }
    if name == "Vai" then { return Option.some(value: unicode_tables_vai()) }
    if name == "Variation_Selector" then { return Option.some(value: unicode_tables_variation_selector()) }
    if name == "Vithkuqi" then { return Option.some(value: unicode_tables_vithkuqi()) }
    if name == "Wancho" then { return Option.some(value: unicode_tables_wancho()) }
    if name == "Warang_Citi" then { return Option.some(value: unicode_tables_warang_citi()) }
    if name == "White_Space" then { return Option.some(value: unicode_tables_white_space()) }
    if name == "Yezidi" then { return Option.some(value: unicode_tables_yezidi()) }
    if name == "Yi" then { return Option.some(value: unicode_tables_yi()) }
    if name == "Z" then { return Option.some(value: unicode_tables_z()) }
    if name == "Zanabazar_Square" then { return Option.some(value: unicode_tables_zanabazar_square()) }
    if name == "Zl" then { return Option.some(value: unicode_tables_zl()) }
    if name == "Zp" then { return Option.some(value: unicode_tables_zp()) }
    if name == "Zs" then { return Option.some(value: unicode_tables_zs()) }
    return Option.none
}

function unicode_tables_range_contains(r: UnicodeRange, code: integer) -> boolean {
    if code < r.lo or code > r.hi then {
        return false
    }
    if r.stride == 1 then {
        return true
    }
    return (code - r.lo) % r.stride == 0
}

function unicode_tables_is16(ranges: [UnicodeRange], code: integer) -> boolean {
    let mutable low = 0
    let mutable high = ranges.length()
    while low < high {
        let middle = low + (high - low) / 2
        let r = ranges[middle]
        if code < r.lo then {
            high = middle
        } else if code > r.hi then {
            low = middle + 1
        } else {
            return unicode_tables_range_contains(r, code)
        }
    }
    return false
}

function unicode_tables_is32(ranges: [UnicodeRange], code: integer) -> boolean {
    let mutable low = 0
    let mutable high = ranges.length()
    while low < high {
        let middle = low + (high - low) / 2
        let r = ranges[middle]
        if code < r.lo then {
            high = middle
        } else if code > r.hi then {
            low = middle + 1
        } else {
            return unicode_tables_range_contains(r, code)
        }
    }
    return false
}

function unicode_tables_table_contains(table: UnicodeRangeTable, code: integer) -> boolean {
    if code < 0 or code > 1114111 then {
        return false
    }
    if code <= 65535 then {
        if unicode_tables_is16(table.r16, code) then {
            return true
        }
        return unicode_tables_is32(table.r32, code)
    }
    return unicode_tables_is32(table.r32, code)
}

function unicode_tables_is(table: UnicodeRangeTable, code: integer) -> boolean {
    return unicode_tables_table_contains(table, code)
}

function unicode_tables_in(code: integer, tables: [UnicodeRangeTable]) -> boolean {
    let mutable index = 0
    while index < tables.length() {
        if unicode_tables_table_contains(tables[index], code) then {
            return true
        }
        index += 1
    }
    return false
}

function unicode_tables_is_one_of(code: integer, tables: [UnicodeRangeTable]) -> boolean {
    return unicode_tables_in(code, tables)
}

function unicode_tables_char_is(table: UnicodeRangeTable, ch: character) -> boolean {
    return unicode_tables_table_contains(table, ch as integer)
}


function unicode_tables_graphic_ranges() -> [UnicodeRangeTable] {
    return [unicode_tables_l(), unicode_tables_m(), unicode_tables_n(), unicode_tables_p(), unicode_tables_s(), unicode_tables_zs()]
}

function unicode_tables_print_ranges() -> [UnicodeRangeTable] {
    return [unicode_tables_l(), unicode_tables_m(), unicode_tables_n(), unicode_tables_p(), unicode_tables_s()]
}
