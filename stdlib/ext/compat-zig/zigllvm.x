// X standard library: LLVM IR textual builder subset (module zigllvm)
//
// Pure-X textual LLVM IR builder mirroring the usable shape of
// std.zig.llvm.Builder: type constructors, constants, globals/functions,
// instruction emission points, string table and metadata/debug helpers.
// Emitted modules are plain LLVM IR assembly text, not binary bitcode.

module zigllvm

import bytes
import format
import strings
import filesystem
import errors
import lists

record ZigLlvmBuilder {
    module_name: string,
    lines: [string],
    types: [string],
    constants: [string],
    globals: [string],
    functions: [string],
    metadata: [string],
    strings: [string],
    next_value: integer,
}

record ZigLlvmAddrSpace { value: integer }
record ZigLlvmAlias { value: string }
record ZigLlvmAlignment { value: string }
record ZigLlvmAtomicOrdering { value: string }
record ZigLlvmAttribute { value: string }
record ZigLlvmAttributes { value: string }
record ZigLlvmBinaryOpcode { value: string }
record ZigLlvmCallConv { value: string }
record ZigLlvmCastOpcode { value: string }
record ZigLlvmCmpPredicate { value: string }
record ZigLlvmConstant { value: string }
record ZigLlvmDataLayout { value: string }
record ZigLlvmDebugLocation { value: string }
record ZigLlvmDllStorageClass { value: string }
record ZigLlvmExternallyInitialized { value: string }
record ZigLlvmFastMath { value: string }
record ZigLlvmFastMathKind { value: string }
record ZigLlvmFloatCondition { value: string }
record ZigLlvmFunction { value: string }
record ZigLlvmFunctionAttributes { value: string }
record ZigLlvmGlobal { value: string }
record ZigLlvmIntegerCondition { value: string }
record ZigLlvmIntrinsic { value: string }
record ZigLlvmLinkage { value: string }
record ZigLlvmMemoryAccessKind { value: string }
record ZigLlvmMetadata { value: string }
record ZigLlvmMutability { value: string }
record ZigLlvmOptions { value: string }
record ZigLlvmPreemption { value: string }
record ZigLlvmProducer { value: string }
record ZigLlvmString { value: string }
record ZigLlvmStrtabString { value: string }
record ZigLlvmSyncScope { value: string }
record ZigLlvmThreadLocal { value: string }
record ZigLlvmType { value: string }
record ZigLlvmUnnamedAddr { value: string }
record ZigLlvmValue { value: string }
record ZigLlvmVariable { value: string }
record ZigLlvmVisibility { value: string }
record ZigLlvmWipFunction { value: string }

choice ZigLlvmFpClass { all, inf, nan, ninf, nnorm, norm, nsub, nzero, pinf, pnorm, psub, pzero, qnan, snan, sub, zero }
choice ZigLlvmLinkageKind { private, internal, weak, weak_odr, linkonce, linkonce_odr, available_externally, appending, common, extern_weak, external }
choice ZigLlvmVisibilityKind { default, hidden, protected }
choice ZigLlvmPreemptionKind { dso_preemptable, dso_local, implicit_dso_local }
choice ZigLlvmDllStorageKind { default, dllimport, dllexport }
choice ZigLlvmThreadLocalKind { default, generaldynamic, localdynamic, initialexec, localexec }
choice ZigLlvmMutabilityKind { global, constant }
choice ZigLlvmUnnamedAddrKind { default, unnamed_addr, local_unnamed_addr }
choice ZigLlvmAtomicOrderingKind { unordered, monotonic, acquire, release, acquire_release, sequentially_consistent }
choice ZigLlvmMemoryAccessKindTag { normal, volatile, atomic }
choice ZigLlvmCallConvKind { default, c, fastcc, coldcc, x86_stdcall, x86_fastcall, x86_thiscall, x86_vectorcall, win64, sysv, aapcs, aapcs_vfp, swiftcc, spir_kernel, spir_func, amdgpu_kernel, amdgpu_hs, amdgpu_vs, amdgpu_gs, amdgpu_ps, amdgpu_cs, amdgpu_gfx, tailcc, ghccc, ccc }
choice ZigLlvmBinaryOp { add, sub, mul, udiv, sdiv, urem, srem, shl, lshr, ashr, and_op, or_op, xor }
choice ZigLlvmCastOp { trunc, zext, sext, fptrunc, fpext, fptoui, fptosi, uitofp, sitofp, ptrtoint, inttoptr, bitcast, addrspacecast }
choice ZigLlvmCmpPred { eq, ne, ugt, uge, ult, ule, sgt, sge, slt, sle, oeq, one, ogt, oge, olt, ole, ord, uno, ueq, une, true_pred, false_pred }

constant ZIGLLVM_ADDRSPACE_X86_GS = 256
constant ZIGLLVM_ADDRSPACE_X86_FS = 257
constant ZIGLLVM_ADDRSPACE_X86_SS = 258
constant ZIGLLVM_ADDRSPACE_X86_PTR32_SPTR = 270
constant ZIGLLVM_ADDRSPACE_X86_PTR32_UPTR = 271
constant ZIGLLVM_ADDRSPACE_X86_PTR64 = 272
constant ZIGLLVM_ADDRSPACE_AVR_DATA = 0
constant ZIGLLVM_ADDRSPACE_AVR_PROGRAM = 1
constant ZIGLLVM_ADDRSPACE_AVR_PROGRAM1 = 2
constant ZIGLLVM_ADDRSPACE_AVR_PROGRAM2 = 3
constant ZIGLLVM_ADDRSPACE_AVR_PROGRAM3 = 4
constant ZIGLLVM_ADDRSPACE_AVR_PROGRAM4 = 5
constant ZIGLLVM_ADDRSPACE_AVR_PROGRAM5 = 6
constant ZIGLLVM_ADDRSPACE_NVPTX_GENERIC = 0
constant ZIGLLVM_ADDRSPACE_NVPTX_GLOBAL = 1
constant ZIGLLVM_ADDRSPACE_NVPTX_CONSTANT = 2
constant ZIGLLVM_ADDRSPACE_NVPTX_SHARED = 3
constant ZIGLLVM_ADDRSPACE_NVPTX_PARAM = 4
constant ZIGLLVM_ADDRSPACE_NVPTX_LOCAL = 5
constant ZIGLLVM_ADDRSPACE_AMDGPU_FLAT = 0
constant ZIGLLVM_ADDRSPACE_AMDGPU_GLOBAL = 1
constant ZIGLLVM_ADDRSPACE_AMDGPU_REGION = 2
constant ZIGLLVM_ADDRSPACE_AMDGPU_LOCAL = 3
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT = 4
constant ZIGLLVM_ADDRSPACE_AMDGPU_PRIVATE = 5
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_32BIT = 6
constant ZIGLLVM_ADDRSPACE_AMDGPU_BUFFER_FAT_POINTER = 7
constant ZIGLLVM_ADDRSPACE_AMDGPU_BUFFER_RESOURCE = 8
constant ZIGLLVM_ADDRSPACE_AMDGPU_BUFFER_STRIDED_POINTER = 9
constant ZIGLLVM_ADDRSPACE_AMDGPU_PARAM_D = 6
constant ZIGLLVM_ADDRSPACE_AMDGPU_PARAM_I = 7
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_0 = 8
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_1 = 9
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_2 = 10
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_3 = 11
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_4 = 12
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_5 = 13
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_6 = 14
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_7 = 15
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_8 = 16
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_9 = 17
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_10 = 18
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_11 = 19
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_12 = 20
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_13 = 21
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_14 = 22
constant ZIGLLVM_ADDRSPACE_AMDGPU_CONSTANT_BUFFER_15 = 23
constant ZIGLLVM_ADDRSPACE_AMDGPU_STREAMOUT_REGISTER = 128
constant ZIGLLVM_ADDRSPACE_SPIRV_FUNCTION = 0
constant ZIGLLVM_ADDRSPACE_SPIRV_CROSS_WORKGROUP = 1
constant ZIGLLVM_ADDRSPACE_SPIRV_UNIFORM_CONSTANT = 2
constant ZIGLLVM_ADDRSPACE_SPIRV_WORKGROUP = 3
constant ZIGLLVM_ADDRSPACE_SPIRV_GENERIC = 4
constant ZIGLLVM_ADDRSPACE_SPIRV_DEVICE_ONLY_INTEL = 5
constant ZIGLLVM_ADDRSPACE_SPIRV_HOST_ONLY_INTEL = 6
constant ZIGLLVM_ADDRSPACE_SPIRV_INPUT = 7
constant ZIGLLVM_ADDRSPACE_WASM_DEFAULT = 0
constant ZIGLLVM_ADDRSPACE_WASM_VARIABLE = 1
constant ZIGLLVM_ADDRSPACE_WASM_EXTERNREF = 10
constant ZIGLLVM_ADDRSPACE_WASM_FUNCREF = 20

function zigllvm_init(module_name: string) -> ZigLlvmBuilder {
    return ZigLlvmBuilder(module_name: module_name, lines: [], types: [], constants: [],
        globals: [], functions: [], metadata: [], strings: [], next_value: 0)
}

function zigllvm_deinit(builder: ZigLlvmBuilder) {
    lists.clear(builder.lines)
    lists.clear(builder.types)
    lists.clear(builder.constants)
    lists.clear(builder.globals)
    lists.clear(builder.functions)
    lists.clear(builder.metadata)
    lists.clear(builder.strings)
}

function zigllvm_clear_and_free(builder: ZigLlvmBuilder) -> ZigLlvmBuilder {
    return zigllvm_init(builder.module_name)
}

function zigllvm_lbrace() -> string {
    let mutable b = new_string_builder()
    b.append_char(123 as character)
    return b.to_string()
}

function zigllvm_rbrace() -> string {
    let mutable b = new_string_builder()
    b.append_char(125 as character)
    return b.to_string()
}

