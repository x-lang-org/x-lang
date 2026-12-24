// X standard library: Zig language-level type and calling-convention descriptors (module ziglang)
//
// Declarations and helpers mirroring std.lang: enum choices generated from
// Zig 0.17.1 lang.zig tags, records for type/options structures, and real
// helpers for optimize modes, endianness, calling conventions and panic.

module ziglang

import strings
import testing
import zigtarget

choice AddressSpace {
    generic,
    gs,
    fs,
    ss,
    far,
    global,
    constant,
    param,
    shared,
    local,
    private,
    input,
    output,
    uniform,
    push_constant,
    storage_buffer,
    physical_storage_buffer,
    flash,
    flash1,
    flash2,
    flash3,
    flash4,
    flash5,
    cog,
    hub,
    lut,
    externref,
    funcref,
}
choice AtomicOrder {
    unordered,
    monotonic,
    acquire,
    release,
    acq_rel,
    seq_cst,
}
choice BranchHint {
    none,
    likely,
    unlikely,
    cold,
    unpredictable,
}
choice CallModifier {
    auto,
    never_tail,
    never_inline,
    no_suspend,
    always_tail,
    always_inline,
    compile_time,
}
choice CodeModel {
    default,
    extreme,
    kernel,
    large,
    medany,
    medium,
    medlow,
    medmid,
    normal,
    small,
    tiny,
}
choice CompilerBackend {
    other,
    stage1,
    stage2_llvm,
    stage2_c,
    stage2_wasm,
    stage2_arm,
    stage2_x86_64,
    stage2_aarch64,
    stage2_x86,
    stage2_riscv64,
    stage2_sparc64,
    stage2_spirv,
    stage2_powerpc,
    stage2_loongarch,
    zsf_spork8,
}
choice Endian {
    big,
    little,
}
choice FloatMode {
    strict,
    optimized,
}
choice GlobalLinkage {
    strong,
    weak,
}
choice LinkMode {
    static,
    dynamic,
}
choice Optimize {
    debug,
    safe,
    fast,
    small,
}
choice Signedness {
    signed,
    unsigned,
}
choice SymbolVisibility {
    default,
    hidden,
    protected,
}
choice UnwindTables {
    none,
    sync,
    async,
}
choice WasiExecModel {
    command,
    reactor,
}
choice CallingConventionTag {
    auto,
    async,
    naked,
    inline,
    x86_64_sysv,
    x86_64_x32,
    x86_64_win,
    x86_64_regcall_v3_sysv,
    x86_64_regcall_v4_win,
    x86_64_vectorcall,
    x86_64_interrupt,
    x86_64_preserve_none,
    x86_sysv,
    x86_win,
    x86_mingw,
    x86_stdcall,
    x86_fastcall,
    x86_thiscall,
    x86_thiscall_mingw,
    x86_regcall_v3,
    x86_regcall_v4_win,
    x86_vectorcall,
    x86_interrupt,
    x86_16_cdecl,
    x86_16_stdcall,
    x86_16_regparmcall,
    x86_16_interrupt,
    aarch64_aapcs,
    aarch64_aapcs_darwin,
    aarch64_aapcs_win,
    aarch64_vfabi,
    aarch64_vfabi_sve,
    aarch64_preserve_none,
    alpha_osf,
    arm_aapcs,
    arm_aapcs_vfp,
    arm_interrupt,
    mips64_n64,
    mips64_n32,
    mips64_interrupt,
    mips_o32,
    mips_interrupt,
    riscv64_lp64,
    riscv64_lp64_v,
    riscv64_interrupt,
    riscv32_ilp32,
    riscv32_ilp32_v,
    riscv32_interrupt,
    sparc64_sysv,
    sparc_sysv,
    powerpc64_elf,
    powerpc64_elf_altivec,
    powerpc64_elf_v2,
    powerpc_sysv,
    powerpc_sysv_altivec,
    powerpc_aix,
    powerpc_aix_altivec,
    wasm_mvp,
    arc_sysv,
    arc_interrupt,
    avr_gnu,
    avr_builtin,
    avr_signal,
    avr_interrupt,
    bpf_std,
    csky_sysv,
    csky_interrupt,
    hexagon_sysv,
    hexagon_sysv_hvx,
    hppa_elf,
    hppa64_elf,
    kvx_lp64,
    kvx_ilp32,
    lanai_sysv,
    loongarch64_lp64,
    loongarch32_ilp32,
    m68k_sysv,
    m68k_gnu,
    m68k_rtd,
    m68k_interrupt,
    m88k_sysv,
    microblaze_std,
    microblaze_interrupt,
    msp430_eabi,
    msp430_interrupt,
    or1k_sysv,
    propeller_sysv,
    s390x_sysv,
    s390x_sysv_vx,
    sh_gnu,
    sh_renesas,
    sh_interrupt,
    ve_sysv,
    xcore_xs1,
    xcore_xs2,
    xtensa_call0,
    xtensa_windowed,
    amdgcn_device,
    amdgcn_kernel,
    amdgcn_cs,
    nvptx_device,
    nvptx_kernel,
    spirv_device,
    spirv_vertex,
    spirv_kernel,
    spirv_fragment,
    spirv_task,
    spirv_mesh,
    ez80_cet,
    ez80_tiflags,
    spork8,
}

