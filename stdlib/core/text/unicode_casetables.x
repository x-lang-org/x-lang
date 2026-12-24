// X standard library: Unicode case tables and category/property metadata (module unicode_casetables)
//
// Implements Go unicode.CaseRanges, SpecialCase (TurkishCase/AzeriCase),
// Categories/CategoryAliases/Properties/Scripts maps and fold tables from
// Go 1.27 unicode tables (Unicode 17.0.0).

module unicode_casetables

import errors
import unicode
import unicode_tables

record UnicodeCaseRange {
    lo: integer,
    hi: integer,
    upper: integer,
    lower: integer,
    title: integer,
}

constant UNICODE_CASETABLES_MAX_RUNE = 1114111
constant UNICODE_CASETABLES_UPPER_LOWER = 1114112
constant UNICODE_CASETABLES_UPPER_CASE = 0
constant UNICODE_CASETABLES_LOWER_CASE = 1
constant UNICODE_CASETABLES_TITLE_CASE = 2

function unicode_casetables_case_ranges() -> [UnicodeCaseRange] {
    return [
        UnicodeCaseRange(lo: 65, hi: 90, upper: 0, lower: 32, title: 0), UnicodeCaseRange(lo: 97, hi: 122, upper: -32, lower: 0, title: -32), UnicodeCaseRange(lo: 181, hi: 181, upper: 743, lower: 0, title: 743), UnicodeCaseRange(lo: 192, hi: 214, upper: 0, lower: 32, title: 0), UnicodeCaseRange(lo: 216, hi: 222, upper: 0, lower: 32, title: 0), UnicodeCaseRange(lo: 224, hi: 246, upper: -32, lower: 0, title: -32),
        UnicodeCaseRange(lo: 248, hi: 254, upper: -32, lower: 0, title: -32), UnicodeCaseRange(lo: 255, hi: 255, upper: 121, lower: 0, title: 121), UnicodeCaseRange(lo: 304, hi: 304, upper: 0, lower: -199, title: 0), UnicodeCaseRange(lo: 305, hi: 305, upper: -232, lower: 0, title: -232), UnicodeCaseRange(lo: 376, hi: 376, upper: 0, lower: -121, title: 0), UnicodeCaseRange(lo: 383, hi: 383, upper: -300, lower: 0, title: -300),
        UnicodeCaseRange(lo: 384, hi: 384, upper: 195, lower: 0, title: 195), UnicodeCaseRange(lo: 385, hi: 385, upper: 0, lower: 210, title: 0), UnicodeCaseRange(lo: 390, hi: 390, upper: 0, lower: 206, title: 0), UnicodeCaseRange(lo: 393, hi: 394, upper: 0, lower: 205, title: 0), UnicodeCaseRange(lo: 398, hi: 398, upper: 0, lower: 79, title: 0), UnicodeCaseRange(lo: 399, hi: 399, upper: 0, lower: 202, title: 0),
        UnicodeCaseRange(lo: 400, hi: 400, upper: 0, lower: 203, title: 0), UnicodeCaseRange(lo: 403, hi: 403, upper: 0, lower: 205, title: 0), UnicodeCaseRange(lo: 404, hi: 404, upper: 0, lower: 207, title: 0), UnicodeCaseRange(lo: 405, hi: 405, upper: 97, lower: 0, title: 97), UnicodeCaseRange(lo: 406, hi: 406, upper: 0, lower: 211, title: 0), UnicodeCaseRange(lo: 407, hi: 407, upper: 0, lower: 209, title: 0),
        UnicodeCaseRange(lo: 410, hi: 410, upper: 163, lower: 0, title: 163), UnicodeCaseRange(lo: 411, hi: 411, upper: 42561, lower: 0, title: 42561), UnicodeCaseRange(lo: 412, hi: 412, upper: 0, lower: 211, title: 0), UnicodeCaseRange(lo: 413, hi: 413, upper: 0, lower: 213, title: 0), UnicodeCaseRange(lo: 414, hi: 414, upper: 130, lower: 0, title: 130), UnicodeCaseRange(lo: 415, hi: 415, upper: 0, lower: 214, title: 0),
        UnicodeCaseRange(lo: 422, hi: 422, upper: 0, lower: 218, title: 0), UnicodeCaseRange(lo: 425, hi: 425, upper: 0, lower: 218, title: 0), UnicodeCaseRange(lo: 430, hi: 430, upper: 0, lower: 218, title: 0), UnicodeCaseRange(lo: 433, hi: 434, upper: 0, lower: 217, title: 0), UnicodeCaseRange(lo: 439, hi: 439, upper: 0, lower: 219, title: 0), UnicodeCaseRange(lo: 447, hi: 447, upper: 56, lower: 0, title: 56),
        UnicodeCaseRange(lo: 452, hi: 452, upper: 0, lower: 2, title: 1), UnicodeCaseRange(lo: 453, hi: 453, upper: -1, lower: 1, title: 0), UnicodeCaseRange(lo: 454, hi: 454, upper: -2, lower: 0, title: -1), UnicodeCaseRange(lo: 455, hi: 455, upper: 0, lower: 2, title: 1), UnicodeCaseRange(lo: 456, hi: 456, upper: -1, lower: 1, title: 0), UnicodeCaseRange(lo: 457, hi: 457, upper: -2, lower: 0, title: -1),
        UnicodeCaseRange(lo: 458, hi: 458, upper: 0, lower: 2, title: 1), UnicodeCaseRange(lo: 459, hi: 459, upper: -1, lower: 1, title: 0), UnicodeCaseRange(lo: 460, hi: 460, upper: -2, lower: 0, title: -1), UnicodeCaseRange(lo: 477, hi: 477, upper: -79, lower: 0, title: -79), UnicodeCaseRange(lo: 497, hi: 497, upper: 0, lower: 2, title: 1), UnicodeCaseRange(lo: 498, hi: 498, upper: -1, lower: 1, title: 0),
        UnicodeCaseRange(lo: 499, hi: 499, upper: -2, lower: 0, title: -1), UnicodeCaseRange(lo: 502, hi: 502, upper: 0, lower: -97, title: 0), UnicodeCaseRange(lo: 503, hi: 503, upper: 0, lower: -56, title: 0), UnicodeCaseRange(lo: 544, hi: 544, upper: 0, lower: -130, title: 0), UnicodeCaseRange(lo: 570, hi: 570, upper: 0, lower: 10795, title: 0), UnicodeCaseRange(lo: 573, hi: 573, upper: 0, lower: -163, title: 0),
        UnicodeCaseRange(lo: 574, hi: 574, upper: 0, lower: 10792, title: 0), UnicodeCaseRange(lo: 575, hi: 576, upper: 10815, lower: 0, title: 10815), UnicodeCaseRange(lo: 579, hi: 579, upper: 0, lower: -195, title: 0), UnicodeCaseRange(lo: 580, hi: 580, upper: 0, lower: 69, title: 0), UnicodeCaseRange(lo: 581, hi: 581, upper: 0, lower: 71, title: 0), UnicodeCaseRange(lo: 592, hi: 592, upper: 10783, lower: 0, title: 10783),
        UnicodeCaseRange(lo: 593, hi: 593, upper: 10780, lower: 0, title: 10780), UnicodeCaseRange(lo: 594, hi: 594, upper: 10782, lower: 0, title: 10782), UnicodeCaseRange(lo: 595, hi: 595, upper: -210, lower: 0, title: -210), UnicodeCaseRange(lo: 596, hi: 596, upper: -206, lower: 0, title: -206), UnicodeCaseRange(lo: 598, hi: 599, upper: -205, lower: 0, title: -205), UnicodeCaseRange(lo: 601, hi: 601, upper: -202, lower: 0, title: -202),
        UnicodeCaseRange(lo: 603, hi: 603, upper: -203, lower: 0, title: -203), UnicodeCaseRange(lo: 604, hi: 604, upper: 42319, lower: 0, title: 42319), UnicodeCaseRange(lo: 608, hi: 608, upper: -205, lower: 0, title: -205), UnicodeCaseRange(lo: 609, hi: 609, upper: 42315, lower: 0, title: 42315), UnicodeCaseRange(lo: 611, hi: 611, upper: -207, lower: 0, title: -207), UnicodeCaseRange(lo: 612, hi: 612, upper: 42343, lower: 0, title: 42343),
        UnicodeCaseRange(lo: 613, hi: 613, upper: 42280, lower: 0, title: 42280), UnicodeCaseRange(lo: 614, hi: 614, upper: 42308, lower: 0, title: 42308), UnicodeCaseRange(lo: 616, hi: 616, upper: -209, lower: 0, title: -209), UnicodeCaseRange(lo: 617, hi: 617, upper: -211, lower: 0, title: -211), UnicodeCaseRange(lo: 618, hi: 618, upper: 42308, lower: 0, title: 42308), UnicodeCaseRange(lo: 619, hi: 619, upper: 10743, lower: 0, title: 10743),
        UnicodeCaseRange(lo: 620, hi: 620, upper: 42305, lower: 0, title: 42305), UnicodeCaseRange(lo: 623, hi: 623, upper: -211, lower: 0, title: -211), UnicodeCaseRange(lo: 625, hi: 625, upper: 10749, lower: 0, title: 10749), UnicodeCaseRange(lo: 626, hi: 626, upper: -213, lower: 0, title: -213), UnicodeCaseRange(lo: 629, hi: 629, upper: -214, lower: 0, title: -214), UnicodeCaseRange(lo: 637, hi: 637, upper: 10727, lower: 0, title: 10727),
        UnicodeCaseRange(lo: 640, hi: 640, upper: -218, lower: 0, title: -218), UnicodeCaseRange(lo: 642, hi: 642, upper: 42307, lower: 0, title: 42307), UnicodeCaseRange(lo: 643, hi: 643, upper: -218, lower: 0, title: -218), UnicodeCaseRange(lo: 647, hi: 647, upper: 42282, lower: 0, title: 42282), UnicodeCaseRange(lo: 648, hi: 648, upper: -218, lower: 0, title: -218), UnicodeCaseRange(lo: 649, hi: 649, upper: -69, lower: 0, title: -69),
        UnicodeCaseRange(lo: 650, hi: 651, upper: -217, lower: 0, title: -217), UnicodeCaseRange(lo: 652, hi: 652, upper: -71, lower: 0, title: -71), UnicodeCaseRange(lo: 658, hi: 658, upper: -219, lower: 0, title: -219), UnicodeCaseRange(lo: 669, hi: 669, upper: 42261, lower: 0, title: 42261), UnicodeCaseRange(lo: 670, hi: 670, upper: 42258, lower: 0, title: 42258), UnicodeCaseRange(lo: 837, hi: 837, upper: 84, lower: 0, title: 84),
        UnicodeCaseRange(lo: 891, hi: 893, upper: 130, lower: 0, title: 130), UnicodeCaseRange(lo: 895, hi: 895, upper: 0, lower: 116, title: 0), UnicodeCaseRange(lo: 902, hi: 902, upper: 0, lower: 38, title: 0), UnicodeCaseRange(lo: 904, hi: 906, upper: 0, lower: 37, title: 0), UnicodeCaseRange(lo: 908, hi: 908, upper: 0, lower: 64, title: 0), UnicodeCaseRange(lo: 910, hi: 911, upper: 0, lower: 63, title: 0),
        UnicodeCaseRange(lo: 913, hi: 929, upper: 0, lower: 32, title: 0), UnicodeCaseRange(lo: 931, hi: 939, upper: 0, lower: 32, title: 0), UnicodeCaseRange(lo: 940, hi: 940, upper: -38, lower: 0, title: -38), UnicodeCaseRange(lo: 941, hi: 943, upper: -37, lower: 0, title: -37), UnicodeCaseRange(lo: 945, hi: 961, upper: -32, lower: 0, title: -32), UnicodeCaseRange(lo: 962, hi: 962, upper: -31, lower: 0, title: -31),
        UnicodeCaseRange(lo: 963, hi: 971, upper: -32, lower: 0, title: -32), UnicodeCaseRange(lo: 972, hi: 972, upper: -64, lower: 0, title: -64), UnicodeCaseRange(lo: 973, hi: 974, upper: -63, lower: 0, title: -63), UnicodeCaseRange(lo: 975, hi: 975, upper: 0, lower: 8, title: 0), UnicodeCaseRange(lo: 976, hi: 976, upper: -62, lower: 0, title: -62), UnicodeCaseRange(lo: 977, hi: 977, upper: -57, lower: 0, title: -57),
        UnicodeCaseRange(lo: 981, hi: 981, upper: -47, lower: 0, title: -47), UnicodeCaseRange(lo: 982, hi: 982, upper: -54, lower: 0, title: -54), UnicodeCaseRange(lo: 983, hi: 983, upper: -8, lower: 0, title: -8), UnicodeCaseRange(lo: 1008, hi: 1008, upper: -86, lower: 0, title: -86), UnicodeCaseRange(lo: 1009, hi: 1009, upper: -80, lower: 0, title: -80), UnicodeCaseRange(lo: 1010, hi: 1010, upper: 7, lower: 0, title: 7),
        UnicodeCaseRange(lo: 1011, hi: 1011, upper: -116, lower: 0, title: -116), UnicodeCaseRange(lo: 1012, hi: 1012, upper: 0, lower: -60, title: 0), UnicodeCaseRange(lo: 1013, hi: 1013, upper: -96, lower: 0, title: -96), UnicodeCaseRange(lo: 1017, hi: 1017, upper: 0, lower: -7, title: 0), UnicodeCaseRange(lo: 1021, hi: 1023, upper: 0, lower: -130, title: 0), UnicodeCaseRange(lo: 1024, hi: 1039, upper: 0, lower: 80, title: 0),
        UnicodeCaseRange(lo: 1040, hi: 1071, upper: 0, lower: 32, title: 0), UnicodeCaseRange(lo: 1072, hi: 1103, upper: -32, lower: 0, title: -32), UnicodeCaseRange(lo: 1104, hi: 1119, upper: -80, lower: 0, title: -80), UnicodeCaseRange(lo: 1216, hi: 1216, upper: 0, lower: 15, title: 0), UnicodeCaseRange(lo: 1231, hi: 1231, upper: -15, lower: 0, title: -15), UnicodeCaseRange(lo: 1329, hi: 1366, upper: 0, lower: 48, title: 0),
        UnicodeCaseRange(lo: 1377, hi: 1414, upper: -48, lower: 0, title: -48), UnicodeCaseRange(lo: 4256, hi: 4293, upper: 0, lower: 7264, title: 0), UnicodeCaseRange(lo: 4295, hi: 4295, upper: 0, lower: 7264, title: 0), UnicodeCaseRange(lo: 4301, hi: 4301, upper: 0, lower: 7264, title: 0), UnicodeCaseRange(lo: 4304, hi: 4346, upper: 3008, lower: 0, title: 0), UnicodeCaseRange(lo: 4349, hi: 4351, upper: 3008, lower: 0, title: 0),
        UnicodeCaseRange(lo: 5024, hi: 5103, upper: 0, lower: 38864, title: 0), UnicodeCaseRange(lo: 5104, hi: 5109, upper: 0, lower: 8, title: 0), UnicodeCaseRange(lo: 5112, hi: 5117, upper: -8, lower: 0, title: -8), UnicodeCaseRange(lo: 7296, hi: 7296, upper: -6254, lower: 0, title: -6254), UnicodeCaseRange(lo: 7297, hi: 7297, upper: -6253, lower: 0, title: -6253), UnicodeCaseRange(lo: 7298, hi: 7298, upper: -6244, lower: 0, title: -6244),
        UnicodeCaseRange(lo: 7299, hi: 7300, upper: -6242, lower: 0, title: -6242), UnicodeCaseRange(lo: 7301, hi: 7301, upper: -6243, lower: 0, title: -6243), UnicodeCaseRange(lo: 7302, hi: 7302, upper: -6236, lower: 0, title: -6236), UnicodeCaseRange(lo: 7303, hi: 7303, upper: -6181, lower: 0, title: -6181), UnicodeCaseRange(lo: 7304, hi: 7304, upper: 35266, lower: 0, title: 35266), UnicodeCaseRange(lo: 7312, hi: 7354, upper: 0, lower: -3008, title: 0),
        UnicodeCaseRange(lo: 7357, hi: 7359, upper: 0, lower: -3008, title: 0), UnicodeCaseRange(lo: 7545, hi: 7545, upper: 35332, lower: 0, title: 35332), UnicodeCaseRange(lo: 7549, hi: 7549, upper: 3814, lower: 0, title: 3814), UnicodeCaseRange(lo: 7566, hi: 7566, upper: 35384, lower: 0, title: 35384), UnicodeCaseRange(lo: 7835, hi: 7835, upper: -59, lower: 0, title: -59), UnicodeCaseRange(lo: 7838, hi: 7838, upper: 0, lower: -7615, title: 0),
        UnicodeCaseRange(lo: 7936, hi: 7943, upper: 8, lower: 0, title: 8), UnicodeCaseRange(lo: 7944, hi: 7951, upper: 0, lower: -8, title: 0), UnicodeCaseRange(lo: 7952, hi: 7957, upper: 8, lower: 0, title: 8), UnicodeCaseRange(lo: 7960, hi: 7965, upper: 0, lower: -8, title: 0), UnicodeCaseRange(lo: 7968, hi: 7975, upper: 8, lower: 0, title: 8), UnicodeCaseRange(lo: 7976, hi: 7983, upper: 0, lower: -8, title: 0),
        UnicodeCaseRange(lo: 7984, hi: 7991, upper: 8, lower: 0, title: 8), UnicodeCaseRange(lo: 7992, hi: 7999, upper: 0, lower: -8, title: 0), UnicodeCaseRange(lo: 8000, hi: 8005, upper: 8, lower: 0, title: 8), UnicodeCaseRange(lo: 8008, hi: 8013, upper: 0, lower: -8, title: 0), UnicodeCaseRange(lo: 8017, hi: 8017, upper: 8, lower: 0, title: 8), UnicodeCaseRange(lo: 8019, hi: 8019, upper: 8, lower: 0, title: 8),
        UnicodeCaseRange(lo: 8021, hi: 8021, upper: 8, lower: 0, title: 8), UnicodeCaseRange(lo: 8023, hi: 8023, upper: 8, lower: 0, title: 8), UnicodeCaseRange(lo: 8025, hi: 8025, upper: 0, lower: -8, title: 0), UnicodeCaseRange(lo: 8027, hi: 8027, upper: 0, lower: -8, title: 0), UnicodeCaseRange(lo: 8029, hi: 8029, upper: 0, lower: -8, title: 0), UnicodeCaseRange(lo: 8031, hi: 8031, upper: 0, lower: -8, title: 0),
        UnicodeCaseRange(lo: 8032, hi: 8039, upper: 8, lower: 0, title: 8), UnicodeCaseRange(lo: 8040, hi: 8047, upper: 0, lower: -8, title: 0), UnicodeCaseRange(lo: 8048, hi: 8049, upper: 74, lower: 0, title: 74), UnicodeCaseRange(lo: 8050, hi: 8053, upper: 86, lower: 0, title: 86), UnicodeCaseRange(lo: 8054, hi: 8055, upper: 100, lower: 0, title: 100), UnicodeCaseRange(lo: 8056, hi: 8057, upper: 128, lower: 0, title: 128),
        UnicodeCaseRange(lo: 8058, hi: 8059, upper: 112, lower: 0, title: 112), UnicodeCaseRange(lo: 8060, hi: 8061, upper: 126, lower: 0, title: 126), UnicodeCaseRange(lo: 8064, hi: 8071, upper: 8, lower: 0, title: 8), UnicodeCaseRange(lo: 8072, hi: 8079, upper: 0, lower: -8, title: 0), UnicodeCaseRange(lo: 8080, hi: 8087, upper: 8, lower: 0, title: 8), UnicodeCaseRange(lo: 8088, hi: 8095, upper: 0, lower: -8, title: 0),
        UnicodeCaseRange(lo: 8096, hi: 8103, upper: 8, lower: 0, title: 8), UnicodeCaseRange(lo: 8104, hi: 8111, upper: 0, lower: -8, title: 0), UnicodeCaseRange(lo: 8112, hi: 8113, upper: 8, lower: 0, title: 8), UnicodeCaseRange(lo: 8115, hi: 8115, upper: 9, lower: 0, title: 9), UnicodeCaseRange(lo: 8120, hi: 8121, upper: 0, lower: -8, title: 0), UnicodeCaseRange(lo: 8122, hi: 8123, upper: 0, lower: -74, title: 0),
        UnicodeCaseRange(lo: 8124, hi: 8124, upper: 0, lower: -9, title: 0), UnicodeCaseRange(lo: 8126, hi: 8126, upper: -7205, lower: 0, title: -7205), UnicodeCaseRange(lo: 8131, hi: 8131, upper: 9, lower: 0, title: 9), UnicodeCaseRange(lo: 8136, hi: 8139, upper: 0, lower: -86, title: 0), UnicodeCaseRange(lo: 8140, hi: 8140, upper: 0, lower: -9, title: 0), UnicodeCaseRange(lo: 8144, hi: 8145, upper: 8, lower: 0, title: 8),
        UnicodeCaseRange(lo: 8152, hi: 8153, upper: 0, lower: -8, title: 0), UnicodeCaseRange(lo: 8154, hi: 8155, upper: 0, lower: -100, title: 0), UnicodeCaseRange(lo: 8160, hi: 8161, upper: 8, lower: 0, title: 8), UnicodeCaseRange(lo: 8165, hi: 8165, upper: 7, lower: 0, title: 7), UnicodeCaseRange(lo: 8168, hi: 8169, upper: 0, lower: -8, title: 0), UnicodeCaseRange(lo: 8170, hi: 8171, upper: 0, lower: -112, title: 0),
        UnicodeCaseRange(lo: 8172, hi: 8172, upper: 0, lower: -7, title: 0), UnicodeCaseRange(lo: 8179, hi: 8179, upper: 9, lower: 0, title: 9), UnicodeCaseRange(lo: 8184, hi: 8185, upper: 0, lower: -128, title: 0), UnicodeCaseRange(lo: 8186, hi: 8187, upper: 0, lower: -126, title: 0), UnicodeCaseRange(lo: 8188, hi: 8188, upper: 0, lower: -9, title: 0), UnicodeCaseRange(lo: 8486, hi: 8486, upper: 0, lower: -7517, title: 0),
        UnicodeCaseRange(lo: 8490, hi: 8490, upper: 0, lower: -8383, title: 0), UnicodeCaseRange(lo: 8491, hi: 8491, upper: 0, lower: -8262, title: 0), UnicodeCaseRange(lo: 8498, hi: 8498, upper: 0, lower: 28, title: 0), UnicodeCaseRange(lo: 8526, hi: 8526, upper: -28, lower: 0, title: -28), UnicodeCaseRange(lo: 8544, hi: 8559, upper: 0, lower: 16, title: 0), UnicodeCaseRange(lo: 8560, hi: 8575, upper: -16, lower: 0, title: -16),
        UnicodeCaseRange(lo: 9398, hi: 9423, upper: 0, lower: 26, title: 0), UnicodeCaseRange(lo: 9424, hi: 9449, upper: -26, lower: 0, title: -26), UnicodeCaseRange(lo: 11264, hi: 11311, upper: 0, lower: 48, title: 0), UnicodeCaseRange(lo: 11312, hi: 11359, upper: -48, lower: 0, title: -48), UnicodeCaseRange(lo: 11362, hi: 11362, upper: 0, lower: -10743, title: 0), UnicodeCaseRange(lo: 11363, hi: 11363, upper: 0, lower: -3814, title: 0),
        UnicodeCaseRange(lo: 11364, hi: 11364, upper: 0, lower: -10727, title: 0), UnicodeCaseRange(lo: 11365, hi: 11365, upper: -10795, lower: 0, title: -10795), UnicodeCaseRange(lo: 11366, hi: 11366, upper: -10792, lower: 0, title: -10792), UnicodeCaseRange(lo: 11373, hi: 11373, upper: 0, lower: -10780, title: 0), UnicodeCaseRange(lo: 11374, hi: 11374, upper: 0, lower: -10749, title: 0), UnicodeCaseRange(lo: 11375, hi: 11375, upper: 0, lower: -10783, title: 0),
        UnicodeCaseRange(lo: 11376, hi: 11376, upper: 0, lower: -10782, title: 0), UnicodeCaseRange(lo: 11390, hi: 11391, upper: 0, lower: -10815, title: 0), UnicodeCaseRange(lo: 11520, hi: 11557, upper: -7264, lower: 0, title: -7264), UnicodeCaseRange(lo: 11559, hi: 11559, upper: -7264, lower: 0, title: -7264), UnicodeCaseRange(lo: 11565, hi: 11565, upper: -7264, lower: 0, title: -7264), UnicodeCaseRange(lo: 42877, hi: 42877, upper: 0, lower: -35332, title: 0),
        UnicodeCaseRange(lo: 42893, hi: 42893, upper: 0, lower: -42280, title: 0), UnicodeCaseRange(lo: 42900, hi: 42900, upper: 48, lower: 0, title: 48), UnicodeCaseRange(lo: 42922, hi: 42922, upper: 0, lower: -42308, title: 0), UnicodeCaseRange(lo: 42923, hi: 42923, upper: 0, lower: -42319, title: 0), UnicodeCaseRange(lo: 42924, hi: 42924, upper: 0, lower: -42315, title: 0), UnicodeCaseRange(lo: 42925, hi: 42925, upper: 0, lower: -42305, title: 0),
        UnicodeCaseRange(lo: 42926, hi: 42926, upper: 0, lower: -42308, title: 0), UnicodeCaseRange(lo: 42928, hi: 42928, upper: 0, lower: -42258, title: 0), UnicodeCaseRange(lo: 42929, hi: 42929, upper: 0, lower: -42282, title: 0), UnicodeCaseRange(lo: 42930, hi: 42930, upper: 0, lower: -42261, title: 0), UnicodeCaseRange(lo: 42931, hi: 42931, upper: 0, lower: 928, title: 0), UnicodeCaseRange(lo: 42948, hi: 42948, upper: 0, lower: -48, title: 0),
        UnicodeCaseRange(lo: 42949, hi: 42949, upper: 0, lower: -42307, title: 0), UnicodeCaseRange(lo: 42950, hi: 42950, upper: 0, lower: -35384, title: 0), UnicodeCaseRange(lo: 42955, hi: 42955, upper: 0, lower: -42343, title: 0), UnicodeCaseRange(lo: 42972, hi: 42972, upper: 0, lower: -42561, title: 0), UnicodeCaseRange(lo: 43859, hi: 43859, upper: -928, lower: 0, title: -928), UnicodeCaseRange(lo: 43888, hi: 43967, upper: -38864, lower: 0, title: -38864),
        UnicodeCaseRange(lo: 65313, hi: 65338, upper: 0, lower: 32, title: 0), UnicodeCaseRange(lo: 65345, hi: 65370, upper: -32, lower: 0, title: -32), UnicodeCaseRange(lo: 66560, hi: 66599, upper: 0, lower: 40, title: 0), UnicodeCaseRange(lo: 66600, hi: 66639, upper: -40, lower: 0, title: -40), UnicodeCaseRange(lo: 66736, hi: 66771, upper: 0, lower: 40, title: 0), UnicodeCaseRange(lo: 66776, hi: 66811, upper: -40, lower: 0, title: -40),
        UnicodeCaseRange(lo: 66928, hi: 66938, upper: 0, lower: 39, title: 0), UnicodeCaseRange(lo: 66940, hi: 66954, upper: 0, lower: 39, title: 0), UnicodeCaseRange(lo: 66956, hi: 66962, upper: 0, lower: 39, title: 0), UnicodeCaseRange(lo: 66964, hi: 66965, upper: 0, lower: 39, title: 0), UnicodeCaseRange(lo: 66967, hi: 66977, upper: -39, lower: 0, title: -39), UnicodeCaseRange(lo: 66979, hi: 66993, upper: -39, lower: 0, title: -39),
        UnicodeCaseRange(lo: 66995, hi: 67001, upper: -39, lower: 0, title: -39), UnicodeCaseRange(lo: 67003, hi: 67004, upper: -39, lower: 0, title: -39), UnicodeCaseRange(lo: 68736, hi: 68786, upper: 0, lower: 64, title: 0), UnicodeCaseRange(lo: 68800, hi: 68850, upper: -64, lower: 0, title: -64), UnicodeCaseRange(lo: 68944, hi: 68965, upper: 0, lower: 32, title: 0), UnicodeCaseRange(lo: 68976, hi: 68997, upper: -32, lower: 0, title: -32),
        UnicodeCaseRange(lo: 71840, hi: 71871, upper: 0, lower: 32, title: 0), UnicodeCaseRange(lo: 71872, hi: 71903, upper: -32, lower: 0, title: -32), UnicodeCaseRange(lo: 93760, hi: 93791, upper: 0, lower: 32, title: 0), UnicodeCaseRange(lo: 93792, hi: 93823, upper: -32, lower: 0, title: -32), UnicodeCaseRange(lo: 93856, hi: 93880, upper: 0, lower: 27, title: 0), UnicodeCaseRange(lo: 93883, hi: 93907, upper: -27, lower: 0, title: -27),
        UnicodeCaseRange(lo: 125184, hi: 125217, upper: 0, lower: 34, title: 0), UnicodeCaseRange(lo: 125218, hi: 125251, upper: -34, lower: 0, title: -34),
    ]
}