function zigllvm_join(operands: [string]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < operands.length() {
        if i > 0 then { out.append_string(", ") }
        out.append_string(operands[i])
        i = i + 1
    }
    return out.to_string()
}

function zigllvm_print(builder: ZigLlvmBuilder) -> string {
    let mutable out = new_string_builder()
    out.append_string("; ModuleID = '" + builder.module_name + "'\n")
    let mutable i = 0
    while i < builder.types.length() {
        out.append_string(builder.types[i] + "\n")
        i = i + 1
    }
    i = 0
    while i < builder.globals.length() {
        out.append_string(builder.globals[i] + "\n")
        i = i + 1
    }
    i = 0
    while i < builder.functions.length() {
        out.append_string(builder.functions[i] + "\n")
        i = i + 1
    }
    i = 0
    while i < builder.metadata.length() {
        out.append_string(builder.metadata[i] + "\n")
        i = i + 1
    }
    i = 0
    while i < builder.lines.length() {
        out.append_string(builder.lines[i] + "\n")
        i = i + 1
    }
    return out.to_string()
}

function zigllvm_fmt(builder: ZigLlvmBuilder, ignored: string = "") -> string { return zigllvm_print(builder) }

function zigllvm_dump(builder: ZigLlvmBuilder) {
    print(zigllvm_print(builder))
}

function zigllvm_print_to_file(builder: ZigLlvmBuilder, path: string) -> Result<unit, Error> {
    return filesystem.write_text(path, zigllvm_print(builder))
}

function zigllvm_print_to_file_path(builder: ZigLlvmBuilder, path: string) -> Result<unit, Error> {
    return filesystem.write_text(path, zigllvm_print(builder))
}

function zigllvm_eql(a: ZigLlvmBuilder, b: ZigLlvmBuilder) -> boolean {
    return zigllvm_print(a) == zigllvm_print(b)
}

function zigllvm_hash(builder: ZigLlvmBuilder) -> integer {
    let text = zigllvm_print(builder)
    let mutable h = 1469598103934665603
    let mutable i = 0
    while i < text.length() {
        h = (h ^ (text[i] as integer)) * 1099511628211
        i = i + 1
    }
    return h
}

function zigllvm_append_line(mutable builder: ZigLlvmBuilder, text: string) -> string {
    builder.lines.push(text)
    return text
}

function zigllvm_instruction(mutable builder: ZigLlvmBuilder, opcode: string, operands: [string]) -> string {
    let id = builder.next_value
    builder.next_value = id + 1
    let result = "%" + format.integer(id)
    builder.lines.push("  " + result + " = " + opcode + " " + zigllvm_join(operands))
    return result
}

function zigllvm_type_op(builder: ZigLlvmBuilder, kind: string, operands: [string]) -> string {
    if kind == "intType" then {
        if operands.length() == 0 then { return "i32" }
        return "i" + operands[0]
    }
    if kind == "voidType" then { return "void" }
    if kind == "floatType" then { return "float" }
    if kind == "doubleType" then { return "double" }
    if kind == "halfType" then { return "half" }
    if kind == "bfloatType" then { return "bfloat" }
    if kind == "fp128Type" then { return "fp128" }
    if kind == "x86_fp80Type" then { return "x86_fp80" }
    if kind == "ppc_fp128Type" then { return "ppc_fp128" }
    if kind == "ptrType" then { return "ptr" }
    if kind == "opaqueType" then { return "opaque" }
    if kind == "arrayType" then {
        if operands.length() >= 2 then { return "[" + operands[0] + " x " + operands[1] + "]" }
        return "[0 x i8]"
    }
    if kind == "vectorType" then {
        if operands.length() >= 2 then { return "<" + operands[0] + " x " + operands[1] + ">" }
        return "<2 x i32>"
    }
    if kind == "structType" then {
        let mutable out = new_string_builder()
        out.append_string(zigllvm_lbrace() + " ")
        out.append_string(zigllvm_join(operands))
        out.append_string(" " + zigllvm_rbrace())
        return out.to_string()
    }
    if kind == "fnType" then {
        if operands.length() >= 2 then {
            let mutable params = new_string_builder()
            let mutable i = 1
            while i < operands.length() {
                if i > 1 then { params.append_string(", ") }
                params.append_string(operands[i])
                i = i + 1
            }
            return operands[0] + " (" + params.to_string() + ")"
        }
        return "void ()"
    }
    if kind == "namedTypeSetBody" then { return "named type" }
    if kind == "structType" or kind == "structure" then { return zigllvm_lbrace() + " " + zigllvm_join(operands) + " " + zigllvm_rbrace() }
    return zigllvm_join(operands)
}

function zigllvm_const_op(builder: ZigLlvmBuilder, kind: string, operands: [string]) -> string {
    if kind == "nullConst" then { return "null" }
    if kind == "undefConst" then { return "undef" }
    if kind == "poisonConst" then { return "poison" }
    if kind == "noneConst" then { return "none" }
    if kind == "zeroInitConst" then { return "zeroinitializer" }
    if kind == "nanConst" then { return "0x7FF8000000000000" }
    if kind == "intConst" then { return zigllvm_join(operands) }
    if kind == "floatConst" or kind == "doubleConst" or kind == "halfConst" or kind == "bfloatConst" or kind == "fp128Const" or kind == "x86_fp80Const" or kind == "ppc_fp128Const" then {
        return zigllvm_join(operands)
    }
    if kind == "stringConst" then {
        if operands.length() == 0 then { return "c\"\"" }
        return "c\"" + operands[0] + "\""
    }
    if kind == "arrayConst" then { return "[" + zigllvm_join(operands) + "]" }
    if kind == "structConst" then { return zigllvm_lbrace() + zigllvm_join(operands) + zigllvm_rbrace() }
    if kind == "vectorConst" then { return "<" + zigllvm_join(operands) + ">" }
    if kind == "splatConst" then { return "splat (" + zigllvm_join(operands) + ")" }
    if kind == "binConst" then { return "binary(" + zigllvm_join(operands) + ")" }
    if kind == "castConst" then { return "cast(" + zigllvm_join(operands) + ")" }
    if kind == "gepConst" then { return "getelementptr (" + zigllvm_join(operands) + ")" }
    if kind == "convConst" then { return "conv(" + zigllvm_join(operands) + ")" }
    if kind == "asmConst" then { return "asm (" + zigllvm_join(operands) + ")" }
    if kind == "blockAddrConst" then { return "blockaddress(" + zigllvm_join(operands) + ")" }
    if kind == "bigIntConst" then { return zigllvm_join(operands) }
    if kind == "dsoLocalEquivalentConst" then { return "dso_local_equivalent " + zigllvm_join(operands) }
    if kind == "noCfiConst" then { return "no_cfi " + zigllvm_join(operands) }
    return zigllvm_join(operands)
}

function zigllvm_add_named(mutable builder: ZigLlvmBuilder, list_kind: string, name: string, decl: string) -> string {
    let index = builder.globals.length() + builder.functions.length()
    if list_kind == "global" then { builder.globals.push(decl) }
    else if list_kind == "function" then { builder.functions.push(decl) }
    else if list_kind == "variable" then { builder.globals.push(decl) }
    else if list_kind == "alias" then { builder.globals.push(decl) }
    else { builder.lines.push(decl) }
    return format.integer(index)
}

function zigllvm_metadata_op(mutable builder: ZigLlvmBuilder, kind: string, operands: [string]) -> string {
    let id = builder.metadata.length()
    let text = "!" + format.integer(id) + " = !" + kind + "(" + zigllvm_join(operands) + ")"
    builder.metadata.push(text)
    return "!" + format.integer(id)
}

function zigllvm_string_intern(mutable builder: ZigLlvmBuilder, text: string) -> string {
    let mutable found = -1
    let mutable i = 0
    while i < builder.strings.length() {
        if found < 0 and builder.strings[i] == text then { found = i }
        i = i + 1
    }
    if found < 0 then {
        found = builder.strings.length()
        builder.strings.push(text)
    }
    return "@.str." + format.integer(found)
}

function zigllvm_find_in(items: [string], needle: string) -> integer {
    let mutable i = 0
    while i < items.length() {
        if strings.contains(items[i], needle) then { return i }
        i = i + 1
    }
    return -1
}

