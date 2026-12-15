// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests continue and break.

module main

import testing

function continue_plain_ssa() -> integer {
    let mutable n: integer = 0
    {
        let mutable i = 0
        while i < 10 {
            if i == 6 {
                i += 1
                continue
            }
            n = i
            i += 1
        }
    }
    return n
}

function continue_labeled_ssa() -> integer {
    let mutable n: integer = 0
    {
        let mutable i = 0
        label 'next:
        while i < 10 {
            if i == 6 {
                i += 1
                continue 'next
            }
            n = i
            i += 1
        }
    }
    return n
}

function continue_plain_inner_ssa() -> integer {
    let mutable n: integer = 0
    {
        let mutable j = 0
        while j < 30 {
            {
                let mutable i = 0
                while i < 10 {
                    if i == 6 {
                        i += 1
                        continue
                    }
                    n = i
                    i += 1
                }
            }
            n += j
            j += 10
        }
    }
    return n
}

function continue_labeled_inner_ssa() -> integer {
    let mutable n: integer = 0
    {
        let mutable j = 0
        while j < 30 {
            {
                let mutable i = 0
                label 'next:
                while i < 10 {
                    if i == 6 {
                        i += 1
                        continue 'next
                    }
                    n = i
                    i += 1
                }
            }
            n += j
            j += 10
        }
    }
    return n
}

function continue_labeled_outer_ssa() -> integer {
    let mutable n: integer = 0
    {
        let mutable j = 0
        label 'next:
        while j < 30 {
            {
                let mutable i = 0
                while i < 10 {
                    if i == 6 {
                        j += 10
                        continue 'next
                    }
                    n = i
                    i += 1
                }
            }
            n += j
            j += 10
        }
    }
    return n
}

function break_plain_ssa() -> integer {
    let mutable n: integer = 0
    {
        let mutable i = 0
        while i < 10 {
            if i == 6 {
                break
            }
            n = i
            i += 1
        }
    }
    return n
}

function break_labeled_ssa() -> integer {
    let mutable n: integer = 0
    {
        let mutable i = 0
        label 'next:
        while i < 10 {
            if i == 6 {
                break 'next
            }
            n = i
            i += 1
        }
    }
    return n
}

function break_plain_inner_ssa() -> integer {
    let mutable n: integer = 0
    {
        let mutable j = 0
        while j < 30 {
            {
                let mutable i = 0
                while i < 10 {
                    if i == 6 {
                        break
                    }
                    n = i
                    i += 1
                }
            }
            n += j
            j += 10
        }
    }
    return n
}

function break_labeled_inner_ssa() -> integer {
    let mutable n: integer = 0
    {
        let mutable j = 0
        while j < 30 {
            {
                let mutable i = 0
                label 'next:
                while i < 10 {
                    if i == 6 {
                        break 'next
                    }
                    n = i
                    i += 1
                }
            }
            n += j
            j += 10
        }
    }
    return n
}

function break_labeled_outer_ssa() -> integer {
    let mutable n: integer = 0
    {
        let mutable j = 0
        label 'next:
        while j < 30 {
            {
                let mutable i = 0
                while i < 10 {
                    if i == 6 {
                        break 'next
                    }
                    n = i
                    i += 1
                }
            }
            n += j
            j += 10
        }
    }
    return n
}

let mutable g: integer
let mutable h: integer

function switch_plain_ssa() -> integer {
    let mutable n: integer = 0
    when g is {
        0 => {
            n = 1
            break
            n = 2
        }
    }
    return n
}

function switch_labeled_ssa() -> integer {
    let mutable n: integer = 0
    label 'done:
    when g is {
        0 => {
            n = 1
            break 'done
            n = 2
        }
    }
    return n
}

function switch_plain_inner_ssa() -> integer {
    let mutable n: integer = 0
    when g is {
        0 => {
            n = 1
            when h is {
                0 => {
                    n += 10
                    break
                }
            }
            n = 2
        }
    }
    return n
}

function switch_labeled_inner_ssa() -> integer {
    let mutable n: integer = 0
    when g is {
        0 => {
            n = 1
            label 'done:
            when h is {
                0 => {
                    n += 10
                    break 'done
                }
            }
            n = 2
        }
    }
    return n
}

function switch_labeled_outer_ssa() -> integer {
    let mutable n: integer = 0
    label 'done:
    when g is {
        0 => {
            n = 1
            when h is {
                0 => {
                    n += 10
                    break 'done
                }
            }
            n = 2
        }
    }
    return n
}

// TestBreakContinue tests that continue and break statements do what they say.
export function test_break_continue(mutable t: &testing::T) {
    let mutable tests_1 = ([struct { name: string, fn: () -> integer, want: integer }; 15]) { struct { name: string, fn: () -> integer, want: integer } { name: "continuePlain_ssa", fn: continue_plain_ssa, want: 9 }, struct { name: string, fn: () -> integer, want: integer } { name: "continueLabeled_ssa", fn: continue_labeled_ssa, want: 9 }, struct { name: string, fn: () -> integer, want: integer } { name: "continuePlainInner_ssa", fn: continue_plain_inner_ssa, want: 29 }, struct { name: string, fn: () -> integer, want: integer } { name: "continueLabeledInner_ssa", fn: continue_labeled_inner_ssa, want: 29 }, struct { name: string, fn: () -> integer, want: integer } { name: "continueLabeledOuter_ssa", fn: continue_labeled_outer_ssa, want: 5 }, struct { name: string, fn: () -> integer, want: integer } { name: "breakPlain_ssa", fn: break_plain_ssa, want: 5 }, struct { name: string, fn: () -> integer, want: integer } { name: "breakLabeled_ssa", fn: break_labeled_ssa, want: 5 }, struct { name: string, fn: () -> integer, want: integer } { name: "breakPlainInner_ssa", fn: break_plain_inner_ssa, want: 25 }, struct { name: string, fn: () -> integer, want: integer } { name: "breakLabeledInner_ssa", fn: break_labeled_inner_ssa, want: 25 }, struct { name: string, fn: () -> integer, want: integer } { name: "breakLabeledOuter_ssa", fn: break_labeled_outer_ssa, want: 5 }, struct { name: string, fn: () -> integer, want: integer } { name: "switchPlain_ssa", fn: switch_plain_ssa, want: 1 }, struct { name: string, fn: () -> integer, want: integer } { name: "switchLabeled_ssa", fn: switch_labeled_ssa, want: 1 }, struct { name: string, fn: () -> integer, want: integer } { name: "switchPlainInner_ssa", fn: switch_plain_inner_ssa, want: 2 }, struct { name: string, fn: () -> integer, want: integer } { name: "switchLabeledInner_ssa", fn: switch_labeled_inner_ssa, want: 2 }, struct { name: string, fn: () -> integer, want: integer } { name: "switchLabeledOuter_ssa", fn: switch_labeled_outer_ssa, want: 11 } }
    for test_1 in tests_1 {
        {
            let mutable got = test_1.fn()
            if got != test_1.want {
                t.errorf("%s()=%d, want %d", test_1.name, got, test_1.want)
            }
        }
    }
}
