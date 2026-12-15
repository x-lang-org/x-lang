// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.3 — src/encoding/json/jsontext/state_test.x
module jsontext

import fmt
import slices
import strings
import testing
import unicode.utf8

export function test_pointer(mutable t: &testing::T) {
    let tests: [struct { in: Pointer, want_parent: Pointer, want_last: string, want_tokens: [string], want_valid: boolean }] = [struct { in: Pointer, want_parent: Pointer, want_last: string, want_tokens: [string], want_valid: boolean } {
        in: "",
        want_parent: "",
        want_last: "",
        want_tokens: nil,
        want_valid: true,
    }, struct { in: Pointer, want_parent: Pointer, want_last: string, want_tokens: [string], want_valid: boolean } {
        in: "a",
        want_parent: "",
        want_last: "a",
        want_tokens: ["a"],
        want_valid: false,
    }, struct { in: Pointer, want_parent: Pointer, want_last: string, want_tokens: [string], want_valid: boolean } {
        in: "~",
        want_parent: "",
        want_last: "~",
        want_tokens: ["~"],
        want_valid: false,
    }, struct { in: Pointer, want_parent: Pointer, want_last: string, want_tokens: [string], want_valid: boolean } {
        in: "/a",
        want_parent: "",
        want_last: "a",
        want_tokens: ["a"],
        want_valid: true,
    }, struct { in: Pointer, want_parent: Pointer, want_last: string, want_tokens: [string], want_valid: boolean } {
        in: "/foo/bar",
        want_parent: "/foo",
        want_last: "bar",
        want_tokens: ["foo", "bar"],
        want_valid: true,
    }, struct { in: Pointer, want_parent: Pointer, want_last: string, want_tokens: [string], want_valid: boolean } {
        in: "///",
        want_parent: "//",
        want_last: "",
        want_tokens: ["", "", ""],
        want_valid: true,
    }, struct { in: Pointer, want_parent: Pointer, want_last: string, want_tokens: [string], want_valid: boolean } {
        in: "/~0~1",
        want_parent: "",
        want_last: "~/",
        want_tokens: ["~/"],
        want_valid: true,
    }, struct { in: Pointer, want_parent: Pointer, want_last: string, want_tokens: [string], want_valid: boolean } {
        in: "/\xde\xad\xbe\xef",
        want_parent: "",
        want_last: "\xde\xad\xbe\xef",
        want_tokens: ["\xde\xad\xbe\xef"],
        want_valid: false,
    }]
    for tt in tests {
        {
            let got = tt.in.parent()
            if got != tt.want_parent {
                t.errorf("Pointer(%q).Parent = %q, want %q", tt.in, got, tt.want_parent)
            }
        }
        {
            let got = tt.in.last_token()
            if got != tt.want_last {
                t.errorf("Pointer(%q).Last = %q, want %q", tt.in, got, tt.want_last)
            }
        }
        if strings::has_prefix(tt.in as string, "/") {
            let mutable want_roundtrip = tt.in
            if not utf8::valid_string(want_roundtrip as string) {
                want_roundtrip = want_roundtrip as [character] as Pointer
            }
            {
                let got = tt.in.parent().append_token(tt.in.last_token())
                if got != want_roundtrip {
                    t.errorf("Pointer(%q).Parent().AppendToken(LastToken()) = %q, want %q", tt.in, got, tt.in)
                }
            }
            let mutable in = tt.in
            loop {
                if (in + "x").contains(tt.in) {
                    t.errorf("Pointer(%q).Contains(%q) = true, want false", in + "x", tt.in)
                }
                if not in.contains(tt.in) {
                    t.errorf("Pointer(%q).Contains(%q) = false, want true", in, tt.in)
                }
                if in == in.parent() {
                    break
                }
                in = in.parent()
            }
        }
        {
            let got = slices::collect(tt.in.tokens())
            if not slices::equal(got, tt.want_tokens) {
                t.errorf("Pointer(%q).Tokens = %q, want %q", tt.in, got, tt.want_tokens)
            }
        }
        {
            let got = tt.in.is_valid()
            if got != tt.want_valid {
                t.errorf("Pointer(%q).IsValid = %v, want %v", tt.in, got, tt.want_valid)
            }
        }
    }
}

