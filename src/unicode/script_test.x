// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/unicode/script_test.go
module unicode_test

import testing
import unicode as .

export struct T {
    rune: character,
    script: string,
}

let in_category_test: [T] = [
    T { rune: 0x0081, script: "Cc" }, T { rune: 0x200B, script: "Cf" },
    T { rune: 0xf0000, script: "Co" }, T { rune: 0xdb80, script: "Cs" },
    T { rune: 0x0236, script: "Ll" }, T { rune: 0x1d9d, script: "Lm" },
    T { rune: 0x07cf, script: "Lo" }, T { rune: 0x1f8a, script: "Lt" },
    T { rune: 0x03ff, script: "Lu" }, T { rune: 0x0bc1, script: "Mc" },
    T { rune: 0x20df, script: "Me" }, T { rune: 0x07f0, script: "Mn" },
    T { rune: 0x1bb2, script: "Nd" }, T { rune: 0x10147, script: "Nl" },
    T { rune: 0x2478, script: "No" }, T { rune: 0xfe33, script: "Pc" },
    T { rune: 0x2011, script: "Pd" }, T { rune: 0x301e, script: "Pe" },
    T { rune: 0x2e03, script: "Pf" }, T { rune: 0x2e02, script: "Pi" },
    T { rune: 0x0022, script: "Po" }, T { rune: 0x2770, script: "Ps" },
    T { rune: 0x00a4, script: "Sc" }, T { rune: 0xa711, script: "Sk" },
    T { rune: 0x25f9, script: "Sm" }, T { rune: 0x2108, script: "So" },
    T { rune: 0x2028, script: "Zl" }, T { rune: 0x2029, script: "Zp" },
    T { rune: 0x202f, script: "Zs" }, T { rune: 0x04aa, script: "L" },
    T { rune: 0x0009, script: "C" }, T { rune: 0x1712, script: "M" },
    T { rune: 0x0031, script: "N" }, T { rune: 0x00bb, script: "P" },
    T { rune: 0x00a2, script: "S" }, T { rune: 0x00a0, script: "Z" },
    T { rune: 0x0065, script: "LC" }, T { rune: 0x0378, script: "Cn" },
    T { rune: 0x0378, script: "C" }
]

let in_prop_test: [T] = [
    T { rune: 0x0046, script: "ASCII_Hex_Digit" }, T { rune: 0x200F, script: "Bidi_Control" },
    T { rune: 0x2212, script: "Dash" }, T { rune: 0xE0001, script: "Deprecated" },
    T { rune: 0x00B7, script: "Diacritic" }, T { rune: 0x30FE, script: "Extender" },
    T { rune: 0xFF46, script: "Hex_Digit" }, T { rune: 0x2E17, script: "Hyphen" },
    T { rune: 0x2FFB, script: "IDS_Binary_Operator" },
    T { rune: 0x2FF3, script: "IDS_Trinary_Operator" },
    T { rune: 0xFA6A, script: "Ideographic" }, T { rune: 0x200D, script: "Join_Control" },
    T { rune: 0x0EC4, script: "Logical_Order_Exception" },
    T { rune: 0x2FFFF, script: "Noncharacter_Code_Point" },
    T { rune: 0x065E, script: "Other_Alphabetic" },
    T { rune: 0x2065, script: "Other_Default_Ignorable_Code_Point" },
    T { rune: 0x0BD7, script: "Other_Grapheme_Extend" },
    T { rune: 0x0387, script: "Other_ID_Continue" },
    T { rune: 0x212E, script: "Other_ID_Start" },
    T { rune: 0x2094, script: "Other_Lowercase" }, T { rune: 0x2040, script: "Other_Math" },
    T { rune: 0x216F, script: "Other_Uppercase" },
    T { rune: 0x0027, script: "Pattern_Syntax" },
    T { rune: 0x0020, script: "Pattern_White_Space" },
    T { rune: 0x06DD, script: "Prepended_Concatenation_Mark" },
    T { rune: 0x300D, script: "Quotation_Mark" }, T { rune: 0x2EF3, script: "Radical" },
    T { rune: 0x1f1ff, script: "Regional_Indicator" }, T { rune: 0x061F, script: "STerm" },
    T { rune: 0x061F, script: "Sentence_Terminal" }, T { rune: 0x2071, script: "Soft_Dotted" },
    T { rune: 0x003A, script: "Terminal_Punctuation" },
    T { rune: 0x9FC3, script: "Unified_Ideograph" },
    T { rune: 0xFE0F, script: "Variation_Selector" },
    T { rune: 0x0020, script: "White_Space" },
    T { rune: 0x221e, script: "ID_Compat_Math_Start" },
    T { rune: 0x06e3, script: "Modifier_Combining_Mark" },
    T { rune: 0x2080, script: "ID_Compat_Math_Continue" },
    T { rune: 0x2ffe, script: "IDS_Unary_Operator" }
]

export function test_categories(mutable t: &testing::T) {
    let mutable not_tested = ({string: boolean})::new()
    for k in categories.keys() {
        not_tested[k] = true
    }
    for test in in_category_test {
        {
            let (_, ok) = categories[test.script]
            if not ok {
                t.common.fatal(test.script, "not a known category")
            }
        }
        if not is(categories[test.script], test.rune) {
            t.common.errorf("IsCategory(%U, %s) = false, want true", test.rune, test.script)
        }
        not_tested.remove(test.script)
    }
    for k in not_tested.keys() {
        t.common.error("category not tested:", k)
    }
}

export function test_properties(mutable t: &testing::T) {
    let mutable not_tested = ({string: boolean})::new()
    for k in properties.keys() {
        not_tested[k] = true
    }
    for test in in_prop_test {
        {
            let (_, ok) = properties[test.script]
            if not ok {
                t.common.fatal(test.script, "not a known prop")
            }
        }
        if not is(properties[test.script], test.rune) {
            t.common.errorf("IsCategory(%U, %s) = false, want true", test.rune, test.script)
        }
        not_tested.remove(test.script)
    }
    for k in not_tested.keys() {
        t.common.error("property not tested:", k)
    }
}
