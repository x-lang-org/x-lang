(* Pure OCaml readers/writers for the object formats used by the X toolchain
   drivers: COFF (x86_64 Windows), ELF64 (x86_64 Linux), ar archives, plus a
   compact x86-64 disassembler for `x objdump -d`.

   Pure-X mirror: compiler/stage1/src/stage1_toolchain_obj.x. *)

let byte_at = Xcli_toolchain_util.byte_at
let u16_le = Xcli_toolchain_util.u16_le
let u32_le = Xcli_toolchain_util.u32_le
let i32_le = Xcli_toolchain_util.i32_le
let u64_le = Xcli_toolchain_util.u64_le
let u16_be = Xcli_toolchain_util.u16_be
let u32_be = Xcli_toolchain_util.u32_be
let u64_be = Xcli_toolchain_util.u64_be

let u64_le_i64 s i =
  let lo = Int64.of_int (u32_le s i) and hi = Int64.of_int (u32_le s (i + 4)) in
  Int64.logor (Int64.shift_left hi 32) lo

let u64_be_i64 s i =
  let hi = Int64.of_int (u32_be s i) and lo = Int64.of_int (u32_be s (i + 4)) in
  Int64.logor (Int64.shift_left hi 32) lo

let u32_le_i64 s i = Int64.of_int (u32_le s i)

type format = Coff | Elf64 | Unknown

let format_name = function Coff -> "coff" | Elf64 -> "elf" | Unknown -> "unknown"

let detect_format data =
  let n = String.length data in
  if n >= 4 && String.sub data 0 4 = "\127ELF" then Elf64
  else if n >= 20 && u16_le data 0 = 0x8664 then Coff
  else Unknown

(* ---- COFF --------------------------------------------------------------- *)

type coff_section = {
  cs_name : string;
  cs_vsize : int;
  cs_vaddr : int;
  cs_rawsize : int;
  cs_rawptr : int;
  cs_relptr : int;
  cs_nrel : int;
  cs_chars : int;
  cs_index : int;
}

type coff_symbol = {
  csym_name : string;
  csym_raw_name : string;
  csym_value : int;
  csym_secnum : int;
  csym_type : int;
  csym_sclass : int;
  csym_naux : int;
  csym_index : int;
}

type coff_obj = {
  co_machine : int;
  co_sections : coff_section list;
  co_symbols : coff_symbol list;
  co_symptr : int;
  co_nsym : int;
  co_raw : string;
}

(* COFF string table including its 4-byte length prefix: symbol and section
   name offsets are relative to the start of this table. *)
let coff_strtab data =
  let n = String.length data in
  if n < 20 then ""
  else
    let symptr = u32_le data 8 and nsym = u32_le data 12 in
    let off = symptr + (nsym * 18) in
    if off + 4 > n then ""
    else
      let len = u32_le data off in
      if len < 4 || off + len > n then "" else String.sub data off len

let coff_section_name data (hdr_off : int) =
  let raw = String.sub data hdr_off 8 in
  let name = Xcli_toolchain_util.cstring_at raw 0 8 in
  if String.length name > 0 && name.[0] = '/' then
    let off = int_of_string_opt (String.sub name 1 (String.length name - 1)) in
    match off with
    | Some o ->
        let strtab = coff_strtab data in
        Xcli_toolchain_util.cstring_at strtab o (String.length strtab)
    | None -> name
  else name

let parse_coff data =
  let n = String.length data in
  if n < 20 then None
  else
    let machine = u16_le data 0 in
    let nsec = u16_le data 2 in
    let symptr = u32_le data 8 in
    let nsym = u32_le data 12 in
    let optsz = u16_le data 16 in
    if machine <> 0x8664 then None
    else
      let sec_off = 20 + optsz in
      if sec_off + nsec * 40 > n then None
      else
        let sections = ref [] in
        for i = 0 to nsec - 1 do
          let o = sec_off + i * 40 in
          sections :=
            {
              cs_name = coff_section_name data o;
              cs_vsize = u32_le data (o + 8);
              cs_vaddr = u32_le data (o + 12);
              cs_rawsize = u32_le data (o + 16);
              cs_rawptr = u32_le data (o + 20);
              cs_relptr = u32_le data (o + 24);
              cs_nrel = u16_le data (o + 32);
              cs_chars = u32_le data (o + 36);
              cs_index = i + 1;
            }
            :: !sections
        done;
        let strtab = coff_strtab data in
        let symbols = ref [] in
        let i = ref 0 in
        while !i < nsym && symptr + (!i + 1) * 18 <= n do
          let o = symptr + !i * 18 in
          let raw_name = String.sub data o 8 in
          let name =
            if byte_at raw_name 0 = 0 && byte_at raw_name 1 = 0 && byte_at raw_name 2 = 0
               && byte_at raw_name 3 = 0 then
              let off = u32_le raw_name 4 in
              Xcli_toolchain_util.cstring_at strtab off (String.length strtab)
            else Xcli_toolchain_util.cstring_at raw_name 0 8
          in
          let value = u32_le data (o + 8) in
          let secnum = u16_le data (o + 12) in
          let secnum = if secnum >= 0x8000 then secnum - 0x10000 else secnum in
          let typ = u16_le data (o + 14) in
          let sclass = byte_at data (o + 16) in
          let naux = byte_at data (o + 17) in
          symbols :=
            {
              csym_name = name;
              csym_raw_name = raw_name;
              csym_value = value;
              csym_secnum = secnum;
              csym_type = typ;
              csym_sclass = sclass;
              csym_naux = naux;
              csym_index = !i;
            }
            :: !symbols;
          i := !i + 1 + naux
        done;
        Some
          {
            co_machine = machine;
            co_sections = List.rev !sections;
            co_symbols = List.rev !symbols;
            co_symptr = symptr;
            co_nsym = nsym;
            co_raw = data;
          }

(* ---- ELF64 -------------------------------------------------------------- *)

type elf_section = {
  es_name : string;
  es_type : int;
  es_flags : int;
  es_addr : int;
  es_offset : int;
  es_size : int;
  es_link : int;
  es_info : int;
  es_addralign : int;
  es_entsize : int;
  es_index : int;
}

type elf_symbol = {
  esym_name : string;
  esym_value : int64;
  esym_size : int64;
  esym_info : int;
  esym_other : int;
  esym_shndx : int;
  esym_index : int;
}

type elf_obj = {
  eo_type : int;
  eo_machine : int;
  eo_entry : int64;
  eo_sections : elf_section list;
  eo_symbols : elf_symbol list;
  eo_dynsymbols : elf_symbol list;
  eo_raw : string;
}