function unicode_casetables_turkish_case() -> [UnicodeCaseRange] {
    return [
        UnicodeCaseRange(lo: 73, hi: 73, upper: 0, lower: 232, title: 0), UnicodeCaseRange(lo: 105, hi: 105, upper: 199, lower: 0, title: 199), UnicodeCaseRange(lo: 304, hi: 304, upper: 0, lower: -199, title: 0), UnicodeCaseRange(lo: 305, hi: 305, upper: -232, lower: 0, title: -232),
    ]
}

function unicode_casetables_azeri_case() -> [UnicodeCaseRange] {
    return [
        UnicodeCaseRange(lo: 73, hi: 73, upper: 0, lower: 232, title: 0), UnicodeCaseRange(lo: 105, hi: 105, upper: 199, lower: 0, title: 199), UnicodeCaseRange(lo: 304, hi: 304, upper: 0, lower: -199, title: 0), UnicodeCaseRange(lo: 305, hi: 305, upper: -232, lower: 0, title: -232),
    ]
}

function unicode_casetables_bisect(ranges: [UnicodeCaseRange], code: integer) -> integer {
    let mutable low = 0
    let mutable high = ranges.length()
    while low < high {
        let middle = low + (high - low) / 2
        if ranges[middle].hi < code then {
            low = middle + 1
        } else {
            high = middle
        }
    }
    return low
}

