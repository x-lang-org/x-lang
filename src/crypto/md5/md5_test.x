// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/md5/md5_test.go
module md5

import bytes
import crypto.internal.cryptotest
import crypto.rand
import encoding
import fmt
import hash
import io
import testing
import unsafe

struct Md5Test {
    out: string,
    in: string,
    half_state: string,
}

let golden: [Md5Test] = [
    Md5Test { out: "d41d8cd98f00b204e9800998ecf8427e", in: "", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102Tv\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" },
    Md5Test { out: "0cc175b9c0f1b6a831c399e269772661", in: "a", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102Tv\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" },
    Md5Test { out: "187ef4436122d1cc2f40dc2b92f0eba0", in: "ab", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102Tva\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x01" },
    Md5Test { out: "900150983cd24fb0d6963f7d28e17f72", in: "abc", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102Tva\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x01" },
    Md5Test { out: "e2fc714c4727ee9395f324cd2e7f331f", in: "abcd", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102Tvab\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02" },
    Md5Test { out: "ab56b4d92b40713acc5af89985d4b786", in: "abcde", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102Tvab\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02" },
    Md5Test { out: "e80b5017098950fc58aad83c8c14978e", in: "abcdef", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102Tvabc\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x03" },
    Md5Test { out: "7ac66c0f148de9519b8bd264312c4d64", in: "abcdefg", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102Tvabc\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x03" },
    Md5Test { out: "e8dc4081b13434b45189a720b77b6818", in: "abcdefgh", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102Tvabcd\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x04" },
    Md5Test { out: "8aa99b1f439ff71293e95357bac6fd94", in: "abcdefghi", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102Tvabcd\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x04" },
    Md5Test { out: "a925576942e94b2ef57a066101b48876", in: "abcdefghij", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102Tvabcde\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x05" },
    Md5Test { out: "d747fc1719c7eacb84058196cfe56d57", in: "Discard medicine more than two years old.", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvDiscard medicine mor\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x14" },
    Md5Test { out: "bff2dcb37ef3a44ba43ab144768ca837", in: "He who has a shady past knows that nice guys finish last.", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvHe who has a shady past know\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x1c" },
    Md5Test { out: "0441015ecb54a7342d017ed1bcfdbea5", in: "I wouldn't marry him with a ten foot pole.", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvI wouldn't marry him \x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x15" },
    Md5Test { out: "9e3cac8e9e9757a60c3ea391130d3689", in: "Free! Free!/A trip/to Mars/for 900/empty jars/Burma Shave", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvFree! Free!/A trip/to Mars/f\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x1c" },
    Md5Test { out: "a0f04459b031f916a59a35cc482dc039", in: "The days of the digital watch are numbered.  -Tom Stoppard", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvThe days of the digital watch\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x1d" },
    Md5Test { out: "e7a48e0fe884faf31475d2a04b1362cc", in: "Nepal premier won't resign.", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvNepal premier\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\r" },
    Md5Test { out: "637d2fe925c07c113800509964fb0e06", in: "For every action there is an equal and opposite government program.", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvFor every action there is an equa\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00!" },
    Md5Test { out: "834a8d18d5c6562119cf4c7f5086cb71", in: "His money is twice tainted: 'taint yours and 'taint mine.", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvHis money is twice tainted: \x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x1c" },
    Md5Test { out: "de3a4d2fd6c73ec2db2abad23b444281", in: "There is no reason for any individual to have a computer in their home. -Ken Olsen, 1977", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvThere is no reason for any individual to hav\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00," },
    Md5Test { out: "acf203f997e2cf74ea3aff86985aefaf", in: "It's a tiny change to the code and not completely disgusting. - Bob Manchek", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvIt's a tiny change to the code and no\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00%" },
    Md5Test { out: "e1c1384cb4d2221dfdd7c795a4222c9a", in: "size:  a.out:  bad magic", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102Tvsize:  a.out\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\f" },
    Md5Test { out: "c90f3ddecc54f34228c063d7525bf644", in: "The major problem is with sendmail.  -Mark Horton", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvThe major problem is wit\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x18" },
    Md5Test { out: "cdf7ab6c1fd49bd9933c43f3ea5af185", in: "Give me a rock, paper and scissors and I will move the world.  CCFestoon", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvGive me a rock, paper and scissors a\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00$" },
    Md5Test { out: "83bc85234942fc883c063cbd7f0ad5d0", in: "If the enemy is within range, then so are you.", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvIf the enemy is within \x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x17" },
    Md5Test { out: "277cbe255686b48dd7e8f389394d9299", in: "It's well we cannot hear the screams/That we create in others' dreams.", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvIt's well we cannot hear the scream\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00#" },
    Md5Test { out: "fd3fb0a7ffb8af16603f3d3af98f8e1f", in: "You remind me of a TV show, but that's all right: I watch it anyway.", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvYou remind me of a TV show, but th\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\"" },
    Md5Test { out: "469b13a78ebf297ecda64d4723655154", in: "C is as portable as Stonehedge!!", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvC is as portable\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x10" },
    Md5Test { out: "63eb3a2f466410104731c4b037600110", in: "Even if I could be Shakespeare, I think I should still choose to be Faraday. - A. Huxley", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvEven if I could be Shakespeare, I think I sh\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00," },
    Md5Test { out: "72c2ed7592debca1c90fc0100f931a2f", in: "The fugacity of a constituent in a mixture of gases at a given temperature is proportional to its mole fraction.  Lewis-Randall Rule", half_state: "md5\x01\xa7\xc9\x18\x9b\xc3E\x18\xf2\x82\xfd\xf3$\x9d_\v\nem\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00B" },
    Md5Test { out: "132f7619d33b523b1d9e5bd8e0928355", in: "How can you write a big system without C++?  -Paul Glick", half_state: "md5\x01gE#\x01\xefͫ\x89\x98\xba\xdc\xfe\x102TvHow can you write a big syst\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x1c" }
]

//go:linkname test_golden crypto/md5.TestGolden
export function test_golden(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < golden.length() {
            let g = golden[i]
            let s = fmt::sprintf("%x", sum(g.in as [byte]))
            if s != g.out {
                t.fatalf("Sum function: md5(%s) = %s want %s", g.in, s, g.out)
            }
            let c = new()
            let mutable buf = ([byte])::with_length(g.in.length() + 4)
            {
                let mutable j = 0
                while j < 3 + 4 {
                    if j < 2 {
                        io::write_string(c, g.in)
                    } else if j == 2 {
                        io::write_string(c, g.in[..<g.in.length() / 2])
                        c.sum(nil)
                        io::write_string(c, g.in[g.in.length() / 2..])
                    } else if j > 2 {
                        buf = buf[1..]
                        buf.copy_from(g.in)
                        c.write(buf[..<g.in.length()])
                    }
                    let s = fmt::sprintf("%x", c.sum(nil))
                    if s != g.out {
                        t.fatalf("md5[%d](%s) = %s want %s", j, g.in, s, g.out)
                    }
                    c.reset()
                    j += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname test_golden_marshal crypto/md5.TestGoldenMarshal
export function test_golden_marshal(mutable t: &testing::T) {
    for g in golden {
        let h = new()
        let h2 = new()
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
            t.errorf("md5(%q) state = %q, want %q", g.in, state, g.half_state)
            continue
        }
        if state_append as string != g.half_state {
            t.errorf("md5(%q) stateAppend = %q, want %q", g.in, state_append, g.half_state)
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
                t.errorf("md5(%q) = 0x%x != marshaled 0x%x", g.in, actual, actual2)
            }
        }
    }
}

//go:linkname test_large crypto/md5.TestLarge
export function test_large(mutable t: &testing::T) {
    const N = 10000
    const OFFSETS = 4
    let ok = "2bb571599a4180e1d542f76904adc3df"
    let mutable block = ([byte])::with_length(N + OFFSETS)
    let c = new()
    {
        let mutable offset = 0
        while offset < OFFSETS {
            {
                let mutable i = 0
                while i < N {
                    block[offset + i] = '0' + ((i % 10) as byte)
                    i += 1
                }
            }
            {
                let mutable block_size = 10
                while block_size <= N {
                    let blocks = N / block_size
                    let b = block[offset..<offset + block_size]
                    c.reset()
                    {
                        let mutable i = 0
                        while i < blocks {
                            c.write(b)
                            i += 1
                        }
                    }
                    let s = fmt::sprintf("%x", c.sum(nil))
                    if s != ok {
                        t.fatalf("md5 TestLarge offset=%d, blockSize=%d = %s want %s", offset, block_size, s, ok)
                    }
                    block_size *= 10
                }
            }
            offset += 1
        }
    }
}

//go:linkname test_extra_large crypto/md5.TestExtraLarge
export function test_extra_large(mutable t: &testing::T) {
    const N = 100000
    const OFFSETS = 4
    let ok = "13572e9e296cff52b79c52148313c3a5"
    let mutable block = ([byte])::with_length(N + OFFSETS)
    let c = new()
    {
        let mutable offset = 0
        while offset < OFFSETS {
            {
                let mutable i = 0
                while i < N {
                    block[offset + i] = '0' + ((i % 10) as byte)
                    i += 1
                }
            }
            {
                let mutable block_size = 10
                while block_size <= N {
                    let blocks = N / block_size
                    let b = block[offset..<offset + block_size]
                    c.reset()
                    {
                        let mutable i = 0
                        while i < blocks {
                            c.write(b)
                            i += 1
                        }
                    }
                    let s = fmt::sprintf("%x", c.sum(nil))
                    if s != ok {
                        t.fatalf("md5 TestExtraLarge offset=%d, blockSize=%d = %s want %s", offset, block_size, s, ok)
                    }
                    block_size *= 10
                }
            }
            offset += 1
        }
    }
}

//go:linkname test_block_generic crypto/md5.TestBlockGeneric
// Tests that blockGeneric (pure Go) and block (in assembly for amd64, 386, arm) match.
export function test_block_generic(mutable t: &testing::T) {
    let gen = assert_as<&Digest>(new())
    let asm = assert_as<&Digest>(new())
    let buf = ([byte])::with_length(BLOCK_SIZE * 20)
    rand::read(buf)
    block_generic(gen, buf)
    block(asm, buf)
    if *gen != *asm {
        t.error("block and blockGeneric resulted in different states")
    }
}

// Tests for unmarshaling hashes that have hashed a large amount of data
// The initial hash generation is omitted from the test, because it takes a long time.
// The test contains some already-generated states, and their expected sums
// Tests a problem that is outlined in GitHub issue #29541
// The problem is triggered when an amount of data has been hashed for which
// the data length has a 1 in the 32nd bit. When casted to int, this changes
// the sign of the value, and causes the modulus operation to return a
// different result.
struct UnmarshalTest {
    state: string,
    sum: string,
}

//go:linkname large_unmarshal_tests crypto/md5.largeUnmarshalTests
let large_unmarshal_tests: [UnmarshalTest] = [UnmarshalTest { state: "md5\x01\xa5\xf7\xf0=\xd6S\x85\xd9M\n}\xc3\u0601\x89\xe7@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuv\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x01\xa7VCw", sum: "cddefcf74ffec709a0b45a6a987564d5" }, UnmarshalTest { state: "md5\x01{\xda\x1a\xc7\xc9'?\x83EX\xe0\x88q\xfeG\x18@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuv\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x01\x87VCw", sum: "fd9f41874ab240698e7bc9c3ae70c8e4" }]

//go:linkname safe_sum crypto/md5.safeSum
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

//go:linkname test_large_hashes crypto/md5.TestLargeHashes
export function test_large_hashes(mutable t: &testing::T) {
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

//go:linkname test_allocations crypto/md5.TestAllocations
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

//go:linkname test_md5_hash crypto/md5.TestMD5Hash
export function test_md5_hash(t: &testing::T) {
    cryptotest::test_hash(t, new)
}

//go:linkname test_extra_methods crypto/md5.TestExtraMethods
export function test_extra_methods(t: &testing::T) {
    let mutable h = maybe_cloner(new())
    cryptotest::no_extra_methods(t, &h, "MarshalBinary", "UnmarshalBinary", "AppendBinary")
}

//go:linkname maybe_cloner crypto/md5.maybeCloner
function maybe_cloner(mutable h: hash::Hash) -> any {
    {
        let (mutable c, ok) = try_as<hash::Cloner>(h)
        if ok {
            return &c
        }
    }
    return &h
}

let bench = new()

let buf = ([byte])::with_length(1024 * 1024 * 8 + 1)

//go:linkname sum_inner crypto/md5.sum
let sum_inner = ([byte])::with_length(bench.size())

//go:linkname benchmark_size crypto/md5.benchmarkSize
function benchmark_size(mutable b: &testing::B, size: integer, unaligned: boolean) {
    b.set_bytes(size as int64)
    let mutable buf_1 = buf
    if unaligned {
        if ((&buf_1[0]) as unsafe::Pointer as uintptr) & (unsafe::alignof(0 as uint32) - 1) == 0 {
            buf_1 = buf_1[1..]
        }
    }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            bench.reset()
            bench.write(buf_1[..<size])
            bench.sum(sum_inner[..<0])
            i += 1
        }
    }
}

//go:linkname benchmark_hash8_bytes crypto/md5.BenchmarkHash8Bytes
export function benchmark_hash8_bytes(b: &testing::B) {
    benchmark_size(b, 8, false)
}

//go:linkname benchmark_hash64 crypto/md5.BenchmarkHash64
export function benchmark_hash64(b: &testing::B) {
    benchmark_size(b, 64, false)
}

//go:linkname benchmark_hash128 crypto/md5.BenchmarkHash128
export function benchmark_hash128(b: &testing::B) {
    benchmark_size(b, 128, false)
}

//go:linkname benchmark_hash256 crypto/md5.BenchmarkHash256
export function benchmark_hash256(b: &testing::B) {
    benchmark_size(b, 256, false)
}

//go:linkname benchmark_hash512 crypto/md5.BenchmarkHash512
export function benchmark_hash512(b: &testing::B) {
    benchmark_size(b, 512, false)
}

//go:linkname benchmark_hash1_k crypto/md5.BenchmarkHash1K
export function benchmark_hash1_k(b: &testing::B) {
    benchmark_size(b, 1024, false)
}

//go:linkname benchmark_hash8_k crypto/md5.BenchmarkHash8K
export function benchmark_hash8_k(b: &testing::B) {
    benchmark_size(b, 8192, false)
}

//go:linkname benchmark_hash1_m crypto/md5.BenchmarkHash1M
export function benchmark_hash1_m(b: &testing::B) {
    benchmark_size(b, 1024 * 1024, false)
}

//go:linkname benchmark_hash8_m crypto/md5.BenchmarkHash8M
export function benchmark_hash8_m(b: &testing::B) {
    benchmark_size(b, 8 * 1024 * 1024, false)
}

//go:linkname benchmark_hash8_bytes_unaligned crypto/md5.BenchmarkHash8BytesUnaligned
export function benchmark_hash8_bytes_unaligned(b: &testing::B) {
    benchmark_size(b, 8, true)
}

//go:linkname benchmark_hash1_k_unaligned crypto/md5.BenchmarkHash1KUnaligned
export function benchmark_hash1_k_unaligned(b: &testing::B) {
    benchmark_size(b, 1024, true)
}

//go:linkname benchmark_hash8_k_unaligned crypto/md5.BenchmarkHash8KUnaligned
export function benchmark_hash8_k_unaligned(b: &testing::B) {
    benchmark_size(b, 8192, true)
}