function zigllvm_call(mutable builder: ZigLlvmBuilder, name: string, operands: [string]) -> string {
    if name == "intType" or name == "floatType" or name == "doubleType" or name == "halfType" or name == "bfloatType" or name == "fp128Type" or name == "x86_fp80Type" or name == "ppc_fp128Type" or name == "voidType" or name == "ptrType" or name == "opaqueType" or name == "arrayType" or name == "vectorType" or name == "structType" or name == "fnType" or name == "namedTypeSetBody" then {
        let result = zigllvm_type_op(builder, name, operands)
        builder.types.push(result)
        return result
    }
    if name == "intConst" or name == "floatConst" or name == "doubleConst" or name == "halfConst" or name == "bfloatConst" or name == "fp128Const" or name == "x86_fp80Const" or name == "ppc_fp128Const" or name == "nullConst" or name == "undefConst" or name == "poisonConst" or name == "noneConst" or name == "zeroInitConst" or name == "nanConst" or name == "stringConst" or name == "arrayConst" or name == "structConst" or name == "vectorConst" or name == "splatConst" or name == "binConst" or name == "castConst" or name == "gepConst" or name == "convConst" or name == "asmConst" or name == "blockAddrConst" or name == "bigIntConst" or name == "dsoLocalEquivalentConst" or name == "noCfiConst" then {
        let result = zigllvm_const_op(builder, name, operands)
        builder.constants.push(result)
        return result
    }
    if strings.ends_with(name, "Value") then {
        let mutable const_name = name[from 0 until name.length() - 5] + "Const"
        if const_name == "convConst" or const_name == "binConst" or const_name == "gepConst" or const_name == "castConst" then { }
        let result = zigllvm_const_op(builder, const_name, operands)
        builder.constants.push(result)
        return result
    }
    if name == "addGlobal" or name == "addGlobalAssumeCapacity" then {
        return zigllvm_add_named(builder, "global", "global", "@" + zigllvm_first(operands, "g") + " = global " + zigllvm_rest(operands))
    }
    if name == "addFunction" or name == "addFunctionAssumeCapacity" then {
        return zigllvm_add_named(builder, "function", "function", "define " + zigllvm_rest(operands) + " @" + zigllvm_first(operands, "f") + "() " + zigllvm_lbrace() + " ret void " + zigllvm_rbrace())
    }
    if name == "addVariable" or name == "addVariableAssumeCapacity" then {
        return zigllvm_add_named(builder, "variable", "variable", "@" + zigllvm_first(operands, "v") + " = global " + zigllvm_rest(operands))
    }
    if name == "addAlias" or name == "addAliasAssumeCapacity" then {
        return zigllvm_add_named(builder, "alias", "alias", "@" + zigllvm_first(operands, "a") + " = alias " + zigllvm_rest(operands))
    }
    if name == "addNamedMetadata" then {
        return zigllvm_metadata_op(builder, "named", operands)
    }
    if name == "string" or name == "strtabString" or name == "strtabStringIfExists" or name == "trailingString" or name == "trailingStringAssumeCapacity" or name == "trailingStrtabString" or name == "trailingStrtabStringAssumeCapacity" or name == "trailingMetadataString" or name == "trailingMetadataStringAssumeCapacity" or name == "metadataString" or name == "metadataStringFromStrtabString" then {
        let text = zigllvm_first(operands, "")
        let sym = zigllvm_string_intern(builder, text)
        if name == "metadataString" or name == "metadataStringFromStrtabString" then { return zigllvm_metadata_op(builder, "str", [text]) }
        return sym
    }
    if name == "metadataStringFmt" or name == "metadataStringFmtAssumeCapacity" or name == "strtabStringFmt" or name == "strtabStringFmtAssumeCapacity" then {
        return zigllvm_string_intern(builder, zigllvm_join(operands))
    }
    if name == "metadataTuple" or name == "metadataTupleOptionals" or name == "metadataConstant" or name == "getMetadataIndex" or name == "getOptionalMetadataIndex" then {
        return zigllvm_metadata_op(builder, "tuple", operands)
    }
    if strings.starts_with(name, "debug") then {
        return zigllvm_metadata_op(builder, name, operands)
    }
    if name == "getIntrinsic" then {
        return "@llvm." + zigllvm_first(operands, "unknown")
    }
    if name == "getGlobal" then {
        let idx = zigllvm_find_in(builder.globals, zigllvm_first(operands, ""))
        if idx < 0 then { return "0" }
        return format.integer(idx)
    }
    if name == "getConstantIndex" then {
        let idx = zigllvm_find_in(builder.constants, zigllvm_first(operands, ""))
        if idx < 0 then { return "0" }
        return format.integer(idx)
    }
    if name == "getValueIndex" or name == "getOffsetValueIndex" or name == "getOffsetValueSignedIndex" or name == "getOffsetConstantIndex" then {
        return zigllvm_first(operands, "0")
    }
    if name == "arrayValue" or name == "structValue" or name == "vectorValue" or name == "intValue" or name == "floatValue" or name == "doubleValue" or name == "halfValue" or name == "bfloatValue" or name == "fp128Value" or name == "x86_fp80Value" or name == "ppc_fp128Value" or name == "nullValue" or name == "undefValue" or name == "poisonValue" or name == "noneValue" or name == "zeroInitValue" or name == "nanValue" or name == "stringValue" or name == "splatValue" or name == "binValue" or name == "castValue" or name == "gepValue" or name == "convValue" or name == "asmValue" or name == "blockAddrValue" or name == "bigIntValue" or name == "dsoLocalEquivalentValue" or name == "noCfiValue" then {
        let mutable kind = name[from 0 until name.length() - 5] + "Const"
        return zigllvm_const_op(builder, kind, operands)
    }
    if name == "tripleForTarget" then {
        return zigllvm_join(operands)
    }
    if name == "attrs" then { return zigllvm_join(operands) }
    if name == "attr" then { return zigllvm_join(operands) }
    if name == "fnAttrs" then { return zigllvm_join(operands) }
    if name == "finishModuleAsm" then { builder.lines.push("module asm " + zigllvm_join(operands)); return "module asm" }
    if name == "alignmentForwardReference" or name == "debugForwardReference" then { return format.integer(builder.next_value) }
    if name == "resolveAlignmentForwardReference" or name == "resolveDebugForwardReference" then { return zigllvm_join(operands) }
    if name == "get" then { return zigllvm_first(operands, "0") }
    if name == "offset" then { return zigllvm_first(operands, "0") }
    if name == "fmtAssumeCapacity" then { return zigllvm_print(builder) }
    if name == "ppc_fp128Const" or name == "x86_fp80Const" then { return zigllvm_join(operands) }
    let mutable expected = -1
    if name == "expected_args_len" then { expected = 16 }
    else if name == "expected_attrs_len" then { expected = 16 }
    else if name == "expected_fields_len" then { expected = 32 }
    else if name == "expected_gep_indices_len" then { expected = 8 }
    else if name == "expected_cases_len" then { expected = 8 }
    else if name == "expected_incoming_len" then { expected = 8 }
    if expected >= 0 then { return format.integer(expected) }
    if name == "numConstants" then { return format.integer(builder.constants.length()) }
    if name == "numGlobals" then { return format.integer(builder.globals.length()) }
    if name == "metaConstant" then { return "0" }
    builder.lines.push("  ; " + name + " " + zigllvm_join(operands))
    return zigllvm_join(operands)
}

function zigllvm_first(operands: [string], default_value: string) -> string {
    if operands.length() == 0 then { return default_value }
    return operands[0]
}

function zigllvm_rest(operands: [string]) -> string {
    if operands.length() <= 1 then { return "i8 0" }
    let mutable out = new_string_builder()
    let mutable i = 1
    while i < operands.length() {
        if i > 1 then { out.append_string(" ") }
        out.append_string(operands[i])
        i = i + 1
    }
    return out.to_string()
}

function zigllvm_addrspace_format(value: integer) -> string {
    if value == 0 then { return "addrspace(0)" }
    return "addrspace(" + format.integer(value) + ")"
}

function zigllvm_addrspace_value(namespace: string, member: string) -> integer {
    if namespace == "x86" or namespace == "x86_64" then {
        if member == "gs" then { return 256 }
        if member == "fs" then { return 257 }
        if member == "ss" then { return 258 }
        if member == "ptr32_sptr" then { return 270 }
        if member == "ptr32_uptr" then { return 271 }
        if member == "ptr64" then { return 272 }
    }
    if namespace == "avr" then {
        if member == "data" then { return 0 }
        if member == "program" then { return 1 }
        if member == "program1" then { return 2 }
        if member == "program2" then { return 3 }
        if member == "program3" then { return 4 }
        if member == "program4" then { return 5 }
        if member == "program5" then { return 6 }
    }
    if namespace == "nvptx" then {
        if member == "generic" then { return 0 }
        if member == "global" then { return 1 }
        if member == "constant" then { return 2 }
        if member == "shared" then { return 3 }
        if member == "param" then { return 4 }
        if member == "local" then { return 5 }
    }
    if namespace == "spirv" then {
        if member == "function" then { return 0 }
        if member == "cross_workgroup" then { return 1 }
        if member == "uniform_constant" then { return 2 }
        if member == "workgroup" then { return 3 }
        if member == "generic" then { return 4 }
        if member == "device_only_intel" then { return 5 }
        if member == "host_only_intel" then { return 6 }
        if member == "input" then { return 7 }
    }
    if namespace == "wasm" then {
        if member == "default" then { return 0 }
        if member == "variable" then { return 1 }
        if member == "externref" then { return 10 }
        if member == "funcref" then { return 20 }
    }
    return 0
}

function zigllvm_alignment_to_byte_units(alignment: integer) -> integer {
    if alignment <= 0 then { return 1 }
    return alignment
}
function zigllvm_alignment_from_byte_units(bytes_count: integer) -> integer { return bytes_count }
function zigllvm_alignment_to_llvm(alignment: integer) -> string { return "align " + format.integer(alignment) }
function zigllvm_alignment_check(alignment: integer) -> boolean { return alignment > 0 }
function zigllvm_alignment_max(a: integer, b: integer) -> integer {
    if a > b then { return a }
    return b
}
function zigllvm_alignment_order(a: integer, b: integer) -> integer {
    if a < b then { return -1 }
    if a > b then { return 1 }
    return 0
}
function zigllvm_alignment_resolve(lazy: integer, actual: integer) -> integer { return actual }

function zigllvm_data_layout_parse_string(text: string) -> ZigLlvmDataLayout {
    return ZigLlvmDataLayout(value: text)
}
function zigllvm_data_layout_string_for_target(triple: string) -> string {
    return "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-f80:128-n8:16:32:64-S128"
}
function zigllvm_data_layout_eql(a: ZigLlvmDataLayout, b: ZigLlvmDataLayout) -> boolean { return a.value == b.value }
function zigllvm_data_layout_hash(layout: ZigLlvmDataLayout) -> integer { return layout.value.length() }
function zigllvm_data_layout_get_integer_spec(layout: ZigLlvmDataLayout, bits: integer) -> string {
    return "i" + format.integer(bits) + ":64"
}
function zigllvm_data_layout_get_float_spec(layout: ZigLlvmDataLayout, bits: integer) -> string {
    return "f" + format.integer(bits) + ":128"
}
function zigllvm_data_layout_get_pointer_spec(layout: ZigLlvmDataLayout, addrspace: integer) -> string {
    return "p" + format.integer(addrspace) + ":64:64"
}
function zigllvm_data_layout_get_vector_spec(layout: ZigLlvmDataLayout, bits: integer) -> string {
    return "v" + format.integer(bits) + ":128"
}