function unicode_casetables_case_delta(ranges: [UnicodeCaseRange], code: integer, which: integer) -> integer {
    let index = unicode_casetables_bisect(ranges, code)
    if index >= ranges.length() then {
        return 0
    }
    let r = ranges[index]
    if r.lo > code then {
        return 0
    }
    if r.lo == r.hi then {
        if code != r.lo then { return 0 }
        if which == 0 then { return r.upper }
        if which == 1 then { return r.lower }
        return r.title
    }
    if which == 0 then {
        if r.upper == UNICODE_CASETABLES_UPPER_LOWER then {
            if ((code - r.lo) & 1) == 0 then { return 0 }
            return r.lower
        }
        return r.upper
    }
    if which == 1 then {
        if r.lower == UNICODE_CASETABLES_UPPER_LOWER then {
            if ((code - r.lo) & 1) == 0 then { return r.lower }
            return 0
        }
        return r.lower
    }
    return r.title
}

function unicode_casetables_apply_case(ranges: [UnicodeCaseRange], code: integer, which: integer) -> integer {
    let delta = unicode_casetables_case_delta(ranges, code, which)
    let result = code + delta
    if result < 0 or result > UNICODE_CASETABLES_MAX_RUNE then {
        return code
    }
    return result
}

function unicode_casetables_special_to_upper(cases: [UnicodeCaseRange], code: integer) -> integer {
    let r = unicode_casetables_apply_case(cases, code, 0)
    if r != code then { return r }
    return unicode.to_upper(code as character) as integer
}

