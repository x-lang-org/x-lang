// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/jsontext/fuzz_test.go
module jsontext

import bytes
import errors
import io
import math.rand
import slices
import testing
import encoding.json.internal.jsontest

export function fuzz_coder(mutable f: &testing::F) {
    for td in coder_testdata {
        f.add(0 as int64, td.in as [byte])
    }
    for td in decoder_error_testdata {
        f.add(0 as int64, td.in as [byte])
    }
    for td in encoder_error_testdata {
        f.add(0 as int64, td.want_out as [byte])
    }
    for td in jsontest::data {
        f.add(0 as int64, td.data())
    }
    f.fuzz(function(mutable t: &testing::T, seed: int64, b: [byte]) {
        let mutable tok_vals: [TokOrVal] = nil
        let rn = rand::new_source(seed)
        let src = bytes::new_reader(b)
        let mutable dec = new_decoder(src)
        loop {
            if rn.int63() % 8 > 0 {
                let (tok, err) = dec.read_token()
                if err != nil {
                    if err == io::eof {
                        break
                    }
                    t.common.skipf("Decoder.ReadToken error: %v", err)
                }
                tok_vals = tok_vals.appending(tok.clone())
            } else {
                let (val, err) = dec.read_value()
                if err != nil {
                    {
                        let expect_error = dec.peek_kind() == '}' or dec.peek_kind() == ']'
                        if expect_error {
                            {
                                let (_, ok) = errors::as_type<&SyntacticError>(err)
                                if ok {
                                    continue
                                }
                            }
                        }
                    }
                    if err == io::eof {
                        break
                    }
                    t.common.skipf("Decoder.ReadValue error: %v", err)
                }
                tok_vals = tok_vals.appending(zero_value.extend(val))
            }
        }
        let dst = &bytes::Buffer {}
        let mutable enc = new_encoder(dst)
        for tok_val in tok_vals {
            when tok_val is {
                Token as tok_val => {
                    {
                        let err = enc.write_token(tok_val)
                        if err != nil {
                            t.common.fatalf("Encoder.WriteToken error: %v", err)
                        }
                    }
                }
                Value as tok_val => {
                    {
                        let err = enc.write_value(tok_val)
                        if err != nil {
                            t.common.fatalf("Encoder.WriteValue error: %v", err)
                        }
                    }
                }
            }
        }
        let mutable got: [Token] = nil
        let mutable want: [Token] = nil
        {
            let mutable dec = new_decoder(bytes::new_reader(b))
            while dec.peek_kind() > 0 {
                let (tok, err) = dec.read_token()
                if err != nil {
                    t.common.fatalf("Decoder.ReadToken error: %v", err)
                }
                got = got.appending(tok.clone())
            }
        }
        {
            let mutable dec = new_decoder(dst)
            while dec.peek_kind() > 0 {
                let (tok, err) = dec.read_token()
                if err != nil {
                    t.common.fatalf("Decoder.ReadToken error: %v", err)
                }
                want = want.appending(tok.clone())
            }
        }
        if not equal_tokens(got, want) {
            t.common.fatalf("mismatching output:\ngot  %v\nwant %v", got, want)
        }
    })
}

export function fuzz_resumable_decoder(mutable f: &testing::F) {
    for td in resumable_decoder_testdata {
        f.add(0 as int64, td as [byte])
    }
    f.fuzz(function(mutable t: &testing::T, seed: int64, b: [byte]) {
        let rn = rand::new_source(seed)
        t.run("ReadToken", function(mutable t: &testing::T) {
            let mutable dec_got = new_decoder(&FaultyBuffer { b: b, max_bytes: 8, rand: rn })
            let mutable dec_want = new_decoder(bytes::new_reader(b))
            let (got_tok, got_err) = dec_got.read_token()
            let (want_tok, want_err) = dec_want.read_token()
            if got_tok.string() != want_tok.string() or not equal_error(got_err, want_err) {
                t.common.errorf("Decoder.ReadToken = (%v, %v), want (%v, %v)", got_tok, got_err, want_tok, want_err)
            }
        })
        t.run("ReadValue", function(mutable t: &testing::T) {
            let mutable dec_got = new_decoder(&FaultyBuffer { b: b, max_bytes: 8, rand: rn })
            let mutable dec_want = new_decoder(bytes::new_reader(b))
            let (got_val, got_err) = dec_got.read_value()
            let (want_val, want_err) = dec_want.read_value()
            if not slices::equal(got_val, want_val) or not equal_error(got_err, want_err) {
                t.common.errorf("Decoder.ReadValue = (%s, %v), want (%s, %v)", got_val, got_err, want_val, want_err)
            }
        })
    })
}