export function test_state_machine(mutable t: &testing::T) {
    // To test a state machine, we pass an ordered sequence of operations and
    // check whether the current state is as expected.
    // The operation type is a union type of various possible operations,
    // which either call mutating methods on the state machine or
    // call accessor methods on state machine and verify the results.
    type Operation = any
    // StackLengths checks the results of stateEntry.length accessors.
    type StackLengths = [int64]
    // AppendTokens is sequence of token kinds to append where
    // none of them are expected to fail.
    // For example: `[nft]` is equivalent to the following sequence:
    // pushArray()
    // appendLiteral()
    // appendString()
    // appendNumber()
    // popArray()
    type AppendTokens = string
    // AppendToken is a single token kind to append with the expected error.
    struct AppendToken {
        kind: Kind,
        want: Error,
    }
    // NeedDelim checks the result of the needDelim accessor.
    struct NeedDelim {
        next: Kind,
        want: byte,
    }
    let tests: [struct { label: string, ops: [Operation] }] = [struct { label: string, ops: [Operation] } { label: "TopLevelValues", ops: [
        StackLengths { 0 }, NeedDelim { next: 'n', want: 0 }, "nft" as AppendTokens,
        StackLengths { 3 }, NeedDelim { next: '"', want: 0 }, "\"0[]{}" as AppendTokens,
        StackLengths { 7 }
    ] }, struct { label: string, ops: [Operation] } { label: "ArrayValues", ops: [
        StackLengths { 0 }, NeedDelim { next: '[', want: 0 }, "[" as AppendTokens,
        StackLengths { 1, 0 }, NeedDelim { next: 'n', want: 0 }, "nft" as AppendTokens,
        StackLengths { 1, 3 }, NeedDelim { next: '"', want: ',' }, "\"0[]{}" as AppendTokens,
        StackLengths { 1, 7 }, NeedDelim { next: ']', want: 0 }, "]" as AppendTokens,
        StackLengths { 1 }
    ] }, struct { label: string, ops: [Operation] } { label: "ObjectValues", ops: [
        StackLengths { 0 }, NeedDelim { next: '{', want: 0 }, "{" as AppendTokens,
        StackLengths { 1, 0 }, NeedDelim { next: '"', want: 0 }, "\"" as AppendTokens,
        StackLengths { 1, 1 }, NeedDelim { next: 'n', want: ':' }, "n" as AppendTokens,
        StackLengths { 1, 2 }, NeedDelim { next: '"', want: ',' }, "\"f\"t" as AppendTokens,
        StackLengths { 1, 6 }, "\"\"\"0\"[]\"{}" as AppendTokens, StackLengths { 1, 14 },
        NeedDelim { next: '}', want: 0 }, "}" as AppendTokens, StackLengths { 1 }
    ] }, struct { label: string, ops: [Operation] } { label: "ObjectCardinality", ops: [
        "{" as AppendTokens, AppendToken { kind: 'n', want: err_non_string_name },
        AppendToken { kind: 'f', want: err_non_string_name },
        AppendToken { kind: 't', want: err_non_string_name },
        AppendToken { kind: '0', want: err_non_string_name },
        AppendToken { kind: '{', want: err_non_string_name },
        AppendToken { kind: '[', want: err_non_string_name }, "\"" as AppendTokens,
        AppendToken { kind: '}', want: err_missing_value }, "\"" as AppendTokens,
        "}" as AppendTokens
    ] }, struct { label: string, ops: [Operation] } { label: "MismatchingDelims", ops: [
        AppendToken { kind: '}', want: err_mismatch_delim }, "[[{" as AppendTokens,
        AppendToken { kind: ']', want: err_mismatch_delim }, "}]" as AppendTokens,
        AppendToken { kind: '}', want: err_mismatch_delim }, "]" as AppendTokens,
        AppendToken { kind: ']', want: err_mismatch_delim }
    ] }]
    for tt in tests {
        t.run(tt.label, function(mutable t: &testing::T) {
            let mutable ops: [Operation] = nil
            for op in tt.ops {
                {
                    let (toks, ok) = try_as<AppendTokens>(op)
                    if ok {
                        for k in toks as [byte] {
                            ops = ops.appending(AppendToken { kind: k as Kind, want: nil })
                        }
                        continue
                    }
                }
                ops = ops.appending(op)
            }
            let mutable state = StateMachine {}
            state.reset()
            let mutable sequence: [Kind] = nil
            for op in ops {
                {
                    let op = op
                    when op is {
                        StackLengths as op => {
                            let mutable got: [int64] = nil
                            for i in 0..<state.depth() {
                                let e = state.index(i)
                                got = got.appending(e.length())
                            }
                            let want = op as [int64]
                            if not slices::equal(got, want) {
                                t.fatalf("%s: stack lengths mismatch:\ngot  %v\nwant %v", sequence, got, want)
                            }
                        }
                        AppendToken as op => {
                            let got = state.append(op.kind)
                            if not equal_error(got, op.want) {
                                t.fatalf("%s: append('%c') = %v, want %v", sequence, op.kind, got, op.want)
                            }
                            if got == nil {
                                sequence = sequence.appending(op.kind)
                            }
                        }
                        NeedDelim as op => {
                            {
                                let got = state.need_delim(op.next)
                                if got != op.want {
                                    t.fatalf("%s: needDelim('%c') = '%c', want '%c'", sequence, op.next, got, op.want)
                                }
                            }
                        }
                        _ => {
                            panic(fmt::sprintf("unknown operation: %T", op))
                        }
                    }
                }
            }
        })
    }
}

