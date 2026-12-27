// X standard library: MIR builder helpers (module mirx)
//
// Represents core::intrinsics::mir macro operations as a small MIR
// instruction record (opcode + target/value operands).  Builders mirror the
// MIR building API: Assume, Call, Cast*, Checked, Discriminant, Drop, Field,
// Goto, Move, Offset, PtrMetadata, Return*, SetDiscriminant, Static*,
// Storage*, TailCall, Unreachable, Unwind*, Variant, mir and place.

module mirx

import errors

choice BasicBlock {
    normal_block(value: integer),
    cleanup_block(value: integer),
}

choice UnwindTerminateReason {
    abi_reason,
    in_cleanup,
}

record MirPlace {
    place_name: string,
    place_offset: integer,
}

record MirOp {
    opcode: string,
    target: integer,
    value: integer,
}

function mirx_op(opcode: string, target: integer, value: integer) -> MirOp {
    return MirOp(opcode: opcode, target: target, value: value)
}

function mirx_assume(condition: boolean) -> MirOp {
    if not condition then { errors.panic("mirx: assumption failed") }
    return MirOp(opcode: "assume", target: 0, value: 1)
}

function mirx_basic_block_normal(index: integer) -> BasicBlock {
    return BasicBlock.normal_block(value: index)
}

function mirx_basic_block_cleanup(index: integer) -> BasicBlock {
    return BasicBlock.cleanup_block(value: index)
}

function mirx_call(target: integer, function_index: integer) -> MirOp {
    return MirOp(opcode: "call", target: target, value: function_index)
}

function mirx_cast_ptr_to_ptr(target: integer, value: integer) -> MirOp {
    return MirOp(opcode: "cast_ptr_to_ptr", target: target, value: value)
}

function mirx_cast_transmute(target: integer, value: integer) -> MirOp {
    return MirOp(opcode: "cast_transmute", target: target, value: value)
}

function mirx_cast_unsize(target: integer, value: integer) -> MirOp {
    return MirOp(opcode: "cast_unsize", target: target, value: value)
}

function mirx_checked(target: integer, value: integer) -> MirOp {
    return MirOp(opcode: "checked", target: target, value: value)
}

function mirx_discriminant(target: integer, value: integer) -> MirOp {
    return MirOp(opcode: "discriminant", target: target, value: value)
}

function mirx_drop(target: integer, value: integer) -> MirOp {
    return MirOp(opcode: "drop", target: target, value: value)
}

function mirx_field(target: integer, field_index: integer) -> MirOp {
    return MirOp(opcode: "field", target: target, value: field_index)
}

function mirx_goto(target: integer) -> MirOp {
    return MirOp(opcode: "goto", target: target, value: 0)
}

function mirx_move(target: integer, value: integer) -> MirOp {
    return MirOp(opcode: "move", target: target, value: value)
}

function mirx_offset(target: integer, value: integer) -> MirOp {
    return MirOp(opcode: "offset", target: target, value: value)
}

function mirx_ptr_metadata(target: integer, value: integer) -> MirOp {
    return MirOp(opcode: "ptr_metadata", target: target, value: value)
}

function mirx_return_value(value: integer) -> MirOp {
    return MirOp(opcode: "return", target: 0, value: value)
}

function mirx_return_to(target: integer) -> MirOp {
    return MirOp(opcode: "return_to", target: target, value: 0)
}

function mirx_return_to_arg(target: integer) -> MirOp {
    return MirOp(opcode: "return_to_arg", target: target, value: 0)
}

function mirx_set_discriminant(target: integer, value: integer) -> MirOp {
    return MirOp(opcode: "set_discriminant", target: target, value: value)
}

function mirx_static(name: string) -> MirOp {
    return MirOp(opcode: "static", target: 0, value: name.length())
}

function mirx_static_mut(name: string) -> MirOp {
    return MirOp(opcode: "static_mut", target: 0, value: name.length())
}

function mirx_storage_dead(local: integer) -> MirOp {
    return MirOp(opcode: "storage_dead", target: local, value: 0)
}

function mirx_storage_live(local: integer) -> MirOp {
    return MirOp(opcode: "storage_live", target: local, value: 0)
}

function mirx_tail_call(target: integer, function_index: integer) -> MirOp {
    return MirOp(opcode: "tail_call", target: target, value: function_index)
}

function mirx_unreachable() -> MirOp {
    errors.panic("mirx: unreachable")
}

function mirx_unwind_action_arg(target: integer, value: integer) -> MirOp {
    return MirOp(opcode: "unwind_action_arg", target: target, value: value)
}

function mirx_unwind_cleanup(target: integer) -> MirOp {
    return MirOp(opcode: "unwind_cleanup", target: target, value: 0)
}

function mirx_unwind_continue(target: integer) -> MirOp {
    return MirOp(opcode: "unwind_continue", target: target, value: 0)
}

function mirx_unwind_resume(target: integer) -> MirOp {
    return MirOp(opcode: "unwind_resume", target: target, value: 0)
}

function mirx_unwind_terminate(target: integer) -> MirOp {
    return MirOp(opcode: "unwind_terminate", target: target, value: 0)
}

function mirx_unwind_terminate_reason(reason: UnwindTerminateReason) -> MirOp {
    when reason is {
        UnwindTerminateReason.abi_reason => { return MirOp(opcode: "unwind_terminate_reason", target: 0, value: 0) }
        UnwindTerminateReason.in_cleanup => { return MirOp(opcode: "unwind_terminate_reason", target: 0, value: 1) }
    }
}

function mirx_unwind_unreachable() -> MirOp {
    errors.panic("mirx: unwind unreachable")
}

function mirx_variant(target: integer, value: integer) -> MirOp {
    return MirOp(opcode: "variant", target: target, value: value)
}

function mirx_mir(opcode: string) -> MirOp {
    return MirOp(opcode: opcode, target: 0, value: 0)
}

function mirx_place(name: string, offset: integer) -> MirPlace {
    return MirPlace(place_name: name, place_offset: offset)
}

function mirx_rustc_peek<T>(value: T) -> T {
    return value
}
