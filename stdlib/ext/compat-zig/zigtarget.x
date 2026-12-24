// X standard library: Zig target architecture, OS, ABI and CPU model data (module zigtarget)
//
// Generated from Zig 0.17.1 std/Target.zig and std/Target/*.zig CPU feature and
// model tables. Architecture/OS/ABI/ObjectFormat enums are choices; CPU model
// names are per-architecture choices; all_features/cpu_models functions return
// the real feature and model name lists from the Zig target data.

module zigtarget

import format
import strings

choice ZigArch {
    aarch64,
    aarch64_be,
    alpha,
    amdgcn,
    arc,
    arceb,
    arm,
    armeb,
    avr,
    bpfeb,
    bpfel,
    csky,
    ez80,
    hexagon,
    hppa,
    hppa64,
    kalimba,
    kvx,
    lanai,
    loongarch32,
    loongarch64,
    m68k,
    m88k,
    microblaze,
    microblazeel,
    mips,
    mipsel,
    mips64,
    mips64el,
    msp430,
    nvptx,
    nvptx64,
    or1k,
    powerpc,
    powerpcle,
    powerpc64,
    powerpc64le,
    propeller,
    riscv32,
    riscv32be,
    riscv64,
    riscv64be,
    s390x,
    sh,
    sheb,
    sparc,
    sparc64,
    spork8,
    spirv32,
    spirv64,
    thumb,
    thumbeb,
    ve,
    wasm32,
    wasm64,
    x86_16,
    x86,
    x86_64,
    xcore,
    xtensa,
    xtensaeb,
    z80,
}
choice ZigArchFamily {
    aarch64,
    alpha,
    amdgcn,
    arc,
    arm,
    avr,
    bpf,
    csky,
    hexagon,
    hppa,
    kalimba,
    kvx,
    lanai,
    loongarch,
    m68k,
    m88k,
    microblaze,
    mips,
    msp430,
    nvptx,
    or1k,
    powerpc,
    propeller,
    riscv,
    s390x,
    sh,
    sparc,
    spirv,
    ve,
    wasm,
    x86,
    xcore,
    xtensa,
    z80,
    spork8,
}
choice ZigOsTag {
    freestanding,
    other,
    contiki,
    fuchsia,
    hermit,
    managarm,
    haiku,
    hurd,
    illumos,
    linux,
    plan9,
    rtems,
    serenity,
    dragonfly,
    freebsd,
    netbsd,
    openbsd,
    driverkit,
    ios,
    maccatalyst,
    macos,
    tvos,
    visionos,
    watchos,
    windows,
    uefi,
    wiiu,
    switch,
    gba,
    psx,
    ps3,
    ps4,
    ps5,
    psp,
    vita,
    emscripten,
    wasi,
    amdhsa,
    amdpal,
    cuda,
    mesa3d,
    nvcl,
    opencl,
    opengl,
    vulkan,
    tios,
    ashetos,
}
choice ZigAbi {
    none,
    gnu,
    gnuabin32,
    gnuabi64,
    gnueabi,
    gnueabihf,
    gnuf32,
    gnusf,
    gnux32,
    eabi,
    eabihf,
    abin32,
    x32,
    ilp32,
    android,
    androideabi,
    musl,
    muslabin32,
    muslabi64,
    musleabi,
    musleabihf,
    muslf32,
    muslsf,
    muslx32,
    msvc,
    itanium,
    simulator,
    ohos,
    ohoseabi,
    call0,
    hard,
    soft,
}
choice ZigObjectFormat {
    c,
    coff,
    elf,
    hex,
    macho,
    plan9,
    raw,
    spirv,
    wasm,
}
choice ZigEndian {
    big,
    little,
}
choice ZigAbiFloat {
    soft,
    hard,
}

choice aarch64 {
    a64fx,
    ampere1,
    ampere1a,
    ampere1b,
    ampere1c,
    apple_a10,
    apple_a11,
    apple_a12,
    apple_a13,
    apple_a14,
    apple_a15,
    apple_a16,
    apple_a17,
    apple_a18,
    apple_a19,
    apple_a7,
    apple_a8,
    apple_a9,
    apple_m1,
    apple_m2,
    apple_m3,
    apple_m4,
    apple_m5,
    apple_s10,
    apple_s4,
    apple_s5,
    apple_s6,
    apple_s7,
    apple_s8,
    apple_s9,
    c1_nano,
    c1_premium,
    c1_pro,
    c1_ultra,
    carmel,
    cobalt_100,
    cortex_a320,
    cortex_a34,
    cortex_a35,
    cortex_a510,
    cortex_a520,
    cortex_a520ae,
    cortex_a53,
    cortex_a55,
    cortex_a57,
    cortex_a65,
    cortex_a65ae,
    cortex_a710,
    cortex_a715,
    cortex_a72,
    cortex_a720,
    cortex_a720ae,
    cortex_a725,
    cortex_a73,
    cortex_a75,
    cortex_a76,
    cortex_a76ae,
    cortex_a77,
    cortex_a78,
    cortex_a78ae,
    cortex_a78c,
    cortex_r82,
    cortex_r82ae,
    cortex_x1,
    cortex_x1c,
    cortex_x2,
    cortex_x3,
    cortex_x4,
    cortex_x925,
    cyclone,
    emag,
    exynos_m1,
    exynos_m2,
    exynos_m3,
    exynos_m4,
    exynos_m5,
    falkor,
    fujitsu_monaka,
    gb10,
    generic,
    grace,
    kryo,
    neoverse_512tvb,
    neoverse_e1,
    neoverse_n1,
    neoverse_n2,
    neoverse_n3,
    neoverse_v1,
    neoverse_v2,
    neoverse_v3,
    neoverse_v3ae,
    olympus,
    oryon_1,
    saphira,
    thunderx,
    thunderx2t99,
    thunderx3t110,
    thunderxt81,
    thunderxt83,
    thunderxt88,
    tsv110,
    xgene1,
}
choice alpha {
    ev4,
    ev45,
    ev5,
    ev56,
    ev6,
    ev67,
    pca56,
}
choice amdgcn {
    bonaire,
    carrizo,
    fiji,
    generic,
    generic_hsa,
    gfx1010,
    gfx1011,
    gfx1012,
    gfx1013,
    gfx1030,
    gfx1031,
    gfx1032,
    gfx1033,
    gfx1034,
    gfx1035,
    gfx1036,
    gfx10_1_generic,
    gfx10_3_generic,
    gfx1100,
    gfx1101,
    gfx1102,
    gfx1103,
    gfx1150,
    gfx1151,
    gfx1152,
    gfx1153,
    gfx11_generic,
    gfx1200,
    gfx1201,
    gfx1250,
    gfx1251,
    gfx12_generic,
    gfx600,
    gfx601,
    gfx602,
    gfx700,
    gfx701,
    gfx702,
    gfx703,
    gfx704,
    gfx705,
    gfx801,
    gfx802,
    gfx803,
    gfx805,
    gfx810,
    gfx900,
    gfx902,
    gfx904,
    gfx906,
    gfx908,
    gfx909,
    gfx90a,
    gfx90c,
    gfx942,
    gfx950,
    gfx9_4_generic,
    gfx9_generic,
    hainan,
    hawaii,
    iceland,
    kabini,
    kaveri,
    mullins,
    oland,
    pitcairn,
    polaris10,
    polaris11,
    stoney,
    tahiti,
    tonga,
    tongapro,
    verde,
}
choice arc {
    generic,
}
choice arm {
    arm1020e,
    arm1020t,
    arm1022e,
    arm10e,
    arm10tdmi,
    arm1136j_s,
    arm1136jf_s,
    arm1156t2_s,
    arm1156t2f_s,
    arm1176jz_s,
    arm1176jzf_s,
    arm710t,
    arm720t,
    arm7tdmi,
    arm7tdmi_s,
    arm8,
    arm810,
    arm9,
    arm920,
    arm920t,
    arm922t,
    arm926ej_s,
    arm940t,
    arm946e_s,
    arm966e_s,
    arm968e_s,
    arm9e,
    arm9tdmi,
    baseline,
    cortex_a12,
    cortex_a15,
    cortex_a17,
    cortex_a32,
    cortex_a35,
    cortex_a5,
    cortex_a510,
    cortex_a53,
    cortex_a55,
    cortex_a57,
    cortex_a7,
    cortex_a710,
    cortex_a72,
    cortex_a73,
    cortex_a75,
    cortex_a76,
    cortex_a76ae,
    cortex_a77,
    cortex_a78,
    cortex_a78ae,
    cortex_a78c,
    cortex_a8,
    cortex_a9,
    cortex_m0,
    cortex_m0plus,
    cortex_m1,
    cortex_m23,
    cortex_m3,
    cortex_m33,
    cortex_m35p,
    cortex_m4,
    cortex_m52,
    cortex_m55,
    cortex_m7,
    cortex_m85,
    cortex_r4,
    cortex_r4f,
    cortex_r5,
    cortex_r52,
    cortex_r52plus,
    cortex_r7,
    cortex_r8,
    cortex_x1,
    cortex_x1c,
    cyclone,
    ep9312,
    exynos_m1,
    exynos_m2,
    exynos_m3,
    exynos_m4,
    exynos_m5,
    generic,
    iwmmxt,
    krait,
    kryo,
    mpcore,
    mpcorenovfp,
    neoverse_n1,
    neoverse_n2,
    neoverse_v1,
    sc000,
    sc300,
    star_mc1,
    star_mc3,
    strongarm,
    strongarm110,
    strongarm1100,
    strongarm1110,
    swift,
    xscale,
}
choice avr {
    at43usb320,
    at43usb355,
    at76c711,
    at86rf401,
    at90c8534,
    at90can128,
    at90can32,
    at90can64,
    at90pwm1,
    at90pwm161,
    at90pwm2,
    at90pwm216,
    at90pwm2b,
    at90pwm3,
    at90pwm316,
    at90pwm3b,
    at90pwm81,
    at90s1200,
    at90s2313,
    at90s2323,
    at90s2333,
    at90s2343,
    at90s4414,
    at90s4433,
    at90s4434,
    at90s8515,
    at90s8535,
    at90scr100,
    at90usb1286,
    at90usb1287,
    at90usb162,
    at90usb646,
    at90usb647,
    at90usb82,
    at94k,
    ata5272,
    ata5505,
    ata5702m322,
    ata5782,
    ata5790,
    ata5790n,
    ata5791,
    ata5795,
    ata5831,
    ata6285,
    ata6286,
    ata6289,
    ata6612c,
    ata6613c,
    ata6614q,
    ata6616c,
    ata6617c,
    ata664251,
    ata8210,
    ata8510,
    atmega103,
    atmega128,
    atmega1280,
    atmega1281,
    atmega1284,
    atmega1284p,
    atmega1284rfr2,
    atmega128a,
    atmega128rfa1,
    atmega128rfr2,
    atmega16,
    atmega1608,
    atmega1609,
    atmega161,
    atmega162,
    atmega163,
    atmega164a,
    atmega164p,
    atmega164pa,
    atmega165,
    atmega165a,
    atmega165p,
    atmega165pa,
    atmega168,
    atmega168a,
    atmega168p,
    atmega168pa,
    atmega168pb,
    atmega169,
    atmega169a,
    atmega169p,
    atmega169pa,
    atmega16a,
    atmega16hva,
    atmega16hva2,
    atmega16hvb,
    atmega16hvbrevb,
    atmega16m1,
    atmega16u2,
    atmega16u4,
    atmega2560,
    atmega2561,
    atmega2564rfr2,
    atmega256rfr2,
    atmega32,
    atmega3208,
    atmega3209,
    atmega323,
    atmega324a,
    atmega324p,
    atmega324pa,
    atmega324pb,
    atmega325,
    atmega3250,
    atmega3250a,
    atmega3250p,
    atmega3250pa,
    atmega325a,
    atmega325p,
    atmega325pa,
    atmega328,
    atmega328p,
    atmega328pb,
    atmega329,
    atmega3290,
    atmega3290a,
    atmega3290p,
    atmega3290pa,
    atmega329a,
    atmega329p,
    atmega329pa,
    atmega32a,
    atmega32c1,
    atmega32hvb,
    atmega32hvbrevb,
    atmega32m1,
    atmega32u2,
    atmega32u4,
    atmega32u6,
    atmega406,
    atmega48,
    atmega4808,
    atmega4809,
    atmega48a,
    atmega48p,
    atmega48pa,
    atmega48pb,
    atmega64,
    atmega640,
    atmega644,
    atmega644a,
    atmega644p,
    atmega644pa,
    atmega644rfr2,
    atmega645,
    atmega6450,
    atmega6450a,
    atmega6450p,
    atmega645a,
    atmega645p,
    atmega649,
    atmega6490,
    atmega6490a,
    atmega6490p,
    atmega649a,
    atmega649p,
    atmega64a,
    atmega64c1,
    atmega64hve,
    atmega64hve2,
    atmega64m1,
    atmega64rfr2,
    atmega8,
    atmega808,
    atmega809,
    atmega8515,
    atmega8535,
    atmega88,
    atmega88a,
    atmega88p,
    atmega88pa,
    atmega88pb,
    atmega8a,
    atmega8hva,
    atmega8u2,
    attiny10,
    attiny102,
    attiny104,
    attiny11,
    attiny12,
    attiny13,
    attiny13a,
    attiny15,
    attiny1604,
    attiny1606,
    attiny1607,
    attiny1614,
    attiny1616,
    attiny1617,
    attiny1624,
    attiny1626,
    attiny1627,
    attiny1634,
    attiny167,
    attiny20,
    attiny202,
    attiny204,
    attiny212,
    attiny214,
    attiny22,
    attiny2313,
    attiny2313a,
    attiny24,
    attiny24a,
    attiny25,
    attiny26,
    attiny261,
    attiny261a,
    attiny28,
    attiny3216,
    attiny3217,
    attiny3224,
    attiny3226,
    attiny3227,
    attiny4,
    attiny40,
    attiny402,
    attiny404,
    attiny406,
    attiny412,
    attiny414,
    attiny416,
    attiny417,
    attiny4313,
    attiny43u,
    attiny44,
    attiny441,
    attiny44a,
    attiny45,
    attiny461,
    attiny461a,
    attiny48,
    attiny5,
    attiny804,
    attiny806,
    attiny807,
    attiny814,
    attiny816,
    attiny817,
    attiny828,
    attiny84,
    attiny841,
    attiny84a,
    attiny85,
    attiny861,
    attiny861a,
    attiny87,
    attiny88,
    attiny9,
    atxmega128a1,
    atxmega128a1u,
    atxmega128a3,
    atxmega128a3u,
    atxmega128a4u,
    atxmega128b1,
    atxmega128b3,
    atxmega128c3,
    atxmega128d3,
    atxmega128d4,
    atxmega16a4,
    atxmega16a4u,
    atxmega16c4,
    atxmega16d4,
    atxmega16e5,
    atxmega192a3,
    atxmega192a3u,
    atxmega192c3,
    atxmega192d3,
    atxmega256a3,
    atxmega256a3b,
    atxmega256a3bu,
    atxmega256a3u,
    atxmega256c3,
    atxmega256d3,
    atxmega32a4,
    atxmega32a4u,
    atxmega32c3,
    atxmega32c4,
    atxmega32d3,
    atxmega32d4,
    atxmega32e5,
    atxmega384c3,
    atxmega384d3,
    atxmega64a1,
    atxmega64a1u,
    atxmega64a3,
    atxmega64a3u,
    atxmega64a4u,
    atxmega64b1,
    atxmega64b3,
    atxmega64c3,
    atxmega64d3,
    atxmega64d4,
    atxmega8e5,
    avr1,
    avr128da28,
    avr128da32,
    avr128da48,
    avr128da64,
    avr128db28,
    avr128db32,
    avr128db48,
    avr128db64,
    avr16dd20,
    avr16dd28,
    avr16dd32,
    avr16du14,
    avr16du20,
    avr16du28,
    avr16du32,
    avr16ea28,
    avr16ea32,
    avr16ea48,
    avr16eb14,
    avr16eb20,
    avr16eb28,
    avr16eb32,
    avr2,
    avr25,
    avr3,
    avr31,
    avr32da28,
    avr32da32,
    avr32da48,
    avr32db28,
    avr32db32,
    avr32db48,
    avr32dd14,
    avr32dd20,
    avr32dd28,
    avr32dd32,
    avr32du14,
    avr32du20,
    avr32du28,
    avr32du32,
    avr32ea28,
    avr32ea32,
    avr32ea48,
    avr32sd20,
    avr32sd28,
    avr32sd32,
    avr35,
    avr4,
    avr5,
    avr51,
    avr6,
    avr64da28,
    avr64da32,
    avr64da48,
    avr64da64,
    avr64db28,
    avr64db32,
    avr64db48,
    avr64db64,
    avr64dd14,
    avr64dd20,
    avr64dd28,
    avr64dd32,
    avr64du28,
    avr64du32,
    avr64ea28,
    avr64ea32,
    avr64ea48,
    avr64sd28,
    avr64sd32,
    avr64sd48,
    avrtiny,
    avrxmega1,
    avrxmega2,
    avrxmega3,
    avrxmega4,
    avrxmega5,
    avrxmega6,
    avrxmega7,
    m3000,
}
choice bpf {
    generic,
    probe,
    v1,
    v2,
    v3,
    v4,
}
choice csky {
    c807,
    c807f,
    c810,
    c810t,
    c810tv,
    c810v,
    c860,
    c860v,
    ck801,
    ck801t,
    ck802,
    ck802j,
    ck802t,
    ck803,
    ck803e,
    ck803ef,
    ck803efh,
    ck803efhr1,
    ck803efhr2,
    ck803efhr3,
    ck803efht,
    ck803efhtr1,
    ck803efhtr2,
    ck803efhtr3,
    ck803efr1,
    ck803efr2,
    ck803efr3,
    ck803eft,
    ck803eftr1,
    ck803eftr2,
    ck803eftr3,
    ck803eh,
    ck803ehr1,
    ck803ehr2,
    ck803ehr3,
    ck803eht,
    ck803ehtr1,
    ck803ehtr2,
    ck803ehtr3,
    ck803er1,
    ck803er2,
    ck803er3,
    ck803et,
    ck803etr1,
    ck803etr2,
    ck803etr3,
    ck803f,
    ck803fh,
    ck803fhr1,
    ck803fhr2,
    ck803fhr3,
    ck803fr1,
    ck803fr2,
    ck803fr3,
    ck803ft,
    ck803ftr1,
    ck803ftr2,
    ck803ftr3,
    ck803h,
    ck803hr1,
    ck803hr2,
    ck803hr3,
    ck803ht,
    ck803htr1,
    ck803htr2,
    ck803htr3,
    ck803r1,
    ck803r2,
    ck803r3,
    ck803s,
    ck803se,
    ck803sef,
    ck803sefn,
    ck803sefnt,
    ck803seft,
    ck803sen,
    ck803sf,
    ck803sfn,
    ck803sn,
    ck803snt,
    ck803st,
    ck803t,
    ck803tr1,
    ck803tr2,
    ck803tr3,
    ck804,
    ck804e,
    ck804ef,
    ck804efh,
    ck804efht,
    ck804eft,
    ck804eh,
    ck804eht,
    ck804et,
    ck804f,
    ck804fh,
    ck804ft,
    ck804h,
    ck804ht,
    ck804t,
    ck805,
    ck805e,
    ck805ef,
    ck805eft,
    ck805et,
    ck805f,
    ck805ft,
    ck805t,
    ck807,
    ck807e,
    ck807ef,
    ck807f,
    ck810,
    ck810e,
    ck810ef,
    ck810eft,
    ck810eftv,
    ck810efv,
    ck810et,
    ck810etv,
    ck810ev,
    ck810f,
    ck810ft,
    ck810ftv,
    ck810fv,
    ck810t,
    ck810tv,
    ck810v,
    ck860,
    ck860f,
    ck860fv,
    ck860v,
    e801,
    e802,
    e802t,
    e803,
    e803t,
    e804d,
    e804df,
    e804dft,
    e804dt,
    e804f,
    e804ft,
    generic,
    i805,
    i805f,
    r807,
    r807f,
    s802,
    s802t,
    s803,
    s803t,
}
choice generic {
    generic,
}
choice hexagon {
    generic,
    hexagonv5,
    hexagonv55,
    hexagonv60,
    hexagonv62,
    hexagonv65,
    hexagonv66,
    hexagonv67,
    hexagonv67t,
    hexagonv68,
    hexagonv69,
    hexagonv71,
    hexagonv71t,
    hexagonv73,
    hexagonv75,
    hexagonv79,
    hexagonv81,
}
choice hppa {
    ns_1,
    ns_2,
    pa_7000,
    pa_7100,
    pa_7100lc,
    pa_7150,
    pa_7200,
    pa_7300lc,
    pa_8000,
    pa_8200,
    pa_8500,
    pa_8600,
    pa_8700,
    pa_8800,
    pa_8900,
    pcx,
    ts_1,
}
choice kvx {
    coolidge_v1,
    coolidge_v2,
}
choice lanai {
    generic,
    v11,
}
choice loongarch {
    generic_la32,
    generic_la64,
    la32rv1_0,
    la32v1_0,
    la464,
    la64v1_0,
    la64v1_1,
    la664,
}
choice m68k {
    M68000,
    M68010,
    M68020,
    M68030,
    M68040,
    M68060,
    generic,
}
choice mips {
    allegrex,
    generic,
    i6400,
    i6500,
    mips1,
    mips2,
    mips3,
    mips32,
    mips32r2,
    mips32r3,
    mips32r5,
    mips32r6,
    mips4,
    mips5,
    mips64,
    mips64r2,
    mips64r3,
    mips64r5,
    mips64r6,
    octeon,
    octeon_plus,
    p5600,
    r3000a,
}
choice msp430 {
    generic,
    msp430,
    msp430x,
}
choice nvptx {
    sm_100,
    sm_100a,
    sm_100f,
    sm_101,
    sm_101a,
    sm_101f,
    sm_103,
    sm_103a,
    sm_103f,
    sm_110,
    sm_110a,
    sm_110f,
    sm_120,
    sm_120a,
    sm_120f,
    sm_121,
    sm_121a,
    sm_121f,
    sm_20,
    sm_21,
    sm_30,
    sm_32,
    sm_35,
    sm_37,
    sm_50,
    sm_52,
    sm_53,
    sm_60,
    sm_61,
    sm_62,
    sm_70,
    sm_72,
    sm_75,
    sm_80,
    sm_86,
    sm_87,
    sm_88,
    sm_89,
    sm_90,
    sm_90a,
}
choice powerpc {
    a2,
    e500,
    e500mc,
    e5500,
    future,
    g3,
    g4,
    g4_plus,
    g5,
    generic,
    ppc,
    ppc64,
    ppc64le,
    pwr10,
    pwr11,
    pwr3,
    pwr4,
    pwr5,
    pwr5x,
    pwr6,
    pwr6x,
    pwr7,
    pwr8,
    pwr9,
}
choice propeller {
    p1,
    p2,
}
choice riscv {
    andes_45_series,
    andes_a25,
    andes_a45,
    andes_ax25,
    andes_ax45,
    andes_ax45mpv,
    andes_n45,
    andes_nx45,
    baseline_rv32,
    baseline_rv64,
    generic,
    generic_ooo,
    generic_rv32,
    generic_rv64,
    mips_p8700,
    rocket,
    rocket_rv32,
    rocket_rv64,
    rp2350_hazard3,
    sifive_7_series,
    sifive_e20,
    sifive_e21,
    sifive_e24,
    sifive_e31,
    sifive_e34,
    sifive_e76,
    sifive_p450,
    sifive_p470,
    sifive_p550,
    sifive_p670,
    sifive_p870,
    sifive_s21,
    sifive_s51,
    sifive_s54,
    sifive_s76,
    sifive_u54,
    sifive_u74,
    sifive_x280,
    sifive_x390,
    spacemit_a100,
    spacemit_x100,
    spacemit_x60,
    syntacore_scr1_base,
    syntacore_scr1_max,
    syntacore_scr3_rv32,
    syntacore_scr3_rv64,
    syntacore_scr4_rv32,
    syntacore_scr4_rv64,
    syntacore_scr5_rv32,
    syntacore_scr5_rv64,
    syntacore_scr7,
    tt_ascalon_d8,
    veyron_v1,
    xiangshan_kunminghu,
    xiangshan_nanhu,
}
choice s390x {
    arch10,
    arch11,
    arch12,
    arch13,
    arch14,
    arch15,
    arch8,
    arch9,
    generic,
    z10,
    z13,
    z14,
    z15,
    z16,
    z17,
    z196,
    zEC12,
}
choice sparc {
    at697e,
    at697f,
    f934,
    generic,
    gr712rc,
    gr740,
    hypersparc,
    leon2,
    leon3,
    leon4,
    ma2080,
    ma2085,
    ma2100,
    ma2150,
    ma2155,
    ma2450,
    ma2455,
    ma2480,
    ma2485,
    ma2x5x,
    ma2x8x,
    myriad2,
    myriad2_1,
    myriad2_2,
    myriad2_3,
    niagara,
    niagara2,
    niagara3,
    niagara4,
    sparclet,
    sparclite,
    sparclite86x,
    supersparc,
    tsc701,
    ultrasparc,
    ultrasparc3,
    ut699,
    v7,
    v8,
    v9,
}
choice spirv {
    generic,
    opencl_v2,
    vulkan_v1_2,
}
choice ve {
    generic,
}
choice wasm {
    bleeding_edge,
    generic,
    lime1,
    mvp,
}
choice x86 {
    alderlake,
    amdfam10,
    arrowlake,
    arrowlake_s,
    athlon,
    athlon64,
    athlon64_sse3,
    athlon_4,
    athlon_fx,
    athlon_mp,
    athlon_tbird,
    athlon_xp,
    atom,
    atom_sse4_2_movbe,
    barcelona,
    bdver1,
    bdver2,
    bdver3,
    bdver4,
    bonnell,
    broadwell,
    btver1,
    btver2,
    c3,
    c3_2,
    cannonlake,
    cascadelake,
    clearwaterforest,
    cooperlake,
    core2,
    corei7,
    diamondrapids,
    emeraldrapids,
    generic,
    geode,
    goldmont,
    goldmont_plus,
    gracemont,
    grandridge,
    graniterapids,
    graniterapids_d,
    haswell,
    i386,
    i486,
    i586,
    i686,
    i86,
    icelake_client,
    icelake_server,
    ivybridge,
    k6,
    k6_2,
    k6_3,
    k8,
    k8_sse3,
    knl,
    knm,
    lakemont,
    lunarlake,
    meteorlake,
    nehalem,
    nocona,
    novalake,
    opteron,
    opteron_sse3,
    pantherlake,
    penryn,
    pentium,
    pentium2,
    pentium3,
    pentium3m,
    pentium4,
    pentium_m,
    pentium_mmx,
    pentiumpro,
    prescott,
    raptorlake,
    rocketlake,
    sandybridge,
    sapphirerapids,
    sierraforest,
    silvermont,
    skx,
    skylake,
    skylake_avx512,
    slm,
    tigerlake,
    tremont,
    westmere,
    wildcatlake,
    winchip2,
    winchip_c6,
    x86_64,
    x86_64_v2,
    x86_64_v3,
    x86_64_v4,
    yonah,
    znver1,
    znver2,
    znver3,
    znver4,
    znver5,
}
choice xcore {
    generic,
    xs1b_generic,
}
choice xtensa {
    esp32,
    esp8266,
    generic,
}

