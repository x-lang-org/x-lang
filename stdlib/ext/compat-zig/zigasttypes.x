// X standard library: Zig AST/ZIR type declarations (module zigasttypes)
//
// Generated enum choices from the Zig compiler AST node/error tags plus record
// declarations for compiler-facing AST/ZIR types.

module zigasttypes

record ZigAstFull {
    source: string,
}

choice ZigAstErrorTag {
chained_comparison_operators,
decl_between_fields,
expected_block,
expected_block_or_assignment,
expected_block_or_expr,
expected_block_or_field,
expected_container_members,
expected_expr,
expected_expr_or_assignment,
expected_expr_or_var_decl,
expected_fn,
expected_inlinable,
expected_labelable,
expected_param_list,
expected_prefix_expr,
expected_primary_type_expr,
expected_pub_item,
expected_return_type,
expected_semi_or_else,
expected_semi_or_lbrace,
expected_statement,
expected_suffix_op,
expected_type_expr,
expected_var_decl,
expected_var_decl_or_fn,
expected_loop_payload,
expected_container,
extern_fn_body,
extra_addrspace_qualifier,
extra_align_qualifier,
ptr_mod_on_array_child_type,
invalid_bit_range,
same_line_doc_comment,
unattached_doc_comment,
test_doc_comment,
comptime_doc_comment,
varargs_nonfinal,
expected_semi_after_decl,
expected_semi_after_stmt,
expected_comma_after_field,
expected_comma_after_arg,
expected_comma_after_param,
expected_comma_after_initializer,
expected_comma_after_switch_prong,
expected_comma_after_for_operand,
expected_comma_after_capture,
expected_initializer,
mismatched_binary_op_whitespace,
invalid_ampersand_ampersand,
c_style_container,
expected_var_const,
wrong_equal_var_decl,
var_const_decl,
zig_style_container,
previous_field,
next_field,
expected_token,
invalid_byte
}

choice ZigAstNodeTag {
root,
test_decl,
global_var_decl,
local_var_decl,
simple_var_decl,
aligned_var_decl,
field_access,
unwrap_optional,
equal_equal,
bang_equal,
less_than,
greater_than,
less_or_equal,
greater_or_equal,
assign_mul,
assign_div,
assign_mod,
assign_add,
assign_sub,
assign_shl,
assign_shl_sat,
assign_shr,
assign_bit_and,
assign_bit_xor,
assign_bit_or,
assign_mul_wrap,
assign_add_wrap,
assign_sub_wrap,
assign_mul_sat,
assign_add_sat,
assign_sub_sat,
assign,
assign_destructure,
merge_error_sets,
mul,
div,
mod,
mul_wrap,
mul_sat,
add,
sub,
array_cat,
add_wrap,
sub_wrap,
add_sat,
sub_sat,
shl,
shl_sat,
shr,
bit_and,
bit_xor,
bit_or,
bool_and,
bool_or,
bool_not,
negation,
bit_not,
negation_wrap,
address_of,
optional_type,
array_type,
array_type_sentinel,
ptr_type_aligned,
ptr_type_sentinel,
ptr_type,
ptr_type_bit_range,
slice_open,
slice,
slice_sentinel,
deref,
array_access,
array_init_one,
array_init_one_comma,
array_init_dot_two,
array_init_dot_two_comma,
array_init_dot,
array_init_dot_comma,
array_init,
array_init_comma,
struct_init_one,
struct_init_one_comma,
struct_init_dot_two,
struct_init_dot_two_comma,
struct_init_dot,
struct_init_dot_comma,
struct_init,
struct_init_comma,
call_one,
call_one_comma,
call,
call_comma,
switch_comma,
switch_case_one,
switch_case_inline_one,
switch_case,
switch_case_inline,
switch_range,
while_simple,
while_cont,
for_simple,
for_range,
if_simple,
fn_proto_simple,
fn_proto_multi,
fn_proto_one,
fn_proto,
fn_decl,
anyframe_type,
anyframe_literal,
char_literal,
number_literal,
unreachable_literal,
identifier,
enum_literal,
string_literal,
multiline_string_literal,
grouped_expression,
builtin_call_two,
builtin_call_two_comma,
builtin_call,
builtin_call_comma,
error_set_decl,
container_decl,
container_decl_trailing,
container_decl_two,
container_decl_two_trailing,
container_decl_arg,
container_decl_arg_trailing,
tagged_union,
tagged_union_trailing,
tagged_union_two,
tagged_union_two_trailing,
tagged_union_enum_tag,
tagged_union_enum_tag_trailing,
container_field_init,
container_field_align,
container_field,
block_two,
block_two_semicolon,
block,
block_semicolon,
asm_simple,
asm_output,
asm_input,
error_value,
error_union,
tree
}

choice ZigAstMode { zig, zon }