let parse_elf data =
  let n = String.length data in
  if n < 64 || String.sub data 0 4 <> "\127ELF" || byte_at data 4 <> 2 then None
  else
    let e_type = u16_le data 16 in
    let e_machine = u16_le data 18 in
    let e_entry = u64_le_i64 data 24 in
    let e_shoff = u32_le data 40 in
    let e_shentsize = u16_le data 58 in
    let e_shnum = u16_le data 60 in
    let e_shstrndx = u16_le data 62 in
    if e_shoff = 0 || e_shentsize < 64 || e_shoff + e_shnum * e_shentsize > n then None
    else
      let raw_sections = Array.make e_shnum (0, 0, 0, 0, 0, 0, 0, 0, 0, 0) in
      for i = 0 to e_shnum - 1 do
        let o = e_shoff + i * e_shentsize in
        raw_sections.(i) <-
          ( u32_le data o, u32_le data (o + 4), u64_le data (o + 8), u64_le data (o + 16),
            u64_le data (o + 24), u64_le data (o + 32), u32_le data (o + 40),
            u32_le data (o + 44), u64_le data (o + 48), u64_le data (o + 56) )
      done;
      let shstr =
        if e_shstrndx < e_shnum then
          let _, _, _, _, off, size, _, _, _, _ = raw_sections.(e_shstrndx) in
          if off + size <= n then String.sub data off size else ""
        else ""
      in
      let sections = ref [] in
      for i = e_shnum - 1 downto 0 do
        let name_off, typ, flags, addr, off, size, link, info, align, entsize =
          raw_sections.(i)
        in
        let name = Xcli_toolchain_util.cstring_at shstr name_off (String.length shstr) in
        sections :=
          {
            es_name = name;
            es_type = typ;
            es_flags = flags;
            es_addr = addr;
            es_offset = off;
            es_size = size;
            es_link = link;
            es_info = info;
            es_addralign = align;
            es_entsize = entsize;
            es_index = i;
          }
          :: !sections
      done;
      let sections = !sections in
      let read_syms symtab_name =
        match List.find_opt (fun s -> s.es_name = symtab_name) sections with
        | None -> []
        | Some symsec ->
            let strsec =
              match List.find_opt (fun s -> s.es_index = symsec.es_link) sections with
              | Some s -> s
              | None -> { es_name = ""; es_type = 0; es_flags = 0; es_addr = 0;
                          es_offset = 0; es_size = 0; es_link = 0; es_info = 0;
                          es_addralign = 0; es_entsize = 0; es_index = 0 }
            in
            let strtab =
              if strsec.es_offset + strsec.es_size <= n then
                String.sub data strsec.es_offset strsec.es_size
              else ""
            in
            let entsize = if symsec.es_entsize > 0 then symsec.es_entsize else 24 in
            let count = if entsize > 0 then symsec.es_size / entsize else 0 in
            let out = ref [] in
            for i = count - 1 downto 0 do
              let o = symsec.es_offset + i * entsize in
              if o + 24 <= n then begin
                let name_off = u32_le data o in
                let info = byte_at data (o + 4) in
                let other = byte_at data (o + 5) in
                let shndx = u16_le data (o + 6) in
                let value = u64_le_i64 data (o + 8) in
                let size = u64_le_i64 data (o + 16) in
                let name = Xcli_toolchain_util.cstring_at strtab name_off (String.length strtab) in
                out :=
                  {
                    esym_name = name;
                    esym_value = value;
                    esym_size = size;
                    esym_info = info;
                    esym_other = other;
                    esym_shndx = shndx;
                    esym_index = i;
                  }
                  :: !out
              end
            done;
            !out
      in
      Some
        {
          eo_type = e_type;
          eo_machine = e_machine;
          eo_entry = e_entry;
          eo_sections = sections;
          eo_symbols = read_syms ".symtab";
          eo_dynsymbols = read_syms ".dynsym";
          eo_raw = data;
        }

(* ---- unified symbol view ------------------------------------------------ *)

type nm_entry = {
  n_name : string;
  n_address : int64;
  n_type : char;
  n_section : string;
  n_size : int64;
  n_defined : bool;
  n_global : bool;
  n_debug : bool;
}

let coff_section_type_char (co : coff_obj) (secnum : int) =
  if secnum = 0 then 'U'
  else if secnum = -1 then 'A'
  else if secnum < 0 then 'N'
  else
    match List.find_opt (fun s -> s.cs_index = secnum) co.co_sections with
    | None -> '?'
    | Some s ->
        let name = s.cs_name in
        if String.length name >= 5 && String.sub name 0 5 = ".text" then 'T'
        else if String.length name >= 5 && String.sub name 0 5 = ".data" then 'D'
        else if String.length name >= 4 && String.sub name 0 4 = ".bss" then 'B'
        else if String.length name >= 6 && String.sub name 0 6 = ".rdata" then 'R'
        else if String.length name >= 5 && String.sub name 0 5 = ".pdata" then 'R'
        else if String.length name >= 5 && String.sub name 0 5 = ".xdata" then 'R'
        else 'N'

let coff_nm_entries (co : coff_obj) =
  List.filter_map
    (fun (s : coff_symbol) ->
       if s.csym_name = "" then None
       else
         let is_section_sym =
           String.length s.csym_name > 0 && s.csym_name.[0] = '.'
           && s.csym_sclass = 3
         in
         let is_file = s.csym_name = ".file" || s.csym_sclass = 103 in
         if is_section_sym || is_file then None
         else
           let defined = s.csym_secnum > 0 || s.csym_secnum = -1 in
           let global = s.csym_sclass = 2 in
           let base = coff_section_type_char co s.csym_secnum in
           let typ = if global || not defined then base else Char.lowercase_ascii base in
           let secname =
             if s.csym_secnum > 0 then
               match List.find_opt (fun sec -> sec.cs_index = s.csym_secnum) co.co_sections with
               | Some sec -> sec.cs_name
               | None -> ""
             else ""
           in
           let debug = s.csym_secnum < 0 || s.csym_sclass = 103 in
           Some
             {
               n_name = s.csym_name;
               n_address = Int64.of_int s.csym_value;
               n_type = typ;
               n_section = secname;
               n_size = 0L;
               n_defined = defined;
               n_global = global;
               n_debug = debug;
             })
    co.co_symbols

let elf_section_type_char (eo : elf_obj) (shndx : int) =
  if shndx = 0 then 'U'
  else if shndx = 0xfff1 then 'A'
  else if shndx >= 0xff00 then 'N'
  else
    match List.find_opt (fun s -> s.es_index = shndx) eo.eo_sections with
    | None -> '?'
    | Some s ->
        let name = s.es_name in
        let flags = s.es_flags in
        if flags land 4 <> 0 then 'T' (* SHF_EXECINSTR *)
        else if flags land 2 <> 0 then 'R' (* SHF_ALLOC, not exec *)
        else if flags land 1 <> 0 then 'B' (* SHF_WRITE *)
        else if String.length name >= 5 && String.sub name 0 5 = ".text" then 'T'
        else 'N'

let elf_nm_entries (eo : elf_obj) (syms : elf_symbol list) =
  List.filter_map
    (fun (s : elf_symbol) ->
       if s.esym_name = "" then None
       else
         let bind = s.esym_info lsr 4 in
         let typ = s.esym_info land 15 in
         let defined = s.esym_shndx <> 0 in
         let global = bind = 1 || bind = 2 in
         let base =
           if typ = 3 then 'T' (* STT_SECTION *)
           else if typ = 4 then 'F' (* STT_FILE *)
           else elf_section_type_char eo s.esym_shndx
         in
         let ch =
           if typ = 4 then 'N'
           else if bind = 2 then (if defined then Char.lowercase_ascii base else 'w')
           else if global then base
           else Char.lowercase_ascii base
         in
         let secname =
           match List.find_opt (fun sec -> sec.es_index = s.esym_shndx) eo.eo_sections with
           | Some sec -> sec.es_name
           | None -> ""
         in
         let debug = typ = 4 || (String.length secname >= 6 && String.sub secname 0 6 = ".debug") in
         Some
           {
             n_name = s.esym_name;
             n_address = s.esym_value;
             n_type = ch;
             n_section = secname;
             n_size = s.esym_size;
             n_defined = defined;
             n_global = global;
             n_debug = debug;
           })
    syms

