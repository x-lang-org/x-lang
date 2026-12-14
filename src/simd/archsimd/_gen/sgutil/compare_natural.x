// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/sgutil/compare_natural.go
module sgutil

import strconv
import strings

// is_digit returns true if the byte is an ASCII digit.
function is_digit(b: byte) -> boolean {
    return b >= '0' and b <= '9'
}

// compare_natural performs a "natural sort" comparison of two strings.
// It compares non-digit sections lexicographically and digit sections
// numerically.  In the case of string-unequal "equal" strings like
// "a01b" and "a1b", strings.Compare breaks the tie.
// It returns:
// -1 if s1 < s2
// 0 if s1 == s2
// +1 if s1 > s2
export function compare_natural(s1: string, s2: string) -> integer {
    let mutable i = 0
    let mutable j = 0
    let len1 = s1.length()
    let len2 = s2.length()
    while i < len1 and j < len2 {
        if is_digit(s1[i]) and is_digit(s2[j]) {
            let num_start1 = i
            while i < len1 and is_digit(s1[i]) {
                i += 1
            }
            let (num1, _) = strconv::atoi(s1[num_start1..<i])
            let num_start2 = j
            while j < len2 and is_digit(s2[j]) {
                j += 1
            }
            let (num2, _) = strconv::atoi(s2[num_start2..<j])
            if num1 < num2 {
                return -1
            }
            if num1 > num2 {
                return 1
            }
            {
                let ln1 = i - num_start1
                let ln2 = j - num_start2
                if ln1 != ln2 {
                    return ln1 - ln2
                }
            }
        } else {
            if s1[i] < s2[j] {
                return -1
            }
            if s1[i] > s2[j] {
                return 1
            }
            i += 1
            j += 1
        }
    }
    return strings::compare(s1, s2)
}