record ZigCpuModel {
    arch: string,
    name: string,
    features: [string],
}

record ZigCpuFeatureSet {
    features: [string],
}

record ZigCpu {
    arch: string,
    model: ZigCpuModel,
    features: ZigCpuFeatureSet,
}

record ZigTargetOs {
    tag: string,
    version: string,
}

record ZigOsVersionRange {
    minimum: string,
    maximum: string,
    has_minimum: boolean,
    has_maximum: boolean,
}

record ZigWindowsVersion {
    major: integer,
    minor: integer,
    build: integer,
}

record ZigSemanticVersion {
    major: integer,
    minor: integer,
    patch: integer,
}

record ZigDynamicLinker {
    kind: string,
    path: string,
}

record ZigTargetQuery {
    arch: string,
    os: string,
    abi: string,
    cpu_model: string,
    os_version_min: string,
    os_version_max: string,
    glibc_version: string,
}

alias FeatureName = string
alias CpuModelName = string
alias QueryCpuModel = string
alias QueryOsVersion = string
alias VersionRange = string

function zigtarget_arch_is_x86(arch: string) -> boolean {
    return "x86" == arch or "x86_16" == arch or "x86_64" == arch
}

function zigtarget_arch_is_arm(arch: string) -> boolean {
    return "arm" == arch or "armeb" == arch or "thumb" == arch or "thumbeb" == arch
}

function zigtarget_arch_is_thumb(arch: string) -> boolean {
    return "thumb" == arch or "thumbeb" == arch
}

function zigtarget_arch_is_aarch64(arch: string) -> boolean {
    return "aarch64" == arch or "aarch64_be" == arch
}

function zigtarget_arch_is_arc(arch: string) -> boolean {
    return "arc" == arch or "arceb" == arch
}

function zigtarget_arch_is_hppa(arch: string) -> boolean {
    return "hppa" == arch or "hppa64" == arch
}

function zigtarget_arch_is_wasm(arch: string) -> boolean {
    return "wasm32" == arch or "wasm64" == arch
}

function zigtarget_arch_is_loongarch(arch: string) -> boolean {
    return "loongarch32" == arch or "loongarch64" == arch
}

function zigtarget_arch_is_riscv(arch: string) -> boolean {
    return "riscv32" == arch or "riscv32be" == arch or "riscv64" == arch or "riscv64be" == arch
}

function zigtarget_arch_is_riscv32(arch: string) -> boolean {
    return "riscv32" == arch or "riscv32be" == arch
}

function zigtarget_arch_is_riscv64(arch: string) -> boolean {
    return "riscv64" == arch or "riscv64be" == arch
}

function zigtarget_arch_is_mips(arch: string) -> boolean {
    return zigtarget_arch_is_mips32(arch) or zigtarget_arch_is_mips64(arch)
}

function zigtarget_arch_is_mips32(arch: string) -> boolean {
    return "mips" == arch or "mipsel" == arch
}

function zigtarget_arch_is_mips64(arch: string) -> boolean {
    return "mips64" == arch or "mips64el" == arch
}

function zigtarget_arch_is_powerpc(arch: string) -> boolean {
    return zigtarget_arch_is_powerpc32(arch) or zigtarget_arch_is_powerpc64(arch)
}

function zigtarget_arch_is_powerpc32(arch: string) -> boolean {
    return "powerpc" == arch or "powerpcle" == arch
}

function zigtarget_arch_is_powerpc64(arch: string) -> boolean {
    return "powerpc64" == arch or "powerpc64le" == arch
}

function zigtarget_arch_is_sparc(arch: string) -> boolean {
    return "sparc" == arch or "sparc64" == arch
}

function zigtarget_arch_is_sh(arch: string) -> boolean {
    return "sh" == arch or "sheb" == arch
}

function zigtarget_arch_is_bpf(arch: string) -> boolean {
    return "bpfeb" == arch or "bpfel" == arch
}

function zigtarget_arch_is_nvptx(arch: string) -> boolean {
    return "nvptx" == arch or "nvptx64" == arch
}

function zigtarget_arch_is_xtensa(arch: string) -> boolean {
    return "xtensa" == arch or "xtensaeb" == arch
}

function zigtarget_arch_is_spirv(arch: string) -> boolean {
    return arch == "spirv32" or arch == "spirv64"
}

function zigtarget_arch_is_microblaze(arch: string) -> boolean {
    return "microblaze" == arch or "microblazeel" == arch
}

function zigtarget_arch_is_AARCH64(arch: string) -> boolean { return zigtarget_arch_is_aarch64(arch) }
function zigtarget_arch_is_Aarch64(arch: string) -> boolean { return zigtarget_arch_is_aarch64(arch) }
function zigtarget_arch_is_LoongArch(arch: string) -> boolean { return zigtarget_arch_is_loongarch(arch) }
function zigtarget_arch_is_Loongarch(arch: string) -> boolean { return zigtarget_arch_is_loongarch(arch) }
function zigtarget_arch_is_MIPS(arch: string) -> boolean { return zigtarget_arch_is_mips(arch) }
function zigtarget_arch_is_MIPS32(arch: string) -> boolean { return zigtarget_arch_is_mips32(arch) }
function zigtarget_arch_is_MIPS64(arch: string) -> boolean { return zigtarget_arch_is_mips64(arch) }
function zigtarget_arch_is_Mips(arch: string) -> boolean { return zigtarget_arch_is_mips(arch) }
function zigtarget_arch_is_Mips32(arch: string) -> boolean { return zigtarget_arch_is_mips32(arch) }
function zigtarget_arch_is_Mips64(arch: string) -> boolean { return zigtarget_arch_is_mips64(arch) }
function zigtarget_arch_is_PowerPC(arch: string) -> boolean { return zigtarget_arch_is_powerpc(arch) }
function zigtarget_arch_is_PowerPC32(arch: string) -> boolean { return zigtarget_arch_is_powerpc32(arch) }
function zigtarget_arch_is_PowerPC64(arch: string) -> boolean { return zigtarget_arch_is_powerpc64(arch) }
function zigtarget_arch_is_Powerpc32(arch: string) -> boolean { return zigtarget_arch_is_powerpc32(arch) }
function zigtarget_arch_is_Powerpc64(arch: string) -> boolean { return zigtarget_arch_is_powerpc64(arch) }
function zigtarget_arch_is_RISCV(arch: string) -> boolean { return zigtarget_arch_is_riscv(arch) }
function zigtarget_arch_is_Riscv(arch: string) -> boolean { return zigtarget_arch_is_riscv(arch) }
function zigtarget_arch_is_SPARC(arch: string) -> boolean { return zigtarget_arch_is_sparc(arch) }
function zigtarget_arch_is_Sparc(arch: string) -> boolean { return zigtarget_arch_is_sparc(arch) }
function zigtarget_arch_is_SpirV(arch: string) -> boolean { return zigtarget_arch_is_spirv(arch) }
function zigtarget_arch_is_Spirv(arch: string) -> boolean { return zigtarget_arch_is_spirv(arch) }

function zigtarget_arch_family(arch: string) -> string {
    if arch == "aarch64" then { return "aarch64" }
    if arch == "aarch64_be" then { return "aarch64" }
    if arch == "alpha" then { return "alpha" }
    if arch == "amdgcn" then { return "amdgcn" }
    if arch == "arc" then { return "arc" }
    if arch == "arceb" then { return "arc" }
    if arch == "arm" then { return "arm" }
    if arch == "armeb" then { return "arm" }
    if arch == "avr" then { return "avr" }
    if arch == "bpfeb" then { return "bpf" }
    if arch == "bpfel" then { return "bpf" }
    if arch == "csky" then { return "csky" }
    if arch == "ez80" then { return "z80" }
    if arch == "z80" then { return "z80" }
    if arch == "hexagon" then { return "hexagon" }
    if arch == "hppa" then { return "hppa" }
    if arch == "hppa64" then { return "hppa" }
    if arch == "kalimba" then { return "kalimba" }
    if arch == "kvx" then { return "kvx" }
    if arch == "lanai" then { return "lanai" }
    if arch == "loongarch32" then { return "loongarch" }
    if arch == "loongarch64" then { return "loongarch" }
    if arch == "m68k" then { return "m68k" }
    if arch == "m88k" then { return "m88k" }
    if arch == "microblaze" then { return "microblaze" }
    if arch == "microblazeel" then { return "microblaze" }
    if arch == "mips" then { return "mips" }
    if arch == "mips64" then { return "mips" }
    if arch == "mips64el" then { return "mips" }
    if arch == "mipsel" then { return "mips" }
    if arch == "msp430" then { return "msp430" }
    if arch == "nvptx" then { return "nvptx" }
    if arch == "nvptx64" then { return "nvptx" }
    if arch == "or1k" then { return "or1k" }
    if arch == "powerpc" then { return "powerpc" }
    if arch == "powerpc64" then { return "powerpc" }
    if arch == "powerpc64le" then { return "powerpc" }
    if arch == "powerpcle" then { return "powerpc" }
    if arch == "propeller" then { return "propeller" }
    if arch == "riscv32" then { return "riscv" }
    if arch == "riscv32be" then { return "riscv" }
    if arch == "riscv64" then { return "riscv" }
    if arch == "riscv64be" then { return "riscv" }
    if arch == "s390x" then { return "s390x" }
    if arch == "sh" then { return "sh" }
    if arch == "sheb" then { return "sh" }
    if arch == "sparc" then { return "sparc" }
    if arch == "sparc64" then { return "sparc" }
    if arch == "spirv32" then { return "spirv" }
    if arch == "spirv64" then { return "spirv" }
    if arch == "spork8" then { return "spork8" }
    if arch == "thumb" then { return "arm" }
    if arch == "thumbeb" then { return "arm" }
    if arch == "ve" then { return "ve" }
    if arch == "wasm32" then { return "wasm" }
    if arch == "wasm64" then { return "wasm" }
    if arch == "x86" then { return "x86" }
    if arch == "x86_16" then { return "x86" }
    if arch == "x86_64" then { return "x86" }
    if arch == "xcore" then { return "xcore" }
    if arch == "xtensa" then { return "xtensa" }
    if arch == "xtensaeb" then { return "xtensa" }
    return "unknown"
}

function zigtarget_arch_endian(arch: string) -> string {
    if arch == "aarch64" then { return "little" }
    if arch == "alpha" then { return "little" }
    if arch == "amdgcn" then { return "little" }
    if arch == "arc" then { return "little" }
    if arch == "arm" then { return "little" }
    if arch == "avr" then { return "little" }
    if arch == "bpfel" then { return "little" }
    if arch == "csky" then { return "little" }
    if arch == "ez80" then { return "little" }
    if arch == "z80" then { return "little" }
    if arch == "hexagon" then { return "little" }
    if arch == "kalimba" then { return "little" }
    if arch == "kvx" then { return "little" }
    if arch == "loongarch32" then { return "little" }
    if arch == "loongarch64" then { return "little" }
    if arch == "microblazeel" then { return "little" }
    if arch == "mips64el" then { return "little" }
    if arch == "mipsel" then { return "little" }
    if arch == "msp430" then { return "little" }
    if arch == "nvptx" then { return "little" }
    if arch == "nvptx64" then { return "little" }
    if arch == "powerpc64le" then { return "little" }
    if arch == "powerpcle" then { return "little" }
    if arch == "propeller" then { return "little" }
    if arch == "riscv32" then { return "little" }
    if arch == "riscv64" then { return "little" }
    if arch == "sh" then { return "little" }
    if arch == "spirv32" then { return "little" }
    if arch == "spirv64" then { return "little" }
    if arch == "thumb" then { return "little" }
    if arch == "ve" then { return "little" }
    if arch == "wasm32" then { return "little" }
    if arch == "wasm64" then { return "little" }
    if arch == "x86" then { return "little" }
    if arch == "x86_16" then { return "little" }
    if arch == "x86_64" then { return "little" }
    if arch == "xcore" then { return "little" }
    if arch == "xtensa" then { return "little" }
    if arch == "aarch64_be" then { return "big" }
    if arch == "arceb" then { return "big" }
    if arch == "armeb" then { return "big" }
    if arch == "bpfeb" then { return "big" }
    if arch == "hppa" then { return "big" }
    if arch == "hppa64" then { return "big" }
    if arch == "lanai" then { return "big" }
    if arch == "m68k" then { return "big" }
    if arch == "m88k" then { return "big" }
    if arch == "microblaze" then { return "big" }
    if arch == "mips" then { return "big" }
    if arch == "mips64" then { return "big" }
    if arch == "or1k" then { return "big" }
    if arch == "powerpc" then { return "big" }
    if arch == "powerpc64" then { return "big" }
    if arch == "riscv32be" then { return "big" }
    if arch == "riscv64be" then { return "big" }
    if arch == "s390x" then { return "big" }
    if arch == "sheb" then { return "big" }
    if arch == "sparc" then { return "big" }
    if arch == "sparc64" then { return "big" }
    if arch == "spork8" then { return "big" }
    if arch == "thumbeb" then { return "big" }
    if arch == "xtensaeb" then { return "big" }
    return "little"
}

