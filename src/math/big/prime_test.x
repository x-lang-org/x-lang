// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/math/big/prime_test.x
module big

import fmt
import strings
import testing
import unicode
import unsafe as _

let primes = [
    "2", "3", "5", "7", "11", "13756265695458089029", "13496181268022124907",
    "10953742525620032441", "17908251027575790097", "18699199384836356663",
    "98920366548084643601728869055592650835572950932266967461790948584315647051443",
    "94560208308847015747498523884063394671606671904944666360068158221458669711639",
    "449417999055441493994709297093108513015373787049558499205492347871729927573118262811508386655998299074566974373711472560655026288668094291699357843464363003144674940345912431129144354948751003607115263071543163",
    "230975859993204150666423538988557839555560243929065415434980904258310530753006723857139742334640122533598517597674807096648905501653461687601339782814316124971547968912893214002992086353183070342498989426570593",
    "5521712099665906221540423207019333379125265462121169655563495403888449493493629943498064604536961775110765377745550377067893607246020694972959780839151452457728855382113555867743022746090187341871655890805971735385789993",
    "203956878356401977405765866929034577280193993314348263094772646453283062722701277632936616063144088173312372882677123879538709400158306567338328279154499698366071906766440037074217117805690872792848149112022286332144876183376326512083574821647933992961249917319836219304274280243803104015000563790123",
    "3618502788666131106986593281521497120414687020801267626233049500247285301239",
    "57896044618658097711785492504343953926634992332820282019728792003956564819949",
    "9850501549098619803069760025035903451269934817616361666987073351061430442874302652853566563721228910201656997576599",
    "42307582002575910332922579714097346549017899709713998034217522897561970639123926132812109468141778230245837569601494931472367",
    "6864797660130609714981900799081393217269435300143305409394463459185543183397656052122559640661454554977296311391480858037121987999716643812574028291115057151"
]

let composites = [
    "0", "1", "21284175091214687912771199898307297748211672914763848041968395774954376176754",
    "6084766654921918907427900243509372380954290099172559290432744450051395395951",
    "84594350493221918389213352992032324280367711247940675652888030554255915464401",
    "82793403787388584738507275144194252681", "1195068768795265792518361315725116351898245581",
    "\n     80383745745363949125707961434194210813883768828755814583748891752229\n      74273765333652186502336163960045457915042023603208766569966760987284\n       0439654082329287387918508691668573282677617710293896977394701670823\n        0428687109997439976544144845341155872450633409279022275296229414984\n         2306881685404326457534018329786111298960644845216191652872597534901",
    "989", "3239", "5777", "10877", "27971", "29681", "30739", "31631", "39059", "72389",
    "73919", "75077", "100127", "113573", "125249", "137549", "137801", "153931", "155819",
    "161027", "162133", "189419", "218321", "231703", "249331", "370229", "429479", "430127",
    "459191", "473891", "480689", "600059", "621781", "632249", "635627", "3673744903",
    "3281593591", "2385076987", "2738053141", "2009621503", "1502682721", "255866131",
    "117987841", "587861", "6368689", "8725753", "80579735209", "105919633"
]

//x:linkname cut_space math/big.cutSpace
function cut_space(r: character) -> character {
    if unicode::is_space(r) {
        return -1
    }
    return r
}

//x:linkname test_probably_prime math/big.TestProbablyPrime
export function test_probably_prime(mutable t: &testing::T) {
    let mutable nreps = 20
    if testing::short() {
        nreps = 1
    }
    for (i, s) in primes {
        let (mutable p, _) = (&Int {}).set_string(s, 10)
        if not p.probably_prime(nreps) or (nreps != 1 and not p.probably_prime(1)) or not p.probably_prime(0) {
            t.errorf("#%d prime found to be non-prime (%s)", i, s)
        }
    }
    for (i, s) in composites {
        s = strings::map(cut_space, s)
        let (mutable c, _) = (&Int {}).set_string(s, 10)
        if c.probably_prime(nreps) or (nreps != 1 and c.probably_prime(1)) or c.probably_prime(0) {
            t.errorf("#%d composite found to be prime (%s)", i, s)
        }
    }
    let mutable c = new_int(11)
    for n in (([integer]) { -1, 0, 1 }) {
        function() {
            defer function() {
                if n < 0 and recover() == nil {
                    t.fatalf("expected panic from ProbablyPrime(%d)", n)
                }
            }()
            if not c.probably_prime(n) {
                t.fatalf("%v should be a prime", c)
            }
        }()
    }
}

//x:linkname benchmark_probably_prime math/big.BenchmarkProbablyPrime
export function benchmark_probably_prime(mutable b: &testing::B) {
    let mutable stk = get_stack()
    defer stk.free()
    let (mutable p, _) = (&Int {}).set_string("203956878356401977405765866929034577280193993314348263094772646453283062722701277632936616063144088173312372882677123879538709400158306567338328279154499698366071906766440037074217117805690872792848149112022286332144876183376326512083574821647933992961249917319836219304274280243803104015000563790123", 10)
    for n in (([integer]) { 0, 1, 5, 10, 20 }) {
        b.run(fmt::sprintf("n=%d", n), function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    p.probably_prime(n)
                    i += 1
                }
            }
        })
    }
    b.run("Lucas", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                p.abs_field.probably_prime_lucas(stk)
                i += 1
            }
        }
    })
    b.run("MillerRabinBase2", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                p.abs_field.probably_prime_miller_rabin(stk, 1, true)
                i += 1
            }
        }
    })
}

//x:linkname test_miller_rabin_pseudoprimes math/big.TestMillerRabinPseudoprimes
export function test_miller_rabin_pseudoprimes(t: &testing::T) {
    let mutable stk = get_stack()
    defer stk.free()
    test_pseudoprimes(t, "probablyPrimeMillerRabin", function(n: Nat) -> boolean {
        return n.probably_prime_miller_rabin(stk, 1, true) and not n.probably_prime_lucas(stk)
    }, [
        2047, 3277, 4033, 4681, 8321, 15841, 29341, 42799, 49141, 52633, 65281, 74665, 80581,
        85489, 88357, 90751
    ])
}

//x:linkname test_lucas_pseudoprimes math/big.TestLucasPseudoprimes
export function test_lucas_pseudoprimes(t: &testing::T) {
    let mutable stk = get_stack()
    defer stk.free()
    test_pseudoprimes(t, "probablyPrimeLucas", function(n: Nat) -> boolean {
        return n.probably_prime_lucas(stk) and not n.probably_prime_miller_rabin(stk, 1, true)
    }, [989, 3239, 5777, 10877, 27971, 29681, 30739, 31631, 39059, 72389, 73919, 75077])
}

//x:linkname test_pseudoprimes math/big.testPseudoprimes
function test_pseudoprimes(mutable t: &testing::T, name: string, cond: (Nat) -> boolean, mutable want: [integer]) {
    let mutable n = Nat { 1 }
    {
        let mutable i = 3
        while i < 100000 {
            if testing::short() {
                if want.length() == 0 {
                    break
                }
                if i < want[0] - 2 {
                    i = want[0] - 2
                }
            }
            n[0] = i as Word
            let pseudo = cond(n)
            if pseudo and (want.length() == 0 or i != want[0]) {
                t.errorf("%s(%v, base=2) = true, want false", name, i)
            } else if not pseudo and want.length() >= 1 and i == want[0] {
                t.errorf("%s(%v, base=2) = false, want true", name, i)
            }
            if want.length() > 0 and i == want[0] {
                want = want[1..]
            }
            i += 2
        }
    }
    if want.length() > 0 {
        t.fatalf("forgot to test %v", want)
    }
}
