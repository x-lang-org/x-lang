// X standard library: Zig ZIR container and helper types (module zigzir)
//
// Pure-X declarations and helper implementations for the public std.zig.Zir
// container/index/flag surface. Full ZIR instruction lowering belongs to the
// compiler; record declarations and bit/index helpers are provided here.

module zigzir

import format
import strings
import lists

record ZigZirDeclContents {
    decls: [string],
}

record ZigZirDeclFlags {
    flags: integer,
}

record ZigZirSwitchBlock {
    scalar_cases_len: integer,
    multi_cases_len: integer,
    items: [string],
    any_ranges: boolean,
}

record ZigZirFieldIterator {
    fields: [string],
    index: integer,
}

record ZigZirCaseIterator {
    cases: [string],
    index: integer,
}

record ZigZirInstRef {
    value: integer,
}

function zigzir_decl_contents_init(decls: [string]) -> ZigZirDeclContents {
    return ZigZirDeclContents(decls: decls)
}

function zigzir_decl_contents_clear(contents: ZigZirDeclContents) -> ZigZirDeclContents {
    return ZigZirDeclContents(decls: [])
}

function zigzir_decl_contents_deinit(contents: ZigZirDeclContents) {
    lists.clear(contents.decls)
}

function zigzir_inst_index_to_optional(index: integer) -> integer { return index }
function zigzir_inst_index_to_ref(index: integer) -> integer { return index }
function zigzir_inst_optional_index_unwrap(index: integer) -> integer { return index }
function zigzir_inst_ref_to_index(ref_value: integer) -> integer { return ref_value }
function zigzir_inst_ref_to_index_allow_none(ref_value: integer) -> Option<integer> {
    if ref_value < 0 then { return Option.none }
    return Option.some(value: ref_value)
}
function zigzir_inst_ref_static_len() -> integer { return 1024 }
function zigzir_inst_data_get(data: [integer], index: integer) -> integer {
    if index < 0 or index >= data.length() then { return 0 }
    return data[index]
}
function zigzir_inst_data_get_str(data: [string], index: integer) -> string {
    if index < 0 or index >= data.length() then { return "" }
    return data[index]
}
function zigzir_inst_capture_wrap(value: integer) -> integer { return value }
function zigzir_inst_capture_unwrap(value: integer) -> integer { return value }
function zigzir_inst_capture_unwrapped(value: integer) -> integer { return value }

function zigzir_decl_flags_has_lib_name(flags: ZigZirDeclFlags) -> boolean { return (flags.flags & 1) != 0 }
function zigzir_decl_flags_has_name(flags: ZigZirDeclFlags) -> boolean { return (flags.flags & 2) != 0 }
function zigzir_decl_flags_has_special_bodies(flags: ZigZirDeclFlags) -> boolean { return (flags.flags & 4) != 0 }
function zigzir_decl_flags_has_type_body(flags: ZigZirDeclFlags) -> boolean { return (flags.flags & 8) != 0 }
function zigzir_decl_flags_has_value_body(flags: ZigZirDeclFlags) -> boolean { return (flags.flags & 16) != 0 }
function zigzir_decl_flags_is_pub(flags: ZigZirDeclFlags) -> boolean { return (flags.flags & 32) != 0 }
function zigzir_decl_flags_is_threadlocal(flags: ZigZirDeclFlags) -> boolean { return (flags.flags & 64) != 0 }
function zigzir_decl_flags_kind(flags: ZigZirDeclFlags) -> string {
    if (flags.flags & 128) != 0 then { return "const" }
    return "var"
}
function zigzir_decl_flags_linkage(flags: ZigZirDeclFlags) -> string { return "internal" }

