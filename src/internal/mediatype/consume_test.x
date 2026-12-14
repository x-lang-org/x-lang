// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/mediatype/consume_test.go
module mediatype

import testing

export function test_consume_token(mutable t: &testing::T) {
    let tests: [[string; 3]; 4] = [["foo bar", "foo", " bar"], ["bar", "bar", ""], ["", "", ""], [" foo", "", " foo"]]
    for test in tests {
        let (token, rest) = consume_token(test[0])
        let expected_token = test[1]
        let expected_rest = test[2]
        if token != expected_token {
            t.common.errorf("expected to consume token '%s', not '%s' from '%s'", expected_token, token, test[0])
        } else if rest != expected_rest {
            t.common.errorf("expected to have left '%s', not '%s' after reading token '%s' from '%s'", expected_rest, rest, token, test[0])
        }
    }
}

export function test_consume_value(mutable t: &testing::T) {
    let tests: [[string; 3]; 10] = [
        ["foo bar", "foo", " bar"], ["bar", "bar", ""], [" bar ", "", " bar "],
        ["\"My value\"end", "My value", "end"], ["\"My value\" end", "My value", " end"],
        ["\"\\\\\" rest", "\\", " rest"], ["\"My \\\" value\"end", "My \" value", "end"],
        ["\"\\\" rest", "", "\"\\\" rest"],
        ["\"C:\\dev\\go\\robots.txt\"", "C:\\dev\\go\\robots.txt", ""],
        ["\"C:\\新建文件夹\\中文第二次测试.mp4\"", "C:\\新建文件夹\\中文第二次测试.mp4", ""]
    ]
    for test in tests {
        let (value, rest) = consume_value(test[0])
        let expected_value = test[1]
        let expected_rest = test[2]
        if value != expected_value {
            t.common.errorf("expected to consume value [%s], not [%s] from [%s]", expected_value, value, test[0])
        } else if rest != expected_rest {
            t.common.errorf("expected to have left [%s], not [%s] after reading value [%s] from [%s]", expected_rest, rest, value, test[0])
        }
    }
}

export function test_consume_media_param(mutable t: &testing::T) {
    let tests: [[string; 4]; 11] = [
        [" ; foo=bar", "foo", "bar", ""], ["; foo=bar", "foo", "bar", ""],
        [";foo=bar", "foo", "bar", ""], [";FOO=bar", "foo", "bar", ""],
        [";foo=\"bar\"", "foo", "bar", ""], [";foo=\"bar\"; ", "foo", "bar", "; "],
        [";foo=\"bar\"; foo=baz", "foo", "bar", "; foo=baz"],
        [" ; boundary=----CUT;", "boundary", "----CUT", ";"],
        [" ; key=value;  blah=\"value\";name=\"foo\" ", "key", "value", ";  blah=\"value\";name=\"foo\" "],
        [";  blah=\"value\";name=\"foo\" ", "blah", "value", ";name=\"foo\" "],
        [";name=\"foo\" ", "name", "foo", " "]
    ]
    for test in tests {
        let (param, value, rest) = consume_media_param(test[0])
        let expected_param = test[1]
        let expected_value = test[2]
        let expected_rest = test[3]
        if param != expected_param {
            t.common.errorf("expected to consume param [%s], not [%s] from [%s]", expected_param, param, test[0])
        } else if value != expected_value {
            t.common.errorf("expected to consume value [%s], not [%s] from [%s]", expected_value, value, test[0])
        } else if rest != expected_rest {
            t.common.errorf("expected to have left [%s], not [%s] after reading [%s/%s] from [%s]", expected_rest, rest, param, value, test[0])
        }
    }
}