alias ZigAtomicRmwOp = string
alias ZigReduceOp = string
alias ZigOutputMode = string
alias ZigTypeId = string
alias ZigOptimizeMode = string
alias ZigVaList = string
alias ZigExternDecoration = string
alias ZigExternRelocation = string
alias ZigFieldAttributes = string
alias ZigContainerLayout = string
alias ZigPointerSize = string
alias ZigCallingConventionOptions = string
alias ZigAssemblyClobbers = string

record ZigCallingConvention {
    tag: string,
    incoming_stack_alignment: integer,
}

record ZigSourceLocation {
    file: string,
    line: integer,
    column: integer,
}

record ZigStackTrace {
    frames: [string],
}

record ZigExportOptions {
    name: string,
    linkage: string,
    visibility: string,
}

record ZigExternOptions {
    name: string,
    library_name: string,
    linkage: string,
    decoration: string,
    relocation: string,
}

record ZigPrefetchOptions {
    rw: string,
    locality: integer,
    cache: string,
}

record ZigLangType {
    tag: string,
}

record ZigTypeArray {
    elem: ZigLangType,
    len: integer,
    sentinel: Option<string>,
}

record ZigTypePointer {
    size: string,
    sentinel: Option<string>,
    alignment: integer,
    address_space: string,
    attributes: string,
}

record ZigTypeFn {
    calling_convention: ZigCallingConvention,
    return_type: ZigLangType,
    params: [string],
    attributes: string,
}

record ZigTypeStruct {
    layout: string,
    fields: [string],
    field_attributes: string,
}

record ZigTypeUnion {
    layout: string,
    fields: [string],
}

record ZigTypeEnum {
    tag_type: string,
    fields: [string],
    mode: string,
}

record ZigTypeErrorSet {
    errors: [string],
}

record ZigTypeErrorUnion {
    payload: ZigLangType,
    error_set: ZigLangType,
}

record ZigTypeFloat {
    bits: integer,
}

record ZigTypeInt {
    signedness: string,
    bits: integer,
}

record ZigTypeOptional {
    child: ZigLangType,
}

record ZigTypeOpaque {
    name: string,
}

record ZigTypeVector {
    len: integer,
    child: ZigLangType,
}

record ZigTypeFrame {
    stack_alignment: integer,
}

record ZigTypeSpirv {
    address_space: string,
}

record ZigTypeSpirvImage {
    format: string,
    dimensionality: string,
    depth: string,
    arrayed: boolean,
    sampled: boolean,
    access: string,
    usage: string,
}

record ZigX86RegparmOptions {
    in_regs: integer,
    out_regs: integer,
}