function unicode_casetables_special_to_lower(cases: [UnicodeCaseRange], code: integer) -> integer {
    let r = unicode_casetables_apply_case(cases, code, 1)
    if r != code then { return r }
    return unicode.to_lower(code as character) as integer
}

function unicode_casetables_special_to_title(cases: [UnicodeCaseRange], code: integer) -> integer {
    let r = unicode_casetables_apply_case(cases, code, 2)
    if r != code then { return r }
    return unicode.to_title(code as character) as integer
}

function unicode_casetables_category_aliases() -> [[string]] {
    return [
        ["Cased_Letter", "LC"], ["Close_Punctuation", "Pe"], ["Combining_Mark", "M"], ["Connector_Punctuation", "Pc"],
        ["Control", "Cc"], ["Currency_Symbol", "Sc"], ["Dash_Punctuation", "Pd"], ["Decimal_Number", "Nd"],
        ["Enclosing_Mark", "Me"], ["Final_Punctuation", "Pf"], ["Format", "Cf"], ["Initial_Punctuation", "Pi"],
        ["Letter", "L"], ["Letter_Number", "Nl"], ["Line_Separator", "Zl"], ["Lowercase_Letter", "Ll"],
        ["Mark", "M"], ["Math_Symbol", "Sm"], ["Modifier_Letter", "Lm"], ["Modifier_Symbol", "Sk"],
        ["Nonspacing_Mark", "Mn"], ["Number", "N"], ["Open_Punctuation", "Ps"], ["Other", "C"],
        ["Other_Letter", "Lo"], ["Other_Number", "No"], ["Other_Punctuation", "Po"], ["Other_Symbol", "So"],
        ["Paragraph_Separator", "Zp"], ["Private_Use", "Co"], ["Punctuation", "P"], ["Separator", "Z"],
        ["Space_Separator", "Zs"], ["Spacing_Mark", "Mc"], ["Surrogate", "Cs"], ["Symbol", "S"],
        ["Titlecase_Letter", "Lt"], ["Unassigned", "Cn"], ["Uppercase_Letter", "Lu"], ["cntrl", "Cc"],
        ["digit", "Nd"], ["punct", "P"],
    ]
}