function zigtarget_arch_plan9_ext(arch: string) -> string {
    if arch == "aarch64" then { return ".7" }
    if arch == "arm" then { return ".5" }
    if arch == "mips" then { return ".v" }
    if arch == "mipsel" then { return ".v" }
    if arch == "powerpc" then { return ".q" }
    if arch == "powerpcle" then { return ".q" }
    if arch == "sparc" then { return ".k" }
    if arch == "x86" then { return ".8" }
    if arch == "x86_64" then { return ".6" }
    return ".X"
}

function zigtarget_arch_from_calling_convention(tag: string) -> [string] {
    if strings.starts_with(tag, "x86_64_") then { return ["x86_64"] }
    if strings.starts_with(tag, "x86_") then { return ["x86"] }
    if strings.starts_with(tag, "aarch64_") then { return ["aarch64", "aarch64_be"] }
    if strings.starts_with(tag, "arm_") then { return ["arm", "armeb", "thumb", "thumbeb"] }
    if strings.starts_with(tag, "riscv") then { return ["riscv32", "riscv32be", "riscv64", "riscv64be"] }
    if strings.starts_with(tag, "mips") then { return ["mips", "mipsel", "mips64", "mips64el"] }
    if strings.starts_with(tag, "sparc") then { return ["sparc", "sparc64"] }
    if strings.starts_with(tag, "wasm") then { return ["wasm32", "wasm64"] }
    if strings.starts_with(tag, "powerpc") then { return ["powerpc", "powerpcle", "powerpc64", "powerpc64le"] }
    return []
}

function zigtarget_features_Query() -> [string] {
    let items: [string] = []
    return items
}

function zigtarget_cpu_models_Query() -> [string] {
    let items: [string] = []
    return items
}

function zigtarget_features_aarch64() -> [string] {
    let items: [string] = ["a320", "addr_lsl_slow_14", "aes", "aggressive_fma", "aggressive_interleaving", "alternate_sextload_cvt_f32_pattern", "altnzcv", "alu_lsl_fast", "am", "amvs", "arith_bcc_fusion", "arith_cbz_fusion", "ascend_store_address", "avoid_ldapur", "balance_fp_ops", "bf16", "brbe", "bti", "btie", "call_saved_x10", "call_saved_x11", "call_saved_x12", "call_saved_x13", "call_saved_x14", "call_saved_x15", "call_saved_x18", "call_saved_x8", "call_saved_x9", "ccdp", "ccidx", "ccpp", "chk", "clrbhb", "cmh", "cmp_bcc_fusion", "cmpbr", "complxnum", "contextidr_el2", "cpa", "crc", "crypto", "cssc", "d128", "disable_fast_inc_vl", "disable_latency_sched_heuristic", "disable_ldp", "disable_maximize_scalable_bandwidth", "disable_stp", "disable_unpredicated_ld_st_lower", "dit", "dotprod", "ecv", "el2vmsa", "el3", "enable_select_opt", "ete", "execute_only", "exynos_cheap_as_move", "f16f32dot", "f16f32mm", "f16mm", "f32mm", "f64mm", "f8f16mm", "f8f32mm", "faminmax", "fgt", "fix_cortex_a53_835769", "flagm", "fmv", "force_32bit_jump_tables", "fp16fml", "fp8", "fp8dot2", "fp8dot4", "fp8fma", "fp_armv8", "fpac", "fprcvt", "fptoint", "fujitsu_monaka", "fullfp16", "fuse_address", "fuse_addsub_2reg_const1", "fuse_adrp_add", "fuse_aes", "fuse_arith_logic", "fuse_crypto_eor", "fuse_csel", "fuse_cset", "fuse_literals", "gcie", "gcs", "harden_sls_blr", "harden_sls_nocomdat", "harden_sls_retbr", "hbc", "hcx", "i8mm", "ite", "jsconv", "ldp_aligned_only", "lor", "ls64", "lscp", "lse", "lse128", "lse2", "lsfe", "lsui", "lut", "max_interleave_factor_4", "mec", "mops", "mops_go", "mpam", "mpamv2", "mte", "mtetc", "neon", "nmi", "no_bti_at_return_twice", "no_neg_immediates", "no_sve_fp_ld1r", "no_zcz_fpr64", "nv", "occmo", "olympus", "outline_atomics", "pan", "pan_rwv", "pauth", "pauth_lr", "pcdphint", "perfmon", "poe2", "pops", "predictable_select_expensive", "predres", "prfm_slc_target", "rand", "ras", "rasv2", "rcpc", "rcpc3", "rcpc_immo", "rdm", "reserve_lr_for_ra", "reserve_x1", "reserve_x10", "reserve_x11", "reserve_x12", "reserve_x13", "reserve_x14", "reserve_x15", "reserve_x18", "reserve_x2", "reserve_x20", "reserve_x21", "reserve_x22", "reserve_x23", "reserve_x24", "reserve_x25", "reserve_x26", "reserve_x27", "reserve_x28", "reserve_x3", "reserve_x4", "reserve_x5", "reserve_x6", "reserve_x7", "reserve_x9", "rme", "sb", "sel2", "sha2", "sha3", "slow_misaligned_128store", "slow_paired_128", "slow_strqro_store", "sm4", "sme", "sme2", "sme2p1", "sme2p2", "sme2p3", "sme_b16b16", "sme_f16f16", "sme_f64f64", "sme_f8f16", "sme_f8f32", "sme_fa64", "sme_i16i64", "sme_lutv2", "sme_mop4", "sme_tmop", "spe", "spe_eef", "specres2", "specrestrict", "ssbs", "ssve_aes", "ssve_bitperm", "ssve_fexpa", "ssve_fp8dot2", "ssve_fp8dot4", "ssve_fp8fma", "store_pair_suppress", "stp_aligned_only", "strict_align", "sve", "sve2", "sve2_aes", "sve2_bitperm", "sve2_sha3", "sve2_sm4", "sve2p1", "sve2p2", "sve2p3", "sve_aes", "sve_aes2", "sve_b16b16", "sve_b16mm", "sve_bfscale", "sve_bitperm", "sve_f16f32mm", "sve_sha3", "sve_sm4", "tagged_globals", "tev", "the", "tlb_rmi", "tlbid", "tlbiw", "tpidr_el1", "tpidr_el2", "tpidr_el3", "tpidrro_el0", "tracev8_4", "trbe", "uaops", "use_experimental_zeroing_pseudos", "use_fixed_over_scalable_if_equal_cost", "use_postra_scheduler", "use_reciprocal_square_root", "use_wzr_to_vec_move", "v8_1a", "v8_2a", "v8_3a", "v8_4a", "v8_5a", "v8_6a", "v8_7a", "v8_8a", "v8_9a", "v8a", "v8r", "v9_1a", "v9_2a", "v9_3a", "v9_4a", "v9_5a", "v9_6a", "v9_7a", "v9a", "vh", "wfxt", "xs", "zcm_fpr128", "zcm_fpr32", "zcm_fpr64", "zcm_gpr32", "zcm_gpr64", "zcz_fp_workaround", "zcz_fpr128", "zcz_gpr32", "zcz_gpr64"]
    return items
}

function zigtarget_cpu_models_aarch64() -> [string] {
    let items: [string] = ["a64fx", "ampere1", "ampere1a", "ampere1b", "ampere1c", "apple_a10", "apple_a11", "apple_a12", "apple_a13", "apple_a14", "apple_a15", "apple_a16", "apple_a17", "apple_a18", "apple_a19", "apple_a7", "apple_a8", "apple_a9", "apple_m1", "apple_m2", "apple_m3", "apple_m4", "apple_m5", "apple_s10", "apple_s4", "apple_s5", "apple_s6", "apple_s7", "apple_s8", "apple_s9", "c1_nano", "c1_premium", "c1_pro", "c1_ultra", "carmel", "cobalt_100", "cortex_a320", "cortex_a34", "cortex_a35", "cortex_a510", "cortex_a520", "cortex_a520ae", "cortex_a53", "cortex_a55", "cortex_a57", "cortex_a65", "cortex_a65ae", "cortex_a710", "cortex_a715", "cortex_a72", "cortex_a720", "cortex_a720ae", "cortex_a725", "cortex_a73", "cortex_a75", "cortex_a76", "cortex_a76ae", "cortex_a77", "cortex_a78", "cortex_a78ae", "cortex_a78c", "cortex_r82", "cortex_r82ae", "cortex_x1", "cortex_x1c", "cortex_x2", "cortex_x3", "cortex_x4", "cortex_x925", "cyclone", "emag", "exynos_m1", "exynos_m2", "exynos_m3", "exynos_m4", "exynos_m5", "falkor", "fujitsu_monaka", "gb10", "generic", "grace", "kryo", "neoverse_512tvb", "neoverse_e1", "neoverse_n1", "neoverse_n2", "neoverse_n3", "neoverse_v1", "neoverse_v2", "neoverse_v3", "neoverse_v3ae", "olympus", "oryon_1", "saphira", "thunderx", "thunderx2t99", "thunderx3t110", "thunderxt81", "thunderxt83", "thunderxt88", "tsv110", "xgene1"]
    return items
}

function zigtarget_features_alpha() -> [string] {
    let items: [string] = ["bwx", "cix", "fix", "max"]
    return items
}

function zigtarget_cpu_models_alpha() -> [string] {
    let items: [string] = ["ev4", "ev45", "ev5", "ev56", "ev6", "ev67", "pca56"]
    return items
}

function zigtarget_features_amdgcn() -> [string] {
    let items: [string] = ["1024_addressable_vgprs", "16_bit_insts", "45_bit_num_records_buffer_resource", "64_bit_literals", "a16", "add_min_max_insts", "add_no_carry_insts", "add_sub_u64_insts", "addressablelocalmemorysize163840", "addressablelocalmemorysize32768", "addressablelocalmemorysize327680", "addressablelocalmemorysize65536", "agent_scope_fine_grained_remote_memory_atomics", "allocate1_5xvgprs", "aperture_regs", "architected_flat_scratch", "architected_sgprs", "ashr_pk_insts", "assembler_permissive_wavesize", "atomic_buffer_global_pk_add_f16_insts", "atomic_buffer_global_pk_add_f16_no_rtn_insts", "atomic_buffer_pk_add_bf16_inst", "atomic_csub_no_rtn_insts", "atomic_ds_pk_add_16_insts", "atomic_fadd_no_rtn_insts", "atomic_fadd_rtn_insts", "atomic_flat_pk_add_16_insts", "atomic_fmin_fmax_flat_f32", "atomic_fmin_fmax_flat_f64", "atomic_fmin_fmax_global_f32", "atomic_fmin_fmax_global_f64", "atomic_global_pk_add_bf16_inst", "auto_waitcnt_before_barrier", "back_off_barrier", "bf16_cvt_insts", "bf16_pk_insts", "bf16_trans_insts", "bf8_cvt_scale_insts", "bitop3_insts", "block_vgpr_csr", "bvh_dual_bvh_8_insts", "ci_insts", "clusters", "cube_insts", "cumode", "cvt_fp8_vop1_bug", "cvt_norm_insts", "cvt_pk_f16_f32_inst", "cvt_pknorm_vop2_insts", "cvt_pknorm_vop3_insts", "d16_write_vgpr32", "default_component_broadcast", "default_component_zero", "dl_insts", "dot10_insts", "dot11_insts", "dot12_insts", "dot13_insts", "dot1_insts", "dot2_insts", "dot3_insts", "dot4_insts", "dot5_insts", "dot6_insts", "dot7_insts", "dot8_insts", "dot9_insts", "dpp", "dpp8", "dpp_64bit", "dpp_src1_sgpr", "ds128", "ds_src2_insts", "emulated_system_scope_atomics", "extended_image_insts", "f16bf16_to_fp6bf6_cvt_scale_insts", "f32_to_f16bf16_cvt_sr_insts", "fast_denormal_f32", "fast_fmaf", "flat_address_space", "flat_atomic_fadd_f32_inst", "flat_buffer_global_fadd_f64_inst", "flat_for_global", "flat_global_insts", "flat_gvs_mode", "flat_inst_offsets", "flat_scratch", "flat_scratch_insts", "flat_segment_offset_bug", "fma_mix_bf16_insts", "fma_mix_insts", "fmacf64_inst", "fmaf", "fp4_cvt_scale_insts", "fp64", "fp6bf6_cvt_scale_insts", "fp8_conversion_insts", "fp8_cvt_scale_insts", "fp8_insts", "fp8e5m3_insts", "full_rate_64_ops", "g16", "gcn3_encoding", "gds", "get_wave_id_inst", "gfx10", "gfx10_3_insts", "gfx10_a_encoding", "gfx10_b_encoding", "gfx10_insts", "gfx11", "gfx11_insts", "gfx12", "gfx1250_insts", "gfx12_insts", "gfx7_gfx8_gfx9_insts", "gfx8_insts", "gfx9", "gfx90a_insts", "gfx940_insts", "gfx950_insts", "gfx9_insts", "globally_addressable_scratch", "gws", "half_rate_64_ops", "ieee_minimum_maximum_insts", "image_gather4_d16_bug", "image_insts", "image_store_d16_bug", "inst_fwd_prefetch_bug", "int_clamp_insts", "inv_2pi_inline_imm", "kernarg_preload", "lds_barrier_arrive_atomic", "lds_branch_vmem_war_hazard", "lds_misaligned_bug", "ldsbankcount16", "ldsbankcount32", "lerp_inst", "load_store_opt", "lshl_add_u64_inst", "mad_intra_fwd_bug", "mad_mac_f32_insts", "mad_mix_insts", "mad_u32_inst", "mai_insts", "max_hard_clause_length_32", "max_hard_clause_length_63", "max_private_element_size_16", "max_private_element_size_4", "max_private_element_size_8", "mcast_load_insts", "memory_atomic_fadd_f32_denormal_support", "mfma_inline_literal_bug", "mimg_r128", "min3_max3_pkf16", "minimum3_maximum3_f16", "minimum3_maximum3_f32", "minimum3_maximum3_pkf16", "movrel", "msaa_load_dst_sel_bug", "negative_scratch_offset_bug", "negative_unaligned_scratch_offset_bug", "no_data_dep_hazard", "no_sdst_cmpx", "nsa_clause_bug", "nsa_encoding", "nsa_to_vmem_bug", "offset_3f_bug", "packed_fp32_ops", "packed_tid", "partial_nsa_encoding", "permlane16_swap", "permlane32_swap", "pk_add_min_max_insts", "pk_fmac_f16_inst", "point_sample_accel", "precise_memory", "priv_enabled_trap2_nop_bug", "prng_inst", "promote_alloca", "prt_strict_null", "pseudo_scalar_trans", "qsad_insts", "r128_a16", "real_true16", "relaxed_buffer_oob_mode", "required_export_priority", "requires_cov6", "restricted_soffset", "s_memrealtime", "s_memtime_inst", "s_wakeup_barrier_inst", "sad_insts", "safe_cu_prefetch", "safe_smem_prefetch", "salu_float", "scalar_atomics", "scalar_dwordx3_loads", "scalar_flat_scratch_insts", "scalar_stores", "sdwa", "sdwa_mav", "sdwa_omod", "sdwa_out_mods_vopc", "sdwa_scalar", "sdwa_sdst", "sea_islands", "setprio_inc_wg_inst", "setreg_vgpr_msb_fixup", "sgpr_init_bug", "shader_cycles_hi_lo_registers", "shader_cycles_register", "si_scheduler", "smem_to_vector_write_hazard", "southern_islands", "sramecc", "sramecc_support", "tanh_insts", "tensor_cvt_lut_insts", "tgsplit", "transpose_load_f4f6_insts", "trap_handler", "trig_reduced_range", "true16", "unaligned_access_mode", "unaligned_buffer_access", "unaligned_ds_access", "unaligned_scratch_access", "unpacked_d16_vmem", "unsafe_ds_offset_folding", "user_sgpr_init16_bug", "valu_trans_use_hazard", "vcmpx_exec_war_hazard", "vcmpx_permlane_hazard", "vgpr_align2", "vgpr_index_mode", "vmem_pref_insts", "vmem_to_lds_load_insts", "vmem_to_scalar_write_hazard", "vmem_write_vgpr_in_order", "volcanic_islands", "vop3_literal", "vop3p", "vopd", "vscnt", "wait_xcnt", "waits_before_system_scope_stores", "wavefrontsize16", "wavefrontsize32", "wavefrontsize64", "xf32_insts", "xnack", "xnack_support"]
    return items
}

function zigtarget_cpu_models_amdgcn() -> [string] {
    let items: [string] = ["bonaire", "carrizo", "fiji", "generic", "generic_hsa", "gfx1010", "gfx1011", "gfx1012", "gfx1013", "gfx1030", "gfx1031", "gfx1032", "gfx1033", "gfx1034", "gfx1035", "gfx1036", "gfx10_1_generic", "gfx10_3_generic", "gfx1100", "gfx1101", "gfx1102", "gfx1103", "gfx1150", "gfx1151", "gfx1152", "gfx1153", "gfx11_generic", "gfx1200", "gfx1201", "gfx1250", "gfx1251", "gfx12_generic", "gfx600", "gfx601", "gfx602", "gfx700", "gfx701", "gfx702", "gfx703", "gfx704", "gfx705", "gfx801", "gfx802", "gfx803", "gfx805", "gfx810", "gfx900", "gfx902", "gfx904", "gfx906", "gfx908", "gfx909", "gfx90a", "gfx90c", "gfx942", "gfx950", "gfx9_4_generic", "gfx9_generic", "hainan", "hawaii", "iceland", "kabini", "kaveri", "mullins", "oland", "pitcairn", "polaris10", "polaris11", "stoney", "tahiti", "tonga", "tongapro", "verde"]
    return items
}

function zigtarget_features_arc() -> [string] {
    let items: [string] = ["norm"]
    return items
}

function zigtarget_cpu_models_arc() -> [string] {
    let items: [string] = ["generic"]
    return items
}

function zigtarget_features_arm() -> [string] {
    let items: [string] = ["32bit", "8msecext", "aapcs_frame_chain", "aclass", "acquire_release", "aes", "atomics_32", "avoid_movs_shop", "avoid_muls", "avoid_partial_cpsr", "bf16", "big_endian_instructions", "branch_align_64", "cde", "cdecp0", "cdecp1", "cdecp2", "cdecp3", "cdecp4", "cdecp5", "cdecp6", "cdecp7", "cheap_predicable_cpsr", "clrbhb", "cortex_a510", "crc", "crypto", "d32", "db", "dfb", "disable_postra_scheduler", "dont_widen_vmovs", "dotprod", "dsp", "execute_only", "expand_fp_mlx", "fix_cmse_cve_2021_35465", "fix_cortex_a57_aes_1742098", "fp16", "fp16fml", "fp64", "fp_armv8", "fp_armv8d16", "fp_armv8d16sp", "fp_armv8sp", "fpao", "fpregs", "fpregs16", "fpregs64", "fullfp16", "fuse_aes", "fuse_literals", "harden_sls_blr", "harden_sls_nocomdat", "harden_sls_retbr", "has_v4t", "has_v5t", "has_v5te", "has_v6", "has_v6k", "has_v6m", "has_v6t2", "has_v7", "has_v7clrex", "has_v8", "has_v8_1a", "has_v8_1m_main", "has_v8_2a", "has_v8_3a", "has_v8_4a", "has_v8_5a", "has_v8_6a", "has_v8_7a", "has_v8_8a", "has_v8_9a", "has_v8m", "has_v8m_main", "has_v9_1a", "has_v9_2a", "has_v9_3a", "has_v9_4a", "has_v9_5a", "has_v9_6a", "has_v9_7a", "has_v9a", "hwdiv", "hwdiv_arm", "i8mm", "iwmmxt", "iwmmxt2", "lob", "long_calls", "loop_align", "m55", "m85", "mclass", "mp", "muxed_units", "mve", "mve1beat", "mve2beat", "mve4beat", "mve_fp", "neon", "neon_fpmovs", "neonfp", "no_branch_predictor", "no_bti_at_return_twice", "no_movt", "no_neg_immediates", "noarm", "nonpipelined_vfp", "pacbti", "perfmon", "prefer_ishst", "prefer_vmovsr", "prof_unpr", "ras", "rclass", "read_tp_tpidrprw", "read_tp_tpidruro", "read_tp_tpidrurw", "reserve_r9", "ret_addr_stack", "sb", "sha2", "slow_fp_brcc", "slow_load_D_subreg", "slow_odd_reg", "slow_vdup32", "slow_vgetlni32", "slowfpvfmx", "slowfpvmlx", "soft_float", "splat_vfp_neon", "strict_align", "thumb2", "thumb_mode", "trustzone", "use_mipipeliner", "use_misched", "v2", "v2a", "v3", "v3m", "v4", "v4t", "v5t", "v5te", "v5tej", "v6", "v6j", "v6k", "v6kz", "v6m", "v6sm", "v6t2", "v7a", "v7em", "v7m", "v7r", "v7ve", "v8_1a", "v8_1m_main", "v8_2a", "v8_3a", "v8_4a", "v8_5a", "v8_6a", "v8_7a", "v8_8a", "v8_9a", "v8a", "v8m", "v8m_main", "v8r", "v9_1a", "v9_2a", "v9_3a", "v9_4a", "v9_5a", "v9_6a", "v9_7a", "v9a", "vfp2", "vfp2sp", "vfp3", "vfp3d16", "vfp3d16sp", "vfp3sp", "vfp4", "vfp4d16", "vfp4d16sp", "vfp4sp", "virtualization", "vldn_align", "vmlx_forwarding", "vmlx_hazards", "wide_stride_vfp", "xscale", "zcz"]
    return items
}

