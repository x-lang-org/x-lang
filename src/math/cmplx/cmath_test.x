// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/cmplx/cmath_test.go
module cmplx

import math
import testing

// The higher-precision values in vc26 were used to derive the
// input arguments vc (see also comment below). For reference
// only (do not delete).
let vc26: [complex64] = [
    4.97901192488367350108546816 + 7.73887247457810456552351752i,
    7.73887247457810456552351752 - 0.27688005719200159404635997i,
    -0.27688005719200159404635997 - 5.01060361827107492160848778i,
    -5.01060361827107492160848778 + 9.63629370719841737980004837i,
    9.63629370719841737980004837 + 2.92637723924396464525443662i,
    2.92637723924396464525443662 + 5.22908343145930665230025625i,
    5.22908343145930665230025625 + 2.72793991043601025126008608i,
    2.72793991043601025126008608 + 1.82530809168085506044576505i,
    1.82530809168085506044576505 - 8.68592476857560136238589621i,
    -8.68592476857560136238589621 + 4.97901192488367350108546816i
]

let vc: [complex64] = [
    4.9790119248836735e+00 + 7.7388724745781045e+00i,
    7.7388724745781045e+00 - 2.7688005719200159e-01i,
    -2.7688005719200159e-01 - 5.0106036182710749e+00i,
    -5.0106036182710749e+00 + 9.6362937071984173e+00i,
    9.6362937071984173e+00 + 2.9263772392439646e+00i,
    2.9263772392439646e+00 + 5.2290834314593066e+00i,
    5.2290834314593066e+00 + 2.7279399104360102e+00i,
    2.7279399104360102e+00 + 1.8253080916808550e+00i,
    1.8253080916808550e+00 - 8.6859247685756013e+00i,
    -8.6859247685756013e+00 + 4.9790119248836735e+00i
]

let abs_inner = [
    9.2022120669932650313380972e+00, 7.7438239742296106616261394e+00,
    5.0182478202557746902556648e+00, 1.0861137372799545160704002e+01,
    1.0070841084922199607011905e+01, 5.9922447613166942183705192e+00,
    5.8978784056736762299945176e+00, 3.2822866700678709020367184e+00,
    8.8756430028990417290744307e+00, 1.0011785496777731986390856e+01
]

let acos_inner: [complex64] = [
    1.0017679804707456328694569 - 2.9138232718554953784519807i,
    0.03606427612041407369636057 + 2.7358584434576260925091256i,
    1.6249365462333796703711823 + 2.3159537454335901187730929i,
    2.0485650849650740120660391 - 3.0795576791204117911123886i,
    0.29621132089073067282488147 - 3.0007392508200622519398814i,
    1.0664555914934156601503632 - 2.4872865024796011364747111i,
    0.48681307452231387690013905 - 2.463655912283054555225301i,
    0.6116977071277574248407752 - 1.8734458851737055262693056i,
    1.3649311280370181331184214 + 2.8793528632328795424123832i,
    2.6189310485682988308904501 - 2.9956543302898767795858704i
]

let acosh_inner: [complex64] = [
    2.9138232718554953784519807 + 1.0017679804707456328694569i,
    2.7358584434576260925091256 - 0.03606427612041407369636057i,
    2.3159537454335901187730929 - 1.6249365462333796703711823i,
    3.0795576791204117911123886 + 2.0485650849650740120660391i,
    3.0007392508200622519398814 + 0.29621132089073067282488147i,
    2.4872865024796011364747111 + 1.0664555914934156601503632i,
    2.463655912283054555225301 + 0.48681307452231387690013905i,
    1.8734458851737055262693056 + 0.6116977071277574248407752i,
    2.8793528632328795424123832 - 1.3649311280370181331184214i,
    2.9956543302898767795858704 + 2.6189310485682988308904501i
]

let asin_inner: [complex64] = [
    0.56902834632415098636186476 + 2.9138232718554953784519807i,
    1.5347320506744825455349611 - 2.7358584434576260925091256i,
    -0.054140219438483051139860579 - 2.3159537454335901187730929i,
    -0.47776875817017739283471738 + 3.0795576791204117911123886i,
    1.2745850059041659464064402 + 3.0007392508200622519398814i,
    0.50434073530148095908095852 + 2.4872865024796011364747111i,
    1.0839832522725827423311826 + 2.463655912283054555225301i,
    0.9590986196671391943905465 + 1.8734458851737055262693056i,
    0.20586519875787848611290031 - 2.8793528632328795424123832i,
    -1.0481347217734022116591284 + 2.9956543302898767795858704i
]

let asinh_inner: [complex64] = [
    2.9113760469415295679342185 + 0.99639459545704326759805893i,
    2.7441755423994259061579029 - 0.035468308789000500601119392i,
    -2.2962136462520690506126678 - 1.5144663565690151885726707i,
    -3.0771233459295725965402455 + 1.0895577967194013849422294i,
    3.0048366100923647417557027 + 0.29346979169819220036454168i,
    2.4800059370795363157364643 + 1.0545868606049165710424232i,
    2.4718773838309585611141821 + 0.47502344364250803363708842i,
    1.8910743588080159144378396 + 0.56882925572563602341139174i,
    2.8735426423367341878069406 - 1.362376149648891420997548i,
    -2.9981750586172477217567878 + 0.5183571985225367505624207i
]

let atan_inner: [complex64] = [
    1.5115747079332741358607654 + 0.091324403603954494382276776i,
    1.4424504323482602560806727 - 0.0045416132642803911503770933i,
    -1.5593488703630532674484026 - 0.20163295409248362456446431i,
    -1.5280619472445889867794105 + 0.081721556230672003746956324i,
    1.4759909163240799678221039 + 0.028602969320691644358773586i,
    1.4877353772046548932715555 + 0.14566877153207281663773599i,
    1.4206983927779191889826 + 0.076830486127880702249439993i,
    1.3162236060498933364869556 + 0.16031313000467530644933363i,
    1.5473450684303703578810093 - 0.11064907507939082484935782i,
    -1.4841462340185253987375812 + 0.049341850305024399493142411i
]

let atanh_inner: [complex64] = [
    0.058375027938968509064640438 + 1.4793488495105334458167782i,
    0.12977343497790381229915667 - 1.5661009410463561327262499i,
    -0.010576456067347252072200088 - 1.3743698658402284549750563i,
    -0.042218595678688358882784918 + 1.4891433968166405606692604i,
    0.095218997991316722061828397 + 1.5416884098777110330499698i,
    0.079965459366890323857556487 + 1.4252510353873192700350435i,
    0.15051245471980726221708301 + 1.4907432533016303804884461i,
    0.25082072933993987714470373 + 1.392057665392187516442986i,
    0.022896108815797135846276662 - 1.4609224989282864208963021i,
    -0.08665624101841876130537396 + 1.5207902036935093480142159i
]

let conj_inner: [complex64] = [
    4.9790119248836735e+00 - 7.7388724745781045e+00i,
    7.7388724745781045e+00 + 2.7688005719200159e-01i,
    -2.7688005719200159e-01 + 5.0106036182710749e+00i,
    -5.0106036182710749e+00 - 9.6362937071984173e+00i,
    9.6362937071984173e+00 - 2.9263772392439646e+00i,
    2.9263772392439646e+00 - 5.2290834314593066e+00i,
    5.2290834314593066e+00 - 2.7279399104360102e+00i,
    2.7279399104360102e+00 - 1.8253080916808550e+00i,
    1.8253080916808550e+00 + 8.6859247685756013e+00i,
    -8.6859247685756013e+00 - 4.9790119248836735e+00i
]

