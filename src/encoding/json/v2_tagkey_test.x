// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2_tagkey_test.go
module json

import testing

struct BasicLatin2xTag {
    export v: string,
}

struct BasicLatin3xTag {
    export v: string,
}

struct BasicLatin4xTag {
    export v: string,
}

struct BasicLatin5xTag {
    export v: string,
}

struct BasicLatin6xTag {
    export v: string,
}

struct BasicLatin7xTag {
    export v: string,
}

struct MiscPlaneTag {
    export v: string,
}

struct PercentSlashTag {
    export v: string,
}

struct PunctuationTag {
    export v: string,
}

struct DashTag {
    export v: string,
}

struct EmptyTag {
    export w: string,
}

struct MisnamedTag {
    export x: string,
}

struct BadFormatTag {
    export y: string,
}

struct BadCodeTag {
    export z: string,
}

struct SpaceTag {
    export q: string,
}

struct UnicodeTag {
    export w: string,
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
        key: "W",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: MisnamedTag { x: "Animal Kingdom" },
        value: "Animal Kingdom",
        key: "X",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: BadFormatTag { y: "Orfevre" },
        value: "Orfevre",
        key: "Y",
    }, struct { export case_name: CaseName, raw: any, value: string, key: string } {
        case_name: name(""),
        raw: BadCodeTag { z: "Reliable Man" },
        value: "Reliable Man",
        key: "Z",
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
                t.common.fatalf("%s: Marshal error: %v", tt.case_name.where, err)
            }
            let mutable f: any = nil
            err = unmarshal(b, &f)
            if err != nil {
                t.common.fatalf("%s: Unmarshal error: %v", tt.case_name.where, err)
            }
            for (k, v) in assert_as<{string: any}>(f) {
                if k == tt.key {
                    {
                        let (s, ok) = try_as<string>(v)
                        if not ok or s != tt.value {
                            t.common.fatalf("%s: Unmarshal(%#q) value:\n\tgot:  %q\n\twant: %q", tt.case_name.where, b, s, tt.value)
                        }
                    }
                } else {
                    t.common.fatalf("%s: Unmarshal(%#q): unexpected key: %q", tt.case_name.where, b, k)
                }
            }
        })
    }
}