function zigtarget_cpu_models_arm() -> [string] {
    let items: [string] = ["arm1020e", "arm1020t", "arm1022e", "arm10e", "arm10tdmi", "arm1136j_s", "arm1136jf_s", "arm1156t2_s", "arm1156t2f_s", "arm1176jz_s", "arm1176jzf_s", "arm710t", "arm720t", "arm7tdmi", "arm7tdmi_s", "arm8", "arm810", "arm9", "arm920", "arm920t", "arm922t", "arm926ej_s", "arm940t", "arm946e_s", "arm966e_s", "arm968e_s", "arm9e", "arm9tdmi", "baseline", "cortex_a12", "cortex_a15", "cortex_a17", "cortex_a32", "cortex_a35", "cortex_a5", "cortex_a510", "cortex_a53", "cortex_a55", "cortex_a57", "cortex_a7", "cortex_a710", "cortex_a72", "cortex_a73", "cortex_a75", "cortex_a76", "cortex_a76ae", "cortex_a77", "cortex_a78", "cortex_a78ae", "cortex_a78c", "cortex_a8", "cortex_a9", "cortex_m0", "cortex_m0plus", "cortex_m1", "cortex_m23", "cortex_m3", "cortex_m33", "cortex_m35p", "cortex_m4", "cortex_m52", "cortex_m55", "cortex_m7", "cortex_m85", "cortex_r4", "cortex_r4f", "cortex_r5", "cortex_r52", "cortex_r52plus", "cortex_r7", "cortex_r8", "cortex_x1", "cortex_x1c", "cyclone", "ep9312", "exynos_m1", "exynos_m2", "exynos_m3", "exynos_m4", "exynos_m5", "generic", "iwmmxt", "krait", "kryo", "mpcore", "mpcorenovfp", "neoverse_n1", "neoverse_n2", "neoverse_v1", "sc000", "sc300", "star_mc1", "star_mc3", "strongarm", "strongarm110", "strongarm1100", "strongarm1110", "swift", "xscale"]
    return items
}

function zigtarget_features_avr() -> [string] {
    let items: [string] = ["addsubiw", "avr0", "avr1", "avr2", "avr25", "avr3", "avr31", "avr35", "avr4", "avr5", "avr51", "avr6", "avrtiny", "break", "des", "eijmpcall", "elpm", "elpmx", "ijmpcall", "jmpcall", "lowbytefirst", "lpm", "lpmx", "memmappedregs", "movw", "mul", "rmw", "smallstack", "special", "spm", "spmx", "sram", "tinyencoding", "wrappingrjmp", "xmega", "xmega2", "xmega3", "xmega4", "xmegau"]
    return items
}

function zigtarget_cpu_models_avr() -> [string] {
    let items: [string] = ["at43usb320", "at43usb355", "at76c711", "at86rf401", "at90c8534", "at90can128", "at90can32", "at90can64", "at90pwm1", "at90pwm161", "at90pwm2", "at90pwm216", "at90pwm2b", "at90pwm3", "at90pwm316", "at90pwm3b", "at90pwm81", "at90s1200", "at90s2313", "at90s2323", "at90s2333", "at90s2343", "at90s4414", "at90s4433", "at90s4434", "at90s8515", "at90s8535", "at90scr100", "at90usb1286", "at90usb1287", "at90usb162", "at90usb646", "at90usb647", "at90usb82", "at94k", "ata5272", "ata5505", "ata5702m322", "ata5782", "ata5790", "ata5790n", "ata5791", "ata5795", "ata5831", "ata6285", "ata6286", "ata6289", "ata6612c", "ata6613c", "ata6614q", "ata6616c", "ata6617c", "ata664251", "ata8210", "ata8510", "atmega103", "atmega128", "atmega1280", "atmega1281", "atmega1284", "atmega1284p", "atmega1284rfr2", "atmega128a", "atmega128rfa1", "atmega128rfr2", "atmega16", "atmega1608", "atmega1609", "atmega161", "atmega162", "atmega163", "atmega164a", "atmega164p", "atmega164pa", "atmega165", "atmega165a", "atmega165p", "atmega165pa", "atmega168", "atmega168a", "atmega168p", "atmega168pa", "atmega168pb", "atmega169", "atmega169a", "atmega169p", "atmega169pa", "atmega16a", "atmega16hva", "atmega16hva2", "atmega16hvb", "atmega16hvbrevb", "atmega16m1", "atmega16u2", "atmega16u4", "atmega2560", "atmega2561", "atmega2564rfr2", "atmega256rfr2", "atmega32", "atmega3208", "atmega3209", "atmega323", "atmega324a", "atmega324p", "atmega324pa", "atmega324pb", "atmega325", "atmega3250", "atmega3250a", "atmega3250p", "atmega3250pa", "atmega325a", "atmega325p", "atmega325pa", "atmega328", "atmega328p", "atmega328pb", "atmega329", "atmega3290", "atmega3290a", "atmega3290p", "atmega3290pa", "atmega329a", "atmega329p", "atmega329pa", "atmega32a", "atmega32c1", "atmega32hvb", "atmega32hvbrevb", "atmega32m1", "atmega32u2", "atmega32u4", "atmega32u6", "atmega406", "atmega48", "atmega4808", "atmega4809", "atmega48a", "atmega48p", "atmega48pa", "atmega48pb", "atmega64", "atmega640", "atmega644", "atmega644a", "atmega644p", "atmega644pa", "atmega644rfr2", "atmega645", "atmega6450", "atmega6450a", "atmega6450p", "atmega645a", "atmega645p", "atmega649", "atmega6490", "atmega6490a", "atmega6490p", "atmega649a", "atmega649p", "atmega64a", "atmega64c1", "atmega64hve", "atmega64hve2", "atmega64m1", "atmega64rfr2", "atmega8", "atmega808", "atmega809", "atmega8515", "atmega8535", "atmega88", "atmega88a", "atmega88p", "atmega88pa", "atmega88pb", "atmega8a", "atmega8hva", "atmega8u2", "attiny10", "attiny102", "attiny104", "attiny11", "attiny12", "attiny13", "attiny13a", "attiny15", "attiny1604", "attiny1606", "attiny1607", "attiny1614", "attiny1616", "attiny1617", "attiny1624", "attiny1626", "attiny1627", "attiny1634", "attiny167", "attiny20", "attiny202", "attiny204", "attiny212", "attiny214", "attiny22", "attiny2313", "attiny2313a", "attiny24", "attiny24a", "attiny25", "attiny26", "attiny261", "attiny261a", "attiny28", "attiny3216", "attiny3217", "attiny3224", "attiny3226", "attiny3227", "attiny4", "attiny40", "attiny402", "attiny404", "attiny406", "attiny412", "attiny414", "attiny416", "attiny417", "attiny4313", "attiny43u", "attiny44", "attiny441", "attiny44a", "attiny45", "attiny461", "attiny461a", "attiny48", "attiny5", "attiny804", "attiny806", "attiny807", "attiny814", "attiny816", "attiny817", "attiny828", "attiny84", "attiny841", "attiny84a", "attiny85", "attiny861", "attiny861a", "attiny87", "attiny88", "attiny9", "atxmega128a1", "atxmega128a1u", "atxmega128a3", "atxmega128a3u", "atxmega128a4u", "atxmega128b1", "atxmega128b3", "atxmega128c3", "atxmega128d3", "atxmega128d4", "atxmega16a4", "atxmega16a4u", "atxmega16c4", "atxmega16d4", "atxmega16e5", "atxmega192a3", "atxmega192a3u", "atxmega192c3", "atxmega192d3", "atxmega256a3", "atxmega256a3b", "atxmega256a3bu", "atxmega256a3u", "atxmega256c3", "atxmega256d3", "atxmega32a4", "atxmega32a4u", "atxmega32c3", "atxmega32c4", "atxmega32d3", "atxmega32d4", "atxmega32e5", "atxmega384c3", "atxmega384d3", "atxmega64a1", "atxmega64a1u", "atxmega64a3", "atxmega64a3u", "atxmega64a4u", "atxmega64b1", "atxmega64b3", "atxmega64c3", "atxmega64d3", "atxmega64d4", "atxmega8e5", "avr1", "avr128da28", "avr128da32", "avr128da48", "avr128da64", "avr128db28", "avr128db32", "avr128db48", "avr128db64", "avr16dd20", "avr16dd28", "avr16dd32", "avr16du14", "avr16du20", "avr16du28", "avr16du32", "avr16ea28", "avr16ea32", "avr16ea48", "avr16eb14", "avr16eb20", "avr16eb28", "avr16eb32", "avr2", "avr25", "avr3", "avr31", "avr32da28", "avr32da32", "avr32da48", "avr32db28", "avr32db32", "avr32db48", "avr32dd14", "avr32dd20", "avr32dd28", "avr32dd32", "avr32du14", "avr32du20", "avr32du28", "avr32du32", "avr32ea28", "avr32ea32", "avr32ea48", "avr32sd20", "avr32sd28", "avr32sd32", "avr35", "avr4", "avr5", "avr51", "avr6", "avr64da28", "avr64da32", "avr64da48", "avr64da64", "avr64db28", "avr64db32", "avr64db48", "avr64db64", "avr64dd14", "avr64dd20", "avr64dd28", "avr64dd32", "avr64du28", "avr64du32", "avr64ea28", "avr64ea32", "avr64ea48", "avr64sd28", "avr64sd32", "avr64sd48", "avrtiny", "avrxmega1", "avrxmega2", "avrxmega3", "avrxmega4", "avrxmega5", "avrxmega6", "avrxmega7", "m3000"]
    return items
}

function zigtarget_features_bpf() -> [string] {
    let items: [string] = ["allows_misaligned_mem_access", "alu32", "dummy", "dwarfris"]
    return items
}

function zigtarget_cpu_models_bpf() -> [string] {
    let items: [string] = ["generic", "probe", "v1", "v2", "v3", "v4"]
    return items
}

function zigtarget_features_csky() -> [string] {
    let items: [string] = ["10e60", "2e3", "3e3r1", "3e3r2", "3e3r3", "3e7", "7e10", "btst16", "cache", "ccrt", "ck801", "ck802", "ck803", "ck803s", "ck804", "ck805", "ck807", "ck810", "ck810v", "ck860", "ck860v", "constpool", "doloop", "dsp1e2", "dsp_silan", "dspe60", "dspv2", "e1", "e2", "edsp", "elrw", "fdivdu", "float1e2", "float1e3", "float3e4", "float7e60", "floate1", "fpuv2_df", "fpuv2_sf", "fpuv3_df", "fpuv3_hf", "fpuv3_hi", "fpuv3_sf", "hard_float", "hard_float_abi", "hard_tp", "high_registers", "hwdiv", "istack", "java", "mp", "mp1e2", "multiple_stld", "nvic", "pushpop", "smart", "soft_tp", "stack_size", "trust", "vdsp2e3", "vdsp2e60f", "vdspv1", "vdspv2"]
    return items
}

function zigtarget_cpu_models_csky() -> [string] {
    let items: [string] = ["c807", "c807f", "c810", "c810t", "c810tv", "c810v", "c860", "c860v", "ck801", "ck801t", "ck802", "ck802j", "ck802t", "ck803", "ck803e", "ck803ef", "ck803efh", "ck803efhr1", "ck803efhr2", "ck803efhr3", "ck803efht", "ck803efhtr1", "ck803efhtr2", "ck803efhtr3", "ck803efr1", "ck803efr2", "ck803efr3", "ck803eft", "ck803eftr1", "ck803eftr2", "ck803eftr3", "ck803eh", "ck803ehr1", "ck803ehr2", "ck803ehr3", "ck803eht", "ck803ehtr1", "ck803ehtr2", "ck803ehtr3", "ck803er1", "ck803er2", "ck803er3", "ck803et", "ck803etr1", "ck803etr2", "ck803etr3", "ck803f", "ck803fh", "ck803fhr1", "ck803fhr2", "ck803fhr3", "ck803fr1", "ck803fr2", "ck803fr3", "ck803ft", "ck803ftr1", "ck803ftr2", "ck803ftr3", "ck803h", "ck803hr1", "ck803hr2", "ck803hr3", "ck803ht", "ck803htr1", "ck803htr2", "ck803htr3", "ck803r1", "ck803r2", "ck803r3", "ck803s", "ck803se", "ck803sef", "ck803sefn", "ck803sefnt", "ck803seft", "ck803sen", "ck803sf", "ck803sfn", "ck803sn", "ck803snt", "ck803st", "ck803t", "ck803tr1", "ck803tr2", "ck803tr3", "ck804", "ck804e", "ck804ef", "ck804efh", "ck804efht", "ck804eft", "ck804eh", "ck804eht", "ck804et", "ck804f", "ck804fh", "ck804ft", "ck804h", "ck804ht", "ck804t", "ck805", "ck805e", "ck805ef", "ck805eft", "ck805et", "ck805f", "ck805ft", "ck805t", "ck807", "ck807e", "ck807ef", "ck807f", "ck810", "ck810e", "ck810ef", "ck810eft", "ck810eftv", "ck810efv", "ck810et", "ck810etv", "ck810ev", "ck810f", "ck810ft", "ck810ftv", "ck810fv", "ck810t", "ck810tv", "ck810v", "ck860", "ck860f", "ck860fv", "ck860v", "e801", "e802", "e802t", "e803", "e803t", "e804d", "e804df", "e804dft", "e804dt", "e804f", "e804ft", "generic", "i805", "i805f", "r807", "r807f", "s802", "s802t", "s803", "s803t"]
    return items
}

function zigtarget_features_generic() -> [string] {
    let items: [string] = []
    return items
}

function zigtarget_cpu_models_generic() -> [string] {
    let items: [string] = ["generic"]
    return items
}

function zigtarget_features_hexagon() -> [string] {
    let items: [string] = ["audio", "cabac", "compound", "duplex", "hvx", "hvx_ieee_fp", "hvx_length128b", "hvx_length64b", "hvx_qfloat", "hvxv60", "hvxv62", "hvxv65", "hvxv66", "hvxv67", "hvxv68", "hvxv69", "hvxv71", "hvxv73", "hvxv75", "hvxv79", "hvxv81", "long_calls", "mem_noshuf", "memops", "noreturn_stack_elim", "nvj", "nvs", "packets", "prev65", "reserved_r19", "small_data", "tinycore", "v5", "v55", "v60", "v62", "v65", "v66", "v67", "v68", "v69", "v71", "v73", "v75", "v79", "v81", "zreg"]
    return items
}

function zigtarget_cpu_models_hexagon() -> [string] {
    let items: [string] = ["generic", "hexagonv5", "hexagonv55", "hexagonv60", "hexagonv62", "hexagonv65", "hexagonv66", "hexagonv67", "hexagonv67t", "hexagonv68", "hexagonv69", "hexagonv71", "hexagonv71t", "hexagonv73", "hexagonv75", "hexagonv79", "hexagonv81"]
    return items
}

function zigtarget_features_hppa() -> [string] {
    let items: [string] = ["64bit", "max_1", "max_2", "v1_1", "v2_0"]
    return items
}

function zigtarget_cpu_models_hppa() -> [string] {
    let items: [string] = ["ns_1", "ns_2", "pa_7000", "pa_7100", "pa_7100lc", "pa_7150", "pa_7200", "pa_7300lc", "pa_8000", "pa_8200", "pa_8500", "pa_8600", "pa_8700", "pa_8800", "pa_8900", "pcx", "ts_1"]
    return items
}

function zigtarget_features_kvx() -> [string] {
    let items: [string] = ["v3_1", "v3_2", "v4_1"]
    return items
}

function zigtarget_cpu_models_kvx() -> [string] {
    let items: [string] = ["coolidge_v1", "coolidge_v2"]
    return items
}

function zigtarget_features_lanai() -> [string] {
    let items: [string] = []
    return items
}

function zigtarget_cpu_models_lanai() -> [string] {
    let items: [string] = ["generic", "v11"]
    return items
}

function zigtarget_features_loongarch() -> [string] {
    let items: [string] = ["32bit", "32s", "64bit", "d", "div32", "f", "frecipe", "la_global_with_abs", "la_global_with_pcrel", "la_local_with_abs", "lam_bh", "lamcas", "lasx", "lbt", "ld_seq_sa", "lsx", "lvz", "prefer_w_inst", "relax", "scq", "ual"]
    return items
}

function zigtarget_cpu_models_loongarch() -> [string] {
    let items: [string] = ["generic_la32", "generic_la64", "la32rv1_0", "la32v1_0", "la464", "la64v1_0", "la64v1_1", "la664"]
    return items
}

function zigtarget_features_m68k() -> [string] {
    let items: [string] = ["isa_68000", "isa_68010", "isa_68020", "isa_68030", "isa_68040", "isa_68060", "isa_68881", "isa_68882", "reserve_a0", "reserve_a1", "reserve_a2", "reserve_a3", "reserve_a4", "reserve_a5", "reserve_a6", "reserve_d0", "reserve_d1", "reserve_d2", "reserve_d3", "reserve_d4", "reserve_d5", "reserve_d6", "reserve_d7"]
    return items
}

function zigtarget_cpu_models_m68k() -> [string] {
    let items: [string] = ["M68000", "M68010", "M68020", "M68030", "M68040", "M68060", "generic"]
    return items
}

function zigtarget_features_mips() -> [string] {
    let items: [string] = ["abs2008", "cnmips", "cnmipsp", "crc", "dsp", "dspr2", "dspr3", "eva", "fp64", "fpxx", "ginv", "gp64", "i6400", "i6500", "long_calls", "micromips", "mips1", "mips16", "mips2", "mips3", "mips32", "mips32r2", "mips32r3", "mips32r5", "mips32r6", "mips3_32", "mips3_32r2", "mips3d", "mips4", "mips4_32", "mips4_32r2", "mips5", "mips5_32r2", "mips64", "mips64r2", "mips64r3", "mips64r5", "mips64r6", "msa", "mt", "nan2008", "noabicalls", "nomadd4", "nooddspreg", "notraps", "p5600", "ptr64", "single_float", "soft_float", "strict_align", "sym32", "use_compact_branches", "use_indirect_jump_hazard", "use_tcc_in_div", "vfpu", "virt", "xgot"]
    return items
}

function zigtarget_cpu_models_mips() -> [string] {
    let items: [string] = ["allegrex", "generic", "i6400", "i6500", "mips1", "mips2", "mips3", "mips32", "mips32r2", "mips32r3", "mips32r5", "mips32r6", "mips4", "mips5", "mips64", "mips64r2", "mips64r3", "mips64r5", "mips64r6", "octeon", "octeon_plus", "p5600", "r3000a"]
    return items
}