let nm_entries ?(dynamic = false) data =
  match detect_format data with
  | Coff -> (
      match parse_coff data with
      | Some co -> (Coff, coff_nm_entries co)
      | None -> (Coff, []))
  | Elf64 -> (
      match parse_elf data with
      | Some eo ->
          let syms = if dynamic then eo.eo_dynsymbols else eo.eo_symbols in
          (Elf64, elf_nm_entries eo syms)
      | None -> (Elf64, []))
  | Unknown -> (Unknown, [])

(* Defined global symbols for archive indexes: (name, member index). *)
let defined_global_symbols data =
  let fmt, entries = nm_entries data in
  match fmt with
  | Unknown -> []
  | _ ->
      List.filter_map
        (fun e ->
           if e.n_defined && e.n_global && e.n_name <> "" then Some e.n_name else None)
        entries

(* ---- ar archives -------------------------------------------------------- *)

type ar_member = {
  am_name : string;
  am_data : string;
  am_mtime : int;
  am_mode : int;
  am_uid : int;
  am_gid : int;
}

let ar_magic = "!<arch>\n"

let parse_archive data =
  let n = String.length data in
  if n < 8 || String.sub data 0 8 <> ar_magic then None
  else
    let pos = ref 8 in
    let longnames = ref "" in
    let members = ref [] in
    let ok = ref true in
    while !ok && !pos + 60 <= n do
      let hdr = !pos in
      let raw_name = String.sub data hdr 16 in
      let size = String.trim (String.sub data (hdr + 48) 10) in
      let size = match int_of_string_opt size with Some v -> v | None -> -1 in
      if size < 0 || hdr + 60 + size > n then ok := false
      else begin
        let body = String.sub data (hdr + 60) size in
        let name = Xcli_toolchain_util.cstring_at raw_name 0 16 in
        let name = String.trim name in
        let mtime = int_of_string_opt (String.trim (String.sub data (hdr + 16) 12)) in
        let mtime = match mtime with Some v -> v | None -> 0 in
        let uid = int_of_string_opt (String.trim (String.sub data (hdr + 28) 6)) in
        let uid = match uid with Some v -> v | None -> 0 in
        let gid = int_of_string_opt (String.trim (String.sub data (hdr + 34) 6)) in
        let gid = match gid with Some v -> v | None -> 0 in
        let mode = int_of_string_opt ("0o" ^ String.trim (String.sub data (hdr + 40) 8)) in
        let mode = match mode with Some v -> v | None -> 0 in
        if name = "/" || name = "/SYM64/" then ()
        else if name = "//" then longnames := body
        else begin
          let real_name =
            if String.length name > 1 && name.[0] = '/' then
              let off = int_of_string_opt (String.sub name 1 (String.length name - 1)) in
              match off with
              | Some o ->
                  let s = !longnames in
                  let rec find_end i = if i >= String.length s || s.[i] = '\n' then i else find_end (i + 1) in
                  let e = find_end o in
                  let raw = if o <= String.length s then String.sub s o (e - o) else "" in
                  if String.length raw > 0 && raw.[String.length raw - 1] = '/' then
                    String.sub raw 0 (String.length raw - 1)
                  else raw
              | None -> name
            else if String.length name > 0 && name.[String.length name - 1] = '/' then
              String.sub name 0 (String.length name - 1)
            else name
          in
          members :=
            { am_name = real_name; am_data = body; am_mtime = mtime; am_mode = mode;
              am_uid = uid; am_gid = gid }
            :: !members
        end;
        pos := hdr + 60 + size + (size land 1)
      end
    done;
    if not !ok then None else Some (List.rev !members)

let ar_header name mtime uid gid mode size =
  let b = Buffer.create 60 in
  let add_field s width =
    let s = if String.length s > width then String.sub s 0 width else s in
    Buffer.add_string b s;
    Buffer.add_string b (String.make (width - String.length s) ' ')
  in
  add_field name 16;
  add_field (string_of_int mtime) 12;
  add_field (string_of_int uid) 6;
  add_field (string_of_int gid) 6;
  add_field (Printf.sprintf "%o" mode) 8;
  add_field (string_of_int size) 10;
  Buffer.add_string b "`\n";
  Buffer.contents b

let build_archive ?(deterministic = true) ?(with_index = true) members =
  let members = Array.of_list members in
  let n = Array.length members in
  (* long name table *)
  let long_buf = Buffer.create 64 in
  let long_off = Array.make n (-1) in
  for i = 0 to n - 1 do
    let name = members.(i).am_name in
    if String.length name > 15 || String.contains name ' ' then begin
      long_off.(i) <- Buffer.length long_buf;
      Buffer.add_string long_buf name;
      Buffer.add_string long_buf "/\n"
    end
  done;
  let long_data = Buffer.contents long_buf in
  let has_long = String.length long_data > 0 in
  (* symbol index *)
  let syms = ref [] in
  if with_index then
    for i = 0 to n - 1 do
      let syms_i = defined_global_symbols members.(i).am_data in
      List.iter (fun s -> syms := (s, i) :: !syms) syms_i
    done;
  let syms = List.rev !syms in
  let sym_data =
    if not with_index then ""
    else
      let b = Buffer.create 64 in
      let add_u32 v =
        Buffer.add_char b (Char.chr ((v lsr 24) land 255));
        Buffer.add_char b (Char.chr ((v lsr 16) land 255));
        Buffer.add_char b (Char.chr ((v lsr 8) land 255));
        Buffer.add_char b (Char.chr (v land 255))
      in
      add_u32 (List.length syms);
      let offsets = Array.make (List.length syms) 0 in
      (* compute member header offsets *)
      let pos = ref 8 in
      let sym_member_size = 4 + 4 * List.length syms + List.fold_left (fun a (s, _) -> a + String.length s + 1) 0 syms in
      let sym_present = List.length syms > 0 in
      if sym_present then pos := !pos + 60 + sym_member_size + (sym_member_size land 1);
      if has_long then pos := !pos + 60 + String.length long_data + (String.length long_data land 1);
      let member_off = Array.make n 0 in
      for i = 0 to n - 1 do
        member_off.(i) <- !pos;
        let sz = String.length members.(i).am_data in
        pos := !pos + 60 + sz + (sz land 1)
      done;
      List.iteri (fun idx (_, mi) -> offsets.(idx) <- member_off.(mi)) syms;
      Array.iter add_u32 offsets;
      List.iter (fun (s, _) -> Buffer.add_string b s; Buffer.add_char b '\000') syms;
      Buffer.contents b
  in
  let out = Buffer.create 1024 in
  Buffer.add_string out ar_magic;
  if with_index && String.length sym_data > 0 then begin
    Buffer.add_string out (ar_header "/" 0 0 0 0 (String.length sym_data));
    Buffer.add_string out sym_data;
    if String.length sym_data land 1 = 1 then Buffer.add_char out '\n'
  end;
  if has_long then begin
    Buffer.add_string out (ar_header "//" 0 0 0 0 (String.length long_data));
    Buffer.add_string out long_data;
    if String.length long_data land 1 = 1 then Buffer.add_char out '\n'
  end;
  for i = 0 to n - 1 do
    let m = members.(i) in
    let name =
      if long_off.(i) >= 0 then "/" ^ string_of_int long_off.(i)
      else m.am_name ^ "/"
    in
    let mtime = if deterministic then 0 else m.am_mtime in
    let uid = if deterministic then 0 else m.am_uid in
    let gid = if deterministic then 0 else m.am_gid in
    let mode = if deterministic then 0o644 else m.am_mode in
    Buffer.add_string out (ar_header name mtime uid gid mode (String.length m.am_data));
    Buffer.add_string out m.am_data;
    if String.length m.am_data land 1 = 1 then Buffer.add_char out '\n'
  done;
  Buffer.contents out