let cos_inner: [complex64] = [
    3.024540920601483938336569e+02 + 1.1073797572517071650045357e+03i,
    1.192858682649064973252758e-01 + 2.7857554122333065540970207e-01i,
    7.2144394304528306603857962e+01 - 2.0500129667076044169954205e+01i,
    2.24921952538403984190541e+03 - 7.317363745602773587049329e+03i,
    -9.148222970032421760015498e+00 + 1.953124661113563541862227e+00i,
    -9.116081175857732248227078e+01 - 1.992669213569952232487371e+01i,
    3.795639179042704640002918e+00 + 6.623513350981458399309662e+00i,
    -2.9144840732498869560679084e+00 - 1.214620271628002917638748e+00i,
    -7.45123482501299743872481e+02 + 2.8641692314488080814066734e+03i,
    -5.371977967039319076416747e+01 + 4.893348341339375830564624e+01i
]

let cosh_inner: [complex64] = [
    8.34638383523018249366948e+00 + 7.2181057886425846415112064e+01i,
    1.10421967379919366952251e+03 - 3.1379638689277575379469861e+02i,
    3.051485206773701584738512e-01 - 2.6805384730105297848044485e-01i,
    -7.33294728684187933370938e+01 + 1.574445942284918251038144e+01i,
    -7.478643293945957535757355e+03 + 1.6348382209913353929473321e+03i,
    4.622316522966235701630926e+00 - 8.088695185566375256093098e+00i,
    -8.544333183278877406197712e+01 + 3.7505836120128166455231717e+01i,
    -1.934457815021493925115198e+00 + 7.3725859611767228178358673e+00i,
    -2.352958770061749348353548e+00 - 2.034982010440878358915409e+00i,
    7.79756457532134748165069e+02 + 2.8549350716819176560377717e+03i
]

let exp_inner: [complex64] = [
    1.669197736864670815125146e+01 + 1.4436895109507663689174096e+02i,
    2.2084389286252583447276212e+03 - 6.2759289284909211238261917e+02i,
    2.227538273122775173434327e-01 + 7.2468284028334191250470034e-01i,
    -6.5182985958153548997881627e-03 - 1.39965837915193860879044e-03i,
    -1.4957286524084015746110777e+04 + 3.269676455931135688988042e+03i,
    9.218158701983105935659273e+00 - 1.6223985291084956009304582e+01i,
    -1.7088175716853040841444505e+02 + 7.501382609870410713795546e+01i,
    -3.852461315830959613132505e+00 + 1.4808420423156073221970892e+01i,
    -4.586775503301407379786695e+00 - 4.178501081246873415144744e+00i,
    4.451337963005453491095747e-05 - 1.62977574205442915935263e-04i
]

let log_inner: [complex64] = [
    2.2194438972179194425697051e+00 + 9.9909115046919291062461269e-01i,
    2.0468956191154167256337289e+00 - 3.5762575021856971295156489e-02i,
    1.6130808329853860438751244e+00 - 1.6259990074019058442232221e+00i,
    2.3851910394823008710032651e+00 + 2.0502936359659111755031062e+00i,
    2.3096442270679923004800651e+00 + 2.9483213155446756211881774e-01i,
    1.7904660933974656106951860e+00 + 1.0605860367252556281902109e+00i,
    1.7745926939841751666177512e+00 + 4.8084556083358307819310911e-01i,
    1.1885403350045342425648780e+00 + 5.8969634164776659423195222e-01i,
    2.1833107837679082586772505e+00 - 1.3636647724582455028314573e+00i,
    2.3037629487273259170991671e+00 + 2.6210913895386013290915234e+00i
]

let log10_inner: [complex64] = [
    9.6389223745559042474184943e-01 + 4.338997735671419492599631e-01i,
    8.8895547241376579493490892e-01 - 1.5531488990643548254864806e-02i,
    7.0055210462945412305244578e-01 - 7.0616239649481243222248404e-01i,
    1.0358753067322445311676952e+00 + 8.9043121238134980156490909e-01i,
    1.003065742975330237172029e+00 + 1.2804396782187887479857811e-01i,
    7.7758954439739162532085157e-01 + 4.6060666333341810869055108e-01i,
    7.7069581462315327037689152e-01 + 2.0882857371769952195512475e-01i,
    5.1617650901191156135137239e-01 + 2.5610186717615977620363299e-01i,
    9.4819982567026639742663212e-01 - 5.9223208584446952284914289e-01i,
    1.0005115362454417135973429e+00 + 1.1383255270407412817250921e+00i
]

struct Ff {
    r: float,
    theta: float,
}

let polar_inner: [Ff] = [
    Ff { r: 9.2022120669932650313380972e+00, theta: 9.9909115046919291062461269e-01 },
    Ff { r: 7.7438239742296106616261394e+00, theta: -3.5762575021856971295156489e-02 },
    Ff { r: 5.0182478202557746902556648e+00, theta: -1.6259990074019058442232221e+00 },
    Ff { r: 1.0861137372799545160704002e+01, theta: 2.0502936359659111755031062e+00 },
    Ff { r: 1.0070841084922199607011905e+01, theta: 2.9483213155446756211881774e-01 },
    Ff { r: 5.9922447613166942183705192e+00, theta: 1.0605860367252556281902109e+00 },
    Ff { r: 5.8978784056736762299945176e+00, theta: 4.8084556083358307819310911e-01 },
    Ff { r: 3.2822866700678709020367184e+00, theta: 5.8969634164776659423195222e-01 },
    Ff { r: 8.8756430028990417290744307e+00, theta: -1.3636647724582455028314573e+00 },
    Ff { r: 1.0011785496777731986390856e+01, theta: 2.6210913895386013290915234e+00 }
]

let pow_inner: [complex64] = [
    -2.499956739197529585028819e+00 + 1.759751724335650228957144e+00i,
    7.357094338218116311191939e+04 - 5.089973412479151648145882e+04i,
    1.320777296067768517259592e+01 - 3.165621914333901498921986e+01i,
    -3.123287828297300934072149e-07 - 1.9849567521490553032502223e-7i,
    8.0622651468477229614813e+04 - 7.80028727944573092944363e+04i,
    -1.0268824572103165858577141e+00 - 4.716844738244989776610672e-01i,
    -4.35953819012244175753187e+01 + 2.2036445974645306917648585e+02i,
    8.3556092283250594950239e-01 - 1.2261571947167240272593282e+01i,
    1.582292972120769306069625e+03 + 1.273564263524278244782512e+04i,
    6.592208301642122149025369e-08 + 2.584887236651661903526389e-08i
]