function zigzir_switch_block_any_ranges(block: ZigZirSwitchBlock) -> boolean { return block.any_ranges }
function zigzir_switch_block_multi_cases_len(block: ZigZirSwitchBlock) -> integer { return block.multi_cases_len }
function zigzir_switch_block_scalar_cases_len(block: ZigZirSwitchBlock) -> integer { return block.scalar_cases_len }
function zigzir_switch_block_total_items_len(block: ZigZirSwitchBlock) -> integer { return block.items.length() }
function zigzir_switch_block_iterate_cases(block: ZigZirSwitchBlock) -> ZigZirCaseIterator {
    return ZigZirCaseIterator(cases: block.items, index: 0)
}
function zigzir_case_iterator_next(iterator: ZigZirCaseIterator) -> ZigZirCaseIterator {
    if iterator.index < iterator.cases.length() then { return ZigZirCaseIterator(cases: iterator.cases, index: iterator.index + 1) }
    return iterator
}

function zigzir_field_iterator_next(iterator: ZigZirFieldIterator) -> ZigZirFieldIterator {
    if iterator.index < iterator.fields.length() then { return ZigZirFieldIterator(fields: iterator.fields, index: iterator.index + 1) }
    return iterator
}
function zigzir_struct_decl_iterate_fields(fields: [string]) -> ZigZirFieldIterator {
    return ZigZirFieldIterator(fields: fields, index: 0)
}
function zigzir_enum_decl_iterate_fields(fields: [string]) -> ZigZirFieldIterator {
    return ZigZirFieldIterator(fields: fields, index: 0)
}
function zigzir_union_decl_iterate_fields(fields: [string]) -> ZigZirFieldIterator {
    return ZigZirFieldIterator(fields: fields, index: 0)
}
function zigzir_opaque_decl_iterate_fields(fields: [string]) -> ZigZirFieldIterator {
    return ZigZirFieldIterator(fields: fields, index: 0)
}

function zigzir_inst_tag_is_always_void(tag: string) -> boolean {
    return tag == "break_inline" or tag == "ret_void" or tag == "store" or tag == "dbg_stmt"
}
function zigzir_inst_tag_is_no_return(tag: string) -> boolean {
    return tag == "ret" or tag == "ret_void" or tag == "ret_ref" or tag == "ret_err" or tag == "ret_safe" or tag == "break_inline" or tag == "unreachable"
}
function zigzir_inst_tag_data_tags() -> [string] {
    return ["tag", "str", "decl", "type_info"]
}

function zigzir_inst_switch_item_info_wrap(value: integer) -> integer { return value }
function zigzir_inst_switch_item_info_unwrap(value: integer) -> integer { return value }
function zigzir_inst_switch_item_info_body_len(value: integer) -> integer { return value & 65535 }
function zigzir_compile_errors_item_notes_len(value: integer) -> integer { return value & 65535 }

