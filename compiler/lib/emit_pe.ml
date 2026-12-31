(* PE32+ (Windows x86_64) executable writer for the stage0 native backend.

   Port of compiler/stage1/src/stage1_emit_pe.x: a from-scratch,
   dependency-free builder for minimal PE32+ console executables targeting
   AMD64.  It produces deterministic bytes: timestamps, symbol table pointers
   and checksums are always zero, so identical inputs always yield
   byte-identical images.

   Layout produced (fixed alignments):
     - DOS header at file offset 0 with `MZ`, e_lfanew = 0x40 at offset 0x3C.
     - `PE\0\0` signature at 0x40, COFF file header (machine 0x8664, optional
       header size 240) at 0x44, PE32+ optional header at 0x58.
     - Section table at 0x148; SizeOfHeaders is the header end rounded up to
       FileAlignment (0x200).
     - Sections are emitted in caller order, each raw payload padded to
       FileAlignment.  Section RVAs must be SectionAlignment (0x1000) multiples.
     - Optional import table: the writer synthesizes a `.idata` section at
       `import_section_rva` (or automatically after the highest section when it
       is 0) containing the IMAGE_IMPORT_DESCRIPTOR array, ILT, IAT,
       IMAGE_IMPORT_BY_NAME entries and DLL name strings for named imports.
       Data directories 1 (import) and 12 (IAT) are populated.

   Limitations (honest scope of this writer):
     - No base relocations: the image must load at its ImageBase; no
       ASLR/DYNAMIC_BASE flag is set.
     - No exports, resources, TLS, exception (.pdata/.xdata), debug, load
       config, or bound imports.  Other data directories are zero.
     - Imports are by name only (hint/name), no ordinal imports or delay-load.
     - Section names are limited to 8 ASCII characters.  No COFF symbol table.
     - Checksum is left zero (Windows loads user executables without it). *)

exception Pe_error of string

let fail fmt = Printf.ksprintf (fun s -> raise (Pe_error s)) fmt

(* ---------------------------------------------------------------- constants *)

let machine_amd64 = 0x8664
let magic_pe32_plus = 0x20B
let default_image_base = 0x140000000L
let file_alignment = 0x200
let section_alignment = 0x1000
let subsystem_windows_gui = 2
let subsystem_console = 3
(* NX_COMPAT | TERMINAL_SERVER_AWARE.  High-entropy VA and dynamic base are
   deliberately NOT set: the writer emits no base relocation table. *)
let dll_characteristics = 0x8100

let scn_cnt_code = 0x00000020
let scn_cnt_initialized_data = 0x00000040
let scn_cnt_uninitialized_data = 0x00000080
let scn_mem_execute = 0x20000000
let scn_mem_read = 0x40000000
let scn_mem_write = 0x80000000
let scn_code = 0x60000020
let scn_rdata = 0x40000040
let scn_data = 0xC0000040
let scn_bss = 0xC0000080

let dos_header_size = 64
let pe_offset = 0x40
let coff_header_size = 20
let optional_header_size = 240
let section_header_size = 40
let section_table_offset = 0x148
let data_directory_count = 16
let max_u32 = 0xFFFFFFFF
let max_image_base_end = 0x7FFFFFFFFFFFL

(* ---------------------------------------------------------------- types *)

type section = {
  name : string;
  rva : int;
  virtual_size : int;
  data : bytes;
  characteristics : int;
}

type import = { dll : string; functions : string list }

type import_plan = {
  rva : int;
  size : int;
  descriptors_size : int;
  ilt_offset : int;
  iat_offset : int;
  iat_size : int;
  hint_names_offset : int;
  dll_names_offset : int;
  thunk_count : int;
  dll_count : int;
}

type output = {
  image : bytes;
  image_base : int64;
  entry_rva : int;
  subsystem : int;
  number_of_sections : int;
  size_of_headers : int;
  size_of_image : int;
  file_size : int;
  import_directory_rva : int;
  import_directory_size : int;
  import_section_rva : int;
  import_iat_rva : int;
  import_iat_size : int;
}

(* ---------------------------------------------------------------- byte buffer *)

type buf = { mutable data : bytes; mutable len : int }

