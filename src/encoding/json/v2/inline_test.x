// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.1 — src/encoding/json/v2/inline_test.x
module json

import os
import os.exec
import strings
import testing

// Whether a function is inlinable is dependent on the Go compiler version
// and also relies on the presence of the Go toolchain itself being installed.
// This test is disabled by default and explicitly enabled with an
// environment variable that is specified in our integration tests,
// which have fine control over exactly which Go version is being tested.
let test_inline_inner = os::getenv("TEST_INLINE") != ""

export function test_inline(mutable t: &testing::T) {
    if not test_inline_inner {
        t.skip_now()
    }
    let pkgs: {string: {string: boolean}} = {
        ".": { "hash64": true, "foldName": true },
        "./internal/jsonwire": {
            "ConsumeWhitespace": true,
            "ConsumeNull": true,
            "ConsumeFalse": true,
            "ConsumeTrue": true,
            "ConsumeSimpleString": true,
            "ConsumeString": true,
            "ConsumeSimpleNumber": true,
            "ConsumeNumber": true,
            "UnquoteMayCopy": true,
            "HasSuffixByte": true,
            "TrimSuffixByte": true,
            "TrimSuffixString": true,
            "TrimSuffixWhitespace": true,
        },
        "./jsontext": {
            "encoderState.NeedFlush": true,
            "Decoder.ReadToken": true,
            "Decoder.ReadValue": true,
            "Encoder.WriteToken": true,
            "Encoder.WriteValue": true,
            "decodeBuffer.needMore": true,
            "stateMachine.appendLiteral": true,
            "stateMachine.appendNumber": true,
            "stateMachine.appendString": true,
            "stateMachine.Depth": true,
            "stateMachine.reset": true,
            "stateMachine.MayAppendDelim": true,
            "stateMachine.needDelim": true,
            "stateMachine.popArray": true,
            "stateMachine.popObject": true,
            "stateMachine.pushArray": true,
            "stateMachine.pushObject": true,
            "stateEntry.Increment": true,
            "stateEntry.decrement": true,
            "stateEntry.isArray": true,
            "stateEntry.isObject": true,
            "stateEntry.Length": true,
            "stateEntry.needImplicitColon": true,
            "stateEntry.needImplicitComma": true,
            "stateEntry.NeedObjectName": true,
            "stateEntry.needObjectValue": true,
            "objectNameStack.reset": true,
            "objectNameStack.length": true,
            "objectNameStack.getUnquoted": true,
            "objectNameStack.push": true,
            "objectNameStack.ReplaceLastQuotedOffset": true,
            "objectNameStack.replaceLastUnquotedName": true,
            "objectNameStack.pop": true,
            "objectNameStack.ensureCopiedBuffer": true,
            "objectNamespace.insertQuoted": true,
            "objectNamespace.InsertUnquoted": true,
            "Token.String": true,
        },
    }
    for (pkg, fncs) in pkgs {
        let mutable cmd = exec::command("go", "build", "-gcflags=-m", pkg)
        let (b, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("exec.Command error: %v\n\n%s", err, b)
        }
        for line in strings::split(b as string, "\n") {
            const PHRASE = ": can inline "
            {
                let i = strings::index(line, PHRASE)
                if i >= 0 {
                    let mutable fnc = line[i + PHRASE.length()..]
                    fnc = strings::replace_all(fnc, "(", "")
                    fnc = strings::replace_all(fnc, "*", "")
                    fnc = strings::replace_all(fnc, ")", "")
                    fncs.remove(fnc)
                }
            }
        }
        for fnc in fncs.keys() {
            t.errorf("%v is not inlinable, expected it to be", fnc)
        }
    }
}