let sin_inner: [complex64] = [
    -1.1073801774240233539648544e+03 + 3.024539773002502192425231e+02i,
    1.0317037521400759359744682e+00 - 3.2208979799929570242818e-02i,
    -2.0501952097271429804261058e+01 - 7.2137981348240798841800967e+01i,
    7.3173638080346338642193078e+03 + 2.249219506193664342566248e+03i,
    -1.964375633631808177565226e+00 - 9.0958264713870404464159683e+00i,
    1.992783647158514838337674e+01 - 9.11555769410191350416942e+01i,
    -6.680335650741921444300349e+00 + 3.763353833142432513086117e+00i,
    1.2794028166657459148245993e+00 - 2.7669092099795781155109602e+00i,
    2.8641693949535259594188879e+03 + 7.451234399649871202841615e+02i,
    -4.893811726244659135553033e+01 - 5.371469305562194635957655e+01i
]

let sinh_inner: [complex64] = [
    8.34559353341652565758198e+00 + 7.2187893208650790476628899e+01i,
    1.1042192548260646752051112e+03 - 3.1379650595631635858792056e+02i,
    -8.239469336509264113041849e-02 + 9.9273668758439489098514519e-01i,
    7.332295456982297798219401e+01 - 1.574585908122833444899023e+01i,
    -7.4786432301380582103534216e+03 + 1.63483823493980029604071e+03i,
    4.595842179016870234028347e+00 - 8.135290105518580753211484e+00i,
    -8.543842533574163435246793e+01 + 3.750798997857594068272375e+01i,
    -1.918003500809465688017307e+00 + 7.4358344619793504041350251e+00i,
    -2.233816733239658031433147e+00 - 2.143519070805995056229335e+00i,
    -7.797564130187551181105341e+02 - 2.8549352346594918614806877e+03i
]

let sqrt_inner: [complex64] = [
    2.6628203086086130543813948e+00 + 1.4531345674282185229796902e+00i,
    2.7823278427251986247149295e+00 - 4.9756907317005224529115567e-02i,
    1.5397025302089642757361015e+00 - 1.6271336573016637535695727e+00i,
    1.7103411581506875260277898e+00 + 2.8170677122737589676157029e+00i,
    3.1390392472953103383607947e+00 + 4.6612625849858653248980849e-01i,
    2.1117080764822417640789287e+00 + 1.2381170223514273234967850e+00i,
    2.3587032281672256703926939e+00 + 5.7827111903257349935720172e-01i,
    1.7335262588873410476661577e+00 + 5.2647258220721269141550382e-01i,
    2.3131094974708716531499282e+00 - 1.8775429304303785570775490e+00i,
    8.1420535745048086240947359e-01 + 3.0575897587277248522656113e+00i
]

let tan_inner: [complex64] = [
    -1.928757919086441129134525e-07 + 1.0000003267499169073251826e+00i,
    1.242412685364183792138948e+00 - 3.17149693883133370106696e+00i,
    -4.6745126251587795225571826e-05 - 9.9992439225263959286114298e-01i,
    4.792363401193648192887116e-09 + 1.0000000070589333451557723e+00i,
    2.345740824080089140287315e-03 + 9.947733046570988661022763e-01i,
    -2.396030789494815566088809e-05 + 9.9994781345418591429826779e-01i,
    -7.370204836644931340905303e-03 + 1.0043553413417138987717748e+00i,
    -3.691803847992048527007457e-02 + 9.6475071993469548066328894e-01i,
    -2.781955256713729368401878e-08 - 1.000000049848910609006646e+00i,
    9.4281590064030478879791249e-05 + 9.9999119340863718183758545e-01i
]

let tanh_inner: [complex64] = [
    1.0000921981225144748819918e+00 + 2.160986245871518020231507e-05i,
    9.9999967727531993209562591e-01 - 1.9953763222959658873657676e-07i,
    -1.765485739548037260789686e+00 + 1.7024216325552852445168471e+00i,
    -9.999189442732736452807108e-01 + 3.64906070494473701938098e-05i,
    9.9999999224622333738729767e-01 - 3.560088949517914774813046e-09i,
    1.0029324933367326862499343e+00 - 4.948790309797102353137528e-03i,
    9.9996113064788012488693567e-01 - 4.226995742097032481451259e-05i,
    1.0074784189316340029873945e+00 - 4.194050814891697808029407e-03i,
    9.9385534229718327109131502e-01 + 5.144217985914355502713437e-02i,
    -1.0000000491604982429364892e+00 - 2.901873195374433112227349e-08i
]

// huge values along the real axis for testing reducePi in Tan
let huge_in: [complex64] = [
    1 << 28, 1 << 29, 1 << 30, 1 << 35, -1 << 120, 1 << 240, 1 << 300, -1 << 480,
    1234567891234567 << 180, -1234567891234567 << 300
]

// Results for tanHuge[i] calculated with https://github.com/robpike/ivy
// using 4096 bits of working precision.
let tan_huge: [complex64] = [
    5.95641897939639421, -0.34551069233430392, -0.78469661331920043, 0.84276385870875983,
    0.40806638884180424, -0.37603456702698076, 4.60901287677810962, 3.39135965054779932,
    -6.76813854009065030, -0.76417695016604922
]

// special cases conform to C99 standard appendix G.6 Complex arithmetic
let inf_inner = math::inf(1)

let nan_inner = math::nan()

let vc_abs_sc: [complex64] = [nan()]

let abs_sc = [math::nan()]

let acos_sc: [struct { in: complex64, want: complex64 }] = [
    struct { in: complex64, want: complex64 } { in: complex(zero, zero), want: complex(math::PI / 2, -zero) },
    struct { in: complex64, want: complex64 } { in: complex(-zero, zero), want: complex(math::PI / 2, -zero) },
    struct { in: complex64, want: complex64 } { in: complex(zero, nan_inner), want: complex(math::PI / 2, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(-zero, nan_inner), want: complex(math::PI / 2, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, inf_inner), want: complex(math::PI / 2, -inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, 1.0), want: complex(math::PI, -inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, 1.0), want: complex(0.0, -inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, inf_inner), want: complex(3 * math::PI / 4, -inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, inf_inner), want: complex(math::PI / 4, -inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, nan_inner), want: complex(nan_inner, -inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, nan_inner), want: complex(nan_inner, inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, inf_inner), want: complex(nan_inner, -inf_inner) },
    struct { in: complex64, want: complex64 } { in: nan(), want: nan() }
]

let acosh_sc: [struct { in: complex64, want: complex64 }] = [
    struct { in: complex64, want: complex64 } { in: complex(zero, zero), want: complex(zero, math::PI / 2) },
    struct { in: complex64, want: complex64 } { in: complex(-zero, zero), want: complex(zero, math::PI / 2) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, inf_inner), want: complex(inf_inner, math::PI / 2) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, 1.0), want: complex(inf_inner, math::PI) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, 1.0), want: complex(inf_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, inf_inner), want: complex(inf_inner, 3 * math::PI / 4) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, inf_inner), want: complex(inf_inner, math::PI / 4) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, nan_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, nan_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, inf_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: nan(), want: nan() }
]

let asin_sc: [struct { in: complex64, want: complex64 }] = [
    struct { in: complex64, want: complex64 } { in: complex(zero, zero), want: complex(zero, zero) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, inf_inner), want: complex(0, inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, 1), want: complex(math::PI / 2, inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, inf_inner), want: complex(math::PI / 4, inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, nan_inner), want: complex(nan_inner, inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, zero), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, 1), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, inf_inner), want: complex(nan_inner, inf_inner) },
    struct { in: complex64, want: complex64 } { in: nan(), want: nan() }
]