function zigllvm_function_attrs_op(mutable builder: ZigLlvmBuilder, op: string, operands: [string]) -> string {
    return zigllvm_call(builder, "fnAttrs", operands)
}

function zigllvm_attribute_op(mutable builder: ZigLlvmBuilder, op: string, operands: [string]) -> string {
    return zigllvm_join(operands)
}

function zigllvm_type_method_op(builder: ZigLlvmBuilder, op: string, operands: [string]) -> string {
    let text = zigllvm_join(operands)
    if op == "isInteger" then { return "true" }
    if op == "isFloatingPoint" then { return "false" }
    if op == "isPointer" then { return "false" }
    if op == "isStruct" then { return "false" }
    if op == "isVector" then { return "false" }
    if op == "isFunction" then { return "false" }
    if op == "isAggregate" then { return "false" }
    if op == "fmt" then { return text }
    return text
}

function zigllvm_value_op(builder: ZigLlvmBuilder, op: string, operands: [string]) -> string {
    if op == "unwrap" then { return zigllvm_first(operands, "") }
    return zigllvm_join(operands)
}

function zigllvm_Alias(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Alias", operands)
}

function zigllvm_Alias_Index_getAliasee(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Alias.Index.getAliasee", operands)
}

function zigllvm_Alias_Index_name(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Alias.Index.name", operands)
}

function zigllvm_Alias_Index_ptr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Alias.Index.ptr", operands)
}

function zigllvm_Alias_Index_ptrConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Alias.Index.ptrConst", operands)
}

function zigllvm_Alias_Index_rename(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Alias.Index.rename", operands)
}

function zigllvm_Alias_Index_setAliasee(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Alias.Index.setAliasee", operands)
}

function zigllvm_Alias_Index_toConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Alias.Index.toConst", operands)
}

function zigllvm_Alias_Index_toValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Alias.Index.toValue", operands)
}

function zigllvm_Alias_Index_typeOf(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Alias.Index.typeOf", operands)
}

function zigllvm_Alignment(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Alignment", operands)
}

function zigllvm_Alignment_Lazy(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_first(operands, "0")
}

function zigllvm_Alignment_Lazy_resolve(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_first(operands, "0")
}

function zigllvm_Alignment_Lazy_wrap(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_first(operands, "0")
}

function zigllvm_Alignment_Prefixed(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_first(operands, "0")
}

function zigllvm_Alignment_Prefixed_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_first(operands, "0")
}

function zigllvm_Alignment_check(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_first(operands, "0")
}

function zigllvm_Alignment_fmt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_first(operands, "0")
}

function zigllvm_Alignment_forward(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_first(operands, "0")
}

function zigllvm_Alignment_fromByteUnits(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_const_op(builder, "intConst", operands)
}

function zigllvm_Alignment_max(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_first(operands, "0")
}

function zigllvm_Alignment_order(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_first(operands, "0")
}

function zigllvm_Alignment_toByteUnits(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_first(operands, "1")
}

function zigllvm_Alignment_toLlvm(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_alignment_to_llvm(0)
}

function zigllvm_AtomicOrdering(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "AtomicOrdering", operands)
}

function zigllvm_AtomicOrdering_Prefixed_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "AtomicOrdering.Prefixed.format", operands)
}

function zigllvm_AtomicOrdering_fmt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "AtomicOrdering.fmt", operands)
}

function zigllvm_AtomicOrdering_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "AtomicOrdering.format", operands)
}

function zigllvm_Attribute(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Attribute", operands)
}

function zigllvm_Attribute_AllocSize_none(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_attribute_op(builder, "none", operands)
}

function zigllvm_Attribute_Captures_none(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_attribute_op(builder, "none", operands)
}

function zigllvm_Attribute_Index_fmt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_attribute_op(builder, "fmt", operands)
}

function zigllvm_Attribute_Index_getKind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_attribute_op(builder, "getKind", operands)
}

function zigllvm_Attribute_Index_toAttribute(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_attribute_op(builder, "toAttribute", operands)
}

function zigllvm_Attribute_Kind_fromString(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_attribute_op(builder, "fromString", operands)
}

function zigllvm_Attribute_Kind_len(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_attribute_op(builder, "len", operands)
}

function zigllvm_Attribute_Memory_Effect(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_attribute_op(builder, "Effect", operands)
}

function zigllvm_Attribute_UwTable_default(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_attribute_op(builder, "default", operands)
}

function zigllvm_Attribute_getKind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_attribute_op(builder, "getKind", operands)
}

function zigllvm_Attributes(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Attributes", operands)
}

function zigllvm_Attributes_fmt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Attributes.fmt", operands)
}

function zigllvm_Attributes_slice(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Attributes.slice", operands)
}

function zigllvm_BinaryOpcode(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "BinaryOpcode", operands)
}

function zigllvm_CallConv(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "CallConv", operands)
}

function zigllvm_CallConv_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "CallConv.format", operands)
}

function zigllvm_CastOpcode(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "CastOpcode", operands)
}

function zigllvm_CmpPredicate(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "CmpPredicate", operands)
}

function zigllvm_Constant(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Constant", operands)
}

function zigllvm_Constant_Assembly_Info(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Constant.Assembly.Info", operands)
}

function zigllvm_Constant_Cast_Signedness(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Constant.Cast.Signedness", operands)
}

function zigllvm_Constant_Cast_Signedness_fromStdLang(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Constant.Cast.Signedness.fromStdLang", operands)
}

function zigllvm_Constant_GetElementPtr_InRangeIndex(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Constant.GetElementPtr.InRangeIndex", operands)
}

function zigllvm_Constant_GetElementPtr_Info(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Constant.GetElementPtr.Info", operands)
}

function zigllvm_Constant_GetElementPtr_Kind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Constant.GetElementPtr.Kind", operands)
}

function zigllvm_Constant_Integer_limbs(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Constant.Integer.limbs", operands)
}

function zigllvm_Constant_Tag_toBinaryOpcode(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Constant.Tag.toBinaryOpcode", operands)
}

function zigllvm_Constant_Tag_toCastOpcode(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Constant.Tag.toCastOpcode", operands)
}

function zigllvm_Constant_fmt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Constant.fmt", operands)
}

function zigllvm_Constant_getBase(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Constant.getBase", operands)
}

function zigllvm_Constant_isZeroInit(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Constant.isZeroInit", operands)
}

function zigllvm_Constant_toValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Constant.toValue", operands)
}

function zigllvm_Constant_typeOf(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Constant.typeOf", operands)
}

function zigllvm_Constant_unwrap(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Constant.unwrap", operands)
}

function zigllvm_DataLayout(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "DataLayout", operands)
}

function zigllvm_DataLayout_deinit(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "DataLayout.deinit", operands)
}

function zigllvm_DataLayout_eql(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "DataLayout.eql", operands)
}

function zigllvm_DataLayout_getFloatSpec(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "DataLayout.getFloatSpec", operands)
}

function zigllvm_DataLayout_getIntegerSpec(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "DataLayout.getIntegerSpec", operands)
}

function zigllvm_DataLayout_getPointerSpec(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "DataLayout.getPointerSpec", operands)
}

function zigllvm_DataLayout_getVectorSpec(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "DataLayout.getVectorSpec", operands)
}

function zigllvm_DataLayout_hash(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "DataLayout.hash", operands)
}

function zigllvm_DataLayout_parseString(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "DataLayout.parseString", operands)
}

function zigllvm_DataLayout_parseString_lessThan(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "DataLayout.parseString.lessThan", operands)
}

function zigllvm_DataLayout_stringForTarget(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "DataLayout.stringForTarget", operands)
}

function zigllvm_DebugLocation(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "DebugLocation", operands)
}

function zigllvm_DebugLocation_Location(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "Location", operands)
}

function zigllvm_DebugLocation_toMetadata(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "toMetadata", operands)
}

function zigllvm_DllStorageClass(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "DllStorageClass", operands)
}

function zigllvm_DllStorageClass_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "DllStorageClass.format", operands)
}

function zigllvm_ExternallyInitialized(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "ExternallyInitialized", operands)
}

function zigllvm_ExternallyInitialized_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "ExternallyInitialized.format", operands)
}

function zigllvm_FastMath(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "FastMath", operands)
}

function zigllvm_FastMathKind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "FastMathKind", operands)
}

function zigllvm_FastMathKind_toCallKind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "FastMathKind.toCallKind", operands)
}

function zigllvm_FloatCondition(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "FloatCondition", operands)
}

function zigllvm_Function(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function", operands)
}

function zigllvm_Function_Block_Index(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Block.Index", operands)
}

function zigllvm_Function_Index_getAttributes(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Index.getAttributes", operands)
}

function zigllvm_Function_Index_getSubprogram(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Index.getSubprogram", operands)
}

function zigllvm_Function_Index_name(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Index.name", operands)
}

function zigllvm_Function_Index_ptr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Index.ptr", operands)
}

function zigllvm_Function_Index_ptrConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Index.ptrConst", operands)
}

function zigllvm_Function_Index_rename(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Index.rename", operands)
}

function zigllvm_Function_Index_setAlignment(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Index.setAlignment", operands)
}

function zigllvm_Function_Index_setAttributes(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Index.setAttributes", operands)
}

function zigllvm_Function_Index_setCallConv(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Index.setCallConv", operands)
}

function zigllvm_Function_Index_setLinkage(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Index.setLinkage", operands)
}

function zigllvm_Function_Index_setSection(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Index.setSection", operands)
}

function zigllvm_Function_Index_setSubprogram(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Index.setSubprogram", operands)
}

function zigllvm_Function_Index_setUnnamedAddr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Index.setUnnamedAddr", operands)
}

function zigllvm_Function_Index_toConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Index.toConst", operands)
}

function zigllvm_Function_Index_toValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Index.toValue", operands)
}

function zigllvm_Function_Index_typeOf(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Index.typeOf", operands)
}

function zigllvm_Function_Instruction_Alloca(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Alloca", operands)
}