(* ---- strip -------------------------------------------------------------- *)

let is_debug_section name =
  let starts p = String.length name >= String.length p && String.sub name 0 (String.length p) = p in
  starts ".debug" || starts ".zdebug" || starts ".stab" || name = ".line"
  || name = ".llvm_addrsig" || starts ".rela.debug" || starts ".rel.debug"
  || starts ".gnu.debuglto_"

let strip_coff ?(keep_sections = []) ~strip_all data =
  match parse_coff data with
  | None -> Error "not a COFF object"
  | Some co ->
      let keep = List.filter (fun s -> List.mem s.cs_name keep_sections || not (is_debug_section s.cs_name)) co.co_sections in
      let old_to_new = Hashtbl.create 16 in
      List.iteri (fun i s -> Hashtbl.replace old_to_new s.cs_index (i + 1)) keep;
      let n = String.length data in
      let out = Buffer.create n in
      Buffer.add_string out (String.sub data 0 20);
      let nsec = List.length keep in
      let b = Bytes.of_string (Buffer.contents out) in
      Bytes.set b 2 (Char.chr (nsec land 255));
      Bytes.set b 3 (Char.chr ((nsec lsr 8) land 255));
      Buffer.clear out;
      Buffer.add_bytes out b;
      let sec_off = 20 + u16_le data 16 in
      (* header size stays the same (optional header size unchanged) *)
      let hdr_placeholder = String.make (nsec * 40) '\000' in
      Buffer.add_string out hdr_placeholder;
      let sec_start = Buffer.length out - nsec * 40 in
      (* symbols *)
      (* COFF symbol records are 18 bytes each; auxiliary records follow their
         symbol and are copied verbatim. *)
      let kept_syms = ref [] in
      List.iter
        (fun (s : coff_symbol) ->
           let drop =
             if s.csym_sclass = 103 || s.csym_name = ".file" then true
             else if s.csym_secnum > 0 then not (Hashtbl.mem old_to_new s.csym_secnum)
             else if s.csym_secnum < 0 && s.csym_secnum <> -1 then
               (* section symbol for a removed section *)
               String.length s.csym_name > 0 && s.csym_name.[0] = '.'
             else if s.csym_secnum = -1 && s.csym_name = "@feat.00" then true
             else if strip_all && s.csym_sclass = 3 then true
             else false
           in
           if not drop then kept_syms := s :: !kept_syms)
        co.co_symbols;
      let kept_syms = List.rev !kept_syms in
      (* Relocation symbol indices refer to the ORIGINAL symbol table.  Build
         the old-index -> new-index map (auxiliary records occupy indices too,
         so the new index advances by 1 + naux) and rewrite every relocation's
         symbol index; relocations whose symbol was dropped are discarded. *)
      let sym_old_to_new = Hashtbl.create 64 in
      let new_sym_index = ref 0 in
      List.iter
        (fun (s : coff_symbol) ->
           Hashtbl.replace sym_old_to_new s.csym_index !new_sym_index;
           new_sym_index := !new_sym_index + 1 + s.csym_naux)
        kept_syms;
      (* write sections *)
      let new_secs = ref [] in
      List.iter
        (fun (s : coff_section) ->
           let raw =
             if s.cs_rawsize > 0 && s.cs_rawptr + s.cs_rawsize <= n then
               String.sub data s.cs_rawptr s.cs_rawsize
             else ""
           in
           let rawptr = if String.length raw > 0 then Buffer.length out else 0 in
           Buffer.add_string out raw;
           (* relocations *)
           let relptr = ref 0 and nrel = ref 0 in
           if s.cs_nrel > 0 && s.cs_relptr + s.cs_nrel * 10 <= n then begin
             let rels = Buffer.create (s.cs_nrel * 10) in
             let count = ref 0 in
             for r = 0 to s.cs_nrel - 1 do
               let o = s.cs_relptr + r * 10 in
               let r_vaddr = u32_le data o in
               let r_sym = u32_le data (o + 4) in
               let r_type = u16_le data (o + 8) in
               match Hashtbl.find_opt sym_old_to_new r_sym with
               | Some new_sym ->
                   let rec10 = Bytes.create 10 in
                   let put32 off v =
                     Bytes.set rec10 off (Char.chr (v land 255));
                     Bytes.set rec10 (off + 1) (Char.chr ((v lsr 8) land 255));
                     Bytes.set rec10 (off + 2) (Char.chr ((v lsr 16) land 255));
                     Bytes.set rec10 (off + 3) (Char.chr ((v lsr 24) land 255))
                   in
                   put32 0 r_vaddr;
                   put32 4 new_sym;
                   Bytes.set rec10 8 (Char.chr (r_type land 255));
                   Bytes.set rec10 9 (Char.chr ((r_type lsr 8) land 255));
                   Buffer.add_bytes rels rec10;
                   incr count
               | None -> ()
             done;
             if !count > 0 then begin
               relptr := Buffer.length out;
               nrel := !count;
               Buffer.add_string out (Buffer.contents rels)
             end
           end;
           new_secs := (s, rawptr, !relptr, !nrel) :: !new_secs)
        keep;
      let new_secs = List.rev !new_secs in
      (* symbol table *)
      let symptr = Buffer.length out in
      let sym_count = ref 0 in
      List.iter
        (fun (s : coff_symbol) ->
           let name8 = s.csym_raw_name in
           let secnum =
             if s.csym_secnum > 0 then
               match Hashtbl.find_opt old_to_new s.csym_secnum with Some v -> v | None -> 0
             else s.csym_secnum
           in
           let rec16 = Bytes.create 18 in
           Bytes.blit_string name8 0 rec16 0 8;
           Bytes.set rec16 8 (Char.chr (s.csym_value land 255));
           Bytes.set rec16 9 (Char.chr ((s.csym_value lsr 8) land 255));
           Bytes.set rec16 10 (Char.chr ((s.csym_value lsr 16) land 255));
           Bytes.set rec16 11 (Char.chr ((s.csym_value lsr 24) land 255));
           let sn = if secnum < 0 then secnum + 0x10000 else secnum in
           Bytes.set rec16 12 (Char.chr (sn land 255));
           Bytes.set rec16 13 (Char.chr ((sn lsr 8) land 255));
           Bytes.set rec16 14 (Char.chr (s.csym_type land 255));
           Bytes.set rec16 15 (Char.chr ((s.csym_type lsr 8) land 255));
           Bytes.set rec16 16 (Char.chr s.csym_sclass);
           Bytes.set rec16 17 (Char.chr (s.csym_naux land 255));
           Buffer.add_bytes out rec16;
           sym_count := !sym_count + 1 + s.csym_naux;
           let aux_src = co.co_symptr + (s.csym_index + 1) * 18 in
           let aux_len = s.csym_naux * 18 in
           if aux_len > 0 && aux_src + aux_len <= n then
             Buffer.add_string out (String.sub data aux_src aux_len))
        kept_syms;
      (* string table: keep the original table (offsets remain valid) *)
      let strtab = coff_strtab data in
      Buffer.add_string out strtab;
      let result = Buffer.to_bytes out in
      let set_u32 off v =
        Bytes.set result off (Char.chr (v land 255));
        Bytes.set result (off + 1) (Char.chr ((v lsr 8) land 255));
        Bytes.set result (off + 2) (Char.chr ((v lsr 16) land 255));
        Bytes.set result (off + 3) (Char.chr ((v lsr 24) land 255))
      in
      set_u32 8 symptr;
      set_u32 12 !sym_count;
      (* rewrite section headers *)
      List.iteri
        (fun i (s, rawptr, relptr, nrel) ->
           let o = sec_start + i * 40 in
           let orig_off = sec_off + (s.cs_index - 1) * 40 in
           let name8 = String.sub data orig_off 8 in
           Bytes.blit_string name8 0 result o 8;
           set_u32 (o + 8) s.cs_vsize;
           set_u32 (o + 12) s.cs_vaddr;
           set_u32 (o + 16) (if rawptr = 0 then 0 else String.length (String.sub data s.cs_rawptr s.cs_rawsize));
           set_u32 (o + 20) rawptr;
           set_u32 (o + 24) relptr;
           set_u32 (o + 28) 0;
           Bytes.set result (o + 32) (Char.chr (nrel land 255));
           Bytes.set result (o + 33) (Char.chr ((nrel lsr 8) land 255));
           Bytes.set result (o + 34) '\000';
           Bytes.set result (o + 35) '\000';
           set_u32 (o + 36) s.cs_chars)
        new_secs;
      Ok (Bytes.to_string result)

