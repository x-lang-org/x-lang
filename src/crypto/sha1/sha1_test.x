// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// SHA-1 hash algorithm. See RFC 3174.

// Translated from go1.27.5 src/crypto/sha1/sha1_test.go
module sha1

import bytes
import crypto.internal.boring
import crypto.internal.cryptotest
import encoding
import fmt
import hash
import io
import testing
import unsafe as _

struct Sha1Test {
    out: string,
    in: string,
    half_state: string,
}

let golden: [Sha1Test] = [
    Sha1Test { out: "76245dbf96f661bd221046197ab8b9f063f11bad", in: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n", half_state: "sha\x01\v\xa0)I\xdeq(8h\x9ev\xe5\x88[\xf8\x81\x17\xba4Daaaaaaaaaaaaaaaaaaaaaa\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x96" },
    Sha1Test { out: "da39a3ee5e6b4b0d3255bfef95601890afd80709", in: "", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" },
    Sha1Test { out: "86f7e437faa5a7fce15d1ddcb9eaeaea377667b8", in: "a", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" },
    Sha1Test { out: "da23614e02469a0d7c7bd1bdab5c9c474b1904dc", in: "ab", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0a\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x01" },
    Sha1Test { out: "a9993e364706816aba3e25717850c26c9cd0d89d", in: "abc", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0a\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x01" },
    Sha1Test { out: "81fe8bfe87576c3ecb22426f8e57847382917acf", in: "abcd", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0ab\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02" },
    Sha1Test { out: "03de6c570bfe24bfc328ccd7ca46b76eadaf4334", in: "abcde", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0ab\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02" },
    Sha1Test { out: "1f8ac10f23c5b5bc1167bda84b833e5c057a77d2", in: "abcdef", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0abc\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x03" },
    Sha1Test { out: "2fb5e13419fc89246865e7a324f476ec624e8740", in: "abcdefg", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0abc\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x03" },
    Sha1Test { out: "425af12a0743502b322e93a015bcf868e324d56a", in: "abcdefgh", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0abcd\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x04" },
    Sha1Test { out: "c63b19f1e4c8b5f76b25c49b8b87f57d8e4872a1", in: "abcdefghi", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0abcd\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x04" },
    Sha1Test { out: "d68c19a0a345b7eab78d5e11e991c026ec60db63", in: "abcdefghij", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0abcde\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x05" },
    Sha1Test { out: "ebf81ddcbe5bf13aaabdc4d65354fdf2044f38a7", in: "Discard medicine more than two years old.", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0Discard medicine mor\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x14" },
    Sha1Test { out: "e5dea09392dd886ca63531aaa00571dc07554bb6", in: "He who has a shady past knows that nice guys finish last.", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0He who has a shady past know\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x1c" },
    Sha1Test { out: "45988f7234467b94e3e9494434c96ee3609d8f8f", in: "I wouldn't marry him with a ten foot pole.", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0I wouldn't marry him \x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x15" },
    Sha1Test { out: "55dee037eb7460d5a692d1ce11330b260e40c988", in: "Free! Free!/A trip/to Mars/for 900/empty jars/Burma Shave", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0Free! Free!/A trip/to Mars/f\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x1c" },
    Sha1Test { out: "b7bc5fb91080c7de6b582ea281f8a396d7c0aee8", in: "The days of the digital watch are numbered.  -Tom Stoppard", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0The days of the digital watch\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x1d" },
    Sha1Test { out: "c3aed9358f7c77f523afe86135f06b95b3999797", in: "Nepal premier won't resign.", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0Nepal premier\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\r" },
    Sha1Test { out: "6e29d302bf6e3a5e4305ff318d983197d6906bb9", in: "For every action there is an equal and opposite government program.", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0For every action there is an equa\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00!" },
    Sha1Test { out: "597f6a540010f94c15d71806a99a2c8710e747bd", in: "His money is twice tainted: 'taint yours and 'taint mine.", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0His money is twice tainted: \x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x1c" },
    Sha1Test { out: "6859733b2590a8a091cecf50086febc5ceef1e80", in: "There is no reason for any individual to have a computer in their home. -Ken Olsen, 1977", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0There is no reason for any individual to hav\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00," },
    Sha1Test { out: "514b2630ec089b8aee18795fc0cf1f4860cdacad", in: "It's a tiny change to the code and not completely disgusting. - Bob Manchek", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0It's a tiny change to the code and no\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00%" },
    Sha1Test { out: "c5ca0d4a7b6676fc7aa72caa41cc3d5df567ed69", in: "size:  a.out:  bad magic", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0size:  a.out\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\f" },
    Sha1Test { out: "74c51fa9a04eadc8c1bbeaa7fc442f834b90a00a", in: "The major problem is with sendmail.  -Mark Horton", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0The major problem is wit\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x18" },
    Sha1Test { out: "0b4c4ce5f52c3ad2821852a8dc00217fa18b8b66", in: "Give me a rock, paper and scissors and I will move the world.  CCFestoon", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0Give me a rock, paper and scissors a\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00$" },
    Sha1Test { out: "3ae7937dd790315beb0f48330e8642237c61550a", in: "If the enemy is within range, then so are you.", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0If the enemy is within \x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x17" },
    Sha1Test { out: "410a2b296df92b9a47412b13281df8f830a9f44b", in: "It's well we cannot hear the screams/That we create in others' dreams.", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0It's well we cannot hear the scream\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00#" },
    Sha1Test { out: "841e7c85ca1adcddbdd0187f1289acb5c642f7f5", in: "You remind me of a TV show, but that's all right: I watch it anyway.", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0You remind me of a TV show, but th\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\"" },
    Sha1Test { out: "163173b825d03b952601376b25212df66763e1db", in: "C is as portable as Stonehedge!!", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0C is as portable\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x10" },
    Sha1Test { out: "32b0377f2687eb88e22106f133c586ab314d5279", in: "Even if I could be Shakespeare, I think I should still choose to be Faraday. - A. Huxley", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0Even if I could be Shakespeare, I think I sh\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00," },
    Sha1Test { out: "0885aaf99b569542fd165fa44e322718f4a984e0", in: "The fugacity of a constituent in a mixture of gases at a given temperature is proportional to its mole fraction.  Lewis-Randall Rule", half_state: "sha\x01x}\xf4\r\xeb\xf2\x10\x87\xe8[\xb2JA$D\xb7\u063ax8em\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00B" },
    Sha1Test { out: "6627d6904d71420b0bf3886ab629623538689f45", in: "How can you write a big system without C++?  -Paul Glick", half_state: "sha\x01gE#\x01\xef\u036b\x89\x98\xba\xdc\xfe\x102Tv\xc3\xd2\xe1\xf0How can you write a big syst\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x1c" }
]

//go:linkname test_golden crypto/sha1.TestGolden
export function test_golden(t: &testing::T) {
    cryptotest::test_all_implementations(t, "sha1", test_golden_inner)
}

//go:linkname test_golden_inner crypto/sha1.testGolden
function test_golden_inner(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < golden.length() {
            let g = golden[i]
            let s = fmt::sprintf("%x", sum(g.in as [byte]))
            if s != g.out {
                t.fatalf("Sum function: sha1(%s) = %s want %s", g.in, s, g.out)
            }
            let c = new()
            {
                let mutable j = 0
                while j < 4 {
                    let mutable sum_1: [byte] = nil
                    when j is {
                        0 | 1 => {
                            io::write_string(c, g.in)
                            sum_1 = c.sum(nil)
                        }
                        2 => {
                            io::write_string(c, g.in[..<g.in.length() / 2])
                            c.sum(nil)
                            io::write_string(c, g.in[g.in.length() / 2..])
                            sum_1 = c.sum(nil)
                        }
                        3 => {
                            if boring::ENABLED {
                                j += 1
                                continue
                            }
                            io::write_string(c, g.in[..<g.in.length() / 2])
                            (assert_as<&Digest>(c)).constant_time_sum(nil)
                            io::write_string(c, g.in[g.in.length() / 2..])
                            sum_1 = (assert_as<&Digest>(c)).constant_time_sum(nil)
                        }
                    }
                    let s = fmt::sprintf("%x", sum_1)
                    if s != g.out {
                        t.fatalf("sha1[%d](%s) = %s want %s", j, g.in, s, g.out)
                    }
                    c.reset()
                    j += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname test_golden_marshal crypto/sha1.TestGoldenMarshal
export function test_golden_marshal(t: &testing::T) {
    cryptotest::test_all_implementations(t, "sha1", test_golden_marshal_inner)
}

//go:linkname test_golden_marshal_inner crypto/sha1.testGoldenMarshal
function test_golden_marshal_inner(mutable t: &testing::T) {
    let h = new()
    let h2 = new()
    for g in golden {
        h.reset()
        h2.reset()
        io::write_string(h, g.in[..<g.in.length() / 2])
        let (state, mutable err) = (assert_as<encoding::BinaryMarshaler>(h)).marshal_binary()
        if err != nil {
            t.errorf("could not marshal: %v", err)
            continue
        }
        let mutable state_append: [byte] = nil
        (state_append, err) = (assert_as<encoding::BinaryAppender>(h)).append_binary(([byte])::with_length_and_capacity(4, 32))
        if err != nil {
            t.errorf("could not marshal: %v", err)
            continue
        }
        state_append = state_append[4..]
        if state as string != g.half_state {
            t.errorf("sha1(%q) state = %+q, want %+q", g.in, state, g.half_state)
            continue
        }
        if state_append as string != g.half_state {
            t.errorf("sha1(%q) stateAppend = %+q, want %+q", g.in, state_append, g.half_state)
            continue
        }
        {
            let err = (assert_as<encoding::BinaryUnmarshaler>(h2)).unmarshal_binary(state)
            if err != nil {
                t.errorf("could not unmarshal: %v", err)
                continue
            }
        }
        io::write_string(h, g.in[g.in.length() / 2..])
        io::write_string(h2, g.in[g.in.length() / 2..])
        {
            let actual = h.sum(nil)
            let actual2 = h2.sum(nil)
            if not bytes::equal(actual, actual2) {
                t.errorf("sha1(%q) = 0x%x != marshaled 0x%x", g.in, actual, actual2)
            }
        }
    }
}

//go:linkname test_size crypto/sha1.TestSize
export function test_size(mutable t: &testing::T) {
    let c = new()
    {
        let got = c.size()
        if got != SIZE {
            t.errorf("Size = %d; want %d", got, SIZE)
        }
    }
}

//go:linkname test_block_size crypto/sha1.TestBlockSize
export function test_block_size(mutable t: &testing::T) {
    let c = new()
    {
        let got = c.block_size()
        if got != BLOCK_SIZE {
            t.errorf("BlockSize = %d; want %d", got, BLOCK_SIZE)
        }
    }
}

// Tests for unmarshaling hashes that have hashed a large amount of data
// The initial hash generation is omitted from the test, because it takes a long time.
// The test contains some already-generated states, and their expected sums
// Tests a problem that is outlined in GitHub issue #29543
// The problem is triggered when an amount of data has been hashed for which
// the data length has a 1 in the 32nd bit. When casted to int, this changes
// the sign of the value, and causes the modulus operation to return a
// different result.
struct UnmarshalTest {
    state: string,
    sum: string,
}

//go:linkname large_unmarshal_tests crypto/sha1.largeUnmarshalTests
let large_unmarshal_tests: [UnmarshalTest] = [UnmarshalTest { state: "sha\x01\x13\xbc\xfe\x83\x8c\xbd\xdfP\x1f\xd8ڿ<\x9eji8t\xe1\xa5@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuv\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x01\xa7VCw", sum: "bc6245c9959cc33e1c2592e5c9ea9b5d0431246c" }, UnmarshalTest { state: "sha\x01m;\x16\xa6R\xbe@\xa9nĈ\xf9S\x03\x00B\xc2\xdcv\xcf@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuv\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x01\x87VCw", sum: "8f2d1c0e4271768f35feb918bfe21ea1387a2072" }]

//go:linkname safe_sum crypto/sha1.safeSum
function safe_sum(h: hash::Hash) -> ([byte], Error) {
    let mutable err: Error = nil
    _ = err
    defer function() {
        {
            let r = recover()
            if r != nil {
                err = fmt::errorf("sum panic: %v", r)
            }
        }
    }()
    return (h.sum(nil), nil)
}

//go:linkname test_large_hashes crypto/sha1.TestLargeHashes
export function test_large_hashes(t: &testing::T) {
    cryptotest::test_all_implementations(t, "sha1", test_large_hashes_inner)
}

//go:linkname test_large_hashes_inner crypto/sha1.testLargeHashes
function test_large_hashes_inner(mutable t: &testing::T) {
    for (i, test) in large_unmarshal_tests {
        let h = new()
        {
            let err = (assert_as<encoding::BinaryUnmarshaler>(h)).unmarshal_binary(test.state as [byte])
            if err != nil {
                t.errorf("test %d could not unmarshal: %v", i, err)
                continue
            }
        }
        let (sum, err) = safe_sum(h)
        if err != nil {
            t.errorf("test %d could not sum: %v", i, err)
            continue
        }
        if fmt::sprintf("%x", sum) != test.sum {
            t.errorf("test %d sum mismatch: expect %s got %x", i, test.sum, sum)
        }
    }
}

//go:linkname test_allocations crypto/sha1.TestAllocations
export function test_allocations(mutable t: &testing::T) {
    cryptotest::skip_test_allocations(t)
    let in = "hello, world!" as [byte]
    let mutable out = ([byte])::with_capacity(SIZE)
    let h = new()
    let n = testing::allocs_per_run(10, function() {
        h.reset()
        h.write(in)
        out = h.sum(out[..<0])
    }) as integer
    if n > 0 {
        t.errorf("allocs = %d, want 0", n)
    }
}

//go:linkname test_sha1_hash crypto/sha1.TestSHA1Hash
export function test_sha1_hash(t: &testing::T) {
    cryptotest::test_all_implementations(t, "sha1", function(t: &testing::T) {
        cryptotest::test_hash(t, new)
    })
}

//go:linkname test_extra_methods crypto/sha1.TestExtraMethods
export function test_extra_methods(t: &testing::T) {
    let mutable h = maybe_cloner(new())
    cryptotest::no_extra_methods(t, &h, "ConstantTimeSum", "MarshalBinary", "UnmarshalBinary", "AppendBinary")
}

//go:linkname maybe_cloner crypto/sha1.maybeCloner
function maybe_cloner(mutable h: hash::Hash) -> any {
    {
        let (mutable c, ok) = try_as<hash::Cloner>(h)
        if ok {
            return &c
        }
    }
    return &h
}

//go:linkname test_out_of_bounds_read crypto/sha1.TestOutOfBoundsRead
export function test_out_of_bounds_read(t: &testing::T) {
    cryptotest::test_all_implementations(t, "sha1", function(t: &testing::T) {
        let (start, end) = cryptotest::boundary_slices(t, 1000)
        for i in 0..<start.length() + 1 {
            sum(start[..<i])
            sum(start[start.length() - i..])
            sum(end[..<i])
            sum(end[end.length() - i..])
        }
    })
}

let bench = new()

let buf = ([byte])::with_length(8192)

//go:linkname benchmark_size crypto/sha1.benchmarkSize
function benchmark_size(mutable b: &testing::B, size: integer) {
    let sum_1 = ([byte])::with_length(bench.size())
    b.run("New", function(mutable b: &testing::B) {
        b.report_allocs()
        b.set_bytes(size as int64)
        {
            let mutable i = 0
            while i < b.n {
                bench.reset()
                bench.write(buf[..<size])
                bench.sum(sum_1[..<0])
                i += 1
            }
        }
    })
    b.run("Sum", function(mutable b: &testing::B) {
        b.report_allocs()
        b.set_bytes(size as int64)
        {
            let mutable i = 0
            while i < b.n {
                sum(buf[..<size])
                i += 1
            }
        }
    })
}

//go:linkname benchmark_hash8_bytes crypto/sha1.BenchmarkHash8Bytes
export function benchmark_hash8_bytes(b: &testing::B) {
    benchmark_size(b, 8)
}

//go:linkname benchmark_hash320_bytes crypto/sha1.BenchmarkHash320Bytes
export function benchmark_hash320_bytes(b: &testing::B) {
    benchmark_size(b, 320)
}

//go:linkname benchmark_hash1_k crypto/sha1.BenchmarkHash1K
export function benchmark_hash1_k(b: &testing::B) {
    benchmark_size(b, 1024)
}

//go:linkname benchmark_hash8_k crypto/sha1.BenchmarkHash8K
export function benchmark_hash8_k(b: &testing::B) {
    benchmark_size(b, 8192)
}