let asinh_sc: [struct { in: complex64, want: complex64 }] = [
    struct { in: complex64, want: complex64 } { in: complex(zero, zero), want: complex(zero, zero) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, inf_inner), want: complex(inf_inner, math::PI / 2) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, 1.0), want: complex(inf_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, inf_inner), want: complex(inf_inner, math::PI / 4) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, nan_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, zero), want: complex(nan_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, inf_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: nan(), want: nan() }
]

let atan_sc: [struct { in: complex64, want: complex64 }] = [
    struct { in: complex64, want: complex64 } { in: complex(0, zero), want: complex(0, zero) },
    struct { in: complex64, want: complex64 } { in: complex(0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(1.0, zero), want: complex(math::PI / 4, zero) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, inf_inner), want: complex(math::PI / 2, zero) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, 1), want: complex(math::PI / 2, zero) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, inf_inner), want: complex(math::PI / 2, zero) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, nan_inner), want: complex(math::PI / 2, zero) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, 1), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, inf_inner), want: complex(nan_inner, zero) },
    struct { in: complex64, want: complex64 } { in: nan(), want: nan() }
]

let atanh_sc: [struct { in: complex64, want: complex64 }] = [
    struct { in: complex64, want: complex64 } { in: complex(zero, zero), want: complex(zero, zero) },
    struct { in: complex64, want: complex64 } { in: complex(zero, nan_inner), want: complex(zero, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, zero), want: complex(inf_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, inf_inner), want: complex(0, math::PI / 2) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, 1.0), want: complex(zero, math::PI / 2) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, inf_inner), want: complex(zero, math::PI / 2) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, nan_inner), want: complex(0, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, inf_inner), want: complex(zero, math::PI / 2) },
    struct { in: complex64, want: complex64 } { in: nan(), want: nan() }
]

let vc_conj_sc: [complex64] = [nan()]

let conj_sc: [complex64] = [nan()]

let cos_sc: [struct { in: complex64, want: complex64 }] = [
    struct { in: complex64, want: complex64 } { in: complex(zero, zero), want: complex(1.0, -zero) },
    struct { in: complex64, want: complex64 } { in: complex(zero, inf_inner), want: complex(inf_inner, -zero) },
    struct { in: complex64, want: complex64 } { in: complex(zero, nan_inner), want: complex(nan_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, inf_inner), want: complex(inf_inner, -inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, zero), want: complex(nan_inner, -zero) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, inf_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, zero), want: complex(nan_inner, -zero) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, inf_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: nan(), want: nan() }
]

let cosh_sc: [struct { in: complex64, want: complex64 }] = [
    struct { in: complex64, want: complex64 } { in: complex(zero, zero), want: complex(1.0, zero) },
    struct { in: complex64, want: complex64 } { in: complex(zero, inf_inner), want: complex(nan_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(zero, nan_inner), want: complex(nan_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, inf_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(1.0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, zero), want: complex(inf_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, 1.0), want: complex(inf_inner * math::cos(1.0), inf_inner * math::sin(1.0)) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, inf_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, nan_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, zero), want: complex(nan_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, inf_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: nan(), want: nan() }
]

let exp_sc: [struct { in: complex64, want: complex64 }] = [
    struct { in: complex64, want: complex64 } { in: complex(zero, zero), want: complex(1.0, zero) },
    struct { in: complex64, want: complex64 } { in: complex(-zero, zero), want: complex(1.0, zero) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, inf_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(1.0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, zero), want: complex(inf_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, 1.0), want: complex(math::copysign(0.0, math::cos(1.0)), math::copysign(0.0, math::sin(1.0))) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, 1.0), want: complex(inf_inner * math::cos(1.0), inf_inner * math::sin(1.0)) },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, inf_inner), want: complex(zero, zero) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, inf_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, nan_inner), want: complex(zero, zero) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, nan_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, zero), want: complex(nan_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, inf_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: nan(), want: nan() }
]

let vc_is_na_nsc: [complex64] = [
    complex(math::inf(-1), math::inf(-1)), complex(math::inf(-1), math::nan()),
    complex(math::nan(), math::inf(-1)), complex(0, math::nan()), complex(math::nan(), 0),
    complex(math::inf(1), math::inf(1)), complex(math::inf(1), math::nan()),
    complex(math::nan(), math::inf(1)), complex(math::nan(), math::nan())
]

let is_na_nsc = [false, false, false, true, true, false, false, false, true]

let log_sc: [struct { in: complex64, want: complex64 }] = [
    struct { in: complex64, want: complex64 } { in: complex(zero, zero), want: complex(-inf_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(-zero, zero), want: complex(-inf_inner, math::PI) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, inf_inner), want: complex(inf_inner, math::PI / 2) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, 1.0), want: complex(inf_inner, math::PI) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, 1.0), want: complex(inf_inner, 0.0) },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, inf_inner), want: complex(inf_inner, 3 * math::PI / 4) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, inf_inner), want: complex(inf_inner, math::PI / 4) },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, nan_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, nan_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, inf_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: nan(), want: nan() }
]

let log10_sc: [struct { in: complex64, want: complex64 }] = [
    struct { in: complex64, want: complex64 } { in: complex(zero, zero), want: complex(-inf_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(-zero, zero), want: complex(-inf_inner, (math::LOG10_E as float) * (math::PI as float)) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, inf_inner), want: complex(inf_inner, (math::LOG10_E as float) * ((math::PI / 2) as float)) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, 1.0), want: complex(inf_inner, (math::LOG10_E as float) * (math::PI as float)) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, 1.0), want: complex(inf_inner, 0.0) },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, inf_inner), want: complex(inf_inner, (math::LOG10_E as float) * ((3 * math::PI / 4) as float)) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, inf_inner), want: complex(inf_inner, (math::LOG10_E as float) * ((math::PI / 4) as float)) },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, nan_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, nan_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, inf_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: nan(), want: nan() }
]

let vc_polar_sc: [complex64] = [nan()]

let polar_sc: [Ff] = [Ff { r: math::nan(), theta: math::nan() }]

let vc_pow_sc: [[complex64; 2]] = [[nan(), nan()], [0, nan()]]

let pow_sc: [complex64] = [nan(), nan()]