let strip_elf ?(keep_sections = []) ~strip_all data =
  match parse_elf data with
  | None -> Error "not an ELF64 object"
  | Some eo ->
      let n = String.length data in
      let keep = List.filter (fun s -> List.mem s.es_name keep_sections || not (is_debug_section s.es_name)) eo.eo_sections in
      (* ELF section indices are 0-based (0 = SHN_UNDEF), so the new index of
         a kept section is its 0-based position in [keep]. *)
      let old_to_new = Hashtbl.create 32 in
      List.iteri (fun i s -> Hashtbl.replace old_to_new s.es_index i) keep;
      let kept_syms =
        List.filter
          (fun (s : elf_symbol) ->
             if s.esym_index = 0 then true
             else if s.esym_shndx = 0 || s.esym_shndx = 0xfff1 then not strip_all
             else
               match Hashtbl.find_opt old_to_new s.esym_shndx with
               | Some _ ->
                   let bind = s.esym_info lsr 4 in
                   let typ = s.esym_info land 15 in
                   if strip_all && (bind = 0 || typ = 4) then false else true
               | None -> false)
          eo.eo_symbols
      in
      let kept_syms =
        if strip_all then
          List.filter (fun (s : elf_symbol) -> s.esym_index = 0 || s.esym_shndx = 0) kept_syms
        else kept_syms
      in
      (* Relocation entries (SHT_RELA = 4, SHT_REL = 9) carry the symbol table
         index in r_info >> 32.  Rewrite it to the new symbol index; drop
         relocations whose symbol was removed. *)
      let sym_old_to_new = Hashtbl.create 64 in
      List.iteri (fun i (s : elf_symbol) -> Hashtbl.replace sym_old_to_new s.esym_index i) kept_syms;
      let out = Buffer.create n in
      Buffer.add_string out (String.sub data 0 64);
      let new_offsets = Hashtbl.create 32 in
      let new_sizes = Hashtbl.create 32 in
      List.iter
        (fun (s : elf_section) ->
           if s.es_type = 8 (* SHT_NOBITS *) || s.es_size = 0 then begin
             Hashtbl.replace new_offsets s.es_index (Buffer.length out);
             Hashtbl.replace new_sizes s.es_index s.es_size
           end else if s.es_name = ".symtab" then begin
             let sym_off = Buffer.length out in
             List.iter
               (fun (sym : elf_symbol) ->
                  let rec24 = Bytes.create 24 in
                  let name_off = u32_le data (s.es_offset + sym.esym_index * 24) in
                  Bytes.set rec24 0 (Char.chr (name_off land 255));
                  Bytes.set rec24 1 (Char.chr ((name_off lsr 8) land 255));
                  Bytes.set rec24 2 (Char.chr ((name_off lsr 16) land 255));
                  Bytes.set rec24 3 (Char.chr ((name_off lsr 24) land 255));
                  Bytes.set rec24 4 (Char.chr sym.esym_info);
                  Bytes.set rec24 5 (Char.chr sym.esym_other);
                  let sh =
                    if sym.esym_shndx = 0 || sym.esym_shndx >= 0xff00 then sym.esym_shndx
                    else match Hashtbl.find_opt old_to_new sym.esym_shndx with Some v -> v | None -> 0
                  in
                  Bytes.set rec24 6 (Char.chr (sh land 255));
                  Bytes.set rec24 7 (Char.chr ((sh lsr 8) land 255));
                  let put64 off v =
                    for k = 0 to 7 do
                      Bytes.set rec24 (off + k) (Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical v (8 * k)) 255L)))
                    done
                  in
                  put64 8 sym.esym_value;
                  put64 16 sym.esym_size;
                  Buffer.add_bytes out rec24)
               kept_syms;
             Hashtbl.replace new_offsets s.es_index sym_off;
             Hashtbl.replace new_sizes s.es_index (List.length kept_syms * 24)
           end else if (s.es_type = 4 || s.es_type = 9) && s.es_size > 0 && s.es_offset + s.es_size <= n then begin
             let entsize = if s.es_entsize > 0 then s.es_entsize else if s.es_type = 4 then 24 else 16 in
             let rel_off = Buffer.length out in
             let count = ref 0 in
             let nent = s.es_size / entsize in
             for r = 0 to nent - 1 do
               let o = s.es_offset + r * entsize in
               let r_info = u64_le data (o + 8) in
               let old_sym = r_info lsr 32 in
               match Hashtbl.find_opt sym_old_to_new old_sym with
               | Some new_sym ->
                   let rec_e = Bytes.create entsize in
                   for k = 0 to entsize - 1 do
                     Bytes.set rec_e k data.[o + k]
                   done;
                   let new_info = (r_info land 0xffffffff) lor (new_sym lsl 32) in
                   for k = 0 to 7 do
                     Bytes.set rec_e (8 + k)
                       (Char.chr ((new_info lsr (8 * k)) land 255))
                   done;
                   Buffer.add_bytes out rec_e;
                   incr count
               | None -> ()
             done;
             Hashtbl.replace new_offsets s.es_index rel_off;
             Hashtbl.replace new_sizes s.es_index (!count * entsize)
           end else begin
             let raw =
               if s.es_offset + s.es_size <= n then String.sub data s.es_offset s.es_size else ""
             in
             let off = Buffer.length out in
             Buffer.add_string out raw;
             Hashtbl.replace new_offsets s.es_index off;
             Hashtbl.replace new_sizes s.es_index (String.length raw)
           end)
        keep;
      while Buffer.length out land 7 <> 0 do Buffer.add_char out '\000' done;
      let shoff = Buffer.length out in
      let nsec = List.length keep in
      let shstrndx = ref 0 in
      let shstr = match List.find_opt (fun x -> x.es_name = ".shstrtab") eo.eo_sections with Some x -> x | None -> { es_name = ""; es_type = 0; es_flags = 0; es_addr = 0; es_offset = 0; es_size = 0; es_link = 0; es_info = 0; es_addralign = 0; es_entsize = 0; es_index = 0 } in
      let shstr_data = if shstr.es_offset + shstr.es_size <= n then String.sub data shstr.es_offset shstr.es_size else "" in
      let find_name_off name =
        let sl = String.length shstr_data in
        let nl = String.length name in
        let found = ref 0 in
        let rec find i =
          if i + nl + 1 <= sl then begin
            if String.sub shstr_data i nl = name && shstr_data.[i + nl] = '\000' then found := i
            else find (i + 1)
          end
        in
        find 0;
        !found
      in
      List.iteri
        (fun i (s : elf_section) ->
           if s.es_name = ".shstrtab" then shstrndx := i;
           let rec64 = Bytes.create 64 in
           let put32 off v =
             for k = 0 to 3 do
               Bytes.set rec64 (off + k) (Char.chr ((v lsr (8 * k)) land 255))
             done
           in
           let put64 off v =
             for k = 0 to 7 do
               Bytes.set rec64 (off + k) (Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical v (8 * k)) 255L)))
             done
           in
           put32 0 (find_name_off s.es_name);
           put32 4 s.es_type;
           put64 8 (Int64.of_int s.es_flags);
           put64 16 (Int64.of_int s.es_addr);
           put64 24 (Int64.of_int (try Hashtbl.find new_offsets s.es_index with Not_found -> 0));
           put64 32 (Int64.of_int (try Hashtbl.find new_sizes s.es_index with Not_found -> 0));
           let new_link = match Hashtbl.find_opt old_to_new s.es_link with Some v -> v | None -> s.es_link in
           let new_info =
             if s.es_name = ".symtab" then begin
               let first_global = ref 0 in
               let idx = ref 0 in
               List.iter
                 (fun (sym : elf_symbol) ->
                    if !first_global = 0 && (sym.esym_info lsr 4) <> 0 then first_global := !idx;
                    incr idx)
                 kept_syms;
               !first_global
             end else if s.es_type = 4 (* SHT_RELA *) then
               match Hashtbl.find_opt old_to_new s.es_info with Some v -> v | None -> s.es_info
             else s.es_info
           in
           put32 40 new_link;
           put32 44 new_info;
           put64 48 (Int64.of_int s.es_addralign);
           put64 56 (Int64.of_int s.es_entsize);
           Buffer.add_bytes out rec64)
        keep;
      let result = Buffer.to_bytes out in
      let set_u16 off v =
        Bytes.set result off (Char.chr (v land 255));
        Bytes.set result (off + 1) (Char.chr ((v lsr 8) land 255))
      in
      let set_u64 off v =
        for k = 0 to 7 do
          Bytes.set result (off + k) (Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical v (8 * k)) 255L)))
        done
      in
      set_u64 40 (Int64.of_int shoff);
      set_u16 60 nsec;
      set_u16 62 !shstrndx;
      Ok (Bytes.to_string result)