function zigtarget_features_msp430() -> [string] {
    let items: [string] = ["ext", "hwmult16", "hwmult32", "hwmultf5"]
    return items
}

function zigtarget_cpu_models_msp430() -> [string] {
    let items: [string] = ["generic", "msp430", "msp430x"]
    return items
}

function zigtarget_features_nvptx() -> [string] {
    let items: [string] = ["ptx32", "ptx40", "ptx41", "ptx42", "ptx43", "ptx50", "ptx60", "ptx61", "ptx62", "ptx63", "ptx64", "ptx65", "ptx70", "ptx71", "ptx72", "ptx73", "ptx74", "ptx75", "ptx76", "ptx77", "ptx78", "ptx80", "ptx81", "ptx82", "ptx83", "ptx84", "ptx85", "ptx86", "ptx87", "ptx88", "ptx90", "sm_100", "sm_100a", "sm_100f", "sm_101", "sm_101a", "sm_101f", "sm_103", "sm_103a", "sm_103f", "sm_110", "sm_110a", "sm_110f", "sm_120", "sm_120a", "sm_120f", "sm_121", "sm_121a", "sm_121f", "sm_20", "sm_21", "sm_30", "sm_32", "sm_35", "sm_37", "sm_50", "sm_52", "sm_53", "sm_60", "sm_61", "sm_62", "sm_70", "sm_72", "sm_75", "sm_80", "sm_86", "sm_87", "sm_88", "sm_89", "sm_90", "sm_90a"]
    return items
}

function zigtarget_cpu_models_nvptx() -> [string] {
    let items: [string] = ["sm_100", "sm_100a", "sm_100f", "sm_101", "sm_101a", "sm_101f", "sm_103", "sm_103a", "sm_103f", "sm_110", "sm_110a", "sm_110f", "sm_120", "sm_120a", "sm_120f", "sm_121", "sm_121a", "sm_121f", "sm_20", "sm_21", "sm_30", "sm_32", "sm_35", "sm_37", "sm_50", "sm_52", "sm_53", "sm_60", "sm_61", "sm_62", "sm_70", "sm_72", "sm_75", "sm_80", "sm_86", "sm_87", "sm_88", "sm_89", "sm_90", "sm_90a"]
    return items
}

function zigtarget_features_powerpc() -> [string] {
    let items: [string] = ["64bit", "64bit_support", "64bitregs", "allow_unaligned_fp_access", "altivec", "booke", "bpermd", "cmpb", "crbits", "crypto", "direct_move", "e500", "efpu2", "extdiv", "fast_MFLR", "fcpsgn", "float128", "fpcvt", "fprnd", "fpu", "fre", "fres", "frsqrte", "frsqrtes", "fsqrt", "fuse_add_logical", "fuse_addi_load", "fuse_addis_load", "fuse_arith_add", "fuse_back2back", "fuse_cmp", "fuse_logical", "fuse_logical_add", "fuse_sha3", "fuse_store", "fuse_wideimm", "fuse_zeromove", "fusion", "hard_float", "htm", "icbt", "invariant_function_descriptors", "isa_future_instructions", "isa_v206_instructions", "isa_v207_instructions", "isa_v30_instructions", "isa_v31_instructions", "isel", "ldbrx", "lfiwax", "longcall", "mfocrf", "mma", "msync", "paired_vector_memops", "partword_atomics", "pcrelative_memops", "popcntd", "power10_vector", "power8_altivec", "power8_vector", "power9_altivec", "power9_vector", "ppc4xx", "ppc6xx", "ppc_postra_sched", "ppc_prera_sched", "predictable_select_expensive", "prefix_instrs", "privileged", "quadword_atomics", "recipprec", "rop_protect", "secure_plt", "slow_popcntd", "spe", "stfiwx", "two_const_nr", "vectors_use_two_units", "vsx"]
    return items
}

function zigtarget_cpu_models_powerpc() -> [string] {
    let items: [string] = ["a2", "e500", "e500mc", "e5500", "future", "g3", "g4", "g4_plus", "g5", "generic", "ppc", "ppc64", "ppc64le", "pwr10", "pwr11", "pwr3", "pwr4", "pwr5", "pwr5x", "pwr6", "pwr6x", "pwr7", "pwr8", "pwr9"]
    return items
}

function zigtarget_features_propeller() -> [string] {
    let items: [string] = ["p2"]
    return items
}

function zigtarget_cpu_models_propeller() -> [string] {
    let items: [string] = ["p1", "p2"]
    return items
}

function zigtarget_features_riscv() -> [string] {
    let items: [string] = ["32bit", "64bit", "a", "add_load_fusion", "addi_load_fusion", "andes45", "auipc_addi_fusion", "auipc_load_fusion", "b", "bfext_fusion", "c", "conditional_cmv_fusion", "d", "disable_latency_sched_heuristic", "disable_misched_load_clustering", "disable_misched_store_clustering", "disable_postmisched_load_clustering", "disable_postmisched_store_clustering", "dlen_factor_2", "e", "enable_vsetvli_sched_heuristic", "exact_asm", "experimental", "experimental_p", "experimental_rvm23u32", "experimental_smpmpmt", "experimental_svukte", "experimental_xrivosvisni", "experimental_xrivosvizip", "experimental_xsfmclic", "experimental_xsfsclic", "experimental_zibi", "experimental_zicfilp", "experimental_zicfiss", "experimental_zvbc32e", "experimental_zvfbfa", "experimental_zvfofp8min", "experimental_zvkgs", "experimental_zvqdotq", "f", "forced_atomics", "h", "i", "ld_add_fusion", "log_vrgather", "lui_addi_fusion", "lui_load_fusion", "m", "mips_p8700", "no_default_unroll", "no_sink_splat_operands", "no_trailing_seq_cst_fence", "optimized_nf2_segment_load_store", "optimized_nf3_segment_load_store", "optimized_nf4_segment_load_store", "optimized_nf5_segment_load_store", "optimized_nf6_segment_load_store", "optimized_nf7_segment_load_store", "optimized_nf8_segment_load_store", "optimized_zero_stride_load", "permissive_zalrsc", "predictable_select_expensive", "prefer_vsetvli_over_read_vlenb", "prefer_w_inst", "q", "relax", "reserve_x1", "reserve_x10", "reserve_x11", "reserve_x12", "reserve_x13", "reserve_x14", "reserve_x15", "reserve_x16", "reserve_x17", "reserve_x18", "reserve_x19", "reserve_x2", "reserve_x20", "reserve_x21", "reserve_x22", "reserve_x23", "reserve_x24", "reserve_x25", "reserve_x26", "reserve_x27", "reserve_x28", "reserve_x29", "reserve_x3", "reserve_x30", "reserve_x31", "reserve_x4", "reserve_x5", "reserve_x6", "reserve_x7", "reserve_x8", "reserve_x9", "rva20s64", "rva20u64", "rva22s64", "rva22u64", "rva23s64", "rva23u64", "rvb23s64", "rvb23u64", "rvi20u32", "rvi20u64", "save_restore", "sdext", "sdtrig", "sha", "shcounterenw", "shgatpa", "shifted_zextw_fusion", "shlcofideleg", "short_forward_branch_ialu", "short_forward_branch_iload", "short_forward_branch_iminmax", "short_forward_branch_imul", "shtvala", "shvsatpa", "shvstvala", "shvstvecd", "shxadd_load_fusion", "single_element_vec_fp64", "smaia", "smcdeleg", "smcntrpmf", "smcsrind", "smctr", "smdbltrp", "smepmp", "smmpm", "smnpm", "smrnmi", "smstateen", "ssaia", "ssccfg", "ssccptr", "sscofpmf", "sscounterenw", "sscsrind", "ssctr", "ssdbltrp", "ssnpm", "sspm", "ssqosid", "ssstateen", "ssstrict", "sstc", "sstvala", "sstvecd", "ssu64xl", "supm", "svade", "svadu", "svbare", "svinval", "svnapot", "svpbmt", "svvptc", "tagged_globals", "unaligned_scalar_mem", "unaligned_vector_mem", "use_postra_scheduler", "v", "ventana_veyron", "vl_dependent_latency", "vxrm_pipeline_flush", "xandesbfhcvt", "xandesperf", "xandesvbfhcvt", "xandesvdot", "xandesvpackfph", "xandesvsinth", "xandesvsintload", "xcvalu", "xcvbi", "xcvbitmanip", "xcvelw", "xcvmac", "xcvmem", "xcvsimd", "xmipscbop", "xmipscmov", "xmipsexectl", "xmipslsp", "xqccmp", "xqci", "xqcia", "xqciac", "xqcibi", "xqcibm", "xqcicli", "xqcicm", "xqcics", "xqcicsr", "xqciint", "xqciio", "xqcilb", "xqcili", "xqcilia", "xqcilo", "xqcilsm", "xqcisim", "xqcisls", "xqcisync", "xsfcease", "xsfmm128t", "xsfmm16t", "xsfmm32a16f", "xsfmm32a32f", "xsfmm32a8f", "xsfmm32a8i", "xsfmm32t", "xsfmm64a64f", "xsfmm64t", "xsfmmbase", "xsfvcp", "xsfvfbfexp16e", "xsfvfexp16e", "xsfvfexp32e", "xsfvfexpa", "xsfvfexpa64e", "xsfvfnrclipxfqf", "xsfvfwmaccqqq", "xsfvqmaccdod", "xsfvqmaccqoq", "xsifivecdiscarddlone", "xsifivecflushdlone", "xsmtvdot", "xtheadba", "xtheadbb", "xtheadbs", "xtheadcmo", "xtheadcondmov", "xtheadfmemidx", "xtheadmac", "xtheadmemidx", "xtheadmempair", "xtheadsync", "xtheadvdot", "xventanacondops", "xwchc", "za128rs", "za64rs", "zaamo", "zabha", "zacas", "zalasr", "zalrsc", "zama16b", "zawrs", "zba", "zbb", "zbc", "zbkb", "zbkc", "zbkx", "zbs", "zca", "zcb", "zcd", "zce", "zcf", "zclsd", "zcmop", "zcmp", "zcmt", "zdinx", "zexth_fusion", "zextw_fusion", "zfa", "zfbfmin", "zfh", "zfhmin", "zfinx", "zhinx", "zhinxmin", "zic64b", "zicbom", "zicbop", "zicboz", "ziccamoa", "ziccamoc", "ziccif", "zicclsm", "ziccrse", "zicntr", "zicond", "zicsr", "zifencei", "zihintntl", "zihintpause", "zihpm", "zilsd", "zilsd_4byte_align", "zimop", "zk", "zkn", "zknd", "zkne", "zknh", "zkr", "zks", "zksed", "zksh", "zkt", "zmmul", "ztso", "zvbb", "zvbc", "zve32f", "zve32x", "zve64d", "zve64f", "zve64x", "zvfbfmin", "zvfbfwma", "zvfh", "zvfhmin", "zvkb", "zvkg", "zvkn", "zvknc", "zvkned", "zvkng", "zvknha", "zvknhb", "zvks", "zvksc", "zvksed", "zvksg", "zvksh", "zvkt", "zvl1024b", "zvl128b", "zvl16384b", "zvl2048b", "zvl256b", "zvl32768b", "zvl32b", "zvl4096b", "zvl512b", "zvl64b", "zvl65536b", "zvl8192b"]
    return items
}

function zigtarget_cpu_models_riscv() -> [string] {
    let items: [string] = ["andes_45_series", "andes_a25", "andes_a45", "andes_ax25", "andes_ax45", "andes_ax45mpv", "andes_n45", "andes_nx45", "baseline_rv32", "baseline_rv64", "generic", "generic_ooo", "generic_rv32", "generic_rv64", "mips_p8700", "rocket", "rocket_rv32", "rocket_rv64", "rp2350_hazard3", "sifive_7_series", "sifive_e20", "sifive_e21", "sifive_e24", "sifive_e31", "sifive_e34", "sifive_e76", "sifive_p450", "sifive_p470", "sifive_p550", "sifive_p670", "sifive_p870", "sifive_s21", "sifive_s51", "sifive_s54", "sifive_s76", "sifive_u54", "sifive_u74", "sifive_x280", "sifive_x390", "spacemit_a100", "spacemit_x100", "spacemit_x60", "syntacore_scr1_base", "syntacore_scr1_max", "syntacore_scr3_rv32", "syntacore_scr3_rv64", "syntacore_scr4_rv32", "syntacore_scr4_rv64", "syntacore_scr5_rv32", "syntacore_scr5_rv64", "syntacore_scr7", "tt_ascalon_d8", "veyron_v1", "xiangshan_kunminghu", "xiangshan_nanhu"]
    return items
}

function zigtarget_features_s390x() -> [string] {
    let items: [string] = ["backchain", "bear_enhancement", "concurrent_functions", "deflate_conversion", "dfp_packed_conversion", "dfp_zoned_conversion", "distinct_ops", "enhanced_dat_2", "enhanced_sort", "execution_hint", "fast_serialization", "fp_extension", "guarded_storage", "high_word", "insert_reference_bits_multiple", "interlocked_access1", "load_and_trap", "load_and_zero_rightmost_byte", "load_store_on_cond", "load_store_on_cond_2", "message_security_assist_extension12", "message_security_assist_extension3", "message_security_assist_extension4", "message_security_assist_extension5", "message_security_assist_extension7", "message_security_assist_extension8", "message_security_assist_extension9", "miscellaneous_extensions", "miscellaneous_extensions_2", "miscellaneous_extensions_3", "miscellaneous_extensions_4", "nnp_assist", "population_count", "processor_activity_instrumentation", "processor_assist", "reset_dat_protection", "reset_reference_bits_multiple", "soft_float", "test_pending_external_interruption", "transactional_execution", "unaligned_symbols", "vector", "vector_enhancements_1", "vector_enhancements_2", "vector_enhancements_3", "vector_packed_decimal", "vector_packed_decimal_enhancement", "vector_packed_decimal_enhancement_2", "vector_packed_decimal_enhancement_3"]
    return items
}

function zigtarget_cpu_models_s390x() -> [string] {
    let items: [string] = ["arch10", "arch11", "arch12", "arch13", "arch14", "arch15", "arch8", "arch9", "generic", "z10", "z13", "z14", "z15", "z16", "z17", "z196", "zEC12"]
    return items
}

function zigtarget_features_sparc() -> [string] {
    let items: [string] = ["64bit", "crypto", "deprecated_v8", "detectroundchange", "fix_tn0009", "fix_tn0010", "fix_tn0011", "fix_tn0012", "fix_tn0013", "fixallfdivsqrt", "hard_quad_float", "hasleoncasa", "hasumacsmac", "insertnopload", "leon", "leoncyclecounter", "leonpwrpsr", "no_fmuls", "no_fsmuld", "no_predictor", "osa2011", "popc", "reserve_g1", "reserve_g2", "reserve_g3", "reserve_g4", "reserve_g5", "reserve_g6", "reserve_g7", "reserve_i0", "reserve_i1", "reserve_i2", "reserve_i3", "reserve_i4", "reserve_i5", "reserve_l0", "reserve_l1", "reserve_l2", "reserve_l3", "reserve_l4", "reserve_l5", "reserve_l6", "reserve_l7", "reserve_o0", "reserve_o1", "reserve_o2", "reserve_o3", "reserve_o4", "reserve_o5", "slow_rdpc", "soft_float", "soft_mul_div", "ua2005", "ua2007", "v8plus", "v9", "vis", "vis2", "vis3"]
    return items
}

function zigtarget_cpu_models_sparc() -> [string] {
    let items: [string] = ["at697e", "at697f", "f934", "generic", "gr712rc", "gr740", "hypersparc", "leon2", "leon3", "leon4", "ma2080", "ma2085", "ma2100", "ma2150", "ma2155", "ma2450", "ma2455", "ma2480", "ma2485", "ma2x5x", "ma2x8x", "myriad2", "myriad2_1", "myriad2_2", "myriad2_3", "niagara", "niagara2", "niagara3", "niagara4", "sparclet", "sparclite", "sparclite86x", "supersparc", "tsc701", "ultrasparc", "ultrasparc3", "ut699", "v7", "v8", "v9"]
    return items
}

function zigtarget_features_spirv() -> [string] {
    let items: [string] = ["abort_khr", "arithmetic_fence_ext", "atomic_float16add_ext", "atomic_float16min_max_ext", "atomic_float32add_ext", "atomic_float32min_max_ext", "atomic_float64add_ext", "atomic_float64min_max_ext", "atomic_storage", "atomic_storage_ops", "b_float16cooperative_matrix_khr", "b_float16dot_product_khr", "b_float16type_khr", "bit_instructions", "clip_distance", "compute_derivative_group_linear_khr", "compute_derivative_group_quads_khr", "constant_data_khr", "cooperative_matrix_khr", "cull_distance", "demote_to_helper_invocation", "denorm_flush_to_zero", "denorm_preserve", "derivative_control", "descriptor_heap_ext", "device_enqueue", "device_group", "dot_product", "dot_product_input4x8bit", "dot_product_input4x8bit_packed", "dot_product_input_all", "draw_parameters", "expect_assume_khr", "float16", "float16buffer", "float64", "float8cooperative_matrix_ext", "float8ext", "float_controls2", "fmakhr", "fragment_barycentric_khr", "fragment_density_ext", "fragment_fully_covered_ext", "fragment_shader_pixel_interlock_ext", "fragment_shader_sample_interlock_ext", "fragment_shader_shading_rate_interlock_ext", "fragment_shading_rate_khr", "generic_pointer", "geometry", "geometry_point_size", "geometry_streams", "group_non_uniform", "group_non_uniform_arithmetic", "group_non_uniform_ballot", "group_non_uniform_clustered", "group_non_uniform_partitioned_ext", "group_non_uniform_quad", "group_non_uniform_rotate_khr", "group_non_uniform_shuffle", "group_non_uniform_shuffle_relative", "group_non_uniform_vote", "group_uniform_arithmetic_khr", "groups", "image_basic", "image_buffer", "image_cube_array", "image_gather_extended", "image_mipmap", "image_ms_array", "image_query", "image_read_write", "image_rect", "input_attachment", "input_attachment_array_dynamic_indexing", "input_attachment_array_non_uniform_indexing", "int16", "int64", "int64atomics", "int64image_ext", "int8", "interpolation_function", "literal_sampler", "long_vector_ext", "matrix", "mesh_shading_ext", "min_lod", "multi_view", "multi_viewport", "named_barrier", "opt_none_ext", "pipe_storage", "pipes", "poison_freeze_khr", "quad_control_khr", "ray_cull_mask_khr", "ray_query_khr", "ray_query_position_fetch_khr", "ray_query_provisional_khr", "ray_tracing_khr", "ray_tracing_opacity_micromap_ext", "ray_tracing_position_fetch_khr", "ray_tracing_provisional_khr", "ray_traversal_primitive_culling_khr", "replicated_composites_ext", "runtime_descriptor_array", "sample_mask_post_depth_coverage", "sample_rate_shading", "sampled_buffer", "sampled_cube_array", "sampled_image_array_dynamic_indexing", "sampled_image_array_non_uniform_indexing", "sampled_rect", "shader64bit_indexing_ext", "shader_clock_khr", "shader_invocation_reorder_ext", "shader_layer", "shader_non_uniform", "shader_viewport_index", "shader_viewport_index_layer_ext", "signed_zero_inf_nan_preserve", "sparse_residency", "SPV_EXT_arithmetic_fence", "SPV_EXT_demote_to_helper_invocation", "SPV_EXT_descriptor_heap", "SPV_EXT_descriptor_indexing", "SPV_EXT_float8", "SPV_EXT_fragment_fully_covered", "SPV_EXT_fragment_invocation_density", "SPV_EXT_fragment_shader_interlock", "SPV_EXT_long_vector", "SPV_EXT_mesh_shader", "SPV_EXT_opacity_micromap", "SPV_EXT_optnone", "SPV_EXT_physical_storage_buffer", "SPV_EXT_replicated_composites", "SPV_EXT_shader_64bit_indexing", "SPV_EXT_shader_atomic_float16_add", "SPV_EXT_shader_atomic_float_add", "SPV_EXT_shader_atomic_float_min_max", "SPV_EXT_shader_image_int64", "SPV_EXT_shader_invocation_reorder", "SPV_EXT_shader_stencil_export", "SPV_EXT_shader_subgroup_partitioned", "SPV_EXT_shader_tile_image", "SPV_EXT_shader_viewport_index_layer", "SPV_KHR_16bit_storage", "SPV_KHR_8bit_storage", "SPV_KHR_abort", "SPV_KHR_bfloat16", "SPV_KHR_bit_instructions", "SPV_KHR_compute_shader_derivatives", "SPV_KHR_constant_data", "SPV_KHR_cooperative_matrix", "SPV_KHR_device_group", "SPV_KHR_expect_assume", "SPV_KHR_float_controls", "SPV_KHR_float_controls2", "SPV_KHR_fma", "SPV_KHR_fragment_shader_barycentric", "SPV_KHR_fragment_shading_rate", "SPV_KHR_integer_dot_product", "SPV_KHR_multiview", "SPV_KHR_poison_freeze", "SPV_KHR_post_depth_coverage", "SPV_KHR_quad_control", "SPV_KHR_ray_cull_mask", "SPV_KHR_ray_query", "SPV_KHR_ray_tracing", "SPV_KHR_ray_tracing_position_fetch", "SPV_KHR_shader_atomic_counter_ops", "SPV_KHR_shader_ballot", "SPV_KHR_shader_clock", "SPV_KHR_shader_draw_parameters", "SPV_KHR_subgroup_rotate", "SPV_KHR_subgroup_vote", "SPV_KHR_uniform_group_instructions", "SPV_KHR_untyped_pointers", "SPV_KHR_variable_pointers", "SPV_KHR_vulkan_memory_model", "SPV_KHR_workgroup_memory_explicit_layout", "stencil_export_ext", "storage_buffer16bit_access", "storage_buffer8bit_access", "storage_buffer_array_dynamic_indexing", "storage_buffer_array_non_uniform_indexing", "storage_image_array_dynamic_indexing", "storage_image_array_non_uniform_indexing", "storage_image_extended_formats", "storage_image_multisample", "storage_image_read_without_format", "storage_image_write_without_format", "storage_input_output16", "storage_push_constant16", "storage_push_constant8", "storage_texel_buffer_array_dynamic_indexing", "storage_texel_buffer_array_non_uniform_indexing", "subgroup_ballot_khr", "subgroup_dispatch", "subgroup_vote_khr", "tessellation", "tessellation_point_size", "tile_image_color_read_access_ext", "tile_image_depth_read_access_ext", "tile_image_stencil_read_access_ext", "transform_feedback", "uniform_and_storage_buffer16bit_access", "uniform_and_storage_buffer8bit_access", "uniform_buffer_array_dynamic_indexing", "uniform_buffer_array_non_uniform_indexing", "uniform_decoration", "uniform_texel_buffer_array_dynamic_indexing", "uniform_texel_buffer_array_non_uniform_indexing", "untyped_pointers_khr", "v1_0", "v1_1", "v1_2", "v1_3", "v1_4", "v1_5", "v1_6", "variable_pointers", "variable_pointers_storage_buffer", "vector16", "vulkan_memory_model", "vulkan_memory_model_device_scope", "workgroup_memory_explicit_layout16bit_access_khr", "workgroup_memory_explicit_layout8bit_access_khr", "workgroup_memory_explicit_layout_khr"]
    return items
}