function zigzir_has_compile_errors(flag: boolean) -> boolean { return flag }
function zigzir_lowering_failed(flag: boolean) -> boolean { return flag }
function zigzir_assert_trackable() -> boolean { return true }
choice ZigZirInstTag {
add,
addwrap,
add_sat,
add_unsafe,
sub,
subwrap,
sub_sat,
mul,
mulwrap,
mul_sat,
div_exact,
div_floor,
div_ceil,
div_trunc,
mod,
rem,
mod_rem,
shl,
shl_exact,
shl_sat,
shr,
shr_exact,
param,
param_comptime,
param_anytype,
param_anytype_comptime,
array_cat,
array_type,
array_type_sentinel,
reify_int,
vector_type,
elem_type,
indexable_ptr_elem_type,
splat_op_result_ty,
from_backing_int_arg_ty,
indexable_ptr_len,
anyframe_type,
as_node,
as_shift_operand,
bit_and,
bitcast,
bit_not,
bit_or,
block,
block_comptime,
block_inline,
declaration,
suspend_block,
bool_not,
bool_br_and,
bool_br_or,
break_inline,
switch_continue,
check_comptime_control_flow,
call,
field_call,
builtin_call,
cmp_lt,
cmp_lte,
cmp_eq,
cmp_gte,
cmp_gt,
cmp_neq,
condbr,
condbr_inline,
try_ptr,
error_set_decl,
dbg_stmt,
dbg_var_ptr,
dbg_var_val,
decl_ref,
decl_val,
load,
div,
elem_ptr_node,
elem_ptr,
elem_ptr_load,
elem_val,
elem_val_imm,
ensure_result_used,
ensure_result_non_error,
ensure_err_union_payload_void,
error_union_type,
error_value,
field_ptr,
field_ptr_load,
field_ptr_named,
field_ptr_named_load,
func,
func_inferred,
func_fancy,
import,
int,
int_big,
float,
float128,
int_type,
is_non_null,
is_non_null_ptr,
is_non_err,
is_non_err_ptr,
ret_is_non_err,
loop,
repeat,
repeat_inline,
for_len,
merge_error_sets,
ref,
deref,
ref_deref,
ret_node,
ret_load,
ret_implicit,
ret_err_value,
ret_ptr,
ret_type,
ptr_type,
slice_start,
slice_end,
slice_sentinel,
slice_length,
slice_sentinel_ty,
store_node,
store_to_inferred_ptr,
str,
negate,
negate_wrap,
typeof,
typeof_builtin,
typeof_log2_int_type,
xor,
optional_type,
optional_payload_safe,
optional_payload_unsafe,
optional_payload_safe_ptr,
optional_payload_unsafe_ptr,
err_union_payload_unsafe,
err_union_payload_unsafe_ptr,
err_union_code,
err_union_code_ptr,
enum_literal,
decl_literal,
decl_literal_no_coerce,
switch_block,
switch_block_ref,
switch_block_err_union,
validate_destructure,
field_type_ref,
opt_eu_base_ptr_init,
coerce_ptr_elem_ty,
validate_ref_ty,
validate_const,
struct_init_empty,
struct_init_empty_result,
struct_init_empty_ref_result,
struct_init_anon,
struct_init,
struct_init_ref,
validate_struct_init_ty,
validate_struct_init_result_ty,
validate_ptr_struct_init,
struct_init_field_type,
struct_init_field_ptr,
array_init_anon,
array_init,
array_init_ref,
validate_array_init_ty,
validate_array_init_result_ty,
validate_array_init_ref_ty,
validate_ptr_array_init,
array_init_elem_type,
array_init_elem_ptr,
union_init,
type_info,
size_of,
bit_size_of,
int_from_ptr,
compile_error,
set_eval_branch_quota,
int_from_enum,
backing_int,
align_of,
int_from_bool,
embed_file,
error_name,
panic,
trap,
set_runtime_safety,
sqrt,
sin,
cos,
tan,
exp,
exp2,
log,
log2,
log10,
abs,
floor,
ceil,
trunc,
round,
tag_name,
type_name,
frame_type,
int_from_float,
float_from_int,
ptr_from_int,
enum_from_int,
from_backing_int,
float_cast,
int_cast,
ptr_cast,
truncate,
has_decl,
has_field,
clz,
ctz,
pop_count,
byte_swap,
bit_reverse,
bit_offset_of,
offset_of,
splat,
reduce,
shuffle,
atomic_load,
atomic_rmw,
atomic_store,
mul_add,
memcpy,
memmove,
memset,
min,
max,
alloc,
alloc_mut,
alloc_comptime_mut,
alloc_inferred,
alloc_inferred_mut,
alloc_inferred_comptime,
alloc_inferred_comptime_mut,
resolve_inferred_alloc,
make_ptr_const,
save_err_ret_index,
restore_err_ret_index_unconditional,
restore_err_ret_index_fn_entry,
extended
}


