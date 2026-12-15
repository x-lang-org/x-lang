// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.3 — src/encoding/json/v2_tagkey_test.x
module json

import testing

struct BasicLatin2xTag {
    export v: string `json:"$%-/"`,
}

struct BasicLatin3xTag {
    export v: string `json:"0123456789"`,
}

struct BasicLatin4xTag {
    export v: string `json:"ABCDEFGHIJKLMO"`,
}

struct BasicLatin5xTag {
    export v: string `json:"PQRSTUVWXYZ_"`,
}

struct BasicLatin6xTag {
    export v: string `json:"abcdefghijklmno"`,
}

struct BasicLatin7xTag {
    export v: string `json:"pqrstuvwxyz"`,
}

struct MiscPlaneTag {
    export v: string `json:"色は匂へど"`,
}

struct PercentSlashTag {
    export v: string `json:"text/html%"`,
}

struct PunctuationTag {
    export v: string `json:"!#$%&()*+-./:;<=>?@[]^_{|}~ "`,
}

struct DashTag {
    export v: string `json:"-,"`,
}

struct EmptyTag {
    export w: string,
}

struct MisnamedTag {
    export x: string `jsom:"Misnamed"`,
}

struct BadFormatTag {
    export y: string `:"BadFormat"`,
}

struct BadCodeTag {
    export z: string `json:" !\"#&'()*+,."`,
}

struct SpaceTag {
    export q: string `json:"With space"`,
}

struct UnicodeTag {
    export w: string `json:"Ελλάδα"`,
}

export function test_struct_tag_object_key(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, raw: any, value: string, key: string }] = [struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: BasicLatin2xTag { v: "2x" },
        value: "2x",
        key: "$%-/",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: BasicLatin3xTag { v: "3x" },
        value: "3x",
        key: "0123456789",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: BasicLatin4xTag { v: "4x" },
        value: "4x",
        key: "ABCDEFGHIJKLMO",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: BasicLatin5xTag { v: "5x" },
        value: "5x",
        key: "PQRSTUVWXYZ_",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: BasicLatin6xTag { v: "6x" },
        value: "6x",
        key: "abcdefghijklmno",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: BasicLatin7xTag { v: "7x" },
        value: "7x",
        key: "pqrstuvwxyz",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: MiscPlaneTag { v: "いろはにほへと" },
        value: "いろはにほへと",
        key: "色は匂へど",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: DashTag { v: "foo" },
        value: "foo",
        key: "-",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: EmptyTag { w: "Pour Moi" },
        value: "Pour Moi",
        key: "w",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: MisnamedTag { x: "Animal Kingdom" },
        value: "Animal Kingdom",
        key: "x",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: BadFormatTag { y: "Orfevre" },
        value: "Orfevre",
        key: "y",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: BadCodeTag { z: "Reliable Man" },
        value: "Reliable Man",
        key: "z",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: PercentSlashTag { v: "brut" },
        value: "brut",
        key: "text/html%",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: PunctuationTag { v: "Union Rags" },
        value: "Union Rags",
        key: "!#$%&()*+-./:;<=>?@[]^_{|}~ ",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: SpaceTag { q: "Perreddu" },
        value: "Perreddu",
        key: "With space",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: UnicodeTag { w: "Loukanikos" },
        value: "Loukanikos",
        key: "Ελλάδα",
    }]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let (b, mutable err) = marshal(tt.raw)
            if err != nil {
                t.fatalf("%s: Marshal error: %v", tt.case_name.where, err)
            }
            let mutable f: any = nil
            err = unmarshal(b, &f)
            if err != nil {
                t.fatalf("%s: Unmarshal error: %v", tt.case_name.where, err)
            }
            for (k, v) in assert_as<{string: any}>(f) {
                if k == tt.key {
                    {
                        let (s, ok) = try_as<string>(v)
                        if not ok or s != tt.value {
                            t.fatalf("%s: Unmarshal(%#q) value:\n\tgot:  %q\n\twant: %q", tt.case_name.where, b, s, tt.value)
                        }
                    }
                } else {
                    t.fatalf("%s: Unmarshal(%#q): unexpected key: %q", tt.case_name.where, b, k)
                }
            }
        })
    }
}
