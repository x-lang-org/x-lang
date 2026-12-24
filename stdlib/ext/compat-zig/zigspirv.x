// X standard library: SPIR-V builtin declarations (module zigspirv)
//
// Declares the SPIR-V Scope and MemorySemantics value types and the none
// semantics constant. Builtin shader variables and barrier intrinsics require
// a SPIR-V code-generation target and inline SPIR-V assembly, which the X
// runtime does not provide.

module zigspirv

choice ZigSpirvScope {
    cross_device,
    device,
    workgroup,
    subgroup,
    invocation,
    queue_family,
    shader_call_khr,
}

record ZigSpirvMemorySemantics {
    acquire: boolean,
    release: boolean,
    acquire_release: boolean,
    sequentially_consistent: boolean,
    uniform_memory: boolean,
    subgroup_memory: boolean,
    workgroup_memory: boolean,
    cross_workgroup_memory: boolean,
    atomic_counter_memory: boolean,
    image_memory: boolean,
    output_memory: boolean,
    make_available: boolean,
    make_visible: boolean,
    volatile_memory: boolean,
}

function zigspirv_memory_semantics_none() -> ZigSpirvMemorySemantics {
    return ZigSpirvMemorySemantics(acquire: false, release: false, acquire_release: false, sequentially_consistent: false,
        uniform_memory: false, subgroup_memory: false, workgroup_memory: false, cross_workgroup_memory: false,
        atomic_counter_memory: false, image_memory: false, output_memory: false, make_available: false,
        make_visible: false, volatile_memory: false)
}

// Symbolic SPIR-V declarations for the shader builtins and intrinsics.
// X does not emit SPIR-V assembly; these helpers return structured descriptors
// (builtin id, storage class, opcode, operands) suitable for inspection/testing.

record ZigSpirvBuiltin {
    name: string,
    storage_class: string,
    components: integer,
    scalar_type: string,
    builtin_id: integer,
}

record ZigSpirvInstruction {
    opcode: integer,
    name: string,
    execution_scope: string,
    memory_scope: string,
    semantics_bits: integer,
    operands: [integer],
    sym: string,
}

function zigspirv_builtin(name: string, storage_class: string, components: integer, scalar_type: string, builtin_id: integer) -> ZigSpirvBuiltin {
    return ZigSpirvBuiltin(name: name, storage_class: storage_class, components: components, scalar_type: scalar_type, builtin_id: builtin_id)
}

function zigspirv_position_in() -> ZigSpirvBuiltin { return zigspirv_builtin("position", "input", 4, "f32", 0) }
function zigspirv_position_out() -> ZigSpirvBuiltin { return zigspirv_builtin("position", "output", 4, "f32", 0) }
function zigspirv_point_size_in() -> ZigSpirvBuiltin { return zigspirv_builtin("point_size", "input", 1, "f32", 1) }
function zigspirv_point_size_out() -> ZigSpirvBuiltin { return zigspirv_builtin("point_size", "output", 1, "f32", 1) }
function zigspirv_invocation_id() -> ZigSpirvBuiltin { return zigspirv_builtin("invocation_id", "input", 1, "u32", 4424) }
function zigspirv_frag_coord() -> ZigSpirvBuiltin { return zigspirv_builtin("frag_coord", "input", 4, "f32", 15) }
function zigspirv_point_coord() -> ZigSpirvBuiltin { return zigspirv_builtin("point_coord", "input", 2, "f32", 16) }
function zigspirv_frag_depth() -> ZigSpirvBuiltin { return zigspirv_builtin("frag_depth", "output", 1, "f32", 22) }
function zigspirv_num_workgroups() -> ZigSpirvBuiltin { return zigspirv_builtin("num_workgroups", "input", 3, "u32", 24) }
function zigspirv_workgroup_size() -> ZigSpirvBuiltin { return zigspirv_builtin("workgroup_size", "input", 3, "u32", 25) }
function zigspirv_workgroup_id() -> ZigSpirvBuiltin { return zigspirv_builtin("workgroup_id", "input", 3, "u32", 26) }
function zigspirv_local_invocation_id() -> ZigSpirvBuiltin { return zigspirv_builtin("local_invocation_id", "input", 3, "u32", 27) }
function zigspirv_global_invocation_id() -> ZigSpirvBuiltin { return zigspirv_builtin("global_invocation_id", "input", 3, "u32", 28) }
function zigspirv_vertex_index() -> ZigSpirvBuiltin { return zigspirv_builtin("vertex_index", "input", 1, "u32", 42) }
function zigspirv_instance_index() -> ZigSpirvBuiltin { return zigspirv_builtin("instance_index", "input", 1, "u32", 43) }