record ZigAstDecl_Error {
    message: string,
}
record ZigAstDecl_Node_ArrayTypeSentinel {
    value: string,
    code: integer,
}
record ZigAstDecl_Node_Asm {
    value: string,
    code: integer,
}
record ZigAstDecl_Node_ContainerField {
    value: string,
    code: integer,
}
record ZigAstDecl_Node_Data {
    value: string,
    code: integer,
}
record ZigAstDecl_Node_FnProto {
    value: string,
    code: integer,
}
record ZigAstDecl_Node_FnProtoOne {
    value: string,
    code: integer,
}
record ZigAstDecl_Node_For {
    value: string,
    code: integer,
}
record ZigAstDecl_Node_GlobalVarDecl {
    value: string,
    code: integer,
}
record ZigAstDecl_Node_If {
    value: string,
    code: integer,
}
record ZigAstDecl_Node_LocalVarDecl {
    value: string,
    code: integer,
}
record ZigAstDecl_Node_PtrType {
    value: string,
    code: integer,
}
record ZigAstDecl_Node_PtrTypeBitRange {
    value: string,
    code: integer,
}
record ZigAstDecl_Node_Slice {
    value: string,
    code: integer,
}
record ZigAstDecl_Node_SliceSentinel {
    value: string,
    code: integer,
}
record ZigAstDecl_Node_SubRange {
    value: string,
    code: integer,
}
record ZigAstDecl_Node_While {
    value: string,
    code: integer,
}
record ZigAstDecl_Node_WhileCont {
    value: string,
    code: integer,
}
record ZigAstDecl_ParseOptions {
    value: string,
    code: integer,
}
record ZigAstDecl_Render {
    value: string,
    code: integer,
}
record ZigAstDecl_Render_Error {
    message: string,
}
record ZigAstDecl_Render_Fixups {
    value: string,
    code: integer,
}
record ZigAstDecl_Render_IndentType {
    value: string,
    code: integer,
}
record ZigAstDecl_full_ArrayInit {
    value: string,
    code: integer,
}
record ZigAstDecl_full_ArrayInit_Components {
    value: string,
    code: integer,
}
record ZigAstDecl_full_ArrayType {
    value: string,
    code: integer,
}
record ZigAstDecl_full_ArrayType_Components {
    value: string,
    code: integer,
}
record ZigAstDecl_full_Asm {
    value: string,
    code: integer,
}
record ZigAstDecl_full_Asm_Components {
    value: string,
    code: integer,
}
record ZigAstDecl_full_AssignDestructure {
    value: string,
    code: integer,
}
record ZigAstDecl_full_AssignDestructure_Components {
    value: string,
    code: integer,
}
record ZigAstDecl_full_Call {
    value: string,
    code: integer,
}
record ZigAstDecl_full_Call_Components {
    value: string,
    code: integer,
}
record ZigAstDecl_full_ContainerDecl {
    value: string,
    code: integer,
}
record ZigAstDecl_full_ContainerDecl_Components {
    value: string,
    code: integer,
}
record ZigAstDecl_full_ContainerField {
    value: string,
    code: integer,
}
record ZigAstDecl_full_ContainerField_Components {
    value: string,
    code: integer,
}
record ZigAstDecl_full_FnProto {
    value: string,
    code: integer,
}
record ZigAstDecl_full_FnProto_Components {
    value: string,
    code: integer,
}
record ZigAstDecl_full_FnProto_Iterator {
    value: string,
    code: integer,
}
record ZigAstDecl_full_FnProto_Param {
    value: string,
    code: integer,
}
record ZigAstDecl_full_For {
    value: string,
    code: integer,
}
record ZigAstDecl_full_For_Components {
    value: string,
    code: integer,
}
record ZigAstDecl_full_If {
    value: string,
    code: integer,
}
record ZigAstDecl_full_If_Components {
    value: string,
    code: integer,
}
record ZigAstDecl_full_PtrType {
    value: string,
    code: integer,
}
record ZigAstDecl_full_PtrType_Components {
    value: string,
    code: integer,
}
record ZigAstDecl_full_Slice {
    value: string,
    code: integer,
}
record ZigAstDecl_full_Slice_Components {
    value: string,
    code: integer,
}
record ZigAstDecl_full_StructInit {
    value: string,
    code: integer,
}
record ZigAstDecl_full_StructInit_Components {
    value: string,
    code: integer,
}
record ZigAstDecl_full_Switch {
    value: string,
    code: integer,
}
record ZigAstDecl_full_Switch_Components {
    value: string,
    code: integer,
}
record ZigAstDecl_full_SwitchCase {
    value: string,
    code: integer,
}
record ZigAstDecl_full_SwitchCase_Components {
    value: string,
    code: integer,
}
record ZigAstDecl_full_VarDecl {
    value: string,
    code: integer,
}
record ZigAstDecl_full_VarDecl_Components {
    value: string,
    code: integer,
}
record ZigAstDecl_full_While {
    value: string,
    code: integer,
}
record ZigAstDecl_full_While_Components {
    value: string,
    code: integer,
}
