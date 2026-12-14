// compile
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue76950.x
module p

export function match_log(input: string) -> boolean {
    let mutable pos = 0
    let n = input.length()
    let mutable match_state = -1
    let mutable c: byte = 0
    jump 'state12
    label 'state8:
    jump 'state65
    label 'state12:
    if pos >= n {
        jump 'end
    }
    c = input[pos]
    when {
        (c >= 0x09 and c <= 0x0A) or (c >= 0x0C and c <= 0x0D) or c == ' ' => {
        }
        c >= '0' and c <= '9' => {
        }
        (c >= 'A' and c <= 'Z') or c == '_' or (c >= 'b' and c <= 'z') => {
        }
        c == '[' => {
            jump 'state8
        }
        c == 'a' => {
        }
        _ => {
            jump 'end
        }
    }
    label 'state64:
    match_state = 179
    if pos >= n {
        jump 'end
    }
    pos = n
    jump 'state64
    label 'state65:
    label 'state66:
    match_state = 181
    if pos >= n {
        jump 'end
    }
    pos = n
    jump 'state66
    label 'end:
    if match_state != -1 {
        when match_state is {
            178 => {
            }
            156 => {
            }
            157 | 158 | 159 | 160 | 161 | 162 | 163 | 164 | 165 | 166 | 167 | 168 | 169 | 170 | 171 | 172 | 173 | 174 | 175 => {
            }
            176 | 177 | 181 | 182 | 183 => {
            }
            179 | 184 => {
            }
            180 => {
            }
        }
        return true
    }
    return false
}