function zigtarget_cpu_models_spirv() -> [string] {
    let items: [string] = ["generic", "opencl_v2", "vulkan_v1_2"]
    return items
}

function zigtarget_features_ve() -> [string] {
    let items: [string] = ["vpu"]
    return items
}

function zigtarget_cpu_models_ve() -> [string] {
    let items: [string] = ["generic"]
    return items
}

function zigtarget_features_wasm() -> [string] {
    let items: [string] = ["atomics", "bulk_memory", "bulk_memory_opt", "call_indirect_overlong", "exception_handling", "extended_const", "fp16", "gc", "multimemory", "multivalue", "mutable_globals", "nontrapping_bulk_memory_len0", "nontrapping_fptoint", "reference_types", "relaxed_simd", "sign_ext", "simd128", "tail_call", "wide_arithmetic"]
    return items
}

function zigtarget_cpu_models_wasm() -> [string] {
    let items: [string] = ["bleeding_edge", "generic", "lime1", "mvp"]
    return items
}

function zigtarget_features_x86() -> [string] {
    let items: [string] = ["16bit_mode", "32bit_mode", "3dnow", "3dnowa", "64bit", "adx", "aes", "allow_light_256_bit", "amx_avx512", "amx_bf16", "amx_complex", "amx_fp16", "amx_fp8", "amx_int8", "amx_movrs", "amx_tf32", "amx_tile", "avx", "avx10_1", "avx10_2", "avx2", "avx512bf16", "avx512bitalg", "avx512bw", "avx512cd", "avx512dq", "avx512er", "avx512f", "avx512fp16", "avx512ifma", "avx512pf", "avx512vbmi", "avx512vbmi2", "avx512vl", "avx512vnni", "avx512vp2intersect", "avx512vpopcntdq", "avxifma", "avxneconvert", "avxvnni", "avxvnniint16", "avxvnniint8", "bmi", "bmi2", "branch_hint", "branchfusion", "bsf_bsr_0_clobbers_result", "ccmp", "cf", "cldemote", "clflushopt", "clwb", "clzero", "cmov", "cmpccxadd", "crc32", "cx16", "cx8", "egpr", "enqcmd", "ermsb", "f16c", "false_deps_getmant", "false_deps_lzcnt_tzcnt", "false_deps_mulc", "false_deps_mullq", "false_deps_perm", "false_deps_popcnt", "false_deps_range", "fast_11bytenop", "fast_15bytenop", "fast_7bytenop", "fast_bextr", "fast_dpwssd", "fast_gather", "fast_hops", "fast_imm16", "fast_lzcnt", "fast_movbe", "fast_scalar_fsqrt", "fast_scalar_shift_masks", "fast_shld_rotate", "fast_variable_crosslane_shuffle", "fast_variable_perlane_shuffle", "fast_vector_fsqrt", "fast_vector_shift_masks", "faster_shift_than_shuffle", "fma", "fma4", "fsgsbase", "fsrm", "fxsr", "gfni", "harden_sls_ijmp", "harden_sls_ret", "hreset", "idivl_to_divb", "idivq_to_divl", "inline_asm_use_gpr32", "invpcid", "kl", "lea_sp", "lea_uses_ag", "lvi_cfi", "lvi_load_hardening", "lwp", "lzcnt", "macrofusion", "mmx", "movbe", "movdir64b", "movdiri", "movrs", "mwaitx", "ndd", "nf", "no_bypass_delay", "no_bypass_delay_blend", "no_bypass_delay_mov", "no_bypass_delay_shuffle", "nopl", "pad_short_functions", "pclmul", "pconfig", "pku", "popcnt", "ppx", "prefer_128_bit", "prefer_256_bit", "prefer_legacy_setcc", "prefer_mask_registers", "prefer_movmsk_over_vtest", "prefer_no_gather", "prefer_no_scatter", "prefetchi", "prefetchwt1", "prfchw", "ptwrite", "push2pop2", "raoint", "rdpid", "rdpru", "rdrnd", "rdseed", "retpoline", "retpoline_external_thunk", "retpoline_indirect_branches", "retpoline_indirect_calls", "rtm", "sahf", "sbb_dep_breaking", "serialize", "seses", "sgx", "sha", "sha512", "shstk", "slow_3ops_lea", "slow_incdec", "slow_lea", "slow_pmaddwd", "slow_pmulld", "slow_pmullq", "slow_shld", "slow_two_mem_ops", "slow_unaligned_mem_16", "slow_unaligned_mem_32", "sm3", "sm4", "smap", "smep", "soft_float", "sse", "sse2", "sse3", "sse4_1", "sse4_2", "sse4a", "sse_unaligned_mem", "ssse3", "tagged_globals", "tbm", "tsxldtrk", "tuning_fast_imm_vector_shift", "uintr", "use_glm_div_sqrt_costs", "use_slm_arith_costs", "usermsr", "vaes", "vpclmulqdq", "vzeroupper", "waitpkg", "wbnoinvd", "widekl", "x32", "x87", "xop", "xsave", "xsavec", "xsaveopt", "xsaves", "zu"]
    return items
}

function zigtarget_cpu_models_x86() -> [string] {
    let items: [string] = ["alderlake", "amdfam10", "arrowlake", "arrowlake_s", "athlon", "athlon64", "athlon64_sse3", "athlon_4", "athlon_fx", "athlon_mp", "athlon_tbird", "athlon_xp", "atom", "atom_sse4_2_movbe", "barcelona", "bdver1", "bdver2", "bdver3", "bdver4", "bonnell", "broadwell", "btver1", "btver2", "c3", "c3_2", "cannonlake", "cascadelake", "clearwaterforest", "cooperlake", "core2", "corei7", "diamondrapids", "emeraldrapids", "generic", "geode", "goldmont", "goldmont_plus", "gracemont", "grandridge", "graniterapids", "graniterapids_d", "haswell", "i386", "i486", "i586", "i686", "i86", "icelake_client", "icelake_server", "ivybridge", "k6", "k6_2", "k6_3", "k8", "k8_sse3", "knl", "knm", "lakemont", "lunarlake", "meteorlake", "nehalem", "nocona", "novalake", "opteron", "opteron_sse3", "pantherlake", "penryn", "pentium", "pentium2", "pentium3", "pentium3m", "pentium4", "pentium_m", "pentium_mmx", "pentiumpro", "prescott", "raptorlake", "rocketlake", "sandybridge", "sapphirerapids", "sierraforest", "silvermont", "skx", "skylake", "skylake_avx512", "slm", "tigerlake", "tremont", "westmere", "wildcatlake", "winchip2", "winchip_c6", "x86_64", "x86_64_v2", "x86_64_v3", "x86_64_v4", "yonah", "znver1", "znver2", "znver3", "znver4", "znver5"]
    return items
}

function zigtarget_features_xcore() -> [string] {
    let items: [string] = []
    return items
}

function zigtarget_cpu_models_xcore() -> [string] {
    let items: [string] = ["generic", "xs1b_generic"]
    return items
}

function zigtarget_features_xtensa() -> [string] {
    let items: [string] = ["bool", "clamps", "coprocessor", "dcache", "debug", "density", "dfpaccel", "div32", "exception", "extendedl32r", "forced_atomics", "fp", "highpriinterrupts", "highpriinterrupts_level3", "highpriinterrupts_level4", "highpriinterrupts_level5", "highpriinterrupts_level6", "highpriinterrupts_level7", "interrupt", "loop", "mac16", "minmax", "miscsr", "mul16", "mul32", "mul32high", "nsa", "prid", "regprotect", "rvector", "s32c1i", "sext", "threadptr", "timers1", "timers2", "timers3", "windowed"]
    return items
}

function zigtarget_cpu_models_xtensa() -> [string] {
    let items: [string] = ["esp32", "esp8266", "generic"]
    return items
}

function zigtarget_all_features(arch: string) -> [string] {
    if arch == "Query" then { return zigtarget_features_Query() }
    if arch == "aarch64" then { return zigtarget_features_aarch64() }
    if arch == "alpha" then { return zigtarget_features_alpha() }
    if arch == "amdgcn" then { return zigtarget_features_amdgcn() }
    if arch == "arc" then { return zigtarget_features_arc() }
    if arch == "arm" then { return zigtarget_features_arm() }
    if arch == "avr" then { return zigtarget_features_avr() }
    if arch == "bpf" then { return zigtarget_features_bpf() }
    if arch == "csky" then { return zigtarget_features_csky() }
    if arch == "generic" then { return zigtarget_features_generic() }
    if arch == "hexagon" then { return zigtarget_features_hexagon() }
    if arch == "hppa" then { return zigtarget_features_hppa() }
    if arch == "kvx" then { return zigtarget_features_kvx() }
    if arch == "lanai" then { return zigtarget_features_lanai() }
    if arch == "loongarch" then { return zigtarget_features_loongarch() }
    if arch == "m68k" then { return zigtarget_features_m68k() }
    if arch == "mips" then { return zigtarget_features_mips() }
    if arch == "msp430" then { return zigtarget_features_msp430() }
    if arch == "nvptx" then { return zigtarget_features_nvptx() }
    if arch == "powerpc" then { return zigtarget_features_powerpc() }
    if arch == "propeller" then { return zigtarget_features_propeller() }
    if arch == "riscv" then { return zigtarget_features_riscv() }
    if arch == "s390x" then { return zigtarget_features_s390x() }
    if arch == "sparc" then { return zigtarget_features_sparc() }
    if arch == "spirv" then { return zigtarget_features_spirv() }
    if arch == "ve" then { return zigtarget_features_ve() }
    if arch == "wasm" then { return zigtarget_features_wasm() }
    if arch == "x86" then { return zigtarget_features_x86() }
    if arch == "xcore" then { return zigtarget_features_xcore() }
    if arch == "xtensa" then { return zigtarget_features_xtensa() }
    let empty: [string] = []
    return empty
}

function zigtarget_all_cpu_models(arch: string) -> [string] {
    if arch == "aarch64" then { return zigtarget_cpu_models_aarch64() }
    if arch == "alpha" then { return zigtarget_cpu_models_alpha() }
    if arch == "amdgcn" then { return zigtarget_cpu_models_amdgcn() }
    if arch == "arc" then { return zigtarget_cpu_models_arc() }
    if arch == "arm" then { return zigtarget_cpu_models_arm() }
    if arch == "avr" then { return zigtarget_cpu_models_avr() }
    if arch == "bpf" then { return zigtarget_cpu_models_bpf() }
    if arch == "csky" then { return zigtarget_cpu_models_csky() }
    if arch == "generic" then { return zigtarget_cpu_models_generic() }
    if arch == "hexagon" then { return zigtarget_cpu_models_hexagon() }
    if arch == "hppa" then { return zigtarget_cpu_models_hppa() }
    if arch == "kvx" then { return zigtarget_cpu_models_kvx() }
    if arch == "lanai" then { return zigtarget_cpu_models_lanai() }
    if arch == "loongarch" then { return zigtarget_cpu_models_loongarch() }
    if arch == "m68k" then { return zigtarget_cpu_models_m68k() }
    if arch == "mips" then { return zigtarget_cpu_models_mips() }
    if arch == "msp430" then { return zigtarget_cpu_models_msp430() }
    if arch == "nvptx" then { return zigtarget_cpu_models_nvptx() }
    if arch == "powerpc" then { return zigtarget_cpu_models_powerpc() }
    if arch == "propeller" then { return zigtarget_cpu_models_propeller() }
    if arch == "riscv" then { return zigtarget_cpu_models_riscv() }
    if arch == "s390x" then { return zigtarget_cpu_models_s390x() }
    if arch == "sparc" then { return zigtarget_cpu_models_sparc() }
    if arch == "spirv" then { return zigtarget_cpu_models_spirv() }
    if arch == "ve" then { return zigtarget_cpu_models_ve() }
    if arch == "wasm" then { return zigtarget_cpu_models_wasm() }
    if arch == "x86" then { return zigtarget_cpu_models_x86() }
    if arch == "xcore" then { return zigtarget_cpu_models_xcore() }
    if arch == "xtensa" then { return zigtarget_cpu_models_xtensa() }
    let empty: [string] = []
    return empty
}

function zigtarget_arch_parse_cpu_model(arch: string, name: string) -> ZigCpuModel {
    let models = zigtarget_all_cpu_models(arch)
    let mutable i = 0
    while i < models.length() {
        if models[i] == name then {
            return ZigCpuModel(arch: arch, name: name, features: [])
        }
        i += 1
    }
    return ZigCpuModel(arch: arch, name: name, features: [])
}

function zigtarget_feature_set(features: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < features.length() {
        out.push(features[i])
        i += 1
    }
    return out
}

function zigtarget_feature_set_has(features: [string], name: string) -> boolean {
    let mutable i = 0
    while i < features.length() {
        if features[i] == name then { return true }
        i += 1
    }
    return false
}

function zigtarget_feature_set_has_all(features: [string], names: [string]) -> boolean {
    let mutable i = 0
    while i < names.length() {
        if not zigtarget_feature_set_has(features, names[i]) then { return false }
        i += 1
    }
    return true
}

function zigtarget_feature_set_has_any(features: [string], names: [string]) -> boolean {
    let mutable i = 0
    while i < names.length() {
        if zigtarget_feature_set_has(features, names[i]) then { return true }
        i += 1
    }
    return false
}

function zigtarget_feature_set_add(features: [string], name: string) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < features.length() {
        out.push(features[i])
        i += 1
    }
    if not zigtarget_feature_set_has(out, name) then { out.push(name) }
    return out
}

function zigtarget_feature_set_remove(features: [string], name: string) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < features.length() {
        if features[i] != name then { out.push(features[i]) }
        i += 1
    }
    return out
}

function zigtarget_feature_set_union(first: [string], second: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < first.length() {
        if not zigtarget_feature_set_has(out, first[i]) then { out.push(first[i]) }
        i += 1
    }
    i = 0
    while i < second.length() {
        if not zigtarget_feature_set_has(out, second[i]) then { out.push(second[i]) }
        i += 1
    }
    return out
}

function zigtarget_feature_set_eql(first: [string], second: [string]) -> boolean {
    let mutable i = 0
    while i < first.length() {
        if not zigtarget_feature_set_has(second, first[i]) then { return false }
        i += 1
    }
    i = 0
    while i < second.length() {
        if not zigtarget_feature_set_has(first, second[i]) then { return false }
        i += 1
    }
    return true
}

function zigtarget_feature_set_count(features: [string]) -> integer { return features.length() }
function zigtarget_feature_set_is_empty(features: [string]) -> boolean { return features.length() == 0 }
function zigtarget_feature_set_is_enabled(features: [string], name: string) -> boolean { return zigtarget_feature_set_has(features, name) }
function zigtarget_feature_set_is_super_set_of(first: [string], second: [string]) -> boolean { return zigtarget_feature_set_has_all(first, second) }
function zigtarget_feature_set_byte_count(features: [string]) -> integer { return features.length() }
function zigtarget_feature_set_usize_count(features: [string]) -> integer { return features.length() }
function zigtarget_feature_set_add_feature_set(first: [string], second: [string]) -> [string] { return zigtarget_feature_set_union(first, second) }

function zigtarget_feature_set_remove_feature_set(first: [string], second: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < first.length() {
        if not zigtarget_feature_set_has(second, first[i]) then { out.push(first[i]) }
        i += 1
    }
    return out
}

function zigtarget_feature_set_as_bytes(features: [string]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < features.length() {
        out.push(features[i].length() % 256)
        i += 1
    }
    return out
}

function zigtarget_cpu_has(cpu: ZigCpu, feature: string) -> boolean { return zigtarget_feature_set_has(cpu.features.features, feature) }
function zigtarget_cpu_has_all(cpu: ZigCpu, features: [string]) -> boolean { return zigtarget_feature_set_has_all(cpu.features.features, features) }
function zigtarget_cpu_has_any(cpu: ZigCpu, features: [string]) -> boolean { return zigtarget_feature_set_has_any(cpu.features.features, features) }
function zigtarget_cpu_model_to_cpu(model: ZigCpuModel) -> ZigCpu { return ZigCpu(arch: model.arch, model: model, features: ZigCpuFeatureSet(features: model.features)) }
function zigtarget_cpu_baseline(arch: string) -> ZigCpu { return ZigCpu(arch: arch, model: ZigCpuModel(arch: arch, name: "baseline", features: []), features: ZigCpuFeatureSet(features: [])) }
function zigtarget_cpu_model_generic(arch: string) -> ZigCpuModel { return ZigCpuModel(arch: arch, name: "generic", features: []) }
function zigtarget_cpu_model_baseline(arch: string) -> ZigCpuModel { return ZigCpuModel(arch: arch, name: "baseline", features: []) }
function zigtarget_cpu_model_eql(first: ZigCpuModel, second: ZigCpuModel) -> boolean { return first.arch == second.arch and first.name == second.name }

