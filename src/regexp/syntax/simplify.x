// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/regexp/syntax/simplify.go
module syntax

// Regexp.simplify returns a regexp equivalent to re but without counted repetitions
// and with various other simplifications, such as rewriting /(?:a+)+/ to /a+/.
// The resulting regexp will execute correctly but its string representation
// will not produce the same parse tree, because capturing parentheses
// may have been duplicated or removed. For example, the simplified form
// for /(x){1,2}/ is /(x)(x)?/ but both parentheses capture as $1.
// The returned regexp may share structure with or be the original.
export function (mutable re: &Regexp).simplify() -> &Regexp {
    if re == nil {
        return nil
    }
    when re.op is {
        OP_CAPTURE | OP_CONCAT | OP_ALTERNATE => {
            let mutable nre = re
            for (i, sub) in re.sub {
                let nsub = sub.simplify()
                if nre == re and nsub != sub {
                    nre = &Regexp {}
                    *nre = *re
                    nre.rune = nil
                    nre.sub = nre.sub0[..<0].extend(re.sub[..<i])
                }
                if nre != re {
                    nre.sub = nre.sub.appending(nsub)
                }
            }
            return nre
        }
        OP_STAR | OP_PLUS | OP_QUEST => {
            let sub = re.sub[0].simplify()
            return simplify1(re.op, re.flags, sub, re)
        }
        OP_REPEAT => {
            if re.min == 0 and re.max == 0 {
                return &Regexp { op: OP_EMPTY_MATCH }
            }
            let sub = re.sub[0].simplify()
            if re.max == -1 {
                if re.min == 0 {
                    return simplify1(OP_STAR, re.flags, sub, nil)
                }
                if re.min == 1 {
                    return simplify1(OP_PLUS, re.flags, sub, nil)
                }
                let mutable nre = &Regexp { op: OP_CONCAT }
                nre.sub = nre.sub0[..<0]
                {
                    let mutable i = 0
                    while i < re.min - 1 {
                        nre.sub = nre.sub.appending(sub)
                        i += 1
                    }
                }
                nre.sub = nre.sub.appending(simplify1(OP_PLUS, re.flags, sub, nil))
                return nre
            }
            if re.min == 1 and re.max == 1 {
                return sub
            }
            let mutable prefix: &Regexp = nil
            if re.min > 0 {
                prefix = &Regexp { op: OP_CONCAT }
                prefix.sub = prefix.sub0[..<0]
                {
                    let mutable i = 0
                    while i < re.min {
                        prefix.sub = prefix.sub.appending(sub)
                        i += 1
                    }
                }
            }
            if re.max > re.min {
                let mutable suffix = simplify1(OP_QUEST, re.flags, sub, nil)
                {
                    let mutable i = re.min + 1
                    while i < re.max {
                        let mutable nre2 = &Regexp { op: OP_CONCAT }
                        nre2.sub = nre2.sub0[..<0].appending_all([sub, suffix])
                        suffix = simplify1(OP_QUEST, re.flags, nre2, nil)
                        i += 1
                    }
                }
                if prefix == nil {
                    return suffix
                }
                prefix.sub = prefix.sub.appending(suffix)
            }
            if prefix != nil {
                return prefix
            }
            return &Regexp { op: OP_NO_MATCH }
        }
    }
    return re
}

// simplify1 implements Simplify for the unary OpStar,
// OpPlus, and OpQuest operators. It returns the simple regexp
// equivalent to
// Regexp{Op: op, Flags: flags, Sub: {sub}}
// under the assumption that sub is already simple, and
// without first allocating that structure. If the regexp
// to be returned turns out to be equivalent to re, simplify1
// returns re instead.
// simplify1 is factored out of Simplify because the implementation
// for other operators generates these unary expressions.
// Letting them call simplify1 makes sure the expressions they
// generate are simple.
function simplify1(op: Op, flags: Flags, sub: &Regexp, mutable re: &Regexp) -> &Regexp {
    if sub.op == OP_EMPTY_MATCH {
        return sub
    }
    if op == sub.op and flags & NON_GREEDY == sub.flags & NON_GREEDY {
        return sub
    }
    if re != nil and re.op == op and re.flags & NON_GREEDY == flags & NON_GREEDY and sub == re.sub[0] {
        return re
    }
    re = &Regexp { op: op, flags: flags }
    re.sub = re.sub0[..<0].appending(sub)
    return re
}