let strip_object ?(keep_sections = []) ~strip_all data =
  match detect_format data with
  | Coff -> strip_coff ~keep_sections ~strip_all data
  | Elf64 -> strip_elf ~keep_sections ~strip_all data
  | Unknown -> Error "unrecognized object format (expected COFF x86_64 or ELF64)"

(* ---- x86-64 disassembler (compact subset) ------------------------------- *)

let reg64 = [| "rax"; "rcx"; "rdx"; "rbx"; "rsp"; "rbp"; "rsi"; "rdi";
               "r8"; "r9"; "r10"; "r11"; "r12"; "r13"; "r14"; "r15" |]
let reg32 = [| "eax"; "ecx"; "edx"; "ebx"; "esp"; "ebp"; "esi"; "edi";
               "r8d"; "r9d"; "r10d"; "r11d"; "r12d"; "r13d"; "r14d"; "r15d" |]
let reg16 = [| "ax"; "cx"; "dx"; "bx"; "sp"; "bp"; "si"; "di";
               "r8w"; "r9w"; "r10w"; "r11w"; "r12w"; "r13w"; "r14w"; "r15w" |]
let reg8 = [| "al"; "cl"; "dl"; "bl"; "spl"; "bpl"; "sil"; "dil";
              "r8b"; "r9b"; "r10b"; "r11b"; "r12b"; "r13b"; "r14b"; "r15b" |]