let sin_sc: [struct { in: complex64, want: complex64 }] = [
    struct { in: complex64, want: complex64 } { in: complex(zero, zero), want: complex(zero, zero) },
    struct { in: complex64, want: complex64 } { in: complex(zero, inf_inner), want: complex(zero, inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(zero, nan_inner), want: complex(zero, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, inf_inner), want: complex(inf_inner, inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, zero), want: complex(nan_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, inf_inner), want: complex(nan_inner, inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, zero), want: complex(nan_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, inf_inner), want: complex(nan_inner, inf_inner) },
    struct { in: complex64, want: complex64 } { in: nan(), want: nan() }
]

let sinh_sc: [struct { in: complex64, want: complex64 }] = [
    struct { in: complex64, want: complex64 } { in: complex(zero, zero), want: complex(zero, zero) },
    struct { in: complex64, want: complex64 } { in: complex(zero, inf_inner), want: complex(zero, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(zero, nan_inner), want: complex(zero, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, inf_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(1.0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, zero), want: complex(inf_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, 1.0), want: complex(inf_inner * math::cos(1.0), inf_inner * math::sin(1.0)) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, inf_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, nan_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, zero), want: complex(nan_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, inf_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: nan(), want: nan() }
]

let sqrt_sc: [struct { in: complex64, want: complex64 }] = [
    struct { in: complex64, want: complex64 } { in: complex(zero, zero), want: complex(zero, zero) },
    struct { in: complex64, want: complex64 } { in: complex(-zero, zero), want: complex(zero, zero) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, inf_inner), want: complex(inf_inner, inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, inf_inner), want: complex(inf_inner, inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, 1.0), want: complex(zero, inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, 1.0), want: complex(inf_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(-inf_inner, nan_inner), want: complex(nan_inner, inf_inner) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, nan_inner), want: complex(inf_inner, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: nan(), want: nan() }
]

let tan_sc: [struct { in: complex64, want: complex64 }] = [
    struct { in: complex64, want: complex64 } { in: complex(zero, zero), want: complex(zero, zero) },
    struct { in: complex64, want: complex64 } { in: complex(zero, nan_inner), want: complex(zero, nan_inner) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, inf_inner), want: complex(zero, 1.0) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, inf_inner), want: complex(zero, 1.0) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, zero), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, inf_inner), want: complex(zero, 1.0) },
    struct { in: complex64, want: complex64 } { in: nan(), want: nan() }
]

let tanh_sc: [struct { in: complex64, want: complex64 }] = [
    struct { in: complex64, want: complex64 } { in: complex(zero, zero), want: complex(zero, zero) },
    struct { in: complex64, want: complex64 } { in: complex(1.0, inf_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(1.0, nan_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, 1.0), want: complex(1.0, math::copysign(0.0, math::sin(2 * 1.0))) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, inf_inner), want: complex(1.0, zero) },
    struct { in: complex64, want: complex64 } { in: complex(inf_inner, nan_inner), want: complex(1.0, zero) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, zero), want: complex(nan_inner, zero) },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, 1.0), want: nan() },
    struct { in: complex64, want: complex64 } { in: complex(nan_inner, inf_inner), want: nan() },
    struct { in: complex64, want: complex64 } { in: nan(), want: nan() }
]

let zero = 0.0

let eps = 1.0 / (1 << 53)

let branch_points: [[complex64; 2]] = [
    [complex(2.0, zero), complex(2.0, eps)], [complex(2.0, -zero), complex(2.0, -eps)],
    [complex(-2.0, zero), complex(-2.0, eps)], [complex(-2.0, -zero), complex(-2.0, -eps)],
    [complex(zero, 2.0), complex(eps, 2.0)], [complex(-zero, 2.0), complex(-eps, 2.0)],
    [complex(zero, -2.0), complex(eps, -2.0)], [complex(-zero, -2.0), complex(-eps, -2.0)]
]

// functions borrowed from pkg/math/all_test.go
function tolerance(a: float, b: float, mutable e: float) -> boolean {
    let mutable d = a - b
    if d < 0 {
        d = -d
    }
    if b != 0 {
        e = e * b
        if e < 0 {
            e = -e
        }
    }
    return d < e
}

function veryclose(a: float, b: float) -> boolean {
    return tolerance(a, b, 4e-16)
}

function alike(a: float, b: float) -> boolean {
    when {
        a != a and b != b => {
            return true
        }
        a == b => {
            return math::signbit(a) == math::signbit(b)
        }
    }
    return false
}

function c_tolerance(a: complex64, b: complex64, mutable e: float) -> boolean {
    let d = abs(a - b)
    if b != 0 {
        e = e * abs(b)
        if e < 0 {
            e = -e
        }
    }
    return d < e
}

function c_soclose(a: complex64, b: complex64, e: float) -> boolean {
    return c_tolerance(a, b, e)
}

function c_veryclose(a: complex64, b: complex64) -> boolean {
    return c_tolerance(a, b, 4e-16)
}

function c_alike(a: complex64, b: complex64) -> boolean {
    let mutable real_alike: boolean = false
    let mutable imag_alike: boolean = false
    if is_exact(b.real()) {
        real_alike = alike(a.real(), b.real())
    } else {
        real_alike = veryclose(a.real(), b.real())
    }
    if is_exact(b.imag()) {
        imag_alike = alike(a.imag(), b.imag())
    } else {
        imag_alike = veryclose(a.imag(), b.imag())
    }
    return real_alike and imag_alike
}

function is_exact(x: float) -> boolean {
    return math::is_nan(x) or math::is_inf(x, 0) or x == 0 or x == 1 or x == -1
}

export function test_abs(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = abs(vc[i])
                if not veryclose(abs_inner[i], f) {
                    t.common.errorf("Abs(%g) = %g, want %g", vc[i], f, abs_inner[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vc_abs_sc.length() {
            {
                let f = abs(vc_abs_sc[i])
                if not alike(abs_sc[i], f) {
                    t.common.errorf("Abs(%g) = %g, want %g", vc_abs_sc[i], f, abs_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_acos(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = acos(vc[i])
                if not c_soclose(acos_inner[i], f, 1e-14) {
                    t.common.errorf("Acos(%g) = %g, want %g", vc[i], f, acos_inner[i])
                }
            }
            i += 1
        }
    }
    for v in acos_sc {
        {
            let f = acos(v.in)
            if not c_alike(v.want, f) {
                t.common.errorf("Acos(%g) = %g, want %g", v.in, f, v.want)
            }
        }
        if math::is_nan(v.in.imag()) or math::is_nan(v.want.imag()) {
            continue
        }
        {
            let f = acos(conj(v.in))
            if not c_alike(conj(v.want), f) and not c_alike(v.in, conj(v.in)) {
                t.common.errorf("Acos(%g) = %g, want %g", conj(v.in), f, conj(v.want))
            }
        }
    }
    for pt in branch_points {
        {
            let f0 = acos(pt[0])
            let f1 = acos(pt[1])
            if not c_veryclose(f0, f1) {
                t.common.errorf("Acos(%g) not continuous, got %g want %g", pt[0], f0, f1)
            }
        }
    }
}

export function test_acosh(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = acosh(vc[i])
                if not c_soclose(acosh_inner[i], f, 1e-14) {
                    t.common.errorf("Acosh(%g) = %g, want %g", vc[i], f, acosh_inner[i])
                }
            }
            i += 1
        }
    }
    for v in acosh_sc {
        {
            let f = acosh(v.in)
            if not c_alike(v.want, f) {
                t.common.errorf("Acosh(%g) = %g, want %g", v.in, f, v.want)
            }
        }
        if math::is_nan(v.in.imag()) or math::is_nan(v.want.imag()) {
            continue
        }
        {
            let f = acosh(conj(v.in))
            if not c_alike(conj(v.want), f) and not c_alike(v.in, conj(v.in)) {
                t.common.errorf("Acosh(%g) = %g, want %g", conj(v.in), f, conj(v.want))
            }
        }
    }
    for pt in branch_points {
        {
            let f0 = acosh(pt[0])
            let f1 = acosh(pt[1])
            if not c_veryclose(f0, f1) {
                t.common.errorf("Acosh(%g) not continuous, got %g want %g", pt[0], f0, f1)
            }
        }
    }
}

export function test_asin(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = asin(vc[i])
                if not c_soclose(asin_inner[i], f, 1e-14) {
                    t.common.errorf("Asin(%g) = %g, want %g", vc[i], f, asin_inner[i])
                }
            }
            i += 1
        }
    }
    for v in asin_sc {
        {
            let f = asin(v.in)
            if not c_alike(v.want, f) {
                t.common.errorf("Asin(%g) = %g, want %g", v.in, f, v.want)
            }
        }
        if math::is_nan(v.in.imag()) or math::is_nan(v.want.imag()) {
            continue
        }
        {
            let f = asin(conj(v.in))
            if not c_alike(conj(v.want), f) and not c_alike(v.in, conj(v.in)) {
                t.common.errorf("Asin(%g) = %g, want %g", conj(v.in), f, conj(v.want))
            }
        }
        if math::is_nan(v.in.real()) or math::is_nan(v.want.real()) {
            continue
        }
        {
            let f = asin(-v.in)
            if not c_alike(-v.want, f) and not c_alike(v.in, -v.in) {
                t.common.errorf("Asin(%g) = %g, want %g", -v.in, f, -v.want)
            }
        }
    }
    for pt in branch_points {
        {
            let f0 = asin(pt[0])
            let f1 = asin(pt[1])
            if not c_veryclose(f0, f1) {
                t.common.errorf("Asin(%g) not continuous, got %g want %g", pt[0], f0, f1)
            }
        }
    }
}