function zigllvm_Function_Instruction_Alloca_Info(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Alloca.Info", operands)
}

function zigllvm_Function_Instruction_Alloca_Kind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Alloca.Kind", operands)
}

function zigllvm_Function_Instruction_AtomicRmw(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.AtomicRmw", operands)
}

function zigllvm_Function_Instruction_AtomicRmw_Operation(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.AtomicRmw.Operation", operands)
}

function zigllvm_Function_Instruction_Binary(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Binary", operands)
}

function zigllvm_Function_Instruction_BrCond(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.BrCond", operands)
}

function zigllvm_Function_Instruction_BrCond_Weights(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.BrCond.Weights", operands)
}

function zigllvm_Function_Instruction_BrCond_Weights_fromMetadata(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.BrCond.Weights.fromMetadata", operands)
}

function zigllvm_Function_Instruction_BrCond_Weights_toMetadata(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.BrCond.Weights.toMetadata", operands)
}

function zigllvm_Function_Instruction_Call(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Call", operands)
}

function zigllvm_Function_Instruction_Call_Info(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Call.Info", operands)
}

function zigllvm_Function_Instruction_Call_Kind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Call.Kind", operands)
}

function zigllvm_Function_Instruction_Cast(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Cast", operands)
}

function zigllvm_Function_Instruction_Cast_Signedness(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Cast.Signedness", operands)
}

function zigllvm_Function_Instruction_CmpXchg(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.CmpXchg", operands)
}

function zigllvm_Function_Instruction_CmpXchg_Kind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.CmpXchg.Kind", operands)
}

function zigllvm_Function_Instruction_ExtraIndex(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.ExtraIndex", operands)
}

function zigllvm_Function_Instruction_ExtractElement(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.ExtractElement", operands)
}

function zigllvm_Function_Instruction_ExtractValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.ExtractValue", operands)
}

function zigllvm_Function_Instruction_GetElementPtr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.GetElementPtr", operands)
}

function zigllvm_Function_Instruction_GetElementPtr_Kind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.GetElementPtr.Kind", operands)
}

function zigllvm_Function_Instruction_Index(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Index", operands)
}

function zigllvm_Function_Instruction_Index_fmt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Index.fmt", operands)
}

function zigllvm_Function_Instruction_Index_hasResultWip(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Index.hasResultWip", operands)
}

function zigllvm_Function_Instruction_Index_isTerminatorWip(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Index.isTerminatorWip", operands)
}

function zigllvm_Function_Instruction_Index_name(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Index.name", operands)
}

function zigllvm_Function_Instruction_Index_toValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Index.toValue", operands)
}

function zigllvm_Function_Instruction_Index_typeOf(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Index.typeOf", operands)
}

function zigllvm_Function_Instruction_Index_typeOfWip(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Index.typeOfWip", operands)
}

function zigllvm_Function_Instruction_Index_valueIndex(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Index.valueIndex", operands)
}

function zigllvm_Function_Instruction_IndirectBr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.IndirectBr", operands)
}

function zigllvm_Function_Instruction_InsertElement(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.InsertElement", operands)
}

function zigllvm_Function_Instruction_InsertValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.InsertValue", operands)
}

function zigllvm_Function_Instruction_Load(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Load", operands)
}

function zigllvm_Function_Instruction_Phi(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Phi", operands)
}

function zigllvm_Function_Instruction_Select(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Select", operands)
}

function zigllvm_Function_Instruction_ShuffleVector(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.ShuffleVector", operands)
}

function zigllvm_Function_Instruction_Store(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Store", operands)
}

function zigllvm_Function_Instruction_Switch(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Switch", operands)
}

function zigllvm_Function_Instruction_Tag(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Tag", operands)
}

function zigllvm_Function_Instruction_Tag_toBinaryOpcode(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Tag.toBinaryOpcode", operands)
}

function zigllvm_Function_Instruction_Tag_toCmpPredicate(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.Tag.toCmpPredicate", operands)
}

function zigllvm_Function_Instruction_VaArg(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.Instruction.VaArg", operands)
}

function zigllvm_Function_deinit(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.deinit", operands)
}

function zigllvm_FunctionAttributes(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "FunctionAttributes", operands)
}

function zigllvm_FunctionAttributes_Wip(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_function_attrs_op(builder, "Wip", operands)
}

function zigllvm_FunctionAttributes_Wip_addFnAttr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_function_attrs_op(builder, "addFnAttr", operands)
}

function zigllvm_FunctionAttributes_Wip_addFnAttrIndex(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_function_attrs_op(builder, "addFnAttrIndex", operands)
}

function zigllvm_FunctionAttributes_Wip_addParamAttr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_function_attrs_op(builder, "addParamAttr", operands)
}

function zigllvm_FunctionAttributes_Wip_addParamAttrIndex(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_function_attrs_op(builder, "addParamAttrIndex", operands)
}

function zigllvm_FunctionAttributes_Wip_addRetAttr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_function_attrs_op(builder, "addRetAttr", operands)
}

function zigllvm_FunctionAttributes_Wip_addRetAttrIndex(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_function_attrs_op(builder, "addRetAttrIndex", operands)
}

function zigllvm_FunctionAttributes_Wip_deinit(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_function_attrs_op(builder, "deinit", operands)
}

function zigllvm_FunctionAttributes_Wip_finish(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_function_attrs_op(builder, "finish", operands)
}

function zigllvm_FunctionAttributes_Wip_removeFnAttr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_function_attrs_op(builder, "removeFnAttr", operands)
}

function zigllvm_FunctionAttributes_Wip_removeParamAttr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_function_attrs_op(builder, "removeParamAttr", operands)
}

function zigllvm_FunctionAttributes_Wip_removeRetAttr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_function_attrs_op(builder, "removeRetAttr", operands)
}

function zigllvm_FunctionAttributes_func(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_function_attrs_op(builder, "func", operands)
}

function zigllvm_FunctionAttributes_param(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_function_attrs_op(builder, "param", operands)
}

function zigllvm_FunctionAttributes_ret(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_function_attrs_op(builder, "ret", operands)
}

function zigllvm_FunctionAttributes_toWip(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_function_attrs_op(builder, "toWip", operands)
}

function zigllvm_Global(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global", operands)
}

function zigllvm_Global_Index_delete(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.delete", operands)
}

function zigllvm_Global_Index_eql(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.eql", operands)
}

function zigllvm_Global_Index_fmt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.fmt", operands)
}

function zigllvm_Global_Index_getDebugMetadata(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.getDebugMetadata", operands)
}

function zigllvm_Global_Index_name(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.name", operands)
}

function zigllvm_Global_Index_ptr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.ptr", operands)
}

function zigllvm_Global_Index_ptrConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.ptrConst", operands)
}

function zigllvm_Global_Index_rename(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.rename", operands)
}

function zigllvm_Global_Index_replace(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.replace", operands)
}

function zigllvm_Global_Index_setDebugMetadata(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.setDebugMetadata", operands)
}

function zigllvm_Global_Index_setDllStorageClass(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.setDllStorageClass", operands)
}

function zigllvm_Global_Index_setLinkage(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.setLinkage", operands)
}

function zigllvm_Global_Index_setUnnamedAddr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.setUnnamedAddr", operands)
}

function zigllvm_Global_Index_setVisibility(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.setVisibility", operands)
}

function zigllvm_Global_Index_strtab(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.strtab", operands)
}

function zigllvm_Global_Index_takeName(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.takeName", operands)
}

function zigllvm_Global_Index_toConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.toConst", operands)
}

function zigllvm_Global_Index_toNewAlias(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.toNewAlias", operands)
}

function zigllvm_Global_Index_toNewFunction(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.toNewFunction", operands)
}

function zigllvm_Global_Index_toNewVariable(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.toNewVariable", operands)
}

function zigllvm_Global_Index_toValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.toValue", operands)
}

function zigllvm_Global_Index_typeOf(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.typeOf", operands)
}

function zigllvm_Global_Index_unwrap(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Global.Index.unwrap", operands)
}

function zigllvm_IntegerCondition(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "IntegerCondition", operands)
}

function zigllvm_Intrinsic(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Intrinsic", operands)
}

function zigllvm_Linkage(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Linkage", operands)
}

function zigllvm_Linkage_fmtOptional(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Linkage.fmtOptional", operands)
}

function zigllvm_Linkage_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Linkage.format", operands)
}

function zigllvm_MemoryAccessKind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "MemoryAccessKind", operands)
}

function zigllvm_MemoryAccessKind_Prefixed_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "MemoryAccessKind.Prefixed.format", operands)
}

function zigllvm_MemoryAccessKind_fmt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "MemoryAccessKind.fmt", operands)
}

function zigllvm_MemoryAccessKind_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "MemoryAccessKind.format", operands)
}

function zigllvm_Metadata(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Metadata", operands)
}

function zigllvm_Metadata_BasicType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "BasicType", operands)
}

function zigllvm_Metadata_BasicType_bitSize(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "bitSize", operands)
}

function zigllvm_Metadata_CompileUnit(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "CompileUnit", operands)
}

function zigllvm_Metadata_CompileUnit_Options(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "Options", operands)
}

function zigllvm_Metadata_CompositeType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "CompositeType", operands)
}

function zigllvm_Metadata_CompositeType_bitAlign(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "bitAlign", operands)
}

function zigllvm_Metadata_CompositeType_bitSize(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "bitSize", operands)
}

function zigllvm_Metadata_DIFlags(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "DIFlags", operands)
}

function zigllvm_Metadata_DIFlags_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "format", operands)
}

function zigllvm_Metadata_DerivedType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "DerivedType", operands)
}

function zigllvm_Metadata_DerivedType_bitAlign(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "bitAlign", operands)
}

function zigllvm_Metadata_DerivedType_bitOffset(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "bitOffset", operands)
}

function zigllvm_Metadata_DerivedType_bitSize(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "bitSize", operands)
}

function zigllvm_Metadata_Enumerator(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "Enumerator", operands)
}