let buf_create cap = { data = Bytes.create (max 16 cap); len = 0 }

let buf_ensure b extra =
  let need = b.len + extra in
  if need > Bytes.length b.data then begin
    let cap = ref (Bytes.length b.data * 2) in
    while !cap < need do cap := !cap * 2 done;
    let nd = Bytes.create !cap in
    Bytes.blit b.data 0 nd 0 b.len;
    b.data <- nd
  end

let buf_u8 b v =
  buf_ensure b 1;
  Bytes.set b.data b.len (Char.chr (v land 0xFF));
  b.len <- b.len + 1

let buf_u16 b v = buf_u8 b v; buf_u8 b (v lsr 8)
let buf_u32 b v = buf_u16 b v; buf_u16 b (v lsr 16)

let buf_u64 b (v : int64) =
  buf_u32 b (Int64.to_int (Int64.logand v 0xFFFFFFFFL));
  buf_u32 b (Int64.to_int (Int64.shift_right_logical v 32))

let buf_zeros b n = for _ = 1 to n do buf_u8 b 0 done

let buf_append_bytes b (src : bytes) =
  let n = Bytes.length src in
  buf_ensure b n;
  Bytes.blit src 0 b.data b.len n;
  b.len <- b.len + n

let buf_append_string b s = buf_append_bytes b (Bytes.of_string s)

let buf_contents b = Bytes.sub b.data 0 b.len

let buf_check b off count what =
  if off < 0 || count < 0 || off + count > b.len then
    fail "buffer %s out of range: offset %d count %d (length %d)" what off count b.len

let buf_patch_u8 b off v =
  buf_check b off 1 "patch_u8";
  Bytes.set b.data off (Char.chr (v land 0xFF))

let buf_patch_u16 b off v =
  buf_check b off 2 "patch_u16";
  Bytes.set b.data off (Char.chr (v land 0xFF));
  Bytes.set b.data (off + 1) (Char.chr ((v lsr 8) land 0xFF))

let buf_patch_u32 b off v =
  buf_check b off 4 "patch_u32";
  Bytes.set b.data off (Char.chr (v land 0xFF));
  Bytes.set b.data (off + 1) (Char.chr ((v lsr 8) land 0xFF));
  Bytes.set b.data (off + 2) (Char.chr ((v lsr 16) land 0xFF));
  Bytes.set b.data (off + 3) (Char.chr ((v lsr 24) land 0xFF))

let buf_patch_u64 b off (v : int64) =
  buf_patch_u32 b off (Int64.to_int (Int64.logand v 0xFFFFFFFFL));
  buf_patch_u32 b (off + 4) (Int64.to_int (Int64.shift_right_logical v 32))

let buf_patch_bytes b off (src : bytes) =
  let n = Bytes.length src in
  buf_check b off n "patch_bytes";
  Bytes.blit src 0 b.data off n

let buf_patch_ascii b off text =
  let n = String.length text in
  buf_check b off n "patch_ascii";
  String.iteri
    (fun i c ->
       let code = Char.code c in
       if code > 127 then
         fail "ASCII text contains a character above U+007F at index %d" i;
       Bytes.set b.data (off + i) c)
    text

(* ---------------------------------------------------------------- helpers *)

let align_up value alignment =
  if alignment <= 0 || alignment land (alignment - 1) <> 0 then
    fail "alignment must be a positive power of two";
  if value < 0 then fail "alignment value must not be negative";
  let rem = value mod alignment in
  if rem = 0 then value else value + (alignment - rem)

let ascii_valid text allow_empty =
  if String.length text = 0 then allow_empty
  else
    let ok = ref true in
    String.iter
      (fun c -> let code = Char.code c in if code < 33 || code > 126 then ok := false)
      text;
    !ok

(* ---------------------------------------------------------------- constructors *)

let section name rva virtual_size data characteristics =
  { name; rva; virtual_size; data; characteristics }

let code_section name rva code = section name rva 0 code scn_code
let rdata_section name rva data = section name rva 0 data scn_rdata
let data_section name rva data = section name rva 0 data scn_data
let import_dll dll functions = { dll; functions }
let kernel32_import functions = { dll = "kernel32.dll"; functions }

(* End of PE writer helpers (writer implementation pending). *)