let disassemble_x64 ~base_addr code =
  let n = String.length code in
  let out = ref [] in
  let pos = ref 0 in
  let hex_of a b =
    let buf = Buffer.create ((b - a) * 3) in
    for i = a to b - 1 do
      if i > a then Buffer.add_char buf ' ';
      Buffer.add_string buf (Printf.sprintf "%02x" (byte_at code i))
    done;
    Buffer.contents buf
  in
  let cc_names = [| "o"; "no"; "b"; "ae"; "e"; "ne"; "be"; "a"; "s"; "ns"; "p"; "np"; "l"; "ge"; "le"; "g" |] in
  let alu_names = [| "add"; "or"; "adc"; "sbb"; "and"; "sub"; "xor"; "cmp" |] in
  let shift_names = [| "rol"; "ror"; "rcl"; "rcr"; "shl"; "shr"; "sal"; "sar" |] in
  let regs_of size =
    if size = 8 then reg64 else if size = 4 then reg32 else if size = 2 then reg16 else reg8
  in
  (* Decode a ModRM (+SIB +disp) operand starting at [p].  Returns
     (reg_field_name, rm_operand_text, next_index). *)
  let modrm_rm p rex_r rex_x rex_b size =
    let m = byte_at code p in
    let mod_ = m lsr 6 and reg = (m lsr 3) land 7 and rm = m land 7 in
    let reg = reg + (if rex_r then 8 else 0) in
    let rm = rm + (if rex_b then 8 else 0) in
    let regs = regs_of size in
    let regname = regs.(reg) in
    let next = ref (p + 1) in
    let operand =
      if mod_ = 3 then regs.(rm)
      else begin
        let base_txt, base_is_rip, base_is_abs =
          if rm land 7 = 4 then begin
            let sib = byte_at code !next in
            incr next;
            let scale = 1 lsl (sib lsr 6) in
            let index = ((sib lsr 3) land 7) + (if rex_x then 8 else 0) in
            let base_r = (sib land 7) + (if rex_b then 8 else 0) in
            let idx_txt =
              if index = 4 then ""
              else if scale = 1 then "+" ^ reg64.(index)
              else Printf.sprintf "+%d*%s" scale reg64.(index)
            in
            if sib land 7 = 5 && mod_ = 0 then
              (idx_txt, false, true)
            else
              (reg64.(base_r) ^ idx_txt, false, false)
          end else if rm land 7 = 5 && mod_ = 0 then ("rip", true, false)
          else (reg64.(rm), false, false)
        in
        let disp_txt =
          if base_is_abs then begin
            let d = i32_le code !next in
            next := !next + 4;
            Printf.sprintf "0x%x" d
          end else if base_is_rip then begin
            let d = i32_le code !next in
            next := !next + 4;
            Printf.sprintf "rip+0x%x" d
          end else if mod_ = 1 then begin
            let d = byte_at code !next in
            let d = if d >= 128 then d - 256 else d in
            incr next;
            if d >= 0 then Printf.sprintf "+0x%x" d else Printf.sprintf "-0x%x" (-d)
          end else if mod_ = 2 then begin
            let d = i32_le code !next in
            next := !next + 4;
            if d >= 0 then Printf.sprintf "+0x%x" d else Printf.sprintf "-0x%x" (-d)
          end else ""
        in
        if base_is_abs then Printf.sprintf "[%s%s]" base_txt (if disp_txt = "" then "" else "+" ^ disp_txt)
        else if base_is_rip then Printf.sprintf "[%s]" disp_txt
        else if disp_txt = "" then Printf.sprintf "[%s]" base_txt
        else Printf.sprintf "[%s%s]" base_txt disp_txt
      end
    in
    (regname, operand, !next)
  in
  while !pos < n do
    let start = !pos in
    let p = ref !pos in
    (* legacy prefixes *)
    let op_size16 = ref false in
    let rep = ref 0 in
    let mutable_loop = ref true in
    while !mutable_loop && !p < n do
      match byte_at code !p with
      | 0x66 -> op_size16 := true; incr p
      | 0xf2 -> rep := 0xf2; incr p
      | 0xf3 -> rep := 0xf3; incr p
      | 0x2e | 0x3e | 0x26 | 0x36 | 0x64 | 0x65 | 0x67 -> incr p
      | 0xf0 -> incr p
      | _ -> mutable_loop := false
    done;
    let rex = byte_at code !p in
    let has_rex = rex >= 0x40 && rex <= 0x4f in
    let rex_w = has_rex && rex land 8 <> 0 in
    let rex_r = has_rex && rex land 4 <> 0 in
    let rex_x = has_rex && rex land 2 <> 0 in
    let rex_b = has_rex && rex land 1 <> 0 in
    if has_rex then incr p;
    let op = byte_at code !p in
    let sz = if rex_w then 8 else if !op_size16 then 2 else 4 in
    let regs = regs_of sz in
    let text = ref "" in
    let advance = ref (!p + 1) in
    let imm32 () = let v = i32_le code (!p + 1) in (Printf.sprintf "0x%x" v, !p + 5) in
    let imm8 () = let v = byte_at code (!p + 1) in (Printf.sprintf "0x%x" v, !p + 2) in
    (match op with
     | 0x90 -> text := (if rex_b then "xchg eax, r8d" else "nop")
     | 0xcc -> text := "int3"
     | 0xc3 -> text := "ret"
     | 0xc9 -> text := "leave"
     | 0x98 -> text := (if rex_w then "cdqe" else if !op_size16 then "cbw" else "cwde")
     | 0x99 -> text := (if rex_w then "cqo" else if !op_size16 then "cwd" else "cdq")
     | 0x9c -> text := "pushfq"
     | 0x9d -> text := "popfq"
     | 0xf4 -> text := "hlt"
     | 0x50 | 0x51 | 0x52 | 0x53 | 0x54 | 0x55 | 0x56 | 0x57 ->
         let r = (op - 0x50) + (if rex_b then 8 else 0) in
         text := "push " ^ reg64.(r)
     | 0x58 | 0x59 | 0x5a | 0x5b | 0x5c | 0x5d | 0x5e | 0x5f ->
         let r = (op - 0x58) + (if rex_b then 8 else 0) in
         text := "pop " ^ reg64.(r)
     | 0xb0 | 0xb1 | 0xb2 | 0xb3 | 0xb4 | 0xb5 | 0xb6 | 0xb7 ->
         let r = (op - 0xb0) + (if rex_b then 8 else 0) in
         let v, nxt = imm8 () in
         text := Printf.sprintf "mov %s, %s" reg8.(r) v;
         advance := nxt
     | 0xb8 | 0xb9 | 0xba | 0xbb | 0xbc | 0xbd | 0xbe | 0xbf ->
         let r = (op - 0xb8) + (if rex_b then 8 else 0) in
         if rex_w then begin
           let v = u64_le_i64 code (!p + 1) in
           text := Printf.sprintf "mov %s, 0x%Lx" reg64.(r) v;
           advance := !p + 9
         end else begin
           let v = u32_le code (!p + 1) in
           text := Printf.sprintf "mov %s, 0x%x" regs.(r) v;
           advance := !p + 5
         end
     | 0xe8 ->
         let rel = i32_le code (!p + 1) in
         text := Printf.sprintf "call 0x%x" (base_addr + !p + 5 + rel);
         advance := !p + 5
     | 0xe9 ->
         let rel = i32_le code (!p + 1) in
         text := Printf.sprintf "jmp 0x%x" (base_addr + !p + 5 + rel);
         advance := !p + 5
     | 0xeb ->
         let rel = byte_at code (!p + 1) in
         let rel = if rel >= 128 then rel - 256 else rel in
         text := Printf.sprintf "jmp 0x%x" (base_addr + !p + 2 + rel);
         advance := !p + 2
     | 0x70 | 0x71 | 0x72 | 0x73 | 0x74 | 0x75 | 0x76 | 0x77
     | 0x78 | 0x79 | 0x7a | 0x7b | 0x7c | 0x7d | 0x7e | 0x7f ->
         let rel = byte_at code (!p + 1) in
         let rel = if rel >= 128 then rel - 256 else rel in
         text := Printf.sprintf "j%s 0x%x" cc_names.(op - 0x70) (base_addr + !p + 2 + rel);
         advance := !p + 2
     | 0x68 ->
         let v, nxt = imm32 () in
         text := Printf.sprintf "push %s" v;
         advance := nxt
     | 0x6a ->
         let v, nxt = imm8 () in
         text := Printf.sprintf "push %s" v;
         advance := nxt
     | 0x04 | 0x0c | 0x14 | 0x1c | 0x24 | 0x2c | 0x34 | 0x3c ->
         let v, nxt = imm8 () in
         text := Printf.sprintf "%s al, %s" alu_names.((op - 4) / 8) v;
         advance := nxt
     | 0x05 | 0x0d | 0x15 | 0x1d | 0x25 | 0x2d | 0x35 | 0x3d ->
         let v, nxt = imm32 () in
         text := Printf.sprintf "%s %s, %s" alu_names.((op - 5) / 8) regs.(0) v;
         advance := nxt
     | 0xa8 ->
         let v, nxt = imm8 () in
         text := Printf.sprintf "test al, %s" v;
         advance := nxt
     | 0xa9 ->
         let v, nxt = imm32 () in
         text := Printf.sprintf "test %s, %s" regs.(0) v;
         advance := nxt
     | 0x89 | 0x8b | 0x01 | 0x03 | 0x29 | 0x2b | 0x39 | 0x3b | 0x31 | 0x33
     | 0x21 | 0x23 | 0x09 | 0x0b | 0x85 | 0x87 | 0x8d | 0x63 ->
         let regname, operand, next = modrm_rm (!p + 1) rex_r rex_x rex_b sz in
         let mnem = match op with
           | 0x89 | 0x8b -> "mov" | 0x01 | 0x03 -> "add"
           | 0x29 | 0x2b -> "sub" | 0x39 | 0x3b -> "cmp"
           | 0x31 | 0x33 -> "xor" | 0x21 | 0x23 -> "and"
           | 0x09 | 0x0b -> "or" | 0x85 -> "test" | 0x87 -> "xchg"
           | 0x8d -> "lea" | 0x63 -> "movsxd" | _ -> "?"
         in
         if op = 0x89 || op = 0x01 || op = 0x29 || op = 0x39 || op = 0x31 || op = 0x21 || op = 0x09 || op = 0x87 then
           text := Printf.sprintf "%s %s, %s" mnem operand regname
         else
           text := Printf.sprintf "%s %s, %s" mnem regname operand;
         advance := next
     | 0x88 | 0x8a | 0x00 | 0x02 | 0x28 | 0x2a | 0x38 | 0x3a | 0x30 | 0x32
     | 0x20 | 0x22 | 0x08 | 0x0a | 0x84 ->
         let regname, operand, next = modrm_rm (!p + 1) rex_r rex_x rex_b 1 in
         let mnem = match op with
           | 0x88 | 0x8a -> "mov" | 0x00 | 0x02 -> "add"
           | 0x28 | 0x2a -> "sub" | 0x38 | 0x3a -> "cmp"
           | 0x30 | 0x32 -> "xor" | 0x20 | 0x22 -> "and"
           | 0x08 | 0x0a -> "or" | 0x84 -> "test" | _ -> "?"
         in
         if op = 0x88 || op = 0x00 || op = 0x28 || op = 0x38 || op = 0x30 || op = 0x20 || op = 0x08 then
           text := Printf.sprintf "%s %s, %s" mnem operand regname
         else
           text := Printf.sprintf "%s %s, %s" mnem regname operand;
         advance := next
     | 0x83 | 0x81 | 0xc7 | 0xc6 | 0xc1 | 0xd1 | 0xd3 | 0xf7 | 0xff | 0x69 | 0x6b ->
         let m = byte_at code (!p + 1) in
         let sub = (m lsr 3) land 7 in
         let regname, operand, next = modrm_rm (!p + 1) rex_r rex_x rex_b sz in
         let _ = regname in
         let imm =
           if op = 0x83 || op = 0xc1 || op = 0xd3 || op = 0x6b then begin
             let v = byte_at code next in
             (Printf.sprintf "0x%x" v, next + 1)
           end else if op = 0x81 || op = 0xc7 || op = 0x69 then begin
             let v = i32_le code next in
             (Printf.sprintf "0x%x" v, next + 4)
           end else if op = 0xc6 then begin
             let v = byte_at code next in
             (Printf.sprintf "0x%x" v, next + 1)
           end else ("", next)
         in
         let mnem =
           match op with
           | 0x83 | 0x81 -> alu_names.(sub)
           | 0xc7 | 0xc6 -> "mov"
           | 0xc1 | 0xd1 | 0xd3 -> shift_names.(sub)
           | 0xf7 -> (match sub with 0 -> "test" | 2 -> "not" | 3 -> "neg" | 4 -> "mul" | 5 -> "imul" | 6 -> "div" | 7 -> "idiv" | _ -> "grp3")
           | 0xff -> (match sub with 0 -> "inc" | 1 -> "dec" | 2 -> "call" | 4 -> "jmp" | 6 -> "push" | _ -> "grp5")
           | 0x69 | 0x6b -> "imul"
           | _ -> "?"
         in
         let f, next2 = imm in
         if f = "" then text := Printf.sprintf "%s %s" mnem operand
         else text := Printf.sprintf "%s %s, %s" mnem operand f;
         advance := next2
     | 0x0f ->
         let op2 = byte_at code (!p + 1) in
         if op2 = 0x05 then begin text := "syscall"; advance := !p + 2 end
         else if op2 = 0x1e && byte_at code (!p + 2) = 0xfa then begin text := "endbr64"; advance := !p + 4 end
         else if op2 = 0x1f then begin
           let _, operand, next = modrm_rm (!p + 2) rex_r rex_x rex_b sz in
           text := Printf.sprintf "nop %s" operand;
           advance := next
         end
         else if op2 = 0x31 then begin text := "rdtsc"; advance := !p + 2 end
         else if op2 = 0xa2 then begin text := "cpuid"; advance := !p + 2 end
         else if op2 >= 0x80 && op2 <= 0x8f then begin
           let rel = i32_le code (!p + 2) in
           text := Printf.sprintf "j%s 0x%x" cc_names.(op2 - 0x80) (base_addr + !p + 6 + rel);
           advance := !p + 6
         end else if op2 >= 0x90 && op2 <= 0x9f then begin
           let _, operand, next = modrm_rm (!p + 2) rex_r rex_x rex_b 1 in
           text := Printf.sprintf "set%s %s" cc_names.(op2 - 0x90) operand;
           advance := next
         end else if op2 >= 0x40 && op2 <= 0x4f then begin
           let regname, operand, next = modrm_rm (!p + 2) rex_r rex_x rex_b sz in
           text := Printf.sprintf "cmov%s %s, %s" cc_names.(op2 - 0x40) regname operand;
           advance := next
         end else if op2 >= 0xc8 && op2 <= 0xcf then begin
           let r = (op2 - 0xc8) + (if rex_b then 8 else 0) in
           text := Printf.sprintf "bswap %s" regs.(r);
           advance := !p + 2
         end else if op2 = 0xb6 || op2 = 0xb7 || op2 = 0xbe || op2 = 0xbf || op2 = 0xaf || op2 = 0xb1 then begin
           let src_sz = if op2 = 0xb6 || op2 = 0xbe then 1 else if op2 = 0xb7 || op2 = 0xbf then 2 else sz in
           let regname, operand, next = modrm_rm (!p + 2) rex_r rex_x rex_b src_sz in
           let mnem = match op2 with 0xb6 | 0xb7 -> "movzx" | 0xbe | 0xbf -> "movsx" | 0xaf -> "imul" | _ -> "cmpxchg" in
           text := Printf.sprintf "%s %s, %s" mnem regname operand;
           advance := next
         end else if op2 = 0x10 || op2 = 0x11 || op2 = 0x28 || op2 = 0x29 || op2 = 0x2e || op2 = 0x2f
                     || op2 = 0x57 || op2 = 0x58 || op2 = 0x59 || op2 = 0x5c || op2 = 0x5e || op2 = 0x6e || op2 = 0x7e then begin
           let is_float = !rep = 0xf2 || !rep = 0xf3 in
           let mnem = match op2 with
             | 0x10 | 0x11 -> if !rep = 0xf3 then "movss" else if !rep = 0xf2 then "movsd" else "movups"
             | 0x28 | 0x29 -> "movaps"
             | 0x2e | 0x2f -> if !rep = 0xf2 then "ucomisd" else "ucomiss"
             | 0x57 -> if !rep = 0xf3 then "xorps" else "xorpd"
             | 0x58 -> if !rep = 0xf2 then "addsd" else if !rep = 0xf3 then "addss" else "addps"
             | 0x59 -> if !rep = 0xf2 then "mulsd" else if !rep = 0xf3 then "mulss" else "mulps"
             | 0x5c -> if !rep = 0xf2 then "subsd" else if !rep = 0xf3 then "subss" else "subps"
             | 0x5e -> if !rep = 0xf2 then "divsd" else if !rep = 0xf3 then "divss" else "divps"
             | 0x6e -> if rex_w then "movq" else "movd"
             | 0x7e -> if !rep = 0xf3 then "movq" else if rex_w then "movq" else "movd"
             | _ -> "sse"
           in
           let _ = is_float in
           let regname, operand, next = modrm_rm (!p + 2) rex_r rex_x rex_b 8 in
           if op2 = 0x11 || op2 = 0x29 || op2 = 0x7e then
             text := Printf.sprintf "%s %s, %s" mnem operand regname
           else
             text := Printf.sprintf "%s %s, %s" mnem regname operand;
           advance := next
         end else begin
           text := Printf.sprintf "db 0x0f, 0x%02x" op2;
           advance := !p + 2
         end
     | _ ->
         text := Printf.sprintf "db 0x%02x" op;
         advance := !p + 1);
    let next = max (start + 1) (min n !advance) in
    out := (start, hex_of start next, !text) :: !out;
    pos := next
  done;
  List.rev !out
