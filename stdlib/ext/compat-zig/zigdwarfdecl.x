// X standard library compatibility layer: Zig 0.17 std.dwarf declarations (module zigdwarfdecl)
//
// Generated declaration surface: records, enum choices, aliases and
// constants extracted from the Zig 0.17.1 standard library.

module zigdwarfdecl

record ZigDwarfDecl_AT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigDwarfDecl_ATE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigDwarfDecl_EH {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigDwarfDecl_EH_PE_Rel {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigDwarfDecl_EH_PE_Type {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigDwarfDecl_FORM {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigDwarfDecl_Format {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigDwarfDecl_LANG {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigDwarfDecl_OP {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigDwarfDecl_TAG {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

choice ZigDwarfChoice_ACCESS {
    private,
    protected,
    public_case
}

choice ZigDwarfChoice_CC {
    hi_user,
    lo_user
}

choice ZigDwarfChoice_CFA {
    gnu_args_size,
    gnu_negative_offset_extended,
    gnu_window_save,
    mips_advance_loc8,
    advance_loc,
    advance_loc1,
    advance_loc2,
    advance_loc4,
    def_cfa,
    def_cfa_expression,
    def_cfa_offset,
    def_cfa_offset_sf,
    def_cfa_register,
    def_cfa_sf,
    expression,
    hi_user,
    lo_user,
    nop,
    offset,
    offset_extended,
    offset_extended_sf,
    register,
    remember_state,
    restore,
    restore_extended,
    restore_state,
    same_value,
    set_loc,
    val_expression,
    val_offset,
    val_offset_sf
}

choice ZigDwarfChoice_CHILDREN {
    no,
    yes
}

choice ZigDwarfChoice_EH_PE {
    rel,
    type,
    omit
}

choice ZigDwarfChoice_LLE {
    base_address,
    base_addressx,
    default_location,
    end_of_list,
    offset_pair,
    start_end,
    start_length,
    startx_endx,
    startx_length
}

choice ZigDwarfChoice_LNCT {
    llvm_source,
    md5,
    directory_index,
    hi_user,
    lo_user,
    path,
    size,
    timestamp
}

choice ZigDwarfChoice_LNE {
    zig_set_decl,
    define_file,
    end_sequence,
    hi_user,
    lo_user,
    padding,
    set_address,
    set_discriminator
}

choice ZigDwarfChoice_LNS {
    advance_line,
    advance_pc,
    const_add_pc,
    copy,
    extended_op,
    fixed_advance_pc,
    negate_stmt,
    set_basic_block,
    set_column,
    set_epilogue_begin,
    set_file,
    set_isa,
    set_prologue_end
}

choice ZigDwarfChoice_RLE {
    base_address,
    base_addressx,
    end_of_list,
    offset_pair,
    start_end,
    start_length,
    startx_endx,
    startx_length
}

choice ZigDwarfChoice_UT {
    compile,
    hi_user,
    lo_user,
    partial,
    skeleton,
    split_compile,
    split_type
}

constant ZIGDWARFDECL_AT__ = 135
constant ZIGDWARFDECL_ATE__ = 0
constant ZIGDWARFDECL_CFA__ = 7
constant ZIGDWARFDECL_EH_PE_OMIT = 255
constant ZIGDWARFDECL_LANG_UPC = 18
constant ZIGDWARFDECL_OP__ = 33
constant ZIGDWARFDECL_UT__ = 2