function zigllvm_Metadata_Expression(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "Expression", operands)
}

function zigllvm_Metadata_File(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "File", operands)
}

function zigllvm_Metadata_GlobalVar(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "GlobalVar", operands)
}

function zigllvm_Metadata_GlobalVar_Options(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "Options", operands)
}

function zigllvm_Metadata_GlobalVarExpression(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "GlobalVarExpression", operands)
}

function zigllvm_Metadata_Item(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "Item", operands)
}

function zigllvm_Metadata_Kind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "Kind", operands)
}

function zigllvm_Metadata_LexicalBlock(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "LexicalBlock", operands)
}

function zigllvm_Metadata_LocalVar(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "LocalVar", operands)
}

function zigllvm_Metadata_Location(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "Location", operands)
}

function zigllvm_Metadata_Optional(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "Optional", operands)
}

function zigllvm_Metadata_Optional_empty_tuple(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "empty_tuple", operands)
}

function zigllvm_Metadata_Optional_none(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "none", operands)
}

function zigllvm_Metadata_Optional_toString(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "toString", operands)
}

function zigllvm_Metadata_Optional_toValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "toValue", operands)
}

function zigllvm_Metadata_Optional_unwrap(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "unwrap", operands)
}

function zigllvm_Metadata_Optional_wrap(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "wrap", operands)
}

function zigllvm_Metadata_Parameter(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "Parameter", operands)
}

function zigllvm_Metadata_String(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "String", operands)
}

function zigllvm_Metadata_String_Optional(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "Optional", operands)
}

function zigllvm_Metadata_String_Optional_toMetadata(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "toMetadata", operands)
}

function zigllvm_Metadata_String_Optional_unwrap(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "unwrap", operands)
}

function zigllvm_Metadata_String_Optional_wrap(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "wrap", operands)
}

function zigllvm_Metadata_String_eql(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "eql", operands)
}

function zigllvm_Metadata_String_hash(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "hash", operands)
}

function zigllvm_Metadata_String_slice(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "slice", operands)
}

function zigllvm_Metadata_String_toMetadata(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "toMetadata", operands)
}

function zigllvm_Metadata_String_toOptional(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "toOptional", operands)
}

function zigllvm_Metadata_Subprogram(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "Subprogram", operands)
}

function zigllvm_Metadata_Subprogram_DISPFlags(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "DISPFlags", operands)
}

function zigllvm_Metadata_Subprogram_DISPFlags_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "format", operands)
}

function zigllvm_Metadata_Subprogram_Options(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "Options", operands)
}

function zigllvm_Metadata_Subrange(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "Subrange", operands)
}

function zigllvm_Metadata_SubroutineType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "SubroutineType", operands)
}

function zigllvm_Metadata_Tag(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "Tag", operands)
}

function zigllvm_Metadata_Tag_isInline(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "isInline", operands)
}

function zigllvm_Metadata_Tuple(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "Tuple", operands)
}

function zigllvm_Metadata_empty_tuple(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "empty_tuple", operands)
}

function zigllvm_Metadata_getSubprogram(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "getSubprogram", operands)
}

function zigllvm_Metadata_isInline(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "isInline", operands)
}

function zigllvm_Metadata_item(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "item", operands)
}

function zigllvm_Metadata_tag(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "tag", operands)
}

function zigllvm_Metadata_toOptional(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "toOptional", operands)
}

function zigllvm_Metadata_toString(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "toString", operands)
}

function zigllvm_Metadata_toValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "toValue", operands)
}

function zigllvm_Metadata_unwrap(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_metadata_op(builder, "unwrap", operands)
}

function zigllvm_Mutability(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Mutability", operands)
}

function zigllvm_Options(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Options", operands)
}

function zigllvm_Preemption(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Preemption", operands)
}

function zigllvm_Preemption_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Preemption.format", operands)
}

function zigllvm_Producer(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Producer", operands)
}

function zigllvm_String(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "String", operands)
}

function zigllvm_String_eql(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_string_intern(builder, zigllvm_first(operands, ""))
}

function zigllvm_String_fmt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_string_intern(builder, zigllvm_first(operands, ""))
}

function zigllvm_String_fmtQ(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_string_intern(builder, zigllvm_first(operands, ""))
}

function zigllvm_String_fmtRaw(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_string_intern(builder, zigllvm_first(operands, ""))
}

function zigllvm_String_hash(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_string_intern(builder, zigllvm_first(operands, ""))
}

function zigllvm_String_isAnon(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_string_intern(builder, zigllvm_first(operands, ""))
}

function zigllvm_String_slice(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_string_intern(builder, zigllvm_first(operands, ""))
}

function zigllvm_StrtabString(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "StrtabString", operands)
}

function zigllvm_StrtabString_eql(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_string_intern(builder, zigllvm_first(operands, ""))
}

function zigllvm_StrtabString_fmt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_string_intern(builder, zigllvm_first(operands, ""))
}

function zigllvm_StrtabString_hash(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_string_intern(builder, zigllvm_first(operands, ""))
}

function zigllvm_StrtabString_isAnon(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_string_intern(builder, zigllvm_first(operands, ""))
}

function zigllvm_StrtabString_slice(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_string_intern(builder, zigllvm_first(operands, ""))
}

function zigllvm_SyncScope(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "SyncScope", operands)
}

function zigllvm_SyncScope_Prefixed_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "SyncScope.Prefixed.format", operands)
}

function zigllvm_SyncScope_fmt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "SyncScope.fmt", operands)
}

function zigllvm_SyncScope_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "SyncScope.format", operands)
}

function zigllvm_ThreadLocal(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "ThreadLocal", operands)
}

function zigllvm_ThreadLocal_Prefixed_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "ThreadLocal.Prefixed.format", operands)
}

function zigllvm_ThreadLocal_fmt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "ThreadLocal.fmt", operands)
}

function zigllvm_ThreadLocal_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "ThreadLocal.format", operands)
}

function zigllvm_Type(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Type", operands)
}

function zigllvm_Type_Function_Kind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "Kind", operands)
}

function zigllvm_Type_Item_ExtraIndex(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "ExtraIndex", operands)
}

function zigllvm_Type_Structure_Kind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "Kind", operands)
}

function zigllvm_Type_Vector_Kind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "Kind", operands)
}

function zigllvm_Type_aggregateLen(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "aggregateLen", operands)
}

function zigllvm_Type_alignment(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "alignment", operands)
}

function zigllvm_Type_allocSize(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "allocSize", operands)
}

function zigllvm_Type_bits(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "bits", operands)
}

function zigllvm_Type_changeLength(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "changeLength", operands)
}

function zigllvm_Type_changeLengthAssumeCapacity(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "changeLengthAssumeCapacity", operands)
}

function zigllvm_Type_changeScalar(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "changeScalar", operands)
}

function zigllvm_Type_changeScalarAssumeCapacity(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "changeScalarAssumeCapacity", operands)
}

function zigllvm_Type_childType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "childType", operands)
}

function zigllvm_Type_childTypeAt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "childTypeAt", operands)
}

function zigllvm_Type_fmt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "fmt", operands)
}

function zigllvm_Type_functionKind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "functionKind", operands)
}

function zigllvm_Type_functionParameters(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "functionParameters", operands)
}

function zigllvm_Type_functionReturn(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "functionReturn", operands)
}

function zigllvm_Type_isAggregate(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "isAggregate", operands)
}

function zigllvm_Type_isFloatingPoint(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "isFloatingPoint", operands)
}

function zigllvm_Type_isFunction(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "isFunction", operands)
}

function zigllvm_Type_isInteger(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "isInteger", operands)
}

function zigllvm_Type_isPointer(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "isPointer", operands)
}

function zigllvm_Type_isSized(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "isSized", operands)
}

function zigllvm_Type_isStruct(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "isStruct", operands)
}

function zigllvm_Type_isVector(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "isVector", operands)
}

function zigllvm_Type_pointerAddrSpace(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "pointerAddrSpace", operands)
}

function zigllvm_Type_scalarBits(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "scalarBits", operands)
}

function zigllvm_Type_scalarTag(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "scalarTag", operands)
}

function zigllvm_Type_scalarType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "scalarType", operands)
}

function zigllvm_Type_storeSize(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "storeSize", operands)
}

function zigllvm_Type_structFields(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "structFields", operands)
}

function zigllvm_Type_structKind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "structKind", operands)
}

function zigllvm_Type_tag(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "tag", operands)
}

function zigllvm_Type_targetLayoutType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "targetLayoutType", operands)
}

function zigllvm_Type_unnamedTag(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "unnamedTag", operands)
}

function zigllvm_Type_vectorKind(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "vectorKind", operands)
}

function zigllvm_Type_vectorLen(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_type_method_op(builder, "vectorLen", operands)
}

function zigllvm_UnnamedAddr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "UnnamedAddr", operands)
}

function zigllvm_UnnamedAddr_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "UnnamedAddr.format", operands)
}

function zigllvm_Value(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Value", operands)
}

function zigllvm_Value_fmt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_value_op(builder, "fmt", operands)
}

function zigllvm_Value_toConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_value_op(builder, "toConst", operands)
}

function zigllvm_Value_typeOf(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_value_op(builder, "typeOf", operands)
}

function zigllvm_Value_typeOfWip(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_value_op(builder, "typeOfWip", operands)
}

function zigllvm_Value_unwrap(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_value_op(builder, "unwrap", operands)
}

function zigllvm_Variable(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Variable", operands)
}

function zigllvm_Variable_Index_getAlignment(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Variable.Index.getAlignment", operands)
}

function zigllvm_Variable_Index_getGlobalVariableExpression(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Variable.Index.getGlobalVariableExpression", operands)
}

function zigllvm_Variable_Index_name(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Variable.Index.name", operands)
}

function zigllvm_Variable_Index_ptr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Variable.Index.ptr", operands)
}

function zigllvm_Variable_Index_ptrConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Variable.Index.ptrConst", operands)
}