// StateMachine.append is a thin wrapper over the other append, pop, or push methods
// based on the token kind.
function (mutable s: &StateMachine).append(k: Kind) -> Error {
    when k is {
        'n' | 'f' | 't' => {
            return s.append_literal()
        }
        '"' => {
            return s.append_string()
        }
        '0' => {
            return s.append_number()
        }
        '{' => {
            return s.push_object()
        }
        '}' => {
            return s.pop_object()
        }
        '[' => {
            return s.push_array()
        }
        ']' => {
            return s.pop_array()
        }
        _ => {
            panic(fmt::sprintf("invalid token kind: '%c'", k))
        }
    }
}

export function test_object_namespace(mutable t: &testing::T) {
    type Operation = any
    struct Insert {
        name: string,
        want_inserted: boolean,
    }
    struct RemoveLast {}
    let ops: [Operation] = [
        Insert { name: "\"\"", want_inserted: true }, RemoveLast {},
        Insert { name: "\"\"", want_inserted: true },
        Insert { name: "\"\"", want_inserted: false },
        Insert { name: "\"alpha\"", want_inserted: true },
        Insert { name: "\"ALPHA\"", want_inserted: true },
        Insert { name: "\"alpha\"", want_inserted: false },
        Insert { name: "\"\\u0061\\u006c\\u0070\\u0068\\u0061\"", want_inserted: false },
        RemoveLast {}, Insert { name: "\"alpha\"", want_inserted: false }, RemoveLast {},
        Insert { name: "\"alpha\"", want_inserted: true }, RemoveLast {},
        Insert { name: "\"alpha\"", want_inserted: true },
        Insert { name: "\"bravo\"", want_inserted: true },
        Insert { name: "\"charlie\"", want_inserted: true },
        Insert { name: "\"delta\"", want_inserted: true },
        Insert { name: "\"echo\"", want_inserted: true },
        Insert { name: "\"foxtrot\"", want_inserted: true },
        Insert { name: "\"golf\"", want_inserted: true },
        Insert { name: "\"hotel\"", want_inserted: true },
        Insert { name: "\"india\"", want_inserted: true },
        Insert { name: "\"juliet\"", want_inserted: true },
        Insert { name: "\"kilo\"", want_inserted: true },
        Insert { name: "\"lima\"", want_inserted: true },
        Insert { name: "\"mike\"", want_inserted: true },
        Insert { name: "\"november\"", want_inserted: true },
        Insert { name: "\"oscar\"", want_inserted: true },
        Insert { name: "\"papa\"", want_inserted: true },
        Insert { name: "\"quebec\"", want_inserted: true },
        Insert { name: "\"romeo\"", want_inserted: true },
        Insert { name: "\"sierra\"", want_inserted: true },
        Insert { name: "\"tango\"", want_inserted: true },
        Insert { name: "\"uniform\"", want_inserted: true },
        Insert { name: "\"victor\"", want_inserted: true },
        Insert { name: "\"whiskey\"", want_inserted: true },
        Insert { name: "\"xray\"", want_inserted: true },
        Insert { name: "\"yankee\"", want_inserted: true },
        Insert { name: "\"zulu\"", want_inserted: true },
        Insert { name: "\"" + "\ufffd" + "\"", want_inserted: true },
        Insert { name: "\"" + "\ufffd" + "\"", want_inserted: false },
        Insert { name: "\"\\ufffd\"", want_inserted: false },
        Insert { name: "\"\\uFFFD\"", want_inserted: false },
        Insert { name: "\"" + "\xff" + "\"", want_inserted: false }, RemoveLast {},
        Insert { name: "\"" + "\ufffd" + "\"", want_inserted: true },
        Insert { name: "\"☺☻☹\"", want_inserted: true },
        Insert { name: "\"☺☻☹\"", want_inserted: false }, RemoveLast {},
        Insert { name: "\"☺☻☹\"", want_inserted: true }
    ]
    let mutable ns = ObjectNamespace {}
    let mutable want_names = ([string])::with_length(0)
    for reset in (([boolean]) { false, true }) {
        if reset {
            ns.reset()
            want_names = nil
        }
        for (i, op) in ops {
            {
                let op = op
                when op is {
                    Insert as op => {
                        let got_inserted = ns.insert_quoted(op.name as [byte], false)
                        if got_inserted != op.want_inserted {
                            t.fatalf("%d: objectNamespace{%v}.insert(%v) = %v, want %v", i, strings::join(want_names, " "), op.name, got_inserted, op.want_inserted)
                        }
                        if got_inserted {
                            let (b, _) = append_unquote(nil, op.name as [byte])
                            want_names = want_names.appending(b as string)
                        }
                    }
                    RemoveLast => {
                        ns.remove_last()
                        want_names = want_names[..<want_names.length() - 1]
                    }
                    _ => {
                        panic(fmt::sprintf("unknown operation: %T", op))
                    }
                }
            }
            let mutable got_names = ([string])::with_length(0)
            for i in 0..<ns.length() {
                got_names = got_names.appending(ns.get_unquoted(i) as string)
            }
            if not slices::equal(got_names, want_names) {
                t.fatalf("%d: objectNamespace = {%v}, want {%v}", i, strings::join(got_names, " "), strings::join(want_names, " "))
            }
        }
        if ns.map_names != nil {
            t.errorf("objectNamespace.mapNames = non-nil, want nil")
        }
        for i in 0..<64 {
            ns.insert_unquoted(fmt::sprintf("name%d", i) as [byte])
        }
        if ns.map_names == nil {
            t.errorf("objectNamespace.mapNames = nil, want non-nil")
        }
    }
}
