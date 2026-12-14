// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/mediatype/consume_test.go
module mediatype

import testing

export function test_consume_token(mutable t: &testing::T) {
    let tests = ([[string; 3]; 4]) { ([string; 3]) { "foo bar", "foo", " bar" }, ([string; 3]) { "bar", "bar", "" }, ([string; 3]) { "", "", "" }, ([string; 3]) { " foo", "", " foo" } }
    for test in tests {
        let (token, rest) = consume_token(test[0])
        let expected_token = test[1]
        let expected_rest = test[2]
        if token != expected_token {
            t.errorf("expected to consume token '%s', not '%s' from '%s'", expected_token, token, test[0])
        } else if rest != expected_rest {
            t.errorf("expected to have left '%s', not '%s' after reading token '%s' from '%s'", expected_rest, rest, token, test[0])
        }
    }
}

export function test_consume_value(mutable t: &testing::T) {
    let tests = ([[string; 3]; 10]) { ([string; 3]) { "foo bar", "foo", " bar" }, ([string; 3]) { "bar", "bar", "" }, ([string; 3]) { " bar ", "", " bar " }, ([string; 3]) { "\"My value\"end", "My value", "end" }, ([string; 3]) { "\"My value\" end", "My value", " end" }, ([string; 3]) { "\"\\\\\" rest", "\\", " rest" }, ([string; 3]) { "\"My \\\" value\"end", "My \" value", "end" }, ([string; 3]) { "\"\\\" rest", "", "\"\\\" rest" }, ([string; 3]) { "\"C:\\dev\\go\\robots.txt\"", "C:\\dev\\go\\robots.txt", "" }, ([string; 3]) { "\"C:\\新建文件夹\\中文第二次测试.mp4\"", "C:\\新建文件夹\\中文第二次测试.mp4", "" } }
    for test in tests {
        let (value, rest) = consume_value(test[0])
        let expected_value = test[1]
        let expected_rest = test[2]
        if value != expected_value {
            t.errorf("expected to consume value [%s], not [%s] from [%s]", expected_value, value, test[0])
        } else if rest != expected_rest {
            t.errorf("expected to have left [%s], not [%s] after reading value [%s] from [%s]", expected_rest, rest, value, test[0])
        }
    }
}

export function test_consume_media_param(mutable t: &testing::T) {
    let tests = ([[string; 4]; 11]) { ([string; 4]) { " ; foo=bar", "foo", "bar", "" }, ([string; 4]) { "; foo=bar", "foo", "bar", "" }, ([string; 4]) { ";foo=bar", "foo", "bar", "" }, ([string; 4]) { ";FOO=bar", "foo", "bar", "" }, ([string; 4]) { ";foo=\"bar\"", "foo", "bar", "" }, ([string; 4]) { ";foo=\"bar\"; ", "foo", "bar", "; " }, ([string; 4]) { ";foo=\"bar\"; foo=baz", "foo", "bar", "; foo=baz" }, ([string; 4]) { " ; boundary=----CUT;", "boundary", "----CUT", ";" }, ([string; 4]) { " ; key=value;  blah=\"value\";name=\"foo\" ", "key", "value", ";  blah=\"value\";name=\"foo\" " }, ([string; 4]) { ";  blah=\"value\";name=\"foo\" ", "blah", "value", ";name=\"foo\" " }, ([string; 4]) { ";name=\"foo\" ", "name", "foo", " " } }
    for test in tests {
        let (param, value, rest) = consume_media_param(test[0])
        let expected_param = test[1]
        let expected_value = test[2]
        let expected_rest = test[3]
        if param != expected_param {
            t.errorf("expected to consume param [%s], not [%s] from [%s]", expected_param, param, test[0])
        } else if value != expected_value {
            t.errorf("expected to consume value [%s], not [%s] from [%s]", expected_value, value, test[0])
        } else if rest != expected_rest {
            t.errorf("expected to have left [%s], not [%s] after reading [%s/%s] from [%s]", expected_rest, rest, param, value, test[0])
        }
    }
}