export function test_asinh(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = asinh(vc[i])
                if not c_soclose(asinh_inner[i], f, 4e-15) {
                    t.common.errorf("Asinh(%g) = %g, want %g", vc[i], f, asinh_inner[i])
                }
            }
            i += 1
        }
    }
    for v in asinh_sc {
        {
            let f = asinh(v.in)
            if not c_alike(v.want, f) {
                t.common.errorf("Asinh(%g) = %g, want %g", v.in, f, v.want)
            }
        }
        if math::is_nan(v.in.imag()) or math::is_nan(v.want.imag()) {
            continue
        }
        {
            let f = asinh(conj(v.in))
            if not c_alike(conj(v.want), f) and not c_alike(v.in, conj(v.in)) {
                t.common.errorf("Asinh(%g) = %g, want %g", conj(v.in), f, conj(v.want))
            }
        }
        if math::is_nan(v.in.real()) or math::is_nan(v.want.real()) {
            continue
        }
        {
            let f = asinh(-v.in)
            if not c_alike(-v.want, f) and not c_alike(v.in, -v.in) {
                t.common.errorf("Asinh(%g) = %g, want %g", -v.in, f, -v.want)
            }
        }
    }
    for pt in branch_points {
        {
            let f0 = asinh(pt[0])
            let f1 = asinh(pt[1])
            if not c_veryclose(f0, f1) {
                t.common.errorf("Asinh(%g) not continuous, got %g want %g", pt[0], f0, f1)
            }
        }
    }
}

export function test_atan(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = atan(vc[i])
                if not c_veryclose(atan_inner[i], f) {
                    t.common.errorf("Atan(%g) = %g, want %g", vc[i], f, atan_inner[i])
                }
            }
            i += 1
        }
    }
    for v in atan_sc {
        {
            let f = atan(v.in)
            if not c_alike(v.want, f) {
                t.common.errorf("Atan(%g) = %g, want %g", v.in, f, v.want)
            }
        }
        if math::is_nan(v.in.imag()) or math::is_nan(v.want.imag()) {
            continue
        }
        {
            let f = atan(conj(v.in))
            if not c_alike(conj(v.want), f) and not c_alike(v.in, conj(v.in)) {
                t.common.errorf("Atan(%g) = %g, want %g", conj(v.in), f, conj(v.want))
            }
        }
        if math::is_nan(v.in.real()) or math::is_nan(v.want.real()) {
            continue
        }
        {
            let f = atan(-v.in)
            if not c_alike(-v.want, f) and not c_alike(v.in, -v.in) {
                t.common.errorf("Atan(%g) = %g, want %g", -v.in, f, -v.want)
            }
        }
    }
    for pt in branch_points {
        {
            let f0 = atan(pt[0])
            let f1 = atan(pt[1])
            if not c_veryclose(f0, f1) {
                t.common.errorf("Atan(%g) not continuous, got %g want %g", pt[0], f0, f1)
            }
        }
    }
}

export function test_atanh(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = atanh(vc[i])
                if not c_veryclose(atanh_inner[i], f) {
                    t.common.errorf("Atanh(%g) = %g, want %g", vc[i], f, atanh_inner[i])
                }
            }
            i += 1
        }
    }
    for v in atanh_sc {
        {
            let f = atanh(v.in)
            if not c_alike(v.want, f) {
                t.common.errorf("Atanh(%g) = %g, want %g", v.in, f, v.want)
            }
        }
        if math::is_nan(v.in.imag()) or math::is_nan(v.want.imag()) {
            continue
        }
        {
            let f = atanh(conj(v.in))
            if not c_alike(conj(v.want), f) and not c_alike(v.in, conj(v.in)) {
                t.common.errorf("Atanh(%g) = %g, want %g", conj(v.in), f, conj(v.want))
            }
        }
        if math::is_nan(v.in.real()) or math::is_nan(v.want.real()) {
            continue
        }
        {
            let f = atanh(-v.in)
            if not c_alike(-v.want, f) and not c_alike(v.in, -v.in) {
                t.common.errorf("Atanh(%g) = %g, want %g", -v.in, f, -v.want)
            }
        }
    }
    for pt in branch_points {
        {
            let f0 = atanh(pt[0])
            let f1 = atanh(pt[1])
            if not c_veryclose(f0, f1) {
                t.common.errorf("Atanh(%g) not continuous, got %g want %g", pt[0], f0, f1)
            }
        }
    }
}