function zigtarget_abi_default(arch: string, os: string) -> string {
    if os == "freestanding" or os == "other" then {
        if arch == "arm" or arch == "armeb" or arch == "csky" or arch == "hppa" or arch == "mips" or arch == "mipsel" or arch == "powerpc" or arch == "powerpcle" or arch == "sh" or arch == "sheb" or arch == "thumb" or arch == "thumbeb" then { return "eabi" }
        return "none"
    }
    if os == "fuchsia" then {
        if arch == "arm" or arch == "thumb" then { return "eabihf" }
        return "none"
    }
    if os == "haiku" then {
        if arch == "arm" then { return "eabihf" }
        return "none"
    }
    if os == "hurd" then { return "gnu" }
    if os == "linux" then {
        if arch == "arm" or arch == "armeb" or arch == "powerpc" or arch == "powerpcle" or arch == "sh" or arch == "sheb" or arch == "thumb" or arch == "thumbeb" then { return "musleabihf" }
        if arch == "mips" or arch == "mipsel" then { return "musleabi" }
        if arch == "mips64" or arch == "mips64el" then { return "muslabi64" }
        if arch == "alpha" or arch == "arc" or arch == "arceb" or arch == "loongarch32" or arch == "sparc" or arch == "sparc64" then { return "gnu" }
        if arch == "csky" then { return "gnueabi" }
        if arch == "hppa" then { return "gnueabihf" }
        if arch == "xtensa" or arch == "xtensaeb" then { return "none" }
        if arch == "hppa64" then { return "eabihf" }
        return "musl"
    }
    if os == "rtems" then {
        if arch == "arm" or arch == "armeb" or arch == "thumb" or arch == "thumbeb" or arch == "mips" or arch == "mipsel" then { return "eabi" }
        if arch == "powerpc" then { return "eabihf" }
        return "none"
    }
    if os == "freebsd" then {
        if arch == "arm" then { return "eabihf" }
        return "none"
    }
    if os == "netbsd" then {
        if arch == "arm" or arch == "armeb" or arch == "powerpc" then { return "eabihf" }
        if arch == "mips" or arch == "mipsel" then { return "eabi" }
        return "none"
    }
    if os == "openbsd" then {
        if arch == "arm" then { return "eabi" }
        if arch == "powerpc" then { return "eabihf" }
        return "none"
    }
    if os == "windows" then { return "gnu" }
    if os == "uefi" then { return "msvc" }
    if os == "3ds" or os == "wiiu" or os == "psp" or os == "vita" then { return "eabihf" }
    if os == "gba" or os == "psx" or os == "ashetos" then { return "eabi" }
    if os == "ps3" then { return "ilp32" }
    if os == "wasi" or os == "emscripten" then { return "musl" }
    return "none"
}

function zigtarget_abi_is_gnu(abi: string) -> boolean {
    return abi == "gnu" or abi == "gnuabin32" or abi == "gnuabi64" or abi == "gnueabi" or abi == "gnueabihf" or abi == "gnuf32" or abi == "gnusf" or abi == "gnux32"
}
function zigtarget_abi_is_musl(abi: string) -> boolean {
    if abi == "musl" or abi == "muslabin32" or abi == "muslabi64" or abi == "musleabi" or abi == "musleabihf" or abi == "muslf32" or abi == "muslsf" or abi == "muslx32" then { return true }
    return zigtarget_abi_is_open_harmony(abi)
}
function zigtarget_abi_is_android(abi: string) -> boolean { return abi == "android" or abi == "androideabi" }
function zigtarget_abi_is_open_harmony(abi: string) -> boolean { return abi == "ohos" or abi == "ohoseabi" }
function zigtarget_abi_float(abi: string) -> string {
    if abi == "androideabi" or abi == "eabi" or abi == "gnueabi" or abi == "musleabi" or abi == "gnusf" or abi == "muslsf" or abi == "ohoseabi" then { return "soft" }
    return "hard"
}

function zigtarget_os_is_darwin(tag: string) -> boolean {
    return tag == "driverkit" or tag == "ios" or tag == "maccatalyst" or tag == "macos" or tag == "tvos" or tag == "visionos" or tag == "watchos"
}
function zigtarget_os_is_bsd(tag: string) -> boolean {
    return zigtarget_os_is_darwin(tag) or tag == "freebsd" or tag == "openbsd" or tag == "netbsd" or tag == "dragonfly"
}
function zigtarget_os_exe_file_ext(tag: string, arch: string) -> string {
    if tag == "windows" then { return ".exe" }
    if tag == "uefi" then { return ".efi" }
    if tag == "plan9" then { return zigtarget_arch_plan9_ext(arch) }
    if arch == "wasm32" or arch == "wasm64" then { return ".wasm" }
    if arch == "spork8" then { return ".bin" }
    return ""
}
function zigtarget_os_dynamic_lib_suffix(tag: string) -> string {
    if tag == "windows" or tag == "uefi" then { return ".dll" }
    if zigtarget_os_is_darwin(tag) then { return ".dylib" }
    return ".so"
}
function zigtarget_os_static_lib_suffix(tag: string, abi: string) -> string {
    if abi == "msvc" or abi == "itanium" then { return ".lib" }
    if tag == "windows" or tag == "uefi" then { return ".lib" }
    return ".a"
}
function zigtarget_os_lib_prefix(tag: string, abi: string) -> string {
    if abi == "msvc" or abi == "itanium" then { return "" }
    if tag == "windows" or tag == "uefi" then { return "" }
    return "lib"
}
function zigtarget_object_format_file_ext(ofmt: string, arch: string) -> string {
    if ofmt == "c" then { return ".c" }
    if ofmt == "coff" then { return ".obj" }
    if ofmt == "elf" or ofmt == "macho" or ofmt == "wasm" then { return ".o" }
    if ofmt == "hex" then { return ".ihex" }
    if ofmt == "plan9" then { return zigtarget_arch_plan9_ext(arch) }
    if ofmt == "raw" then { return ".bin" }
    if ofmt == "spirv" then { return ".spv" }
    return ""
}
function zigtarget_object_format_default(os: string, arch: string) -> string {
    if zigtarget_os_is_darwin(os) then { return "macho" }
    if os == "plan9" then { return "plan9" }
    if os == "uefi" or os == "windows" then { return "coff" }
    if arch == "spirv32" or arch == "spirv64" then { return "spirv" }
    if arch == "wasm32" or arch == "wasm64" then { return "wasm" }
    if arch == "spork8" then { return "raw" }
    return "elf"
}
function zigtarget_dynamic_lib_suffix(os: string) -> string { return zigtarget_os_dynamic_lib_suffix(os) }
function zigtarget_static_lib_suffix(os: string, abi: string) -> string { return zigtarget_os_static_lib_suffix(os, abi) }
function zigtarget_exe_file_ext(os: string, arch: string) -> string { return zigtarget_os_exe_file_ext(os, arch) }
function zigtarget_lib_prefix(os: string, abi: string) -> string { return zigtarget_os_lib_prefix(os, abi) }
function zigtarget_is_gnu_libc(abi: string) -> boolean { return zigtarget_abi_is_gnu(abi) }
function zigtarget_is_musl_libc(abi: string) -> boolean { return zigtarget_abi_is_musl(abi) }
function zigtarget_is_bionic_libc(abi: string) -> boolean { return zigtarget_abi_is_android(abi) }
function zigtarget_is_wasi_libc(os: string) -> boolean { return os == "wasi" }
function zigtarget_is_freebsd_libc(os: string) -> boolean { return os == "freebsd" }
function zigtarget_is_netbsd_libc(os: string) -> boolean { return os == "netbsd" }
function zigtarget_is_openbsd_libc(os: string) -> boolean { return os == "openbsd" }
function zigtarget_is_darwin_libc(os: string) -> boolean { return zigtarget_os_is_darwin(os) }
function zigtarget_is_mingw(abi: string, os: string) -> boolean { return os == "windows" and abi == "gnu" }
function zigtarget_requires_libc(os: string) -> boolean {
    return os == "linux" or os == "windows" or os == "macos" or os == "freebsd" or os == "netbsd" or os == "openbsd" or os == "dragonfly" or os == "android" or os == "ios" or os == "hurd"
}
function zigtarget_zig_triple(arch: string, os: string, abi: string) -> string { return arch + "-" + os + "-" + abi }
function zigtarget_linux_triple(arch: string, abi: string) -> string { return arch + "-linux-" + abi }
function zigtarget_linux_triple_simple(arch: string, abi: string) -> string { return arch + "-linux-" + abi }
function zigtarget_hurd_triple(arch: string, abi: string) -> string { return arch + "-hurd-" + abi }
function zigtarget_hurd_triple_simple(arch: string, abi: string) -> string { return arch + "-hurd-" + abi }
function zigtarget_ptr_bit_width(arch: string) -> integer {
    if arch == "avr" or arch == "msp430" or arch == "x86_16" or arch == "spork8" then { return 16 }
    if arch == "ez80" then { return 24 }
    if arch == "aarch64" or arch == "aarch64_be" or arch == "alpha" or arch == "amdgcn" or arch == "bpfeb" or arch == "bpfel" or arch == "hppa64" or arch == "kvx" or arch == "loongarch64" or arch == "mips64" or arch == "mips64el" or arch == "nvptx64" or arch == "powerpc64" or arch == "powerpc64le" or arch == "riscv64" or arch == "riscv64be" or arch == "s390x" or arch == "sparc64" or arch == "spirv64" or arch == "ve" or arch == "wasm64" or arch == "x86_64" then {
        return 64
    }
    return 32
}

function zigtarget_stack_alignment(arch: string, os: string = "linux") -> integer {
    if arch == "avr" or arch == "ez80" then { return 1 }
    if arch == "m68k" then {
        if os != "netbsd" then { return 2 }
    }
    if arch == "amdgcn" then { return 4 }
    if arch == "arm" or arch == "armeb" or arch == "hexagon" or arch == "hppa" or arch == "lanai" or arch == "mips" or arch == "mipsel" or arch == "sparc" or arch == "thumb" or arch == "thumbeb" then { return 8 }
    if arch == "aarch64" or arch == "aarch64_be" or arch == "alpha" or arch == "bpfeb" or arch == "bpfel" or arch == "hppa64" or arch == "loongarch32" or arch == "loongarch64" or arch == "m88k" or arch == "mips64" or arch == "mips64el" or arch == "powerpc" or arch == "powerpcle" or arch == "powerpc64" or arch == "powerpc64le" or arch == "sparc64" or arch == "ve" or arch == "wasm32" or arch == "wasm64" or arch == "x86_64" or arch == "xtensa" or arch == "xtensaeb" then { return 16 }
    if arch == "riscv32" or arch == "riscv32be" or arch == "riscv64" or arch == "riscv64be" then { return 16 }
    if arch == "x86" then {
        if os == "hurd" or os == "linux" then { return 16 }
    }
    if arch == "kvx" then { return 32 }
    if arch == "spork8" then { return 256 }
    return zigtarget_ptr_bit_width(arch) / 8
}

function zigtarget_stack_growth(arch: string, os: string) -> string {
    if arch == "hppa" or arch == "hppa64" or arch == "spork8" then { return "up" }
    return "down"
}

function zigtarget_c_type_bit_size(arch: string, ctype: string, os: string = "linux", abi: string = "musl") -> integer {
    let mutable mut_t = ctype
    if ctype == "signed char" or ctype == "unsigned char" then { mut_t = "char" }
    else if ctype == "short int" or ctype == "signed short" or ctype == "unsigned short" then { mut_t = "short" }
    else if ctype == "unsigned short int" then { mut_t = "ushort" }
    else if ctype == "signed int" then { mut_t = "int" }
    else if ctype == "unsigned" or ctype == "unsigned int" then { mut_t = "uint" }
    else if ctype == "signed long" then { mut_t = "long" }
    else if ctype == "unsigned long" then { mut_t = "ulong" }
    else if ctype == "long long" or ctype == "long long int" or ctype == "signed long long" then { mut_t = "longlong" }
    else if ctype == "unsigned long long" or ctype == "unsigned long long int" then { mut_t = "ulonglong" }
    let ptr = zigtarget_ptr_bit_width(arch)
    let free_os = os == "freestanding" or os == "other" or os == "ashetos" or os == "tios"
    if free_os then {
        if arch == "msp430" or arch == "x86_16" then {
            if mut_t == "char" then { return 8 }
            if mut_t == "short" or mut_t == "ushort" or mut_t == "int" or mut_t == "uint" then { return 16 }
            if mut_t == "float" or mut_t == "long" or mut_t == "ulong" then { return 32 }
            return 64
        }
        if arch == "avr" then {
            if mut_t == "char" then { return 8 }
            if mut_t == "short" or mut_t == "ushort" or mut_t == "int" or mut_t == "uint" then { return 16 }
            if mut_t == "longlong" or mut_t == "ulonglong" then { return 64 }
            return 32
        }
        if arch == "spork8" then {
            if mut_t == "char" then { return 8 }
            if mut_t == "short" or mut_t == "ushort" or mut_t == "int" or mut_t == "uint" then { return 16 }
            if mut_t == "long" or mut_t == "ulong" or mut_t == "float" then { return 32 }
            return 64
        }
        if arch == "ez80" then {
            if mut_t == "char" then { return 8 }
            if mut_t == "short" or mut_t == "ushort" then { return 16 }
            if mut_t == "int" or mut_t == "uint" then { return 24 }
            if mut_t == "longlong" or mut_t == "ulonglong" or mut_t == "longdouble" then { return 64 }
            return 32
        }
        if mut_t == "char" then { return 8 }
        if mut_t == "short" or mut_t == "ushort" then { return 16 }
        if mut_t == "int" or mut_t == "uint" or mut_t == "float" then { return 32 }
        if mut_t == "long" or mut_t == "ulong" then { return ptr }
        if mut_t == "longlong" or mut_t == "ulonglong" or mut_t == "double" then { return 64 }
        if arch == "x86" or arch == "x86_64" then { return 80 }
        if arch == "alpha" or arch == "riscv32" or arch == "riscv32be" or arch == "riscv64" or arch == "riscv64be" or arch == "aarch64" or arch == "aarch64_be" or arch == "mips64" or arch == "mips64el" or arch == "powerpc" or arch == "powerpcle" or arch == "powerpc64" or arch == "powerpc64le" or arch == "s390x" or arch == "sparc" or arch == "sparc64" or arch == "wasm32" or arch == "wasm64" or arch == "loongarch32" or arch == "loongarch64" or arch == "ve" then { return 128 }
        return 64
    }
    if os == "windows" or os == "uefi" then {
        if mut_t == "char" then { return 8 }
        if mut_t == "short" or mut_t == "ushort" then { return 16 }
        if mut_t == "int" or mut_t == "uint" or mut_t == "float" then { return 32 }
        if mut_t == "long" or mut_t == "ulong" then { return 32 }
        if mut_t == "longlong" or mut_t == "ulonglong" or mut_t == "double" then { return 64 }
        if mut_t == "longdouble" then {
            if (arch == "x86" or arch == "x86_64") and abi == "gnu" then { return 80 }
            return 64
        }
        return 64
    }
    if os == "driverkit" or os == "ios" or os == "maccatalyst" or os == "macos" or os == "tvos" or os == "visionos" or os == "watchos" then {
        if mut_t == "char" then { return 8 }
        if mut_t == "short" or mut_t == "ushort" then { return 16 }
        if mut_t == "int" or mut_t == "uint" or mut_t == "float" then { return 32 }
        if mut_t == "long" or mut_t == "ulong" then {
            if arch == "x86_64" then { return 64 }
            if abi == "ilp32" then { return 32 }
            return 64
        }
        if mut_t == "longlong" or mut_t == "ulonglong" or mut_t == "double" then { return 64 }
        if mut_t == "longdouble" then {
            if arch == "x86_64" then { return 80 }
            return 64
        }
        return 64
    }
    if mut_t == "char" then { return 8 }
    if mut_t == "short" or mut_t == "ushort" then { return 16 }
    if mut_t == "int" or mut_t == "uint" or mut_t == "float" then { return 32 }
    if mut_t == "long" or mut_t == "ulong" then {
        if os == "plan9" then { return 32 }
        return ptr
    }
    if mut_t == "longlong" or mut_t == "ulonglong" or mut_t == "double" then { return 64 }
    if mut_t == "longdouble" then {
        if arch == "x86" or arch == "x86_64" then {
            if abi == "android" or abi == "ohos" then { return 64 }
            return 80
        }
        if arch == "powerpc" or arch == "powerpcle" then {
            if abi == "musleabi" or abi == "musleabihf" then { return 64 }
            if os == "netbsd" or os == "openbsd" then { return 64 }
            return 128
        }
        if arch == "powerpc64" or arch == "powerpc64le" then {
            if abi == "musl" then { return 64 }
            if os == "freebsd" or os == "openbsd" then { return 64 }
            return 128
        }
        if arch == "alpha" then {
            if os == "netbsd" or os == "openbsd" then { return 64 }
            return 128
        }
        if arch == "riscv32" or arch == "riscv32be" or arch == "riscv64" or arch == "riscv64be" or arch == "aarch64" or arch == "aarch64_be" or arch == "s390x" or arch == "mips64" or arch == "mips64el" or arch == "sparc" or arch == "sparc64" or arch == "wasm32" or arch == "wasm64" or arch == "loongarch32" or arch == "loongarch64" or arch == "ve" then { return 128 }
        return 64
    }
    return 32
}

function zigtarget_c_type_byte_size(arch: string, ctype: string, os: string = "linux", abi: string = "musl") -> integer {
    let bits = zigtarget_c_type_bit_size(arch, ctype, os, abi)
    if ctype == "longdouble" then {
        if bits == 32 then { return 4 }
        if bits == 64 then { return 8 }
        if bits == 128 then { return 16 }
        if bits == 80 then {
            let align = zigtarget_c_type_alignment(arch, ctype, os, abi)
            return ((10 + align - 1) / align) * align
        }
    }
    return bits / 8
}

function zigtarget_c_type_alignment(arch: string, ctype: string, os: string = "linux", abi: string = "musl") -> integer {
    let mutable mut_t = ctype
    if ctype == "long long" then { mut_t = "longlong" }
    if ctype == "unsigned long long" then { mut_t = "ulonglong" }
    if arch == "avr" or arch == "ez80" or arch == "spork8" then { return 1 }
    if arch == "x86" then {
        if os == "windows" or os == "uefi" then {
            if mut_t == "longlong" or mut_t == "ulonglong" or mut_t == "double" then { return 8 }
            if mut_t == "longdouble" then {
                if abi == "gnu" then { return 4 }
                return 8
            }
        }
    }
    if arch == "m68k" then {
        if mut_t == "int" or mut_t == "uint" or mut_t == "long" or mut_t == "ulong" then { return 2 }
    }
    if (arch == "wasm32" or arch == "wasm64") and os == "emscripten" and mut_t == "longdouble" then { return 8 }
    let bits = zigtarget_c_type_bit_size(arch, mut_t, os, abi)
    let mutable mut_bytes = (bits + 7) / 8
    let mutable mut_pow = 1
    while mut_pow < mut_bytes { mut_pow = mut_pow * 2 }
    let mutable mut_max = 16
    if arch == "msp430" or arch == "x86_16" then { mut_max = 2 }
    else if arch == "arc" or arch == "arceb" or arch == "csky" or arch == "kalimba" or arch == "microblaze" or arch == "microblazeel" or arch == "or1k" or arch == "propeller" or arch == "sh" or arch == "sheb" or arch == "x86" or arch == "xcore" then { mut_max = 4 }
    else if arch == "amdgcn" or arch == "arm" or arch == "armeb" or arch == "bpfeb" or arch == "bpfel" or arch == "hexagon" or arch == "hppa" or arch == "lanai" or arch == "m68k" or arch == "m88k" or arch == "mips" or arch == "mipsel" or arch == "nvptx" or arch == "nvptx64" or arch == "s390x" or arch == "sparc" or arch == "thumb" or arch == "thumbeb" or arch == "xtensa" or arch == "xtensaeb" then { mut_max = 8 }
    if mut_pow > mut_max then { mut_pow = mut_max }
    return mut_pow
}