function unicode_casetables_properties() -> [[string]] {
    return [
        ["ASCII_Hex_Digit", "ASCII_Hex_Digit"], ["Bidi_Control", "Bidi_Control"], ["Dash", "Dash"], ["Deprecated", "Deprecated"],
        ["Diacritic", "Diacritic"], ["Extender", "Extender"], ["Hex_Digit", "Hex_Digit"], ["Hyphen", "Hyphen"],
        ["IDS_Binary_Operator", "IDS_Binary_Operator"], ["IDS_Trinary_Operator", "IDS_Trinary_Operator"], ["IDS_Unary_Operator", "IDS_Unary_Operator"], ["ID_Compat_Math_Continue", "ID_Compat_Math_Continue"],
        ["ID_Compat_Math_Start", "ID_Compat_Math_Start"], ["Ideographic", "Ideographic"], ["Join_Control", "Join_Control"], ["Logical_Order_Exception", "Logical_Order_Exception"],
        ["Modifier_Combining_Mark", "Modifier_Combining_Mark"], ["Noncharacter_Code_Point", "Noncharacter_Code_Point"], ["Other_Alphabetic", "Other_Alphabetic"], ["Other_Default_Ignorable_Code_Point", "Other_Default_Ignorable_Code_Point"],
        ["Other_Grapheme_Extend", "Other_Grapheme_Extend"], ["Other_ID_Continue", "Other_ID_Continue"], ["Other_ID_Start", "Other_ID_Start"], ["Other_Lowercase", "Other_Lowercase"],
        ["Other_Math", "Other_Math"], ["Other_Uppercase", "Other_Uppercase"], ["Pattern_Syntax", "Pattern_Syntax"], ["Pattern_White_Space", "Pattern_White_Space"],
        ["Prepended_Concatenation_Mark", "Prepended_Concatenation_Mark"], ["Quotation_Mark", "Quotation_Mark"], ["Radical", "Radical"], ["Regional_Indicator", "Regional_Indicator"],
        ["Sentence_Terminal", "Sentence_Terminal"], ["STerm", "Sentence_Terminal"], ["Soft_Dotted", "Soft_Dotted"], ["Terminal_Punctuation", "Terminal_Punctuation"],
        ["Unified_Ideograph", "Unified_Ideograph"], ["Variation_Selector", "Variation_Selector"], ["White_Space", "White_Space"],
    ]
}