export function test_conj(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = conj(vc[i])
                if not c_veryclose(conj_inner[i], f) {
                    t.common.errorf("Conj(%g) = %g, want %g", vc[i], f, conj_inner[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vc_conj_sc.length() {
            {
                let f = conj(vc_conj_sc[i])
                if not c_alike(conj_sc[i], f) {
                    t.common.errorf("Conj(%g) = %g, want %g", vc_conj_sc[i], f, conj_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_cos(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = cos(vc[i])
                if not c_soclose(cos_inner[i], f, 3e-15) {
                    t.common.errorf("Cos(%g) = %g, want %g", vc[i], f, cos_inner[i])
                }
            }
            i += 1
        }
    }
    for v in cos_sc {
        {
            let f = cos(v.in)
            if not c_alike(v.want, f) {
                t.common.errorf("Cos(%g) = %g, want %g", v.in, f, v.want)
            }
        }
        if math::is_nan(v.in.imag()) or math::is_nan(v.want.imag()) {
            continue
        }
        {
            let f = cos(conj(v.in))
            if not c_alike(conj(v.want), f) and not c_alike(v.in, conj(v.in)) {
                t.common.errorf("Cos(%g) = %g, want %g", conj(v.in), f, conj(v.want))
            }
        }
        if math::is_nan(v.in.real()) or math::is_nan(v.want.real()) {
            continue
        }
        {
            let f = cos(-v.in)
            if not c_alike(v.want, f) and not c_alike(v.in, -v.in) {
                t.common.errorf("Cos(%g) = %g, want %g", -v.in, f, v.want)
            }
        }
    }
}

export function test_cosh(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = cosh(vc[i])
                if not c_soclose(cosh_inner[i], f, 2e-15) {
                    t.common.errorf("Cosh(%g) = %g, want %g", vc[i], f, cosh_inner[i])
                }
            }
            i += 1
        }
    }
    for v in cosh_sc {
        {
            let f = cosh(v.in)
            if not c_alike(v.want, f) {
                t.common.errorf("Cosh(%g) = %g, want %g", v.in, f, v.want)
            }
        }
        if math::is_nan(v.in.imag()) or math::is_nan(v.want.imag()) {
            continue
        }
        {
            let f = cosh(conj(v.in))
            if not c_alike(conj(v.want), f) and not c_alike(v.in, conj(v.in)) {
                t.common.errorf("Cosh(%g) = %g, want %g", conj(v.in), f, conj(v.want))
            }
        }
        if math::is_nan(v.in.real()) or math::is_nan(v.want.real()) {
            continue
        }
        {
            let f = cosh(-v.in)
            if not c_alike(v.want, f) and not c_alike(v.in, -v.in) {
                t.common.errorf("Cosh(%g) = %g, want %g", -v.in, f, v.want)
            }
        }
    }
}

export function test_exp(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = exp(vc[i])
                if not c_soclose(exp_inner[i], f, 1e-15) {
                    t.common.errorf("Exp(%g) = %g, want %g", vc[i], f, exp_inner[i])
                }
            }
            i += 1
        }
    }
    for v in exp_sc {
        {
            let f = exp(v.in)
            if not c_alike(v.want, f) {
                t.common.errorf("Exp(%g) = %g, want %g", v.in, f, v.want)
            }
        }
        if math::is_nan(v.in.imag()) or math::is_nan(v.want.imag()) {
            continue
        }
        {
            let f = exp(conj(v.in))
            if not c_alike(conj(v.want), f) and not c_alike(v.in, conj(v.in)) {
                t.common.errorf("Exp(%g) = %g, want %g", conj(v.in), f, conj(v.want))
            }
        }
    }
}

export function test_is_nan(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc_is_na_nsc.length() {
            {
                let f = is_nan(vc_is_na_nsc[i])
                if is_na_nsc[i] != f {
                    t.common.errorf("IsNaN(%v) = %v, want %v", vc_is_na_nsc[i], f, is_na_nsc[i])
                }
            }
            i += 1
        }
    }
}

export function test_log(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = log(vc[i])
                if not c_veryclose(log_inner[i], f) {
                    t.common.errorf("Log(%g) = %g, want %g", vc[i], f, log_inner[i])
                }
            }
            i += 1
        }
    }
    for v in log_sc {
        {
            let f = log(v.in)
            if not c_alike(v.want, f) {
                t.common.errorf("Log(%g) = %g, want %g", v.in, f, v.want)
            }
        }
        if math::is_nan(v.in.imag()) or math::is_nan(v.want.imag()) {
            continue
        }
        {
            let f = log(conj(v.in))
            if not c_alike(conj(v.want), f) and not c_alike(v.in, conj(v.in)) {
                t.common.errorf("Log(%g) = %g, want %g", conj(v.in), f, conj(v.want))
            }
        }
    }
    for pt in branch_points {
        {
            let f0 = log(pt[0])
            let f1 = log(pt[1])
            if not c_veryclose(f0, f1) {
                t.common.errorf("Log(%g) not continuous, got %g want %g", pt[0], f0, f1)
            }
        }
    }
}

export function test_log10(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = log10(vc[i])
                if not c_veryclose(log10_inner[i], f) {
                    t.common.errorf("Log10(%g) = %g, want %g", vc[i], f, log10_inner[i])
                }
            }
            i += 1
        }
    }
    for v in log10_sc {
        {
            let f = log10(v.in)
            if not c_alike(v.want, f) {
                t.common.errorf("Log10(%g) = %g, want %g", v.in, f, v.want)
            }
        }
        if math::is_nan(v.in.imag()) or math::is_nan(v.want.imag()) {
            continue
        }
        {
            let f = log10(conj(v.in))
            if not c_alike(conj(v.want), f) and not c_alike(v.in, conj(v.in)) {
                t.common.errorf("Log10(%g) = %g, want %g", conj(v.in), f, conj(v.want))
            }
        }
    }
}

export function test_polar(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let (r, theta) = polar(vc[i])
                if not veryclose(polar_inner[i].r, r) and not veryclose(polar_inner[i].theta, theta) {
                    t.common.errorf("Polar(%g) = %g, %g want %g, %g", vc[i], r, theta, polar_inner[i].r, polar_inner[i].theta)
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vc_polar_sc.length() {
            {
                let (r, theta) = polar(vc_polar_sc[i])
                if not alike(polar_sc[i].r, r) and not alike(polar_sc[i].theta, theta) {
                    t.common.errorf("Polar(%g) = %g, %g, want %g, %g", vc_polar_sc[i], r, theta, polar_sc[i].r, polar_sc[i].theta)
                }
            }
            i += 1
        }
    }
}