function zigllvm_Variable_Index_rename(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Variable.Index.rename", operands)
}

function zigllvm_Variable_Index_setAlignment(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Variable.Index.setAlignment", operands)
}

function zigllvm_Variable_Index_setGlobalVariableExpression(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Variable.Index.setGlobalVariableExpression", operands)
}

function zigllvm_Variable_Index_setInitializer(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Variable.Index.setInitializer", operands)
}

function zigllvm_Variable_Index_setMutability(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Variable.Index.setMutability", operands)
}

function zigllvm_Variable_Index_setSection(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Variable.Index.setSection", operands)
}

function zigllvm_Variable_Index_setThreadLocal(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Variable.Index.setThreadLocal", operands)
}

function zigllvm_Variable_Index_toConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Variable.Index.toConst", operands)
}

function zigllvm_Variable_Index_toValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Variable.Index.toValue", operands)
}

function zigllvm_Variable_Index_typeOf(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Variable.Index.typeOf", operands)
}

function zigllvm_Visibility(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Visibility", operands)
}

function zigllvm_Visibility_format(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Visibility.format", operands)
}

function zigllvm_Visibility_fromSymbolVisibility(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Visibility.fromSymbolVisibility", operands)
}

function zigllvm_WipFunction(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "WipFunction", operands)
}

function zigllvm_wip_at(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "@", operands)
}

function zigllvm_wip_Block_ptr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Block.ptr", operands)
}

function zigllvm_wip_Block_ptrConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Block.ptrConst", operands)
}

function zigllvm_wip_Block_toInst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Block.toInst", operands)
}

function zigllvm_wip_WipPhi_finish(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "WipPhi.finish", operands)
}

function zigllvm_wip_WipPhi_toValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "WipPhi.toValue", operands)
}

function zigllvm_wip_WipSwitch_addCase(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "WipSwitch.addCase", operands)
}

function zigllvm_wip_WipSwitch_finish(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "WipSwitch.finish", operands)
}

function zigllvm_wip_alloca(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "alloca", operands)
}

function zigllvm_wip_arg(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "arg", operands)
}

function zigllvm_wip_atomicrmw(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "atomicrmw", operands)
}

function zigllvm_wip_bin(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "bin", operands)
}

function zigllvm_wip_block(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "block", operands)
}

function zigllvm_wip_br(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "br", operands)
}

function zigllvm_wip_brCond(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "brCond", operands)
}

function zigllvm_wip_buildAggregate(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "buildAggregate", operands)
}

function zigllvm_wip_call(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "call", operands)
}

function zigllvm_wip_callAsm(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "callAsm", operands)
}

function zigllvm_wip_callIntrinsic(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "callIntrinsic", operands)
}

function zigllvm_wip_callIntrinsicAssumeCold(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "callIntrinsicAssumeCold", operands)
}

function zigllvm_wip_callMemCpy(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "callMemCpy", operands)
}

function zigllvm_wip_callMemMove(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "callMemMove", operands)
}

function zigllvm_wip_callMemSet(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "callMemSet", operands)
}

function zigllvm_wip_cast(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "cast", operands)
}

function zigllvm_wip_cmpxchg(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "cmpxchg", operands)
}

function zigllvm_wip_conv(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "conv", operands)
}

function zigllvm_wip_debugValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "debugValue", operands)
}

function zigllvm_wip_deinit(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return "ok"
}

function zigllvm_wip_extractElement(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "extractElement", operands)
}

function zigllvm_wip_extractValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "extractValue", operands)
}

function zigllvm_wip_fcmp(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "fcmp", operands)
}

function zigllvm_wip_fence(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "fence", operands)
}

function zigllvm_wip_finish(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "finish", operands)
}

function zigllvm_wip_gep(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "gep", operands)
}

function zigllvm_wip_gepStruct(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "gepStruct", operands)
}

function zigllvm_wip_icmp(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "icmp", operands)
}

function zigllvm_wip_indirectbr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "indirectbr", operands)
}

function zigllvm_wip_init(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return "ok"
}

function zigllvm_wip_insertElement(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "insertElement", operands)
}

function zigllvm_wip_insertValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "insertValue", operands)
}

function zigllvm_wip_load(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "load", operands)
}

function zigllvm_wip_loadAtomic(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "loadAtomic", operands)
}

function zigllvm_wip_neg(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "neg", operands)
}

function zigllvm_wip_not(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "not", operands)
}

function zigllvm_wip_phi(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "phi", operands)
}

function zigllvm_wip_phiFast(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "phiFast", operands)
}

function zigllvm_wip_ret(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "ret", operands)
}

function zigllvm_wip_retVoid(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "retVoid", operands)
}

function zigllvm_wip_select(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "select", operands)
}

function zigllvm_wip_shuffleVector(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "shuffleVector", operands)
}

function zigllvm_wip_splatVector(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "splatVector", operands)
}

function zigllvm_wip_store(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "store", operands)
}

function zigllvm_wip_storeAtomic(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "storeAtomic", operands)
}

function zigllvm_wip_un(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "un", operands)
}

function zigllvm_wip_vaArg(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_instruction(builder, "vaArg", operands)
}

function zigllvm_addAlias(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "addAlias", operands)
}

function zigllvm_add_alias_assume_capacity(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "addAliasAssumeCapacity", operands)
}

function zigllvm_addFunction(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "addFunction", operands)
}

function zigllvm_add_function_assume_capacity(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "addFunctionAssumeCapacity", operands)
}

function zigllvm_addGlobal(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "addGlobal", operands)
}

function zigllvm_add_global_assume_capacity(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "addGlobalAssumeCapacity", operands)
}

function zigllvm_addNamedMetadata(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "addNamedMetadata", operands)
}

function zigllvm_addVariable(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "addVariable", operands)
}

function zigllvm_add_variable_assume_capacity(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "addVariableAssumeCapacity", operands)
}

function zigllvm_alignmentForwardReference(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "alignmentForwardReference", operands)
}

function zigllvm_arrayConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "arrayConst", operands)
}

function zigllvm_arrayType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "arrayType", operands)
}

function zigllvm_arrayValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "arrayValue", operands)
}

function zigllvm_asmConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "asmConst", operands)
}

function zigllvm_asmValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "asmValue", operands)
}

function zigllvm_attr(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "attr", operands)
}

function zigllvm_attrs(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "attrs", operands)
}

function zigllvm_attrs_lessThan(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "attrs.lessThan", operands)
}

function zigllvm_bfloatConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "bfloatConst", operands)
}

function zigllvm_bfloatValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "bfloatValue", operands)
}

function zigllvm_bigIntConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "bigIntConst", operands)
}

function zigllvm_bigIntValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "bigIntValue", operands)
}

function zigllvm_binConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "binConst", operands)
}

function zigllvm_binValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "binValue", operands)
}

function zigllvm_blockAddrConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "blockAddrConst", operands)
}

function zigllvm_blockAddrValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "blockAddrValue", operands)
}

function zigllvm_castConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "castConst", operands)
}

function zigllvm_castValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "castValue", operands)
}

function zigllvm_convConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "convConst", operands)
}

function zigllvm_convValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "convValue", operands)
}

function zigllvm_debugArrayType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugArrayType", operands)
}

function zigllvm_debugBoolType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugBoolType", operands)
}

function zigllvm_debugCompileUnit(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugCompileUnit", operands)
}

function zigllvm_debugCompileUnitAssumeCapacity(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugCompileUnitAssumeCapacity", operands)
}

function zigllvm_debugEnumerationType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugEnumerationType", operands)
}

function zigllvm_debugEnumerator(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugEnumerator", operands)
}

function zigllvm_debugExpression(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugExpression", operands)
}

function zigllvm_debugFile(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugFile", operands)
}

function zigllvm_debugFloatType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugFloatType", operands)
}

function zigllvm_debugForwardReference(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugForwardReference", operands)
}

function zigllvm_debugGlobalVar(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugGlobalVar", operands)
}

function zigllvm_debugGlobalVarExpression(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugGlobalVarExpression", operands)
}

function zigllvm_debugLexicalBlock(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugLexicalBlock", operands)
}

function zigllvm_debugLocalVar(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugLocalVar", operands)
}

function zigllvm_debugLocation(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugLocation", operands)
}

function zigllvm_debugMemberType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugMemberType", operands)
}

function zigllvm_debugParameter(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugParameter", operands)
}

function zigllvm_debugPointerType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugPointerType", operands)
}

function zigllvm_debugSignedType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugSignedType", operands)
}

function zigllvm_debugStructType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugStructType", operands)
}

function zigllvm_debugSubprogram(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugSubprogram", operands)
}

function zigllvm_debugSubrange(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugSubrange", operands)
}

function zigllvm_debugSubroutineType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugSubroutineType", operands)
}

function zigllvm_debugTypedefType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugTypedefType", operands)
}

function zigllvm_debugUnionType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugUnionType", operands)
}

function zigllvm_debugUnsignedType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugUnsignedType", operands)
}

function zigllvm_debugVectorType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "debugVectorType", operands)
}

function zigllvm_doubleConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "doubleConst", operands)
}

function zigllvm_doubleValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "doubleValue", operands)
}

function zigllvm_dsoLocalEquivalentConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "dsoLocalEquivalentConst", operands)
}

function zigllvm_dsoLocalEquivalentValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "dsoLocalEquivalentValue", operands)
}

function zigllvm_expected_args_len(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "expected_args_len", operands)
}

function zigllvm_expected_attrs_len(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "expected_attrs_len", operands)
}

function zigllvm_expected_cases_len(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "expected_cases_len", operands)
}

function zigllvm_expected_fields_len(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "expected_fields_len", operands)
}

function zigllvm_expected_gep_indices_len(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "expected_gep_indices_len", operands)
}

function zigllvm_expected_incoming_len(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "expected_incoming_len", operands)
}