export function fuzz_value_format(mutable f: &testing::F) {
    for td in value_testdata {
        f.add(0 as int64, td.in as [byte])
    }
    let is_valid = function(b: [byte], opts: [Options]...) -> boolean {
        let mutable d = new_decoder(bytes::new_reader(b), opts...)
        let (_, err_val) = d.read_value()
        let (_, err_eof) = d.read_token()
        return err_val == nil and err_eof == io::eof
    }
    let strip_whitespace = function(in: [byte]) -> [byte] {
        let mutable out: [byte] = nil
        out = ([byte])::with_capacity(in.length())
        for c in in {
            when c is {
                ' ' | '\n' | '\r' | '\t' => {
                }
                _ => {
                    out = out.appending(c)
                }
            }
        }
        return out
    }
    let all_options: [Options] = [
        allow_duplicate_names(true), allow_invalid_utf8(true), escape_for_html(true),
        escape_for_js(true), preserve_raw_strings(true), canonicalize_raw_ints(true),
        canonicalize_raw_floats(true), reorder_raw_objects(true), space_after_colon(true),
        space_after_comma(true), multiline(true), with_indent("\t"), with_indent_prefix("    ")
    ]
    f.fuzz(function(mutable t: &testing::T, seed: int64, b: [byte]) {
        let valid_rfc7159 = is_valid(b, allow_invalid_utf8(true), allow_duplicate_names(true))
        let valid_rfc8259 = is_valid(b, allow_invalid_utf8(false), allow_duplicate_names(true))
        let valid_rfc7493 = is_valid(b, allow_invalid_utf8(false), allow_duplicate_names(false))
        when {
            not valid_rfc7159 and valid_rfc8259 => {
                t.common.errorf("invalid input per RFC 7159 implies invalid per RFC 8259")
            }
            not valid_rfc8259 and valid_rfc7493 => {
                t.common.errorf("invalid input per RFC 8259 implies invalid per RFC 7493")
            }
        }
        let got_valid = (b as Value).is_valid()
        let want_valid = valid_rfc7493
        if got_valid != want_valid {
            t.common.errorf("Value.IsValid = %v, want %v", got_valid, want_valid)
        }
        let mutable got_compacted = b as string as Value
        let got_compact_ok = got_compacted.compact() == nil
        let want_compact_ok = valid_rfc7159
        if not bytes::equal(strip_whitespace(got_compacted), strip_whitespace(b)) {
            t.common.errorf("stripWhitespace(Value.Compact) = %s, want %s", strip_whitespace(got_compacted), strip_whitespace(b))
        }
        if got_compact_ok != want_compact_ok {
            t.common.errorf("Value.Compact success mismatch: got %v, want %v", got_compact_ok, want_compact_ok)
        }
        let mutable got_indented = b as string as Value
        let got_indent_ok = got_indented.indent() == nil
        let want_indent_ok = valid_rfc7159
        if not bytes::equal(strip_whitespace(got_indented), strip_whitespace(b)) {
            t.common.errorf("stripWhitespace(Value.Indent) = %s, want %s", strip_whitespace(got_indented), strip_whitespace(b))
        }
        if got_indent_ok != want_indent_ok {
            t.common.errorf("Value.Indent success mismatch: got %v, want %v", got_indent_ok, want_indent_ok)
        }
        let mutable got_canonicalized = b as string as Value
        let got_canonicalize_ok = got_canonicalized.canonicalize() == nil
        let want_canonicalize_ok = valid_rfc7493
        if got_canonicalize_ok != want_canonicalize_ok {
            t.common.errorf("Value.Canonicalize success mismatch: got %v, want %v", got_canonicalize_ok, want_canonicalize_ok)
        }
        let mutable opts: [Options] = nil
        let mutable rn = rand::new(rand::new_source(seed))
        for opt in all_options {
            if rn.intn(all_options.length() / 4) == 0 {
                opts = opts.appending(opt)
            }
        }
        let mutable v = b as Value
        v.format(opts...)
    })
}