export function test_pow(mutable t: &testing::T) {
    let zero = complex(0, 0)
    let zero_powers: [[complex64; 2]] = [[0, 1 + 0i], [1.5, 0 + 0i], [-1.5, complex(math::inf(0), 0)], [-1.5 + 1.5i, inf()]]
    for zp in zero_powers {
        {
            let f = pow(zero, zp[0])
            if f != zp[1] {
                t.common.errorf("Pow(%g, %g) = %g, want %g", zero, zp[0], f, zp[1])
            }
        }
    }
    let a = complex(3.0, 3.0)
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = pow(a, vc[i])
                if not c_soclose(pow_inner[i], f, 4e-15) {
                    t.common.errorf("Pow(%g, %g) = %g, want %g", a, vc[i], f, pow_inner[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vc_pow_sc.length() {
            {
                let f = pow(vc_pow_sc[i][0], vc_pow_sc[i][1])
                if not c_alike(pow_sc[i], f) {
                    t.common.errorf("Pow(%g, %g) = %g, want %g", vc_pow_sc[i][0], vc_pow_sc[i][1], f, pow_sc[i])
                }
            }
            i += 1
        }
    }
    for pt in branch_points {
        {
            let f0 = pow(pt[0], 0.1)
            let f1 = pow(pt[1], 0.1)
            if not c_veryclose(f0, f1) {
                t.common.errorf("Pow(%g, 0.1) not continuous, got %g want %g", pt[0], f0, f1)
            }
        }
    }
}

export function test_rect(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = rect(polar_inner[i].r, polar_inner[i].theta)
                if not c_veryclose(vc[i], f) {
                    t.common.errorf("Rect(%g, %g) = %g want %g", polar_inner[i].r, polar_inner[i].theta, f, vc[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vc_polar_sc.length() {
            {
                let f = rect(polar_sc[i].r, polar_sc[i].theta)
                if not c_alike(vc_polar_sc[i], f) {
                    t.common.errorf("Rect(%g, %g) = %g, want %g", polar_sc[i].r, polar_sc[i].theta, f, vc_polar_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_sin(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = sin(vc[i])
                if not c_soclose(sin_inner[i], f, 2e-15) {
                    t.common.errorf("Sin(%g) = %g, want %g", vc[i], f, sin_inner[i])
                }
            }
            i += 1
        }
    }
    for v in sin_sc {
        {
            let f = sin(v.in)
            if not c_alike(v.want, f) {
                t.common.errorf("Sin(%g) = %g, want %g", v.in, f, v.want)
            }
        }
        if math::is_nan(v.in.imag()) or math::is_nan(v.want.imag()) {
            continue
        }
        {
            let f = sin(conj(v.in))
            if not c_alike(conj(v.want), f) and not c_alike(v.in, conj(v.in)) {
                t.common.errorf("Sinh(%g) = %g, want %g", conj(v.in), f, conj(v.want))
            }
        }
        if math::is_nan(v.in.real()) or math::is_nan(v.want.real()) {
            continue
        }
        {
            let f = sin(-v.in)
            if not c_alike(-v.want, f) and not c_alike(v.in, -v.in) {
                t.common.errorf("Sinh(%g) = %g, want %g", -v.in, f, -v.want)
            }
        }
    }
}

export function test_sinh(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = sinh(vc[i])
                if not c_soclose(sinh_inner[i], f, 2e-15) {
                    t.common.errorf("Sinh(%g) = %g, want %g", vc[i], f, sinh_inner[i])
                }
            }
            i += 1
        }
    }
    for v in sinh_sc {
        {
            let f = sinh(v.in)
            if not c_alike(v.want, f) {
                t.common.errorf("Sinh(%g) = %g, want %g", v.in, f, v.want)
            }
        }
        if math::is_nan(v.in.imag()) or math::is_nan(v.want.imag()) {
            continue
        }
        {
            let f = sinh(conj(v.in))
            if not c_alike(conj(v.want), f) and not c_alike(v.in, conj(v.in)) {
                t.common.errorf("Sinh(%g) = %g, want %g", conj(v.in), f, conj(v.want))
            }
        }
        if math::is_nan(v.in.real()) or math::is_nan(v.want.real()) {
            continue
        }
        {
            let f = sinh(-v.in)
            if not c_alike(-v.want, f) and not c_alike(v.in, -v.in) {
                t.common.errorf("Sinh(%g) = %g, want %g", -v.in, f, -v.want)
            }
        }
    }
}

export function test_sqrt(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = sqrt(vc[i])
                if not c_veryclose(sqrt_inner[i], f) {
                    t.common.errorf("Sqrt(%g) = %g, want %g", vc[i], f, sqrt_inner[i])
                }
            }
            i += 1
        }
    }
    for v in sqrt_sc {
        {
            let f = sqrt(v.in)
            if not c_alike(v.want, f) {
                t.common.errorf("Sqrt(%g) = %g, want %g", v.in, f, v.want)
            }
        }
        if math::is_nan(v.in.imag()) or math::is_nan(v.want.imag()) {
            continue
        }
        {
            let f = sqrt(conj(v.in))
            if not c_alike(conj(v.want), f) and not c_alike(v.in, conj(v.in)) {
                t.common.errorf("Sqrt(%g) = %g, want %g", conj(v.in), f, conj(v.want))
            }
        }
    }
    for pt in branch_points {
        {
            let f0 = sqrt(pt[0])
            let f1 = sqrt(pt[1])
            if not c_veryclose(f0, f1) {
                t.common.errorf("Sqrt(%g) not continuous, got %g want %g", pt[0], f0, f1)
            }
        }
    }
}

export function test_tan(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = tan(vc[i])
                if not c_soclose(tan_inner[i], f, 3e-15) {
                    t.common.errorf("Tan(%g) = %g, want %g", vc[i], f, tan_inner[i])
                }
            }
            i += 1
        }
    }
    for v in tan_sc {
        {
            let f = tan(v.in)
            if not c_alike(v.want, f) {
                t.common.errorf("Tan(%g) = %g, want %g", v.in, f, v.want)
            }
        }
        if math::is_nan(v.in.imag()) or math::is_nan(v.want.imag()) {
            continue
        }
        {
            let f = tan(conj(v.in))
            if not c_alike(conj(v.want), f) and not c_alike(v.in, conj(v.in)) {
                t.common.errorf("Tan(%g) = %g, want %g", conj(v.in), f, conj(v.want))
            }
        }
        if math::is_nan(v.in.real()) or math::is_nan(v.want.real()) {
            continue
        }
        {
            let f = tan(-v.in)
            if not c_alike(-v.want, f) and not c_alike(v.in, -v.in) {
                t.common.errorf("Tan(%g) = %g, want %g", -v.in, f, -v.want)
            }
        }
    }
}

export function test_tanh(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < vc.length() {
            {
                let f = tanh(vc[i])
                if not c_soclose(tanh_inner[i], f, 2e-15) {
                    t.common.errorf("Tanh(%g) = %g, want %g", vc[i], f, tanh_inner[i])
                }
            }
            i += 1
        }
    }
    for v in tanh_sc {
        {
            let f = tanh(v.in)
            if not c_alike(v.want, f) {
                t.common.errorf("Tanh(%g) = %g, want %g", v.in, f, v.want)
            }
        }
        if math::is_nan(v.in.imag()) or math::is_nan(v.want.imag()) {
            continue
        }
        {
            let f = tanh(conj(v.in))
            if not c_alike(conj(v.want), f) and not c_alike(v.in, conj(v.in)) {
                t.common.errorf("Tanh(%g) = %g, want %g", conj(v.in), f, conj(v.want))
            }
        }
        if math::is_nan(v.in.real()) or math::is_nan(v.want.real()) {
            continue
        }
        {
            let f = tanh(-v.in)
            if not c_alike(-v.want, f) and not c_alike(v.in, -v.in) {
                t.common.errorf("Tanh(%g) = %g, want %g", -v.in, f, -v.want)
            }
        }
    }
}

// See issue 17577
export function test_infinite_loop_intan_series(mutable t: &testing::T) {
    let want = inf()
    {
        let got = cot(0)
        if got != want {
            t.common.errorf("Cot(0): got %g, want %g", got, want)
        }
    }
}

export function benchmark_abs(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            abs(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_acos(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            acos(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_acosh(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            acosh(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_asin(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            asin(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_asinh(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            asinh(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_atan(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            atan(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_atanh(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            atanh(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_conj(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            conj(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_cos(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            cos(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_cosh(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            cosh(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_exp(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            exp(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_log(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            log(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_log10(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            log10(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_phase(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            phase(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_polar(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            polar(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_pow(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            pow(complex(2.5, 3.5), complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_rect(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            rect(2.5, 1.5)
            i += 1
        }
    }
}

export function benchmark_sin(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sin(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_sinh(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sinh(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_sqrt(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sqrt(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_tan(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            tan(complex(2.5, 3.5))
            i += 1
        }
    }
}

export function benchmark_tanh(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            tanh(complex(2.5, 3.5))
            i += 1
        }
    }
}