function zigtarget_c_char_signedness(arch: string, os: string = "") -> string {
    if os == "driverkit" or os == "ios" or os == "maccatalyst" or os == "macos" or os == "tvos" or os == "visionos" or os == "watchos" or os == "windows" or os == "uefi" or os == "ps3" or os == "vita" then { return "signed" }
    if os == "opengl" then { return "signed" }
    if arch == "aarch64" or arch == "aarch64_be" or arch == "arm" or arch == "armeb" or arch == "arc" or arch == "arceb" or arch == "csky" or arch == "ez80" or arch == "hexagon" or arch == "msp430" or arch == "powerpc" or arch == "powerpcle" or arch == "powerpc64" or arch == "powerpc64le" or arch == "propeller" or arch == "s390x" or arch == "riscv32" or arch == "riscv32be" or arch == "riscv64" or arch == "riscv64be" or arch == "thumb" or arch == "thumbeb" or arch == "xcore" or arch == "xtensa" or arch == "xtensaeb" then { return "unsigned" }
    return "signed"
}

function zigtarget_c_max_int_alignment(arch: string, os: string = "linux") -> integer {
    if arch == "avr" or arch == "ez80" or arch == "spork8" then { return 1 }
    if arch == "msp430" or arch == "x86_16" then { return 2 }
    if arch == "arc" or arch == "arceb" or arch == "csky" or arch == "kalimba" or arch == "microblaze" or arch == "microblazeel" or arch == "or1k" or arch == "propeller" or arch == "sh" or arch == "sheb" or arch == "xcore" then { return 4 }
    if arch == "x86" then {
        if os == "windows" or os == "uefi" then { return 8 }
        return 4
    }
    if arch == "arm" or arch == "armeb" or arch == "hexagon" or arch == "hppa" or arch == "lanai" or arch == "loongarch32" or arch == "m68k" or arch == "m88k" or arch == "mips" or arch == "mipsel" or arch == "powerpc" or arch == "powerpcle" or arch == "riscv32" or arch == "riscv32be" or arch == "s390x" or arch == "sparc" or arch == "thumb" or arch == "thumbeb" or arch == "xtensa" or arch == "xtensaeb" then { return 8 }
    if arch == "aarch64" or arch == "aarch64_be" or arch == "alpha" or arch == "amdgcn" or arch == "bpfel" or arch == "bpfeb" or arch == "hppa64" or arch == "kvx" or arch == "loongarch64" or arch == "mips64" or arch == "mips64el" or arch == "nvptx" or arch == "nvptx64" or arch == "powerpc64" or arch == "powerpc64le" or arch == "riscv64" or arch == "riscv64be" or arch == "sparc64" or arch == "spirv32" or arch == "spirv64" or arch == "ve" or arch == "wasm32" or arch == "wasm64" or arch == "x86_64" then { return 16 }
    return 8
}

function zigtarget_parse_uint(text: string) -> integer {
    if text.length() == 0 then { return -1 }
    let mutable value = 0
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        if code < 48 or code > 57 then { return -1 }
        value = value * 10 + (code - 48)
        i += 1
    }
    return value
}
function zigtarget_parse_semver(text: string) -> ZigSemanticVersion {
    let parts = strings.split(text, ".")
    let mutable major = 0
    let mutable minor = 0
    let mutable patch = 0
    if parts.length() > 0 then { major = zigtarget_parse_uint(parts[0]) }
    if parts.length() > 1 then { minor = zigtarget_parse_uint(parts[1]) }
    if parts.length() > 2 then { patch = zigtarget_parse_uint(parts[2]) }
    return ZigSemanticVersion(major: major, minor: minor, patch: patch)
}
function zigtarget_semver_compare(a: ZigSemanticVersion, b: ZigSemanticVersion) -> integer {
    if a.major != b.major then { if a.major < b.major then { return -1 } else { return 1 } }
    if a.minor != b.minor then { if a.minor < b.minor then { return -1 } else { return 1 } }
    if a.patch != b.patch then { if a.patch < b.patch then { return -1 } else { return 1 } }
    return 0
}
function zigtarget_version_compare_less(first: string, second: string) -> boolean {
    return zigtarget_semver_compare(zigtarget_parse_semver(first), zigtarget_parse_semver(second)) < 0
}
function zigtarget_range_includes_version(minimum: string, maximum: string, has_min: boolean, has_max: boolean, version: string) -> boolean {
    if has_min and zigtarget_version_compare_less(version, minimum) then { return false }
    if has_max and zigtarget_version_compare_less(maximum, version) then { return false }
    return true
}
function zigtarget_range_is_at_least(minimum: string, has_min: boolean, version: string) -> boolean {
    if not has_min then { return true }
    return not zigtarget_version_compare_less(version, minimum)
}
function zigtarget_os_is_at_least(os: string, version: string, minimum: string) -> boolean {
    return not zigtarget_version_compare_less(version, minimum)
}
function zigtarget_os_version_range(os: string, minimum: string, maximum: string) -> ZigOsVersionRange {
    return ZigOsVersionRange(minimum: minimum, maximum: maximum, has_minimum: minimum.length() > 0, has_maximum: maximum.length() > 0)
}
function zigtarget_linux_version_range_includes(minimum: string, maximum: string, version: string) -> boolean {
    return zigtarget_range_includes_version(minimum, maximum, minimum.length() > 0, maximum.length() > 0, version)
}
function zigtarget_linux_version_range_is_at_least(minimum: string, version: string) -> boolean {
    return not zigtarget_version_compare_less(version, minimum)
}
function zigtarget_hurd_version_range_includes(minimum: string, maximum: string, version: string) -> boolean {
    return zigtarget_range_includes_version(minimum, maximum, minimum.length() > 0, maximum.length() > 0, version)
}
function zigtarget_hurd_version_range_is_at_least(minimum: string, version: string) -> boolean {
    return not zigtarget_version_compare_less(version, minimum)
}
function zigtarget_windows_version_parse(text: string) -> ZigWindowsVersion {
    let parts = strings.split(text, ".")
    let mutable major = 0
    let mutable minor = 0
    let mutable build = 0
    if parts.length() > 0 then { major = zigtarget_parse_uint(parts[0]) }
    if parts.length() > 1 then { minor = zigtarget_parse_uint(parts[1]) }
    if parts.length() > 2 then { build = zigtarget_parse_uint(parts[2]) }
    return ZigWindowsVersion(major: major, minor: minor, build: build)
}
function zigtarget_windows_version_format(version: ZigWindowsVersion) -> string {
    return format.integer(version.major) + "." + format.integer(version.minor) + "." + format.integer(version.build)
}
function zigtarget_windows_version_is_at_least(version: ZigWindowsVersion, minimum: ZigWindowsVersion) -> boolean {
    if version.major != minimum.major then { return version.major > minimum.major }
    if version.minor != minimum.minor then { return version.minor > minimum.minor }
    return version.build >= minimum.build
}
function zigtarget_windows_range_includes(minimum: ZigWindowsVersion, maximum: ZigWindowsVersion, version: ZigWindowsVersion) -> boolean {
    return zigtarget_windows_version_is_at_least(version, minimum) and zigtarget_windows_version_is_at_least(maximum, version)
}
function zigtarget_windows_range_is_at_least(minimum: ZigWindowsVersion, version: ZigWindowsVersion) -> boolean {
    return zigtarget_windows_version_is_at_least(version, minimum)
}
function zigtarget_dynamic_linker_get(os: string, arch: string) -> string {
    if zigtarget_os_is_darwin(os) then {
        if arch == "aarch64" or arch == "x86_64" then { return "/usr/lib/dyld" }
        return ""
    }
    if os == "linux" then {
        if arch == "x86_64" then { return "/lib64/ld-linux-x86-64.so.2" }
        if arch == "aarch64" then { return "/lib/ld-linux-aarch64.so.1" }
        if arch == "x86" then { return "/lib/ld-linux.so.2" }
        if arch == "riscv64" then { return "/lib/ld-linux-riscv64-lp64d.so.1" }
        if arch == "riscv32" then { return "/lib/ld-linux-riscv32-ilp32d.so.1" }
        if arch == "powerpc64le" then { return "/lib64/ld64.so.2" }
        if arch == "powerpc64" then { return "/lib64/ld64.so.1" }
        if arch == "s390x" then { return "/lib/ld64.so.1" }
        if arch == "sparc64" then { return "/lib64/ld-linux.so.2" }
        if arch == "sparc" or arch == "alpha" then { return "/lib/ld-linux.so.2" }
        if arch == "loongarch64" then { return "/lib64/ld-linux-loongarch-lp64d.so.1" }
        if arch == "mips" or arch == "mipsel" then { return "/lib/ld.so.1" }
        if arch == "mips64" or arch == "mips64el" then { return "/lib64/ld.so.1" }
        return ""
    }
    if os == "serenity" then {
        if arch == "aarch64" or arch == "riscv64" or arch == "x86_64" then { return "/usr/lib/Loader.so" }
        return ""
    }
    if os == "dragonfly" then {
        if arch == "x86_64" then { return "/libexec/ld-elf.so.2" }
        return ""
    }
    if os == "freebsd" then {
        if arch == "arm" or arch == "aarch64" or arch == "powerpc" or arch == "powerpc64" or arch == "powerpc64le" or arch == "riscv64" or arch == "x86" or arch == "x86_64" then { return "/libexec/ld-elf.so.1" }
        return ""
    }
    if os == "netbsd" then {
        if arch == "alpha" or arch == "arm" or arch == "armeb" or arch == "aarch64" or arch == "aarch64_be" or arch == "hppa" or arch == "m68k" or arch == "mips" or arch == "mipsel" or arch == "mips64" or arch == "mips64el" or arch == "powerpc" or arch == "riscv32" or arch == "riscv64" or arch == "sh" or arch == "sheb" or arch == "sparc" or arch == "sparc64" or arch == "x86" or arch == "x86_64" then { return "/libexec/ld.elf_so" }
        return ""
    }
    if os == "openbsd" then {
        if arch == "alpha" or arch == "arm" or arch == "aarch64" or arch == "hppa" or arch == "m88k" or arch == "mips64" or arch == "mips64el" or arch == "powerpc" or arch == "powerpc64" or arch == "riscv64" or arch == "sh" or arch == "sparc64" or arch == "x86" or arch == "x86_64" then { return "/usr/libexec/ld.so" }
        return ""
    }
    return ""
}

function zigtarget_dynamic_linker_init(path: string) -> ZigDynamicLinker { return ZigDynamicLinker(kind: "path", path: path) }
function zigtarget_dynamic_linker_none() -> ZigDynamicLinker { return ZigDynamicLinker(kind: "none", path: "") }
function zigtarget_dynamic_linker_standard(os: string, arch: string) -> ZigDynamicLinker { return ZigDynamicLinker(kind: "path", path: zigtarget_dynamic_linker_get(os, arch)) }
function zigtarget_dynamic_linker_kind(linker: ZigDynamicLinker) -> string { return linker.kind }
function zigtarget_dynamic_linker_eql(first: ZigDynamicLinker, second: ZigDynamicLinker) -> boolean { return first.kind == second.kind and first.path == second.path }
function zigtarget_dynamic_linker_set(path: string) -> ZigDynamicLinker { return ZigDynamicLinker(kind: "path", path: path) }
function zigtarget_query_parse(triple: string) -> ZigTargetQuery {
    let parts = strings.split(triple, "-")
    let mutable arch = "native"
    let mutable os = "native"
    let mutable abi = "none"
    if parts.length() > 0 then { arch = parts[0] }
    if parts.length() > 1 then { os = parts[1] }
    if parts.length() > 2 then { abi = parts[2] }
    return ZigTargetQuery(arch: arch, os: os, abi: abi, cpu_model: "baseline", os_version_min: "", os_version_max: "", glibc_version: "")
}
function zigtarget_query_zig_triple(query: ZigTargetQuery) -> string {
    if query.arch == "native" and query.os == "native" and query.abi == "none" then { return "native" }
    return query.arch + "-" + query.os + "-" + query.abi
}
function zigtarget_query_eql(first: ZigTargetQuery, second: ZigTargetQuery) -> boolean {
    return first.arch == second.arch and first.os == second.os and first.abi == second.abi and first.cpu_model == second.cpu_model and first.os_version_min == second.os_version_min and first.os_version_max == second.os_version_max and first.glibc_version == second.glibc_version
}
function zigtarget_query_parse_cpu_arch(text: string) -> string { return text }
function zigtarget_query_parse_version(text: string) -> ZigSemanticVersion { return zigtarget_parse_semver(text) }
function zigtarget_query_serialize_cpu(query: ZigTargetQuery) -> string {
    let mutable out = query.arch
    if query.cpu_model.length() > 0 and query.cpu_model != "baseline" then { out = out + "-" + query.cpu_model }
    return out
}
function zigtarget_query_serialize_cpu_alloc(query: ZigTargetQuery) -> string { return zigtarget_query_serialize_cpu(query) }
function zigtarget_query_alloc_description(query: ZigTargetQuery) -> string { return zigtarget_query_zig_triple(query) }
function zigtarget_query_is_native_triple(query: ZigTargetQuery) -> boolean { return query.arch == "native" and query.os == "native" }
function zigtarget_query_is_native_cpu(query: ZigTargetQuery) -> boolean { return query.arch == "native" }
function zigtarget_query_is_native_os(query: ZigTargetQuery) -> boolean { return query.os == "native" }
function zigtarget_query_is_native_abi(query: ZigTargetQuery) -> boolean { return query.abi == "none" or query.abi == "native" }
function zigtarget_query_is_native(query: ZigTargetQuery) -> boolean {
    return zigtarget_query_is_native_triple(query) and zigtarget_query_is_native_cpu(query) and zigtarget_query_is_native_os(query) and zigtarget_query_is_native_abi(query)
}
function zigtarget_query_can_detect_libc(query: ZigTargetQuery) -> boolean { return query.os == "linux" or query.os == "freebsd" }
function zigtarget_query_set_gnu_libc_version(mutable query: ZigTargetQuery, version: string) { query.glibc_version = version }
function zigtarget_query_from_target(arch: string, os: string, abi: string) -> ZigTargetQuery {
    return ZigTargetQuery(arch: arch, os: os, abi: abi, cpu_model: "baseline", os_version_min: "", os_version_max: "", glibc_version: "")
}
function zigtarget_query_cpu_model_eql(first: string, second: string) -> boolean { return first == second }
function zigtarget_query_os_version_eql(first: string, second: string) -> boolean { return first == second }
function zigtarget_query_os_version_eql_opt(first: string, second: string) -> boolean { return first == second }
function zigtarget_default_version_range(os: string, arch: string, abi: string) -> ZigTargetOs { return ZigTargetOs(tag: os, version: "") }
function zigtarget_version_range_tag(os: string) -> string {
    if os == "linux" or os == "freebsd" or os == "netbsd" or os == "openbsd" or os == "dragonfly" then { return "semver" }
    if os == "windows" then { return "windows" }
    return "none"
}
function zigtarget_os_version_range_default(os: string, arch: string, abi: string) -> ZigOsVersionRange {
    return ZigOsVersionRange(minimum: "", maximum: "", has_minimum: false, has_maximum: false)
}
function zigtarget_os_tag_gnu_libc_version(version: string) -> ZigSemanticVersion { return zigtarget_parse_semver(version) }
function zigtarget_to_elf_machine(arch: string) -> integer {
    if arch == "aarch64" or arch == "aarch64_be" then { return 183 }
    if arch == "alpha" then { return 36902 }
    if arch == "amdgcn" then { return 224 }
    if arch == "arc" or arch == "arceb" then { return 195 }
    if arch == "arm" or arch == "armeb" or arch == "thumb" or arch == "thumbeb" then { return 40 }
    if arch == "avr" then { return 83 }
    if arch == "bpfeb" or arch == "bpfel" then { return 247 }
    if arch == "csky" then { return 252 }
    if arch == "ez80" then { return 220 }
    if arch == "hexagon" then { return 164 }
    if arch == "hppa" or arch == "hppa64" then { return 15 }
    if arch == "kalimba" then { return 219 }
    if arch == "kvx" then { return 256 }
    if arch == "lanai" then { return 244 }
    if arch == "loongarch32" or arch == "loongarch64" then { return 258 }
    if arch == "m68k" then { return 4 }
    if arch == "m88k" then { return 5 }
    if arch == "microblaze" or arch == "microblazeel" then { return 189 }
    if arch == "mips" or arch == "mipsel" or arch == "mips64" or arch == "mips64el" then { return 8 }
    if arch == "msp430" then { return 105 }
    if arch == "or1k" then { return 92 }
    if arch == "powerpc" or arch == "powerpcle" then { return 20 }
    if arch == "powerpc64" or arch == "powerpc64le" then { return 21 }
    if arch == "propeller" then { return 20594 }
    if arch == "riscv32" or arch == "riscv32be" or arch == "riscv64" or arch == "riscv64be" then { return 243 }
    if arch == "s390x" then { return 22 }
    if arch == "sh" or arch == "sheb" then { return 42 }
    if arch == "sparc" then { return 2 }
    if arch == "sparc64" then { return 43 }
    if arch == "ve" then { return 251 }
    if arch == "x86" or arch == "x86_16" then { return 3 }
    if arch == "x86_64" then { return 62 }
    if arch == "xcore" then { return 203 }
    if arch == "xtensa" or arch == "xtensaeb" then { return 94 }
    return 0
}

function zigtarget_to_coff_machine(arch: string) -> integer {
    if arch == "alpha" then { return 0x284 }
    if arch == "arm" then { return 0x1c0 }
    if arch == "thumb" then { return 0x1c4 }
    if arch == "aarch64" then { return 0xaa64 }
    if arch == "loongarch32" then { return 0x6232 }
    if arch == "loongarch64" then { return 0x6264 }
    if arch == "mips" then { return 0x160 }
    if arch == "mipsel" then { return 0x162 }
    if arch == "mips64el" then { return 0x166 }
    if arch == "powerpcle" then { return 0x1f0 }
    if arch == "riscv32" then { return 0x5032 }
    if arch == "riscv64" then { return 0x5064 }
    if arch == "sh" then { return 0x1a2 }
    if arch == "x86" or arch == "x86_16" then { return 0x14c }
    if arch == "x86_64" then { return 0x8664 }
    return 0
}

function zigtarget_arch_cpu_models(arch: string) -> [string] { return zigtarget_all_cpu_models(arch) }
function zigtarget_arch_all_features(arch: string) -> [string] { return zigtarget_all_features(arch) }
function zigtarget_address_space_context() -> string { return "" }

function zigtarget_windows_version_latest() -> ZigWindowsVersion { return ZigWindowsVersion(major: 10, minor: 0, build: 26100) }
function zigtarget_windows_version_known_win10_build_numbers() -> [integer] {
    return [10240, 10586, 14393, 15063, 16299, 17134, 17763, 18362, 18363, 19041, 19042, 19043, 19044, 19045, 22000, 22621, 22631]
}
function zigtarget_supports_address_space(arch: string, address_space: string) -> boolean {
    if address_space == "generic" or address_space == "global" or address_space == "constant" or address_space == "local" or address_space == "shared" then { return true }
    if address_space == "fs" or address_space == "gs" or address_space == "ss" then { return arch == "x86" or arch == "x86_16" or arch == "x86_64" }
    if address_space == "far" then { return arch == "x86_16" }
    if address_space == "flash" or address_space == "flash1" or address_space == "flash2" or address_space == "flash3" or address_space == "flash4" or address_space == "flash5" then { return arch == "avr" }
    if address_space == "cog" or address_space == "hub" or address_space == "lut" then { return arch == "propeller" }
    return false
}

// Transitive feature dependency resolution: `deps` holds entries of the form
// "feature:dependency" (both names from the architecture feature table).
function zigtarget_feature_set_populate_dependencies(features: [string], deps: [string]) -> [string] {
    let mutable out = zigtarget_feature_set(features)
    let mutable changed = true
    while changed {
        changed = false
        let mutable i = 0
        while i < deps.length() {
            let entry = deps[i]
            let sep = strings.find(entry, ":")
            let mutable name = entry
            let mutable dep = ""
            when sep is {
                Option.some(value: pos) => {
                    name = entry[from 0 until pos]
                    dep = entry[from pos + 1 until entry.length()]
                }
                Option.none => { }
            }
            if zigtarget_feature_set_has(out, name) and not zigtarget_feature_set_has(out, dep) then {
                out.push(dep)
                changed = true
            }
            i = i + 1
        }
    }
    return out
}