function zigspirv_scope_value(scope: ZigSpirvScope) -> integer {
    when scope is {
        ZigSpirvScope.cross_device => { return 0 }
        ZigSpirvScope.device => { return 1 }
        ZigSpirvScope.workgroup => { return 2 }
        ZigSpirvScope.subgroup => { return 3 }
        ZigSpirvScope.invocation => { return 4 }
        ZigSpirvScope.queue_family => { return 5 }
        ZigSpirvScope.shader_call_khr => { return 6 }
    }
    return 0
}

function zigspirv_semantics_bits(sem: ZigSpirvMemorySemantics) -> integer {
    let mutable bits = 0
    if sem.acquire then { bits = bits | 2 }
    if sem.release then { bits = bits | 4 }
    if sem.acquire_release then { bits = bits | 8 }
    if sem.sequentially_consistent then { bits = bits | 16 }
    if sem.uniform_memory then { bits = bits | 64 }
    if sem.subgroup_memory then { bits = bits | 128 }
    if sem.workgroup_memory then { bits = bits | 256 }
    if sem.cross_workgroup_memory then { bits = bits | 512 }
    if sem.atomic_counter_memory then { bits = bits | 1024 }
    if sem.image_memory then { bits = bits | 2048 }
    if sem.output_memory then { bits = bits | 4096 }
    if sem.make_available then { bits = bits | 8192 }
    if sem.make_visible then { bits = bits | 16384 }
    if sem.volatile_memory then { bits = bits | 32768 }
    return bits
}

function zigspirv_control_barrier(execution: ZigSpirvScope, memory: ZigSpirvScope, semantics: ZigSpirvMemorySemantics) -> ZigSpirvInstruction {
    let mut_exec = zigspirv_scope_value(execution)
    let mut_mem = zigspirv_scope_value(memory)
    let mut_sem = zigspirv_semantics_bits(semantics)
    return ZigSpirvInstruction(opcode: 224, name: "OpControlBarrier", execution_scope: execution, memory_scope: memory,
        semantics_bits: mut_sem, operands: [mut_exec, mut_mem, mut_sem], sym: "")
}

function zigspirv_memory_barrier(memory: ZigSpirvScope, semantics: ZigSpirvMemorySemantics) -> ZigSpirvInstruction {
    let mut_mem = zigspirv_scope_value(memory)
    let mut_sem = zigspirv_semantics_bits(semantics)
    return ZigSpirvInstruction(opcode: 225, name: "OpMemoryBarrier", execution_scope: memory, memory_scope: memory,
        semantics_bits: mut_sem, operands: [mut_mem, mut_sem], sym: "")
}

function zigspirv_workgroup_barrier() -> ZigSpirvInstruction {
    let sem = ZigSpirvMemorySemantics(acquire: false, release: false, acquire_release: true, sequentially_consistent: false,
        uniform_memory: false, subgroup_memory: false, workgroup_memory: true, cross_workgroup_memory: false,
        atomic_counter_memory: false, image_memory: false, output_memory: false, make_available: false,
        make_visible: false, volatile_memory: false)
    return zigspirv_control_barrier(ZigSpirvScope.workgroup, ZigSpirvScope.workgroup, sem)
}

function zigspirv_spec_const(default_value: integer, spec_id: integer) -> ZigSpirvInstruction {
    return ZigSpirvInstruction(opcode: 50, name: "OpSpecConstant", execution_scope: "constant", memory_scope: "none",
        semantics_bits: 0, operands: [default_value, spec_id], sym: "")
}

function zigspirv_image_sample_implicit_lod(image_ref: integer, coordinate: integer) -> ZigSpirvInstruction {
    return ZigSpirvInstruction(opcode: 87, name: "OpImageSampleImplicitLod", execution_scope: "shader", memory_scope: "image",
        semantics_bits: 0, operands: [image_ref, coordinate], sym: "")
}

function zigspirv_image_query_size(image_ref: integer) -> ZigSpirvInstruction {
    return ZigSpirvInstruction(opcode: 104, name: "OpImageQuerySize", execution_scope: "shader", memory_scope: "image",
        semantics_bits: 0, operands: [image_ref], sym: "")
}

function zigspirv_image_write(image_ref: integer, coordinate: integer, texel: integer) -> ZigSpirvInstruction {
    return ZigSpirvInstruction(opcode: 99, name: "OpImageWrite", execution_scope: "shader", memory_scope: "image",
        semantics_bits: 0, operands: [image_ref, coordinate, texel], sym: "")
}

function zigspirv_set_mesh_outputs(vertex_count: integer, primitive_count: integer) -> ZigSpirvInstruction {
    return ZigSpirvInstruction(opcode: 5296, name: "OpSetMeshOutputsEXT", execution_scope: "mesh", memory_scope: "output",
        semantics_bits: 0, operands: [vertex_count, primitive_count], sym: "")
}