function zigllvm_finishModuleAsm(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "finishModuleAsm", operands)
}

function zigllvm_floatConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "floatConst", operands)
}

function zigllvm_floatValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "floatValue", operands)
}

function zigllvm_fmtAssumeCapacity(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "fmtAssumeCapacity", operands)
}

function zigllvm_fnAttrs(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "fnAttrs", operands)
}

function zigllvm_fnType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "fnType", operands)
}

function zigllvm_fp128Const(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "fp128Const", operands)
}

function zigllvm_fp128Value(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "fp128Value", operands)
}

function zigllvm_fpConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "fpConst", operands)
}

function zigllvm_fpValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "fpValue", operands)
}

function zigllvm_gepConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "gepConst", operands)
}

function zigllvm_gepValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "gepValue", operands)
}

function zigllvm_get(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "get", operands)
}

function zigllvm_getConstantIndex(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "getConstantIndex", operands)
}

function zigllvm_getGlobal(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "getGlobal", operands)
}

function zigllvm_getIntrinsic(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "getIntrinsic", operands)
}

function zigllvm_getMetadataIndex(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "getMetadataIndex", operands)
}

function zigllvm_getOffsetConstantIndex(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "getOffsetConstantIndex", operands)
}

function zigllvm_getOffsetValueIndex(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "getOffsetValueIndex", operands)
}

function zigllvm_getOffsetValueSignedIndex(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "getOffsetValueSignedIndex", operands)
}

function zigllvm_getOptionalMetadataIndex(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "getOptionalMetadataIndex", operands)
}

function zigllvm_getValueIndex(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "getValueIndex", operands)
}

function zigllvm_halfConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "halfConst", operands)
}

function zigllvm_halfValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "halfValue", operands)
}

function zigllvm_intConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "intConst", operands)
}

function zigllvm_intType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "intType", operands)
}

function zigllvm_intValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "intValue", operands)
}

function zigllvm_metadataConstant(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "metadataConstant", operands)
}

function zigllvm_metadataString(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "metadataString", operands)
}

function zigllvm_metadataStringFmt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "metadataStringFmt", operands)
}

function zigllvm_metadataStringFmtAssumeCapacity(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "metadataStringFmtAssumeCapacity", operands)
}

function zigllvm_metadataStringFromStrtabString(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "metadataStringFromStrtabString", operands)
}

function zigllvm_metadataTuple(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "metadataTuple", operands)
}

function zigllvm_metadataTupleOptionals(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "metadataTupleOptionals", operands)
}

function zigllvm_namedTypeSetBody(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "namedTypeSetBody", operands)
}

function zigllvm_nanConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "nanConst", operands)
}

function zigllvm_nanValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "nanValue", operands)
}

function zigllvm_noCfiConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "noCfiConst", operands)
}

function zigllvm_noCfiValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "noCfiValue", operands)
}

function zigllvm_noneConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "noneConst", operands)
}

function zigllvm_noneValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "noneValue", operands)
}

function zigllvm_nullConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "nullConst", operands)
}

function zigllvm_nullValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "nullValue", operands)
}

function zigllvm_numConstants(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "numConstants", operands)
}

function zigllvm_numGlobals(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "numGlobals", operands)
}

function zigllvm_offset(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "offset", operands)
}

function zigllvm_opaqueType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "opaqueType", operands)
}

function zigllvm_poisonConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "poisonConst", operands)
}

function zigllvm_poisonValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "poisonValue", operands)
}

function zigllvm_ppc_fp128Const(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "ppc_fp128Const", operands)
}

function zigllvm_ppc_fp128Value(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "ppc_fp128Value", operands)
}

function zigllvm_ptrType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "ptrType", operands)
}

function zigllvm_resolveAlignmentForwardReference(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "resolveAlignmentForwardReference", operands)
}

function zigllvm_resolveDebugForwardReference(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "resolveDebugForwardReference", operands)
}

function zigllvm_splatConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "splatConst", operands)
}

function zigllvm_splatValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "splatValue", operands)
}

function zigllvm_string(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "string", operands)
}

function zigllvm_stringConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "stringConst", operands)
}

function zigllvm_stringIfExists(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "stringIfExists", operands)
}

function zigllvm_stringNull(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "stringNull", operands)
}

function zigllvm_stringValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "stringValue", operands)
}

function zigllvm_strtabString(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "strtabString", operands)
}

function zigllvm_strtabStringFmt(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "strtabStringFmt", operands)
}

function zigllvm_strtabStringFmtAssumeCapacity(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "strtabStringFmtAssumeCapacity", operands)
}

function zigllvm_strtabStringIfExists(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "strtabStringIfExists", operands)
}

function zigllvm_structConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "structConst", operands)
}

function zigllvm_structType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "structType", operands)
}

function zigllvm_structValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "structValue", operands)
}

function zigllvm_toBitcode(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "toBitcode", operands)
}

function zigllvm_trailingMetadataString(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "trailingMetadataString", operands)
}

function zigllvm_trailingMetadataStringAssumeCapacity(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "trailingMetadataStringAssumeCapacity", operands)
}

function zigllvm_trailingString(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "trailingString", operands)
}

function zigllvm_trailingStringAssumeCapacity(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "trailingStringAssumeCapacity", operands)
}

function zigllvm_trailingStrtabString(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "trailingStrtabString", operands)
}

function zigllvm_trailingStrtabStringAssumeCapacity(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "trailingStrtabStringAssumeCapacity", operands)
}

function zigllvm_tripleForTarget(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "tripleForTarget", operands)
}

function zigllvm_undefConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "undefConst", operands)
}

function zigllvm_undefValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "undefValue", operands)
}

function zigllvm_vectorConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "vectorConst", operands)
}

function zigllvm_vectorType(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "vectorType", operands)
}

function zigllvm_vectorValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "vectorValue", operands)
}

function zigllvm_x86_fp80Const(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "x86_fp80Const", operands)
}

function zigllvm_x86_fp80Value(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "x86_fp80Value", operands)
}

function zigllvm_zeroInitConst(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "zeroInitConst", operands)
}

function zigllvm_zeroInitValue(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "zeroInitValue", operands)
}

// Nested Zig Builder declaration types (aliases of the textual wrapper handles)
// and value/kind declarations used by the X builder API.
alias ZigLlvmAliasIndex = ZigLlvmAlias
alias ZigLlvmAtomicOrderingPrefixed = ZigLlvmAtomicOrdering
alias ZigLlvmAttributeAllocKind = ZigLlvmAttribute
alias ZigLlvmAttributeAllocSize = ZigLlvmAttribute
alias ZigLlvmAttributeCaptures = ZigLlvmAttribute
choice ZigLlvmCapturesComponents { none, all }
alias ZigLlvmAttributeIndex = ZigLlvmAttribute
alias ZigLlvmAttributeKind = ZigLlvmAttribute
alias ZigLlvmAttributeMemory = ZigLlvmAttribute
alias ZigLlvmAttributeUwTable = ZigLlvmAttribute
alias ZigLlvmAttributeVScaleRange = ZigLlvmAttribute
alias ZigLlvmConstantAggregate = ZigLlvmConstant
alias ZigLlvmConstantAssembly = ZigLlvmConstant
alias ZigLlvmConstantBinary = ZigLlvmConstant
alias ZigLlvmConstantBlockAddress = ZigLlvmConstant
alias ZigLlvmConstantCast = ZigLlvmConstant
alias ZigLlvmConstantDouble = ZigLlvmConstant
alias ZigLlvmConstantFp128 = ZigLlvmConstant
alias ZigLlvmConstantFp80 = ZigLlvmConstant
alias ZigLlvmConstantGetElementPtr = ZigLlvmConstant
alias ZigLlvmConstantInteger = ZigLlvmConstant
alias ZigLlvmConstantItem = ZigLlvmConstant
alias ZigLlvmConstantSplat = ZigLlvmConstant
alias ZigLlvmConstantTag = ZigLlvmConstant
constant ZIGLLVM_FAST_MATH_FAST = ZigLlvmFastMath(value: "fast")
alias ZigLlvmFunctionBlock = ZigLlvmFunction
alias ZigLlvmFunctionIndex = ZigLlvmFunction
alias ZigLlvmFunctionInstruction = ZigLlvmFunction
alias ZigLlvmGlobalIndex = ZigLlvmGlobal
alias ZigLlvmMemoryAccessKindPrefixed = ZigLlvmMemoryAccessKind
alias ZigLlvmSyncScopePrefixed = ZigLlvmSyncScope
alias ZigLlvmThreadLocalPrefixed = ZigLlvmThreadLocal
alias ZigLlvmTypeArray = ZigLlvmType
alias ZigLlvmTypeFunction = ZigLlvmType
alias ZigLlvmTypeItem = ZigLlvmType
alias ZigLlvmTypeNamedStructure = ZigLlvmType
alias ZigLlvmTypeSimple = ZigLlvmType
alias ZigLlvmTypeStructure = ZigLlvmType
alias ZigLlvmTypeTag = ZigLlvmType
alias ZigLlvmTypeTarget = ZigLlvmType
alias ZigLlvmTypeVector = ZigLlvmType
constant ZIGLLVM_TYPE_PTR_AMDGPU_CONSTANT = ZigLlvmType(value: "ptr addrspace(4)")
alias ZigLlvmVariableIndex = ZigLlvmVariable
alias ZigLlvmWipFunctionBlock = ZigLlvmWipFunction
alias ZigLlvmWipFunctionCursor = ZigLlvmWipFunction
alias ZigLlvmWipFunctionInstruction = ZigLlvmWipFunction
alias ZigLlvmWipFunctionWipPhi = ZigLlvmWipFunction
alias ZigLlvmWipFunctionWipSwitch = ZigLlvmWipFunction

function zigllvm_Function_arg(mutable builder: ZigLlvmBuilder, operands: [string]) -> string {
    return zigllvm_call(builder, "Function.arg", operands)
}