record ZigZirDecl_ExtraIndex {
    value: string,
    code: integer,
}
record ZigZirDecl_FnInfo {
    value: string,
    code: integer,
}
record ZigZirDecl_Header {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_AllocExtended {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_AllocExtended_Small {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_ArrayInit {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_ArrayInitRefTy {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_ArrayTypeSentinel {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_As {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Asm {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Asm_Input {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Asm_Output {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Asm_Small {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_AtomicLoad {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_AtomicRmw {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_AtomicStore {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Bin {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_BinNode {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Block {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_BlockComptime {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_BoolBr {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Break {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_BuiltinCall {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_BuiltinCall_Flags {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Call {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Call_Flags {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Call_Flags_PackedArgsLen {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Call_Flags_PackedModifier {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Capture {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Cmpxchg {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_CompileErrors {
    message: string,
}
record ZigZirDecl_Inst_CompileErrors_Item {
    message: string,
}
record ZigZirDecl_Inst_CondBr {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Data {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Data_FieldEnum {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Declaration {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Declaration_Bodies {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Declaration_Flags {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Declaration_Name {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Declaration_Unwrapped {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Declaration_Unwrapped_Kind {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Declaration_Unwrapped_Linkage {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_ElemPtrImm {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_EnumDecl {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_EnumDecl_Small {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_ErrorSetDecl {
    message: string,
}
record ZigZirDecl_Inst_Export {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Extended {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Extended_InstData {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Field {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_FieldCall {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_FieldNamed {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_FieldParentPtr {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_FieldType {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_FieldTypeRef {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Float128 {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_FullPtrCastFlags {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Func {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Func_RetTy {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Func_SrcLocs {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_FuncFancy {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_FuncFancy_Bits {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Import {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Imports {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Imports_Item {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_InplaceOp {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_LineColumn {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_MulAdd {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_MultiOp {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_NameStrategy {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_NodeMultiOp {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_OpaqueDecl {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_OpaqueDecl_Small {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Param {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Param_Type {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_PtrType {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_ReifyEnum {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_ReifyFn {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_ReifyPointer {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_ReifySliceArgInfo {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_ReifySpirvType {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_ReifyStruct {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_ReifyUnion {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_RestoreErrRetIndex {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_RoundOp {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Select {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Shuffle {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_SliceEnd {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_SliceLength {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_SliceSentinel {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_SliceStart {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Src {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_StdLangValue {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_StructDecl {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_StructDecl_Small {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_StructInit {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_StructInit_Item {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_StructInitAnon {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_StructInitAnon_Item {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_SwitchBlock {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_SwitchBlock_Bits {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_SwitchBlock_Bits_ScalarCasesLen {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_SwitchBlock_ItemInfo {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_SwitchBlock_ItemInfo_Kind {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_SwitchBlock_ItemInfo_Unwrapped {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_SwitchBlock_ProngInfo {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_SwitchBlock_ProngInfo_Capture {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_SwitchBlock_ProngInfo_Else {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_SwitchBlock_ProngInfo_NonErr {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_Try {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_TupleDecl {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_TypeOfPeer {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_UnNode {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_UnionDecl {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_UnionDecl_Kind {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_UnionDecl_Small {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_UnionInit {
    value: string,
    code: integer,
}
record ZigZirDecl_Inst_ValidateDestructure {
    value: string,
    code: integer,
}
record ZigZirDecl_NullTerminatedString {
    value: string,
    code: integer,
}
record ZigZirDecl_UnwrappedEnumDecl {
    value: string,
    code: integer,
}
record ZigZirDecl_UnwrappedEnumDecl_FieldIterator_Field {
    value: string,
    code: integer,
}
record ZigZirDecl_UnwrappedOpaqueDecl {
    value: string,
    code: integer,
}
record ZigZirDecl_UnwrappedStructDecl {
    value: string,
    code: integer,
}
record ZigZirDecl_UnwrappedStructDecl_FieldIterator_Field {
    value: string,
    code: integer,
}
record ZigZirDecl_UnwrappedSwitchBlock_Case {
    value: string,
    code: integer,
}
record ZigZirDecl_UnwrappedSwitchBlock_Case_Else {
    value: string,
    code: integer,
}
record ZigZirDecl_UnwrappedSwitchBlock_Case_Index {
    value: string,
    code: integer,
}
record ZigZirDecl_UnwrappedSwitchBlock_Case_NonErr {
    value: string,
    code: integer,
}
record ZigZirDecl_UnwrappedUnionDecl {
    value: string,
    code: integer,
}
record ZigZirDecl_UnwrappedUnionDecl_FieldIterator_Field {
    value: string,
    code: integer,
}

function zigzir_declaration_name_is_named_test(name: string) -> boolean {
    if name == "comptime" or name == "unnamed_test" then { return false }
    return true
}
function zigzir_declaration_name_to_string(name: string) -> string {
    if name == "comptime" or name == "unnamed_test" then { return "" }
    return name
}
function zigzir_full_ptr_cast_flags_need_result_type_builtin_name(flags: integer) -> string {
    if (flags & 1) != 0 then { return "@ptrCast" }
    if (flags & 2) != 0 then { return "@alignCast" }
    if (flags & 4) != 0 then { return "@addrSpaceCast" }
    return ""
}
function zigzir_union_decl_kind_has_arg_type(kind: string) -> boolean {
    return kind == "tagged_explicit" or kind == "tagged_enum_explicit" or kind == "packed_explicit"
}
function zigzir_union_decl_kind_layout(kind: string) -> string {
    if kind == "extern" then { return "extern" }
    if kind == "packed" or kind == "packed_explicit" then { return "packed" }
    return "auto"
}
function zigzir_case_index_at(value: integer) -> integer { return value }
// This module keeps only pure value helpers and record factories; it owns no
// global ZIR container or allocator state, so teardown has nothing to free.
function zigzir_deinit() { }
function zigzir_inst_tracking_version() -> integer { return 1 }

// --- Additional Zir container accessors built on string/extra-data containers ---

function zigzir_inst_declaration_get_bodies(decl: string) -> [string] {
    return strings.split(decl, ";")
}

function zigzir_inst_float128_get(value: string) -> (integer, integer) {
    let sep = strings.find(value, ",")
    let mutable hi = 0
    let mutable lo = 0
    when sep is {
        Option.some(value: pos) => {
            hi = zigzir_parse_int(value[from 0 until pos])
            lo = zigzir_parse_int(value[from pos + 1 until value.length()])
        }
        Option.none => { lo = zigzir_parse_int(value) }
    }
    return (hi, lo)
}
function zigzir_parse_int(text: string) -> integer {
    let trimmed = strings.trim(text)
    let mutable mut_v = 0
    let mutable i = 0
    let mutable neg = false
    if trimmed.length() > 0 and trimmed[0] == '-' then { neg = true; i = 1 }
    while i < trimmed.length() {
        let c = trimmed[i] as integer
        if c >= 48 and c <= 57 then { mut_v = mut_v * 10 + (c - 48) }
        i = i + 1
    }
    if neg then { return -mut_v }
    return mut_v
}
function zigzir_body_slice(items: [string], start: integer, len: integer) -> [string] {
    let mutable mut_out: [string] = []
    let mutable i = start
    while i < start + len and i < items.length() {
        if i >= 0 then { mut_out.push(items[i]) }
        i = i + 1
    }
    return mut_out
}
function zigzir_extra_data(data: [integer], index: integer) -> integer {
    if index < 0 or index >= data.length() then { return 0 }
    return data[index]
}
function zigzir_find_trackable(names: [string], name: string) -> Option<integer> {
    let mutable i = 0
    while i < names.length() {
        if names[i] == name then { return Option.some(value: i) }
        i = i + 1
    }
    return Option.none
}
function zigzir_find_trackable_fields(names: [string]) -> [string] {
    let mutable mut_out: [string] = []
    let mutable i = 0
    while i < names.length() {
        if names[i].length() > 0 then { mut_out.push(names[i]) }
        i = i + 1
    }
    return mut_out
}
function zigzir_get_associated_src_hash(names: [string], index: integer) -> integer {
    if index < 0 or index >= names.length() then { return 0 }
    let text = names[index]
    let mutable mut_h = 2166136261
    let mutable i = 0
    while i < text.length() {
        mut_h = (mut_h ^ (text[i] as integer)) * 16777619
        i = i + 1
    }
    return mut_h
}
function zigzir_get_declaration(contents: ZigZirDeclContents, name: string) -> Option<integer> {
    return zigzir_find_trackable(contents.decls, name)
}
function zigzir_get_enum_decl(contents: ZigZirDeclContents, name: string) -> [string] {
    return zigzir_type_decls_filtered(contents, "enum", name)
}
function zigzir_get_struct_decl(contents: ZigZirDeclContents, name: string) -> [string] {
    return zigzir_type_decls_filtered(contents, "struct", name)
}
function zigzir_get_union_decl(contents: ZigZirDeclContents, name: string) -> [string] {
    return zigzir_type_decls_filtered(contents, "union", name)
}
function zigzir_get_opaque_decl(contents: ZigZirDeclContents, name: string) -> [string] {
    return zigzir_type_decls_filtered(contents, "opaque", name)
}
function zigzir_type_decls_filtered(contents: ZigZirDeclContents, kind: string, name: string) -> [string] {
    let mutable mut_out: [string] = []
    let mutable i = 0
    while i < contents.decls.length() {
        let d = contents.decls[i]
        if strings.starts_with(d, kind + ":") and (name == "" or strings.ends_with(d, ":" + name)) then {
            mut_out.push(d)
        }
        i = i + 1
    }
    return mut_out
}
function zigzir_get_fn_info(contents: ZigZirDeclContents, name: string) -> Option<string> {
    let mutable mut_i = 0
    while mut_i < contents.decls.length() {
        let d = contents.decls[mut_i]
        when strings.find(d, "fn:" + name) is {
            Option.some(value: pos) => { return Option.some(value: d) }
            Option.none => { }
        }
        mut_i = mut_i + 1
    }
    return Option.none
}
function zigzir_get_param_body(contents: ZigZirDeclContents, name: string) -> [string] {
    let mutable mut_out: [string] = []
    let mutable i = 0
    while i < contents.decls.length() {
        if strings.starts_with(contents.decls[i], "param:" + name + ":") then { mut_out.push(contents.decls[i]) }
        i = i + 1
    }
    return mut_out
}
function zigzir_get_param_name(decl: string) -> string {
    let colon = strings.find(decl, ":")
    when colon is {
        Option.some(value: pos) => {
            let rest = decl[from pos + 1 until decl.length()]
            let colon2 = strings.find(rest, ":")
            when colon2 is {
                Option.some(value: p2) => { return rest[from 0 until p2] }
                Option.none => { return rest }
            }
        }
        Option.none => { return decl }
    }
    return ""
}
function zigzir_get_switch_block(contents: ZigZirDeclContents, name: string) -> ZigZirSwitchBlock {
    let mutable mut_block = ZigZirSwitchBlock(scalar_cases_len: 0, multi_cases_len: 0, items: [], any_ranges: false)
    let mutable i = 0
    while i < contents.decls.length() {
        if strings.starts_with(contents.decls[i], "switch:" + name) then {
            let parts = strings.split(contents.decls[i], ",")
            let mutable mut_items: [string] = []
            let mutable k = 0
            while k < parts.length() { mut_items.push(parts[k]); k = k + 1 }
            mut_block = ZigZirSwitchBlock(scalar_cases_len: mut_items.length(), multi_cases_len: 0, items: mut_items, any_ranges: false)
        }
        i = i + 1
    }
    return mut_block
}
function zigzir_null_terminated_string(data: [integer], offset: integer) -> (string, integer) {
    let mutable mut_sb = new_string_builder()
    let mutable i = offset
    while i < data.length() and data[i] != 0 {
        mut_sb.append_char((data[i] & 255) as character)
        i = i + 1
    }
    let mutable mut_next = i
    if mut_next < data.length() then { mut_next = mut_next + 1 }
    return (mut_sb.to_string(), mut_next)
}
function zigzir_ref_slice(refs: [integer], start: integer, len: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable i = start
    while i < start + len and i < refs.length() {
        if i >= 0 then { mut_out.push(refs[i]) }
        i = i + 1
    }
    return mut_out
}
function zigzir_type_decls(contents: ZigZirDeclContents) -> [string] {
    let mutable mut_out: [string] = []
    let mutable i = 0
    while i < contents.decls.length() {
        if strings.starts_with(contents.decls[i], "type:") then { mut_out.push(contents.decls[i]) }
        i = i + 1
    }
    return mut_out
}