function unicode_casetables_scripts() -> [[string]] {
    return [
        ["Adlam", "Adlam"], ["Ahom", "Ahom"], ["Anatolian_Hieroglyphs", "Anatolian_Hieroglyphs"], ["Arabic", "Arabic"],
        ["Armenian", "Armenian"], ["Avestan", "Avestan"], ["Balinese", "Balinese"], ["Bamum", "Bamum"],
        ["Bassa_Vah", "Bassa_Vah"], ["Batak", "Batak"], ["Bengali", "Bengali"], ["Beria_Erfe", "Beria_Erfe"],
        ["Bhaiksuki", "Bhaiksuki"], ["Bopomofo", "Bopomofo"], ["Brahmi", "Brahmi"], ["Braille", "Braille"],
        ["Buginese", "Buginese"], ["Buhid", "Buhid"], ["Canadian_Aboriginal", "Canadian_Aboriginal"], ["Carian", "Carian"],
        ["Caucasian_Albanian", "Caucasian_Albanian"], ["Chakma", "Chakma"], ["Cham", "Cham"], ["Cherokee", "Cherokee"],
        ["Chorasmian", "Chorasmian"], ["Common", "Common"], ["Coptic", "Coptic"], ["Cuneiform", "Cuneiform"],
        ["Cypriot", "Cypriot"], ["Cypro_Minoan", "Cypro_Minoan"], ["Cyrillic", "Cyrillic"], ["Deseret", "Deseret"],
        ["Devanagari", "Devanagari"], ["Dives_Akuru", "Dives_Akuru"], ["Dogra", "Dogra"], ["Duployan", "Duployan"],
        ["Egyptian_Hieroglyphs", "Egyptian_Hieroglyphs"], ["Elbasan", "Elbasan"], ["Elymaic", "Elymaic"], ["Ethiopic", "Ethiopic"],
        ["Garay", "Garay"], ["Georgian", "Georgian"], ["Glagolitic", "Glagolitic"], ["Gothic", "Gothic"],
        ["Grantha", "Grantha"], ["Greek", "Greek"], ["Gujarati", "Gujarati"], ["Gunjala_Gondi", "Gunjala_Gondi"],
        ["Gurmukhi", "Gurmukhi"], ["Gurung_Khema", "Gurung_Khema"], ["Han", "Han"], ["Hangul", "Hangul"],
        ["Hanifi_Rohingya", "Hanifi_Rohingya"], ["Hanunoo", "Hanunoo"], ["Hatran", "Hatran"], ["Hebrew", "Hebrew"],
        ["Hiragana", "Hiragana"], ["Imperial_Aramaic", "Imperial_Aramaic"], ["Inherited", "Inherited"], ["Inscriptional_Pahlavi", "Inscriptional_Pahlavi"],
        ["Inscriptional_Parthian", "Inscriptional_Parthian"], ["Javanese", "Javanese"], ["Kaithi", "Kaithi"], ["Kannada", "Kannada"],
        ["Katakana", "Katakana"], ["Kawi", "Kawi"], ["Kayah_Li", "Kayah_Li"], ["Kharoshthi", "Kharoshthi"],
        ["Khitan_Small_Script", "Khitan_Small_Script"], ["Khmer", "Khmer"], ["Khojki", "Khojki"], ["Khudawadi", "Khudawadi"],
        ["Kirat_Rai", "Kirat_Rai"], ["Lao", "Lao"], ["Latin", "Latin"], ["Lepcha", "Lepcha"],
        ["Limbu", "Limbu"], ["Linear_A", "Linear_A"], ["Linear_B", "Linear_B"], ["Lisu", "Lisu"],
        ["Lycian", "Lycian"], ["Lydian", "Lydian"], ["Mahajani", "Mahajani"], ["Makasar", "Makasar"],
        ["Malayalam", "Malayalam"], ["Mandaic", "Mandaic"], ["Manichaean", "Manichaean"], ["Marchen", "Marchen"],
        ["Masaram_Gondi", "Masaram_Gondi"], ["Medefaidrin", "Medefaidrin"], ["Meetei_Mayek", "Meetei_Mayek"], ["Mende_Kikakui", "Mende_Kikakui"],
        ["Meroitic_Cursive", "Meroitic_Cursive"], ["Meroitic_Hieroglyphs", "Meroitic_Hieroglyphs"], ["Miao", "Miao"], ["Modi", "Modi"],
        ["Mongolian", "Mongolian"], ["Mro", "Mro"], ["Multani", "Multani"], ["Myanmar", "Myanmar"],
        ["Nabataean", "Nabataean"], ["Nag_Mundari", "Nag_Mundari"], ["Nandinagari", "Nandinagari"], ["New_Tai_Lue", "New_Tai_Lue"],
        ["Newa", "Newa"], ["Nko", "Nko"], ["Nushu", "Nushu"], ["Nyiakeng_Puachue_Hmong", "Nyiakeng_Puachue_Hmong"],
        ["Ogham", "Ogham"], ["Ol_Chiki", "Ol_Chiki"], ["Ol_Onal", "Ol_Onal"], ["Old_Hungarian", "Old_Hungarian"],
        ["Old_Italic", "Old_Italic"], ["Old_North_Arabian", "Old_North_Arabian"], ["Old_Permic", "Old_Permic"], ["Old_Persian", "Old_Persian"],
        ["Old_Sogdian", "Old_Sogdian"], ["Old_South_Arabian", "Old_South_Arabian"], ["Old_Turkic", "Old_Turkic"], ["Old_Uyghur", "Old_Uyghur"],
        ["Oriya", "Oriya"], ["Osage", "Osage"], ["Osmanya", "Osmanya"], ["Pahawh_Hmong", "Pahawh_Hmong"],
        ["Palmyrene", "Palmyrene"], ["Pau_Cin_Hau", "Pau_Cin_Hau"], ["Phags_Pa", "Phags_Pa"], ["Phoenician", "Phoenician"],
        ["Psalter_Pahlavi", "Psalter_Pahlavi"], ["Rejang", "Rejang"], ["Runic", "Runic"], ["Samaritan", "Samaritan"],
        ["Saurashtra", "Saurashtra"], ["Sharada", "Sharada"], ["Shavian", "Shavian"], ["Siddham", "Siddham"],
        ["Sidetic", "Sidetic"], ["SignWriting", "SignWriting"], ["Sinhala", "Sinhala"], ["Sogdian", "Sogdian"],
        ["Sora_Sompeng", "Sora_Sompeng"], ["Soyombo", "Soyombo"], ["Sundanese", "Sundanese"], ["Sunuwar", "Sunuwar"],
        ["Syloti_Nagri", "Syloti_Nagri"], ["Syriac", "Syriac"], ["Tagalog", "Tagalog"], ["Tagbanwa", "Tagbanwa"],
        ["Tai_Le", "Tai_Le"], ["Tai_Tham", "Tai_Tham"], ["Tai_Viet", "Tai_Viet"], ["Tai_Yo", "Tai_Yo"],
        ["Takri", "Takri"], ["Tamil", "Tamil"], ["Tangsa", "Tangsa"], ["Tangut", "Tangut"],
        ["Telugu", "Telugu"], ["Thaana", "Thaana"], ["Thai", "Thai"], ["Tibetan", "Tibetan"],
        ["Tifinagh", "Tifinagh"], ["Tirhuta", "Tirhuta"], ["Todhri", "Todhri"], ["Tolong_Siki", "Tolong_Siki"],
        ["Toto", "Toto"], ["Tulu_Tigalari", "Tulu_Tigalari"], ["Ugaritic", "Ugaritic"], ["Vai", "Vai"],
        ["Vithkuqi", "Vithkuqi"], ["Wancho", "Wancho"], ["Warang_Citi", "Warang_Citi"], ["Yezidi", "Yezidi"],
        ["Yi", "Yi"], ["Zanabazar_Square", "Zanabazar_Square"],
    ]
}

