// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/sqrt_test.go
module big

import fmt
import math
import math.rand
import testing
import unsafe as _

//go:linkname test_float_sqrt64 math/big.TestFloatSqrt64
// test_float_sqrt64 tests that Float.Sqrt of numbers with 53bit mantissa
// behaves like float math.Sqrt.
export function test_float_sqrt64(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 1e5 {
            if i == 1e2 and testing::short() {
                break
            }
            let r = rand::float64_val()
            let mutable got = (&FloatValue {}).set_prec(53)
            got.sqrt(new_float(r))
            let want = new_float(math::sqrt(r))
            if got.cmp(want) != 0 {
                t.fatalf("Sqrt(%g) =\n got %g;\nwant %g", r, got, want)
            }
            i += 1
        }
    }
}

//go:linkname test_float_sqrt math/big.TestFloatSqrt
export function test_float_sqrt(mutable t: &testing::T) {
    for test in [
        struct { x: string, want: string } { x: "0.03125", want: "0.17677669529663688110021109052621225982120898442211850914708496724884155980776337985629844179095519659187673077886403712811560450698134215158051518713749197892665283324093819909447499381264409775757143376369499645074628431682460775184106467733011114982619404115381053858929018135497032545349940642599871090667456829147610370507757690729404938184321879" },
        struct { x: string, want: string } { x: "0.125", want: "0.35355339059327376220042218105242451964241796884423701829416993449768311961552675971259688358191039318375346155772807425623120901396268430316103037427498395785330566648187639818894998762528819551514286752738999290149256863364921550368212935466022229965238808230762107717858036270994065090699881285199742181334913658295220741015515381458809876368643757" },
        struct { x: string, want: string } { x: "0.5", want: "0.70710678118654752440084436210484903928483593768847403658833986899536623923105351942519376716382078636750692311545614851246241802792536860632206074854996791570661133296375279637789997525057639103028573505477998580298513726729843100736425870932044459930477616461524215435716072541988130181399762570399484362669827316590441482031030762917619752737287514" },
        struct { x: string, want: string } { x: "2.0", want: "1.4142135623730950488016887242096980785696718753769480731766797379907324784621070388503875343276415727350138462309122970249248360558507372126441214970999358314132226659275055927557999505011527820605714701095599716059702745345968620147285174186408891986095523292304843087143214508397626036279952514079896872533965463318088296406206152583523950547457503" },
        struct { x: string, want: string } { x: "3.0", want: "1.7320508075688772935274463415058723669428052538103806280558069794519330169088000370811461867572485756756261414154067030299699450949989524788116555120943736485280932319023055820679748201010846749232650153123432669033228866506722546689218379712270471316603678615880190499865373798593894676503475065760507566183481296061009476021871903250831458295239598" },
        struct { x: string, want: string } { x: "4.0", want: "2.0" },
        struct { x: string, want: string } { x: "1p512", want: "1p256" },
        struct { x: string, want: string } { x: "4p1024", want: "2p512" },
        struct { x: string, want: string } { x: "9p2048", want: "3p1024" },
        struct { x: string, want: string } { x: "1p-1024", want: "1p-512" },
        struct { x: string, want: string } { x: "4p-2048", want: "2p-1024" },
        struct { x: string, want: string } { x: "9p-4096", want: "3p-2048" }
    ] {
        for prec in [24, 53, 64, 65, 100, 128, 129, 200, 256, 400, 600, 800, 1000] {
            let mutable x = (&FloatValue {}).set_prec(prec)
            x.parse(test.x, 10)
            let mutable got = (&FloatValue {}).set_prec(prec).sqrt(x)
            let mutable want = (&FloatValue {}).set_prec(prec)
            want.parse(test.want, 10)
            if got.cmp(want) != 0 {
                t.errorf("prec = %d, Sqrt(%v) =\ngot  %g;\nwant %g", prec, test.x, got, want)
            }
            let sq = (&FloatValue {}).set_prec(prec + 32).mul(got, got)
            let mutable diff = (&FloatValue {}).sub(sq, x)
            let mutable err = diff.abs(diff).set_prec(prec)
            let one = (&FloatValue {}).set_prec(prec).set_int64(1)
            let max_err = (&FloatValue {}).mul((&FloatValue {}).set_mant_exp(one, -(prec as integer) + 1), got)
            if err.cmp(max_err) >= 0 {
                t.errorf("prec = %d, Sqrt(%v) =\ngot err  %g;\nwant maxErr %g", prec, test.x, err, max_err)
            }
        }
    }
}

//go:linkname test_float_sqrt_special math/big.TestFloatSqrtSpecial
export function test_float_sqrt_special(mutable t: &testing::T) {
    for test in [struct { x: &FloatValue, want: &FloatValue } { x: new_float(+0), want: new_float(+0) }, struct { x: &FloatValue, want: &FloatValue } { x: new_float(-0), want: new_float(-0) }, struct { x: &FloatValue, want: &FloatValue } { x: new_float(math::inf(+1)), want: new_float(math::inf(+1)) }] {
        let got = (&FloatValue {}).sqrt(test.x)
        if got.neg_field != test.want.neg_field or got.form != test.want.form {
            t.errorf("Sqrt(%v) = %v (neg: %v); want %v (neg: %v)", test.x, got, got.neg_field, test.want, test.want.neg_field)
        }
    }
}

//go:linkname benchmark_float_sqrt math/big.BenchmarkFloatSqrt
export function benchmark_float_sqrt(mutable b: &testing::B) {
    for prec in [64, 128, 256, 1e3, 1e4, 1e5, 1e6] {
        let x = new_float(2)
        let mutable z = (&FloatValue {}).set_prec(prec)
        b.run(fmt::sprintf("%v", prec), function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable n = 0
                while n < b.n {
                    z.sqrt(x)
                    n += 1
                }
            }
        })
    }
}
