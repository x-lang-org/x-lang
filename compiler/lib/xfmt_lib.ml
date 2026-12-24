(* Small indirection so the xfmt executable can call the Xfmt library module
   even though its own main module is also named Xfmt (Dune wraps executable
   modules and shadows the library alias otherwise). *)
let format_source = Xfmt.format_source
let check_source = Xfmt.check_source