record ZigTestFn {
    name: string,
    func: string,
    linkage: string,
}

record ZigAssembly {
    source: string,
    clobbers: string,
}


function ziglang_optimize_from_string(text: string) -> Option<string> {
    if text == "Debug" or text == "debug" then { return Option.some(value: "debug") }
    if text == "ReleaseSafe" or text == "safe" then { return Option.some(value: "safe") }
    if text == "ReleaseFast" or text == "fast" then { return Option.some(value: "fast") }
    if text == "ReleaseSmall" or text == "small" then { return Option.some(value: "small") }
    return Option.none
}

function ziglang_optimize_runtime_safety(mode: string) -> boolean {
    return mode == "debug" or mode == "safe"
}

function ziglang_endian_native() -> string { return "little" }
function ziglang_endian_foreign() -> string { return "big" }

function ziglang_calling_convention(tag: string) -> ZigCallingConvention {
    return ZigCallingConvention(tag: tag, incoming_stack_alignment: 0)
}

function ziglang_calling_convention_c(arch: string) -> ZigCallingConvention {
    if arch == "x86_64" then { return ziglang_calling_convention("x86_64_sysv") }
    if arch == "x86" then { return ziglang_calling_convention("x86_sysv") }
    if arch == "aarch64" or arch == "aarch64_be" then { return ziglang_calling_convention("aarch64_aapcs") }
    if arch == "arm" or arch == "thumb" then { return ziglang_calling_convention("arm_aapcs") }
    if arch == "riscv64" then { return ziglang_calling_convention("riscv64_lp64") }
    if arch == "riscv32" then { return ziglang_calling_convention("riscv32_ilp32") }
    if arch == "wasm32" or arch == "wasm64" then { return ziglang_calling_convention("wasm_mvp") }
    return ziglang_calling_convention("auto")
}

function ziglang_calling_convention_winapi(arch: string) -> ZigCallingConvention {
    if arch == "x86_64" then { return ziglang_calling_convention("x86_64_win") }
    if arch == "x86" then { return ziglang_calling_convention("x86_stdcall") }
    if arch == "aarch64" or arch == "aarch64_be" then { return ziglang_calling_convention("aarch64_aapcs_win") }
    if arch == "thumb" then { return ziglang_calling_convention("arm_aapcs_vfp") }
    return ziglang_calling_convention("auto")
}

function ziglang_calling_convention_kernel(arch: string) -> ZigCallingConvention {
    if arch == "amdgcn" then { return ziglang_calling_convention("amdgcn_kernel") }
    if arch == "nvptx" or arch == "nvptx64" then { return ziglang_calling_convention("nvptx_kernel") }
    if arch == "spirv32" or arch == "spirv64" then { return ziglang_calling_convention("spirv_kernel") }
    return ziglang_calling_convention("auto")
}

function ziglang_calling_convention_eql(first: ZigCallingConvention, second: ZigCallingConvention) -> boolean {
    return first.tag == second.tag and first.incoming_stack_alignment == second.incoming_stack_alignment
}

function ziglang_calling_convention_with_stack_align(cc: ZigCallingConvention, alignment: integer) -> ZigCallingConvention {
    return ZigCallingConvention(tag: cc.tag, incoming_stack_alignment: alignment)
}

function ziglang_calling_convention_archs(cc: ZigCallingConvention) -> [string] {
    return zigtarget.arch_from_calling_convention(cc.tag)
}

function ziglang_source_location(file: string, line: integer, column: integer) -> ZigSourceLocation {
    return ZigSourceLocation(file: file, line: line, column: column)
}

function ziglang_panic(message: string) {
    testing.fail(message)
}

function ziglang_type_tag() -> ZigLangType { return ZigLangType(tag: "type") }
function ziglang_type_void() -> ZigLangType { return ZigLangType(tag: "void") }
function ziglang_type_bool() -> ZigLangType { return ZigLangType(tag: "bool") }