function unicode_casetables_categories() -> [[string]] {
    return [
        ["C", "C"], ["Cc", "Cc"], ["Cf", "Cf"], ["Cn", "Cn"],
        ["Co", "Co"], ["Cs", "Cs"], ["L", "L"], ["LC", "LC"],
        ["Ll", "Ll"], ["Lm", "Lm"], ["Lo", "Lo"], ["Lt", "Lt"],
        ["Lu", "Lu"], ["M", "M"], ["Mc", "Mc"], ["Me", "Me"],
        ["Mn", "Mn"], ["N", "N"], ["Nd", "Nd"], ["Nl", "Nl"],
        ["No", "No"], ["P", "P"], ["Pc", "Pc"], ["Pd", "Pd"],
        ["Pe", "Pe"], ["Pf", "Pf"], ["Pi", "Pi"], ["Po", "Po"],
        ["Ps", "Ps"], ["S", "S"], ["Sc", "Sc"], ["Sk", "Sk"],
        ["Sm", "Sm"], ["So", "So"], ["Z", "Z"], ["Zl", "Zl"],
        ["Zp", "Zp"], ["Zs", "Zs"],
    ]
}

function unicode_casetables_lookup(table: [[string]], key: string) -> Option<string> {
    let mutable i = 0
    while i < table.length() {
        if table[i][0] == key then {
            return Option.some(value: table[i][1])
        }
        i += 1
    }
    return Option.none
}


function unicode_casetables_fold_category() -> [[string]] {
    return [["L", "foldL"], ["Ll", "foldLl"], ["Lt", "foldLt"], ["Lu", "foldLu"], ["M", "foldM"], ["Mn", "foldMn"]]
}

function unicode_casetables_fold_script() -> [[string]] {
    return [["Common", "foldCommon"], ["Greek", "foldGreek"], ["Inherited", "foldInherited"]]
}
