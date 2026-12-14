// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/dict_decoder_test.go
module flate

import bytes
import strings
import testing

export function test_dict_decoder(mutable t: &testing::T) {
    const ABC = "ABC\n"
    const FOX = "The quick brown fox jumped over the lazy dog!\n"
    const POEM = "The Road Not Taken\nRobert Frost\n" + "\n" + "Two roads diverged in a yellow wood,\n" + "And sorry I could not travel both\n" + "And be one traveler, long I stood\n" + "And looked down one as far as I could\n" + "To where it bent in the undergrowth;\n" + "\n" + "Then took the other, as just as fair,\n" + "And having perhaps the better claim,\n" + "Because it was grassy and wanted wear;\n" + "Though as for that the passing there\n" + "Had worn them really about the same,\n" + "\n" + "And both that morning equally lay\n" + "In leaves no step had trodden black.\n" + "Oh, I kept the first for another day!\n" + "Yet knowing how way leads on to way,\n" + "I doubted if I should ever come back.\n" + "\n" + "I shall be telling this with a sigh\n" + "Somewhere ages and ages hence:\n" + "Two roads diverged in a wood, and I-\n" + "I took the one less traveled by,\n" + "And that has made all the difference.\n"
    let poem_refs: [struct { dist: integer, length: integer }] = [
        struct { dist: integer, length: integer } { dist: 0, length: 38 },
        struct { dist: integer, length: integer } { dist: 33, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 48 },
        struct { dist: integer, length: integer } { dist: 79, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 11 },
        struct { dist: integer, length: integer } { dist: 34, length: 5 },
        struct { dist: integer, length: integer } { dist: 0, length: 6 },
        struct { dist: integer, length: integer } { dist: 23, length: 7 },
        struct { dist: integer, length: integer } { dist: 0, length: 8 },
        struct { dist: integer, length: integer } { dist: 50, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 2 },
        struct { dist: integer, length: integer } { dist: 69, length: 3 },
        struct { dist: integer, length: integer } { dist: 34, length: 5 },
        struct { dist: integer, length: integer } { dist: 0, length: 4 },
        struct { dist: integer, length: integer } { dist: 97, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 4 },
        struct { dist: integer, length: integer } { dist: 43, length: 5 },
        struct { dist: integer, length: integer } { dist: 0, length: 6 },
        struct { dist: integer, length: integer } { dist: 7, length: 4 },
        struct { dist: integer, length: integer } { dist: 88, length: 7 },
        struct { dist: integer, length: integer } { dist: 0, length: 12 },
        struct { dist: integer, length: integer } { dist: 80, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 2 },
        struct { dist: integer, length: integer } { dist: 141, length: 4 },
        struct { dist: integer, length: integer } { dist: 0, length: 1 },
        struct { dist: integer, length: integer } { dist: 196, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 3 },
        struct { dist: integer, length: integer } { dist: 157, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 6 },
        struct { dist: integer, length: integer } { dist: 181, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 2 },
        struct { dist: integer, length: integer } { dist: 23, length: 3 },
        struct { dist: integer, length: integer } { dist: 77, length: 3 },
        struct { dist: integer, length: integer } { dist: 28, length: 5 },
        struct { dist: integer, length: integer } { dist: 128, length: 3 },
        struct { dist: integer, length: integer } { dist: 110, length: 4 },
        struct { dist: integer, length: integer } { dist: 70, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 4 },
        struct { dist: integer, length: integer } { dist: 85, length: 6 },
        struct { dist: integer, length: integer } { dist: 0, length: 2 },
        struct { dist: integer, length: integer } { dist: 182, length: 6 },
        struct { dist: integer, length: integer } { dist: 0, length: 4 },
        struct { dist: integer, length: integer } { dist: 133, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 7 },
        struct { dist: integer, length: integer } { dist: 47, length: 5 },
        struct { dist: integer, length: integer } { dist: 0, length: 20 },
        struct { dist: integer, length: integer } { dist: 112, length: 5 },
        struct { dist: integer, length: integer } { dist: 0, length: 1 },
        struct { dist: integer, length: integer } { dist: 58, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 8 },
        struct { dist: integer, length: integer } { dist: 59, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 4 },
        struct { dist: integer, length: integer } { dist: 173, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 5 },
        struct { dist: integer, length: integer } { dist: 114, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 4 },
        struct { dist: integer, length: integer } { dist: 92, length: 5 },
        struct { dist: integer, length: integer } { dist: 0, length: 2 },
        struct { dist: integer, length: integer } { dist: 71, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 2 },
        struct { dist: integer, length: integer } { dist: 76, length: 5 },
        struct { dist: integer, length: integer } { dist: 0, length: 1 },
        struct { dist: integer, length: integer } { dist: 46, length: 3 },
        struct { dist: integer, length: integer } { dist: 96, length: 4 },
        struct { dist: integer, length: integer } { dist: 130, length: 4 },
        struct { dist: integer, length: integer } { dist: 0, length: 3 },
        struct { dist: integer, length: integer } { dist: 360, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 3 },
        struct { dist: integer, length: integer } { dist: 178, length: 5 },
        struct { dist: integer, length: integer } { dist: 0, length: 7 },
        struct { dist: integer, length: integer } { dist: 75, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 3 },
        struct { dist: integer, length: integer } { dist: 45, length: 6 },
        struct { dist: integer, length: integer } { dist: 0, length: 6 },
        struct { dist: integer, length: integer } { dist: 299, length: 6 },
        struct { dist: integer, length: integer } { dist: 180, length: 3 },
        struct { dist: integer, length: integer } { dist: 70, length: 6 },
        struct { dist: integer, length: integer } { dist: 0, length: 1 },
        struct { dist: integer, length: integer } { dist: 48, length: 3 },
        struct { dist: integer, length: integer } { dist: 66, length: 4 },
        struct { dist: integer, length: integer } { dist: 0, length: 3 },
        struct { dist: integer, length: integer } { dist: 47, length: 5 },
        struct { dist: integer, length: integer } { dist: 0, length: 9 },
        struct { dist: integer, length: integer } { dist: 325, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 1 },
        struct { dist: integer, length: integer } { dist: 359, length: 3 },
        struct { dist: integer, length: integer } { dist: 318, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 2 },
        struct { dist: integer, length: integer } { dist: 199, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 1 },
        struct { dist: integer, length: integer } { dist: 344, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 3 },
        struct { dist: integer, length: integer } { dist: 248, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 10 },
        struct { dist: integer, length: integer } { dist: 310, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 3 },
        struct { dist: integer, length: integer } { dist: 93, length: 6 },
        struct { dist: integer, length: integer } { dist: 0, length: 3 },
        struct { dist: integer, length: integer } { dist: 252, length: 3 },
        struct { dist: integer, length: integer } { dist: 157, length: 4 },
        struct { dist: integer, length: integer } { dist: 0, length: 2 },
        struct { dist: integer, length: integer } { dist: 273, length: 5 },
        struct { dist: integer, length: integer } { dist: 0, length: 14 },
        struct { dist: integer, length: integer } { dist: 99, length: 4 },
        struct { dist: integer, length: integer } { dist: 0, length: 1 },
        struct { dist: integer, length: integer } { dist: 464, length: 4 },
        struct { dist: integer, length: integer } { dist: 0, length: 2 },
        struct { dist: integer, length: integer } { dist: 92, length: 4 },
        struct { dist: integer, length: integer } { dist: 495, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 1 },
        struct { dist: integer, length: integer } { dist: 322, length: 4 },
        struct { dist: integer, length: integer } { dist: 16, length: 4 },
        struct { dist: integer, length: integer } { dist: 0, length: 3 },
        struct { dist: integer, length: integer } { dist: 402, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 2 },
        struct { dist: integer, length: integer } { dist: 237, length: 4 },
        struct { dist: integer, length: integer } { dist: 0, length: 2 },
        struct { dist: integer, length: integer } { dist: 432, length: 4 },
        struct { dist: integer, length: integer } { dist: 0, length: 1 },
        struct { dist: integer, length: integer } { dist: 483, length: 5 },
        struct { dist: integer, length: integer } { dist: 0, length: 2 },
        struct { dist: integer, length: integer } { dist: 294, length: 4 },
        struct { dist: integer, length: integer } { dist: 0, length: 2 },
        struct { dist: integer, length: integer } { dist: 306, length: 3 },
        struct { dist: integer, length: integer } { dist: 113, length: 5 },
        struct { dist: integer, length: integer } { dist: 0, length: 1 },
        struct { dist: integer, length: integer } { dist: 26, length: 4 },
        struct { dist: integer, length: integer } { dist: 164, length: 3 },
        struct { dist: integer, length: integer } { dist: 488, length: 4 },
        struct { dist: integer, length: integer } { dist: 0, length: 1 },
        struct { dist: integer, length: integer } { dist: 542, length: 3 },
        struct { dist: integer, length: integer } { dist: 248, length: 6 },
        struct { dist: integer, length: integer } { dist: 0, length: 5 },
        struct { dist: integer, length: integer } { dist: 205, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 8 },
        struct { dist: integer, length: integer } { dist: 48, length: 3 },
        struct { dist: integer, length: integer } { dist: 449, length: 6 },
        struct { dist: integer, length: integer } { dist: 0, length: 2 },
        struct { dist: integer, length: integer } { dist: 192, length: 3 },
        struct { dist: integer, length: integer } { dist: 328, length: 4 },
        struct { dist: integer, length: integer } { dist: 9, length: 5 },
        struct { dist: integer, length: integer } { dist: 433, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 3 },
        struct { dist: integer, length: integer } { dist: 622, length: 25 },
        struct { dist: integer, length: integer } { dist: 615, length: 5 },
        struct { dist: integer, length: integer } { dist: 46, length: 5 },
        struct { dist: integer, length: integer } { dist: 0, length: 2 },
        struct { dist: integer, length: integer } { dist: 104, length: 3 },
        struct { dist: integer, length: integer } { dist: 475, length: 10 },
        struct { dist: integer, length: integer } { dist: 549, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 4 },
        struct { dist: integer, length: integer } { dist: 597, length: 8 },
        struct { dist: integer, length: integer } { dist: 314, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 1 },
        struct { dist: integer, length: integer } { dist: 473, length: 6 },
        struct { dist: integer, length: integer } { dist: 317, length: 5 },
        struct { dist: integer, length: integer } { dist: 0, length: 1 },
        struct { dist: integer, length: integer } { dist: 400, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 3 },
        struct { dist: integer, length: integer } { dist: 109, length: 3 },
        struct { dist: integer, length: integer } { dist: 151, length: 3 },
        struct { dist: integer, length: integer } { dist: 48, length: 4 },
        struct { dist: integer, length: integer } { dist: 0, length: 4 },
        struct { dist: integer, length: integer } { dist: 125, length: 3 },
        struct { dist: integer, length: integer } { dist: 108, length: 3 },
        struct { dist: integer, length: integer } { dist: 0, length: 2 }
    ]
    let mutable got = bytes::Buffer {}
    let mutable want = bytes::Buffer {}
    let mutable dd = DictDecoder {}
    dd.init(1 << 11, nil)
    let write_copy = function(dist: integer, mutable length: integer) {
        while length > 0 {
            let mutable cnt = dd.try_write_copy(dist, length)
            if cnt == 0 {
                cnt = dd.write_copy(dist, length)
            }
            length -= cnt
            if dd.avail_write() == 0 {
                got.write(dd.read_flush())
            }
        }
    }
    let write_string = function(mutable str: string) {
        while str.length() > 0 {
            let cnt = dd.write_slice().copy_from(str)
            str = str[cnt..]
            dd.write_mark(cnt)
            if dd.avail_write() == 0 {
                got.write(dd.read_flush())
            }
        }
    }
    write_string(".")
    want.write_byte('.')
    let mutable str = POEM
    for ref in poem_refs {
        if ref.dist == 0 {
            write_string(str[..<ref.length])
        } else {
            write_copy(ref.dist, ref.length)
        }
        str = str[ref.length..]
    }
    want.write_string(POEM)
    write_copy(dd.hist_size(), 33)
    want.write(want.bytes()[..<33])
    write_string(ABC)
    write_copy(ABC.length(), 59 * ABC.length())
    want.write_string(strings::repeat(ABC, 60))
    write_string(FOX)
    write_copy(FOX.length(), 9 * FOX.length())
    want.write_string(strings::repeat(FOX, 10))
    write_string(".")
    write_copy(1, 9)
    want.write_string(strings::repeat(".", 10))
    write_string(strings::to_upper(POEM))
    write_copy(POEM.length(), 7 * POEM.length())
    want.write_string(strings::repeat(strings::to_upper(POEM), 8))
    write_copy(dd.hist_size(), 10)
    want.write(want.bytes()[want.len() - dd.hist_size()..][..<10])
    got.write(dd.read_flush())
    if got.string() != want.string() {
        t.common.errorf("final string mismatch:\ngot  %q\nwant %q", got.string(), want.string())
    }
}
