// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/s390x/vector.go
module s390x

import cmd.internal.obj

// vop returns the opcode, element size and condition
// setting for the given (possibly extended) mnemonic.
function vop(as: obj::As) -> (uint32, uint32, uint32) {
    when as is {
        AVA => {
            return (OP_VA, 0, 0)
        }
        AVAB => {
            return (OP_VA, 0, 0)
        }
        AVAH => {
            return (OP_VA, 1, 0)
        }
        AVAF => {
            return (OP_VA, 2, 0)
        }
        AVAG => {
            return (OP_VA, 3, 0)
        }
        AVAQ => {
            return (OP_VA, 4, 0)
        }
        AVACC => {
            return (OP_VACC, 0, 0)
        }
        AVACCB => {
            return (OP_VACC, 0, 0)
        }
        AVACCH => {
            return (OP_VACC, 1, 0)
        }
        AVACCF => {
            return (OP_VACC, 2, 0)
        }
        AVACCG => {
            return (OP_VACC, 3, 0)
        }
        AVACCQ => {
            return (OP_VACC, 4, 0)
        }
        AVAC => {
            return (OP_VAC, 0, 0)
        }
        AVACQ => {
            return (OP_VAC, 4, 0)
        }
        AVMSLG => {
            return (OP_VMSL, 3, 0)
        }
        AVMSLEG => {
            return (OP_VMSL, 3, 8)
        }
        AVMSLOG => {
            return (OP_VMSL, 3, 4)
        }
        AVMSLEOG => {
            return (OP_VMSL, 3, 12)
        }
        AVACCC => {
            return (OP_VACCC, 0, 0)
        }
        AVACCCQ => {
            return (OP_VACCC, 4, 0)
        }
        AVN => {
            return (OP_VN, 0, 0)
        }
        AVNC => {
            return (OP_VNC, 0, 0)
        }
        AVAVG => {
            return (OP_VAVG, 0, 0)
        }
        AVAVGB => {
            return (OP_VAVG, 0, 0)
        }
        AVAVGH => {
            return (OP_VAVG, 1, 0)
        }
        AVAVGF => {
            return (OP_VAVG, 2, 0)
        }
        AVAVGG => {
            return (OP_VAVG, 3, 0)
        }
        AVAVGL => {
            return (OP_VAVGL, 0, 0)
        }
        AVAVGLB => {
            return (OP_VAVGL, 0, 0)
        }
        AVAVGLH => {
            return (OP_VAVGL, 1, 0)
        }
        AVAVGLF => {
            return (OP_VAVGL, 2, 0)
        }
        AVAVGLG => {
            return (OP_VAVGL, 3, 0)
        }
        AVCKSM => {
            return (OP_VCKSM, 0, 0)
        }
        AVCEQ => {
            return (OP_VCEQ, 0, 0)
        }
        AVCEQB => {
            return (OP_VCEQ, 0, 0)
        }
        AVCEQH => {
            return (OP_VCEQ, 1, 0)
        }
        AVCEQF => {
            return (OP_VCEQ, 2, 0)
        }
        AVCEQG => {
            return (OP_VCEQ, 3, 0)
        }
        AVCEQBS => {
            return (OP_VCEQ, 0, 1)
        }
        AVCEQHS => {
            return (OP_VCEQ, 1, 1)
        }
        AVCEQFS => {
            return (OP_VCEQ, 2, 1)
        }
        AVCEQGS => {
            return (OP_VCEQ, 3, 1)
        }
        AVCH => {
            return (OP_VCH, 0, 0)
        }
        AVCHB => {
            return (OP_VCH, 0, 0)
        }
        AVCHH => {
            return (OP_VCH, 1, 0)
        }
        AVCHF => {
            return (OP_VCH, 2, 0)
        }
        AVCHG => {
            return (OP_VCH, 3, 0)
        }
        AVCHBS => {
            return (OP_VCH, 0, 1)
        }
        AVCHHS => {
            return (OP_VCH, 1, 1)
        }
        AVCHFS => {
            return (OP_VCH, 2, 1)
        }
        AVCHGS => {
            return (OP_VCH, 3, 1)
        }
        AVCHL => {
            return (OP_VCHL, 0, 0)
        }
        AVCHLB => {
            return (OP_VCHL, 0, 0)
        }
        AVCHLH => {
            return (OP_VCHL, 1, 0)
        }
        AVCHLF => {
            return (OP_VCHL, 2, 0)
        }
        AVCHLG => {
            return (OP_VCHL, 3, 0)
        }
        AVCHLBS => {
            return (OP_VCHL, 0, 1)
        }
        AVCHLHS => {
            return (OP_VCHL, 1, 1)
        }
        AVCHLFS => {
            return (OP_VCHL, 2, 1)
        }
        AVCHLGS => {
            return (OP_VCHL, 3, 1)
        }
        AVCLZ => {
            return (OP_VCLZ, 0, 0)
        }
        AVCLZB => {
            return (OP_VCLZ, 0, 0)
        }
        AVCLZH => {
            return (OP_VCLZ, 1, 0)
        }
        AVCLZF => {
            return (OP_VCLZ, 2, 0)
        }
        AVCLZG => {
            return (OP_VCLZ, 3, 0)
        }
        AVCTZ => {
            return (OP_VCTZ, 0, 0)
        }
        AVCTZB => {
            return (OP_VCTZ, 0, 0)
        }
        AVCTZH => {
            return (OP_VCTZ, 1, 0)
        }
        AVCTZF => {
            return (OP_VCTZ, 2, 0)
        }
        AVCTZG => {
            return (OP_VCTZ, 3, 0)
        }
        AVEC => {
            return (OP_VEC, 0, 0)
        }
        AVECB => {
            return (OP_VEC, 0, 0)
        }
        AVECH => {
            return (OP_VEC, 1, 0)
        }
        AVECF => {
            return (OP_VEC, 2, 0)
        }
        AVECG => {
            return (OP_VEC, 3, 0)
        }
        AVECL => {
            return (OP_VECL, 0, 0)
        }
        AVECLB => {
            return (OP_VECL, 0, 0)
        }
        AVECLH => {
            return (OP_VECL, 1, 0)
        }
        AVECLF => {
            return (OP_VECL, 2, 0)
        }
        AVECLG => {
            return (OP_VECL, 3, 0)
        }
        AVERIM => {
            return (OP_VERIM, 0, 0)
        }
        AVERIMB => {
            return (OP_VERIM, 0, 0)
        }
        AVERIMH => {
            return (OP_VERIM, 1, 0)
        }
        AVERIMF => {
            return (OP_VERIM, 2, 0)
        }
        AVERIMG => {
            return (OP_VERIM, 3, 0)
        }
        AVERLL => {
            return (OP_VERLL, 0, 0)
        }
        AVERLLB => {
            return (OP_VERLL, 0, 0)
        }
        AVERLLH => {
            return (OP_VERLL, 1, 0)
        }
        AVERLLF => {
            return (OP_VERLL, 2, 0)
        }
        AVERLLG => {
            return (OP_VERLL, 3, 0)
        }
        AVERLLV => {
            return (OP_VERLLV, 0, 0)
        }
        AVERLLVB => {
            return (OP_VERLLV, 0, 0)
        }
        AVERLLVH => {
            return (OP_VERLLV, 1, 0)
        }
        AVERLLVF => {
            return (OP_VERLLV, 2, 0)
        }
        AVERLLVG => {
            return (OP_VERLLV, 3, 0)
        }
        AVESLV => {
            return (OP_VESLV, 0, 0)
        }
        AVESLVB => {
            return (OP_VESLV, 0, 0)
        }
        AVESLVH => {
            return (OP_VESLV, 1, 0)
        }
        AVESLVF => {
            return (OP_VESLV, 2, 0)
        }
        AVESLVG => {
            return (OP_VESLV, 3, 0)
        }
        AVESL => {
            return (OP_VESL, 0, 0)
        }
        AVESLB => {
            return (OP_VESL, 0, 0)
        }
        AVESLH => {
            return (OP_VESL, 1, 0)
        }
        AVESLF => {
            return (OP_VESL, 2, 0)
        }
        AVESLG => {
            return (OP_VESL, 3, 0)
        }
        AVESRA => {
            return (OP_VESRA, 0, 0)
        }
        AVESRAB => {
            return (OP_VESRA, 0, 0)
        }
        AVESRAH => {
            return (OP_VESRA, 1, 0)
        }
        AVESRAF => {
            return (OP_VESRA, 2, 0)
        }
        AVESRAG => {
            return (OP_VESRA, 3, 0)
        }
        AVESRAV => {
            return (OP_VESRAV, 0, 0)
        }
        AVESRAVB => {
            return (OP_VESRAV, 0, 0)
        }
        AVESRAVH => {
            return (OP_VESRAV, 1, 0)
        }
        AVESRAVF => {
            return (OP_VESRAV, 2, 0)
        }
        AVESRAVG => {
            return (OP_VESRAV, 3, 0)
        }
        AVESRL => {
            return (OP_VESRL, 0, 0)
        }
        AVESRLB => {
            return (OP_VESRL, 0, 0)
        }
        AVESRLH => {
            return (OP_VESRL, 1, 0)
        }
        AVESRLF => {
            return (OP_VESRL, 2, 0)
        }
        AVESRLG => {
            return (OP_VESRL, 3, 0)
        }
        AVESRLV => {
            return (OP_VESRLV, 0, 0)
        }
        AVESRLVB => {
            return (OP_VESRLV, 0, 0)
        }
        AVESRLVH => {
            return (OP_VESRLV, 1, 0)
        }
        AVESRLVF => {
            return (OP_VESRLV, 2, 0)
        }
        AVESRLVG => {
            return (OP_VESRLV, 3, 0)
        }
        AVX => {
            return (OP_VX, 0, 0)
        }
        AVFAE => {
            return (OP_VFAE, 0, 0)
        }
        AVFAEB => {
            return (OP_VFAE, 0, 0)
        }
        AVFAEH => {
            return (OP_VFAE, 1, 0)
        }
        AVFAEF => {
            return (OP_VFAE, 2, 0)
        }
        AVFAEBS => {
            return (OP_VFAE, 0, 1)
        }
        AVFAEHS => {
            return (OP_VFAE, 1, 1)
        }
        AVFAEFS => {
            return (OP_VFAE, 2, 1)
        }
        AVFAEZB => {
            return (OP_VFAE, 0, 2)
        }
        AVFAEZH => {
            return (OP_VFAE, 1, 2)
        }
        AVFAEZF => {
            return (OP_VFAE, 2, 2)
        }
        AVFAEZBS => {
            return (OP_VFAE, 0, 3)
        }
        AVFAEZHS => {
            return (OP_VFAE, 1, 3)
        }
        AVFAEZFS => {
            return (OP_VFAE, 2, 3)
        }
        AVFEE => {
            return (OP_VFEE, 0, 0)
        }
        AVFEEB => {
            return (OP_VFEE, 0, 0)
        }
        AVFEEH => {
            return (OP_VFEE, 1, 0)
        }
        AVFEEF => {
            return (OP_VFEE, 2, 0)
        }
        AVFEEBS => {
            return (OP_VFEE, 0, 1)
        }
        AVFEEHS => {
            return (OP_VFEE, 1, 1)
        }
        AVFEEFS => {
            return (OP_VFEE, 2, 1)
        }
        AVFEEZB => {
            return (OP_VFEE, 0, 2)
        }
        AVFEEZH => {
            return (OP_VFEE, 1, 2)
        }
        AVFEEZF => {
            return (OP_VFEE, 2, 2)
        }
        AVFEEZBS => {
            return (OP_VFEE, 0, 3)
        }
        AVFEEZHS => {
            return (OP_VFEE, 1, 3)
        }
        AVFEEZFS => {
            return (OP_VFEE, 2, 3)
        }
        AVFENE => {
            return (OP_VFENE, 0, 0)
        }
        AVFENEB => {
            return (OP_VFENE, 0, 0)
        }
        AVFENEH => {
            return (OP_VFENE, 1, 0)
        }
        AVFENEF => {
            return (OP_VFENE, 2, 0)
        }
        AVFENEBS => {
            return (OP_VFENE, 0, 1)
        }
        AVFENEHS => {
            return (OP_VFENE, 1, 1)
        }
        AVFENEFS => {
            return (OP_VFENE, 2, 1)
        }
        AVFENEZB => {
            return (OP_VFENE, 0, 2)
        }
        AVFENEZH => {
            return (OP_VFENE, 1, 2)
        }
        AVFENEZF => {
            return (OP_VFENE, 2, 2)
        }
        AVFENEZBS => {
            return (OP_VFENE, 0, 3)
        }
        AVFENEZHS => {
            return (OP_VFENE, 1, 3)
        }
        AVFENEZFS => {
            return (OP_VFENE, 2, 3)
        }
        AVFA => {
            return (OP_VFA, 0, 0)
        }
        AVFADB => {
            return (OP_VFA, 3, 0)
        }
        AWFADB => {
            return (OP_VFA, 3, 0)
        }
        AWFK => {
            return (OP_WFK, 0, 0)
        }
        AWFKDB => {
            return (OP_WFK, 3, 0)
        }
        AVFCE => {
            return (OP_VFCE, 0, 0)
        }
        AVFCEDB => {
            return (OP_VFCE, 3, 0)
        }
        AVFCEDBS => {
            return (OP_VFCE, 3, 1)
        }
        AWFCEDB => {
            return (OP_VFCE, 3, 0)
        }
        AWFCEDBS => {
            return (OP_VFCE, 3, 1)
        }
        AVFCH => {
            return (OP_VFCH, 0, 0)
        }
        AVFCHDB => {
            return (OP_VFCH, 3, 0)
        }
        AVFCHDBS => {
            return (OP_VFCH, 3, 1)
        }
        AWFCHDB => {
            return (OP_VFCH, 3, 0)
        }
        AWFCHDBS => {
            return (OP_VFCH, 3, 1)
        }
        AVFCHE => {
            return (OP_VFCHE, 0, 0)
        }
        AVFCHEDB => {
            return (OP_VFCHE, 3, 0)
        }
        AVFCHEDBS => {
            return (OP_VFCHE, 3, 1)
        }
        AWFCHEDB => {
            return (OP_VFCHE, 3, 0)
        }
        AWFCHEDBS => {
            return (OP_VFCHE, 3, 1)
        }
        AWFC => {
            return (OP_WFC, 0, 0)
        }
        AWFCDB => {
            return (OP_WFC, 3, 0)
        }
        AVCDG => {
            return (OP_VCDG, 0, 0)
        }
        AVCDGB => {
            return (OP_VCDG, 3, 0)
        }
        AWCDGB => {
            return (OP_VCDG, 3, 0)
        }
        AVCDLG => {
            return (OP_VCDLG, 0, 0)
        }
        AVCDLGB => {
            return (OP_VCDLG, 3, 0)
        }
        AWCDLGB => {
            return (OP_VCDLG, 3, 0)
        }
        AVCGD => {
            return (OP_VCGD, 0, 0)
        }
        AVCGDB => {
            return (OP_VCGD, 3, 0)
        }
        AWCGDB => {
            return (OP_VCGD, 3, 0)
        }
        AVCLGD => {
            return (OP_VCLGD, 0, 0)
        }
        AVCLGDB => {
            return (OP_VCLGD, 3, 0)
        }
        AWCLGDB => {
            return (OP_VCLGD, 3, 0)
        }
        AVFD => {
            return (OP_VFD, 0, 0)
        }
        AVFDDB => {
            return (OP_VFD, 3, 0)
        }
        AWFDDB => {
            return (OP_VFD, 3, 0)
        }
        AVLDE => {
            return (OP_VLDE, 0, 0)
        }
        AVLDEB => {
            return (OP_VLDE, 2, 0)
        }
        AWLDEB => {
            return (OP_VLDE, 2, 0)
        }
        AVLED => {
            return (OP_VLED, 0, 0)
        }
        AVLEDB => {
            return (OP_VLED, 3, 0)
        }
        AWLEDB => {
            return (OP_VLED, 3, 0)
        }
        AVFM => {
            return (OP_VFM, 0, 0)
        }
        AVFMDB => {
            return (OP_VFM, 3, 0)
        }
        AWFMDB => {
            return (OP_VFM, 3, 0)
        }
        AVFMA => {
            return (OP_VFMA, 0, 0)
        }
        AVFMADB => {
            return (OP_VFMA, 3, 0)
        }
        AWFMADB => {
            return (OP_VFMA, 3, 0)
        }
        AVFMS => {
            return (OP_VFMS, 0, 0)
        }
        AVFMSDB => {
            return (OP_VFMS, 3, 0)
        }
        AWFMSDB => {
            return (OP_VFMS, 3, 0)
        }
        AVFPSO => {
            return (OP_VFPSO, 0, 0)
        }
        AVFPSODB => {
            return (OP_VFPSO, 3, 0)
        }
        AWFPSODB => {
            return (OP_VFPSO, 3, 0)
        }
        AVFLCDB => {
            return (OP_VFPSO, 3, 0)
        }
        AWFLCDB => {
            return (OP_VFPSO, 3, 0)
        }
        AVFLNDB => {
            return (OP_VFPSO, 3, 1)
        }
        AWFLNDB => {
            return (OP_VFPSO, 3, 1)
        }
        AVFLPDB => {
            return (OP_VFPSO, 3, 2)
        }
        AWFLPDB => {
            return (OP_VFPSO, 3, 2)
        }
        AVFSQ => {
            return (OP_VFSQ, 0, 0)
        }
        AVFSQDB => {
            return (OP_VFSQ, 3, 0)
        }
        AWFSQDB => {
            return (OP_VFSQ, 3, 0)
        }
        AVFS => {
            return (OP_VFS, 0, 0)
        }
        AVFSDB => {
            return (OP_VFS, 3, 0)
        }
        AWFSDB => {
            return (OP_VFS, 3, 0)
        }
        AVFTCI => {
            return (OP_VFTCI, 0, 0)
        }
        AVFTCIDB => {
            return (OP_VFTCI, 3, 0)
        }
        AWFTCIDB => {
            return (OP_VFTCI, 3, 0)
        }
        AVGFM => {
            return (OP_VGFM, 0, 0)
        }
        AVGFMB => {
            return (OP_VGFM, 0, 0)
        }
        AVGFMH => {
            return (OP_VGFM, 1, 0)
        }
        AVGFMF => {
            return (OP_VGFM, 2, 0)
        }
        AVGFMG => {
            return (OP_VGFM, 3, 0)
        }
        AVGFMA => {
            return (OP_VGFMA, 0, 0)
        }
        AVGFMAB => {
            return (OP_VGFMA, 0, 0)
        }
        AVGFMAH => {
            return (OP_VGFMA, 1, 0)
        }
        AVGFMAF => {
            return (OP_VGFMA, 2, 0)
        }
        AVGFMAG => {
            return (OP_VGFMA, 3, 0)
        }
        AVGEF => {
            return (OP_VGEF, 0, 0)
        }
        AVGEG => {
            return (OP_VGEG, 0, 0)
        }
        AVGBM => {
            return (OP_VGBM, 0, 0)
        }
        AVZERO => {
            return (OP_VGBM, 0, 0)
        }
        AVONE => {
            return (OP_VGBM, 0, 0)
        }
        AVGM => {
            return (OP_VGM, 0, 0)
        }
        AVGMB => {
            return (OP_VGM, 0, 0)
        }
        AVGMH => {
            return (OP_VGM, 1, 0)
        }
        AVGMF => {
            return (OP_VGM, 2, 0)
        }
        AVGMG => {
            return (OP_VGM, 3, 0)
        }
        AVISTR => {
            return (OP_VISTR, 0, 0)
        }
        AVISTRB => {
            return (OP_VISTR, 0, 0)
        }
        AVISTRH => {
            return (OP_VISTR, 1, 0)
        }
        AVISTRF => {
            return (OP_VISTR, 2, 0)
        }
        AVISTRBS => {
            return (OP_VISTR, 0, 1)
        }
        AVISTRHS => {
            return (OP_VISTR, 1, 1)
        }
        AVISTRFS => {
            return (OP_VISTR, 2, 1)
        }
        AVL => {
            return (OP_VL, 0, 0)
        }
        AVLR => {
            return (OP_VLR, 0, 0)
        }
        AVLREP => {
            return (OP_VLREP, 0, 0)
        }
        AVLREPB => {
            return (OP_VLREP, 0, 0)
        }
        AVLREPH => {
            return (OP_VLREP, 1, 0)
        }
        AVLREPF => {
            return (OP_VLREP, 2, 0)
        }
        AVLREPG => {
            return (OP_VLREP, 3, 0)
        }
        AVLC => {
            return (OP_VLC, 0, 0)
        }
        AVLCB => {
            return (OP_VLC, 0, 0)
        }
        AVLCH => {
            return (OP_VLC, 1, 0)
        }
        AVLCF => {
            return (OP_VLC, 2, 0)
        }
        AVLCG => {
            return (OP_VLC, 3, 0)
        }
        AVLEH => {
            return (OP_VLEH, 0, 0)
        }
        AVLEF => {
            return (OP_VLEF, 0, 0)
        }
        AVLEG => {
            return (OP_VLEG, 0, 0)
        }
        AVLEB => {
            return (OP_VLEB, 0, 0)
        }
        AVLEIH => {
            return (OP_VLEIH, 0, 0)
        }
        AVLEIF => {
            return (OP_VLEIF, 0, 0)
        }
        AVLEIG => {
            return (OP_VLEIG, 0, 0)
        }
        AVLEIB => {
            return (OP_VLEIB, 0, 0)
        }
        AVFI => {
            return (OP_VFI, 0, 0)
        }
        AVFIDB => {
            return (OP_VFI, 3, 0)
        }
        AWFIDB => {
            return (OP_VFI, 3, 0)
        }
        AVLGV => {
            return (OP_VLGV, 0, 0)
        }
        AVLGVB => {
            return (OP_VLGV, 0, 0)
        }
        AVLGVH => {
            return (OP_VLGV, 1, 0)
        }
        AVLGVF => {
            return (OP_VLGV, 2, 0)
        }
        AVLGVG => {
            return (OP_VLGV, 3, 0)
        }
        AVLLEZ => {
            return (OP_VLLEZ, 0, 0)
        }
        AVLLEZB => {
            return (OP_VLLEZ, 0, 0)
        }
        AVLLEZH => {
            return (OP_VLLEZ, 1, 0)
        }
        AVLLEZF => {
            return (OP_VLLEZ, 2, 0)
        }
        AVLLEZG => {
            return (OP_VLLEZ, 3, 0)
        }
        AVLM => {
            return (OP_VLM, 0, 0)
        }
        AVLP => {
            return (OP_VLP, 0, 0)
        }
        AVLPB => {
            return (OP_VLP, 0, 0)
        }
        AVLPH => {
            return (OP_VLP, 1, 0)
        }
        AVLPF => {
            return (OP_VLP, 2, 0)
        }
        AVLPG => {
            return (OP_VLP, 3, 0)
        }
        AVLBB => {
            return (OP_VLBB, 0, 0)
        }
        AVLVG => {
            return (OP_VLVG, 0, 0)
        }
        AVLVGB => {
            return (OP_VLVG, 0, 0)
        }
        AVLVGH => {
            return (OP_VLVG, 1, 0)
        }
        AVLVGF => {
            return (OP_VLVG, 2, 0)
        }
        AVLVGG => {
            return (OP_VLVG, 3, 0)
        }
        AVLVGP => {
            return (OP_VLVGP, 0, 0)
        }
        AVLL => {
            return (OP_VLL, 0, 0)
        }
        AVMX => {
            return (OP_VMX, 0, 0)
        }
        AVMXB => {
            return (OP_VMX, 0, 0)
        }
        AVMXH => {
            return (OP_VMX, 1, 0)
        }
        AVMXF => {
            return (OP_VMX, 2, 0)
        }
        AVMXG => {
            return (OP_VMX, 3, 0)
        }
        AVMXL => {
            return (OP_VMXL, 0, 0)
        }
        AVMXLB => {
            return (OP_VMXL, 0, 0)
        }
        AVMXLH => {
            return (OP_VMXL, 1, 0)
        }
        AVMXLF => {
            return (OP_VMXL, 2, 0)
        }
        AVMXLG => {
            return (OP_VMXL, 3, 0)
        }
        AVMRH => {
            return (OP_VMRH, 0, 0)
        }
        AVMRHB => {
            return (OP_VMRH, 0, 0)
        }
        AVMRHH => {
            return (OP_VMRH, 1, 0)
        }
        AVMRHF => {
            return (OP_VMRH, 2, 0)
        }
        AVMRHG => {
            return (OP_VMRH, 3, 0)
        }
        AVMRL => {
            return (OP_VMRL, 0, 0)
        }
        AVMRLB => {
            return (OP_VMRL, 0, 0)
        }
        AVMRLH => {
            return (OP_VMRL, 1, 0)
        }
        AVMRLF => {
            return (OP_VMRL, 2, 0)
        }
        AVMRLG => {
            return (OP_VMRL, 3, 0)
        }
        AVMN => {
            return (OP_VMN, 0, 0)
        }
        AVMNB => {
            return (OP_VMN, 0, 0)
        }
        AVMNH => {
            return (OP_VMN, 1, 0)
        }
        AVMNF => {
            return (OP_VMN, 2, 0)
        }
        AVMNG => {
            return (OP_VMN, 3, 0)
        }
        AVMNL => {
            return (OP_VMNL, 0, 0)
        }
        AVMNLB => {
            return (OP_VMNL, 0, 0)
        }
        AVMNLH => {
            return (OP_VMNL, 1, 0)
        }
        AVMNLF => {
            return (OP_VMNL, 2, 0)
        }
        AVMNLG => {
            return (OP_VMNL, 3, 0)
        }
        AVMAE => {
            return (OP_VMAE, 0, 0)
        }
        AVMAEB => {
            return (OP_VMAE, 0, 0)
        }
        AVMAEH => {
            return (OP_VMAE, 1, 0)
        }
        AVMAEF => {
            return (OP_VMAE, 2, 0)
        }
        AVMAH => {
            return (OP_VMAH, 0, 0)
        }
        AVMAHB => {
            return (OP_VMAH, 0, 0)
        }
        AVMAHH => {
            return (OP_VMAH, 1, 0)
        }
        AVMAHF => {
            return (OP_VMAH, 2, 0)
        }
        AVMALE => {
            return (OP_VMALE, 0, 0)
        }
        AVMALEB => {
            return (OP_VMALE, 0, 0)
        }
        AVMALEH => {
            return (OP_VMALE, 1, 0)
        }
        AVMALEF => {
            return (OP_VMALE, 2, 0)
        }
        AVMALH => {
            return (OP_VMALH, 0, 0)
        }
        AVMALHB => {
            return (OP_VMALH, 0, 0)
        }
        AVMALHH => {
            return (OP_VMALH, 1, 0)
        }
        AVMALHF => {
            return (OP_VMALH, 2, 0)
        }
        AVMALO => {
            return (OP_VMALO, 0, 0)
        }
        AVMALOB => {
            return (OP_VMALO, 0, 0)
        }
        AVMALOH => {
            return (OP_VMALO, 1, 0)
        }
        AVMALOF => {
            return (OP_VMALO, 2, 0)
        }
        AVMAL => {
            return (OP_VMAL, 0, 0)
        }
        AVMALB => {
            return (OP_VMAL, 0, 0)
        }
        AVMALHW => {
            return (OP_VMAL, 1, 0)
        }
        AVMALF => {
            return (OP_VMAL, 2, 0)
        }
        AVMAO => {
            return (OP_VMAO, 0, 0)
        }
        AVMAOB => {
            return (OP_VMAO, 0, 0)
        }
        AVMAOH => {
            return (OP_VMAO, 1, 0)
        }
        AVMAOF => {
            return (OP_VMAO, 2, 0)
        }
        AVME => {
            return (OP_VME, 0, 0)
        }
        AVMEB => {
            return (OP_VME, 0, 0)
        }
        AVMEH => {
            return (OP_VME, 1, 0)
        }
        AVMEF => {
            return (OP_VME, 2, 0)
        }
        AVMH => {
            return (OP_VMH, 0, 0)
        }
        AVMHB => {
            return (OP_VMH, 0, 0)
        }
        AVMHH => {
            return (OP_VMH, 1, 0)
        }
        AVMHF => {
            return (OP_VMH, 2, 0)
        }
        AVMLE => {
            return (OP_VMLE, 0, 0)
        }
        AVMLEB => {
            return (OP_VMLE, 0, 0)
        }
        AVMLEH => {
            return (OP_VMLE, 1, 0)
        }
        AVMLEF => {
            return (OP_VMLE, 2, 0)
        }
        AVMLH => {
            return (OP_VMLH, 0, 0)
        }
        AVMLHB => {
            return (OP_VMLH, 0, 0)
        }
        AVMLHH => {
            return (OP_VMLH, 1, 0)
        }
        AVMLHF => {
            return (OP_VMLH, 2, 0)
        }
        AVMLO => {
            return (OP_VMLO, 0, 0)
        }
        AVMLOB => {
            return (OP_VMLO, 0, 0)
        }
        AVMLOH => {
            return (OP_VMLO, 1, 0)
        }
        AVMLOF => {
            return (OP_VMLO, 2, 0)
        }
        AVML => {
            return (OP_VML, 0, 0)
        }
        AVMLB => {
            return (OP_VML, 0, 0)
        }
        AVMLHW => {
            return (OP_VML, 1, 0)
        }
        AVMLF => {
            return (OP_VML, 2, 0)
        }
        AVMO => {
            return (OP_VMO, 0, 0)
        }
        AVMOB => {
            return (OP_VMO, 0, 0)
        }
        AVMOH => {
            return (OP_VMO, 1, 0)
        }
        AVMOF => {
            return (OP_VMO, 2, 0)
        }
        AVNO => {
            return (OP_VNO, 0, 0)
        }
        AVNOT => {
            return (OP_VNO, 0, 0)
        }
        AVO => {
            return (OP_VO, 0, 0)
        }
        AVPK => {
            return (OP_VPK, 0, 0)
        }
        AVPKH => {
            return (OP_VPK, 1, 0)
        }
        AVPKF => {
            return (OP_VPK, 2, 0)
        }
        AVPKG => {
            return (OP_VPK, 3, 0)
        }
        AVPKLS => {
            return (OP_VPKLS, 0, 0)
        }
        AVPKLSH => {
            return (OP_VPKLS, 1, 0)
        }
        AVPKLSF => {
            return (OP_VPKLS, 2, 0)
        }
        AVPKLSG => {
            return (OP_VPKLS, 3, 0)
        }
        AVPKLSHS => {
            return (OP_VPKLS, 1, 1)
        }
        AVPKLSFS => {
            return (OP_VPKLS, 2, 1)
        }
        AVPKLSGS => {
            return (OP_VPKLS, 3, 1)
        }
        AVPKS => {
            return (OP_VPKS, 0, 0)
        }
        AVPKSH => {
            return (OP_VPKS, 1, 0)
        }
        AVPKSF => {
            return (OP_VPKS, 2, 0)
        }
        AVPKSG => {
            return (OP_VPKS, 3, 0)
        }
        AVPKSHS => {
            return (OP_VPKS, 1, 1)
        }
        AVPKSFS => {
            return (OP_VPKS, 2, 1)
        }
        AVPKSGS => {
            return (OP_VPKS, 3, 1)
        }
        AVPERM => {
            return (OP_VPERM, 0, 0)
        }
        AVPDI => {
            return (OP_VPDI, 0, 0)
        }
        AVPOPCT => {
            return (OP_VPOPCT, 0, 0)
        }
        AVREP => {
            return (OP_VREP, 0, 0)
        }
        AVREPB => {
            return (OP_VREP, 0, 0)
        }
        AVREPH => {
            return (OP_VREP, 1, 0)
        }
        AVREPF => {
            return (OP_VREP, 2, 0)
        }
        AVREPG => {
            return (OP_VREP, 3, 0)
        }
        AVREPI => {
            return (OP_VREPI, 0, 0)
        }
        AVREPIB => {
            return (OP_VREPI, 0, 0)
        }
        AVREPIH => {
            return (OP_VREPI, 1, 0)
        }
        AVREPIF => {
            return (OP_VREPI, 2, 0)
        }
        AVREPIG => {
            return (OP_VREPI, 3, 0)
        }
        AVSCEF => {
            return (OP_VSCEF, 0, 0)
        }
        AVSCEG => {
            return (OP_VSCEG, 0, 0)
        }
        AVSEL => {
            return (OP_VSEL, 0, 0)
        }
        AVSL => {
            return (OP_VSL, 0, 0)
        }
        AVSLB => {
            return (OP_VSLB, 0, 0)
        }
        AVSLDB => {
            return (OP_VSLDB, 0, 0)
        }
        AVSRA => {
            return (OP_VSRA, 0, 0)
        }
        AVSRAB => {
            return (OP_VSRAB, 0, 0)
        }
        AVSRL => {
            return (OP_VSRL, 0, 0)
        }
        AVSRLB => {
            return (OP_VSRLB, 0, 0)
        }
        AVSEG => {
            return (OP_VSEG, 0, 0)
        }
        AVSEGB => {
            return (OP_VSEG, 0, 0)
        }
        AVSEGH => {
            return (OP_VSEG, 1, 0)
        }
        AVSEGF => {
            return (OP_VSEG, 2, 0)
        }
        AVST => {
            return (OP_VST, 0, 0)
        }
        AVSTEH => {
            return (OP_VSTEH, 0, 0)
        }
        AVSTEF => {
            return (OP_VSTEF, 0, 0)
        }
        AVSTEG => {
            return (OP_VSTEG, 0, 0)
        }
        AVSTEB => {
            return (OP_VSTEB, 0, 0)
        }
        AVSTM => {
            return (OP_VSTM, 0, 0)
        }
        AVSTRL => {
            return (OP_VSTRL, 0, 0)
        }
        AVSTL => {
            return (OP_VSTL, 0, 0)
        }
        AVSTRC => {
            return (OP_VSTRC, 0, 0)
        }
        AVSTRCB => {
            return (OP_VSTRC, 0, 0)
        }
        AVSTRCH => {
            return (OP_VSTRC, 1, 0)
        }
        AVSTRCF => {
            return (OP_VSTRC, 2, 0)
        }
        AVSTRCBS => {
            return (OP_VSTRC, 0, 1)
        }
        AVSTRCHS => {
            return (OP_VSTRC, 1, 1)
        }
        AVSTRCFS => {
            return (OP_VSTRC, 2, 1)
        }
        AVSTRCZB => {
            return (OP_VSTRC, 0, 2)
        }
        AVSTRCZH => {
            return (OP_VSTRC, 1, 2)
        }
        AVSTRCZF => {
            return (OP_VSTRC, 2, 2)
        }
        AVSTRCZBS => {
            return (OP_VSTRC, 0, 3)
        }
        AVSTRCZHS => {
            return (OP_VSTRC, 1, 3)
        }
        AVSTRCZFS => {
            return (OP_VSTRC, 2, 3)
        }
        AVS => {
            return (OP_VS, 0, 0)
        }
        AVSB => {
            return (OP_VS, 0, 0)
        }
        AVSH => {
            return (OP_VS, 1, 0)
        }
        AVSF => {
            return (OP_VS, 2, 0)
        }
        AVSG => {
            return (OP_VS, 3, 0)
        }
        AVSQ => {
            return (OP_VS, 4, 0)
        }
        AVSCBI => {
            return (OP_VSCBI, 0, 0)
        }
        AVSCBIB => {
            return (OP_VSCBI, 0, 0)
        }
        AVSCBIH => {
            return (OP_VSCBI, 1, 0)
        }
        AVSCBIF => {
            return (OP_VSCBI, 2, 0)
        }
        AVSCBIG => {
            return (OP_VSCBI, 3, 0)
        }
        AVSCBIQ => {
            return (OP_VSCBI, 4, 0)
        }
        AVSBCBI => {
            return (OP_VSBCBI, 0, 0)
        }
        AVSBCBIQ => {
            return (OP_VSBCBI, 4, 0)
        }
        AVSBI => {
            return (OP_VSBI, 0, 0)
        }
        AVSBIQ => {
            return (OP_VSBI, 4, 0)
        }
        AVSUMG => {
            return (OP_VSUMG, 0, 0)
        }
        AVSUMGH => {
            return (OP_VSUMG, 1, 0)
        }
        AVSUMGF => {
            return (OP_VSUMG, 2, 0)
        }
        AVSUMQ => {
            return (OP_VSUMQ, 0, 0)
        }
        AVSUMQF => {
            return (OP_VSUMQ, 2, 0)
        }
        AVSUMQG => {
            return (OP_VSUMQ, 3, 0)
        }
        AVSUM => {
            return (OP_VSUM, 0, 0)
        }
        AVSUMB => {
            return (OP_VSUM, 0, 0)
        }
        AVSUMH => {
            return (OP_VSUM, 1, 0)
        }
        AVTM => {
            return (OP_VTM, 0, 0)
        }
        AVUPH => {
            return (OP_VUPH, 0, 0)
        }
        AVUPHB => {
            return (OP_VUPH, 0, 0)
        }
        AVUPHH => {
            return (OP_VUPH, 1, 0)
        }
        AVUPHF => {
            return (OP_VUPH, 2, 0)
        }
        AVUPLH => {
            return (OP_VUPLH, 0, 0)
        }
        AVUPLHB => {
            return (OP_VUPLH, 0, 0)
        }
        AVUPLHH => {
            return (OP_VUPLH, 1, 0)
        }
        AVUPLHF => {
            return (OP_VUPLH, 2, 0)
        }
        AVUPLL => {
            return (OP_VUPLL, 0, 0)
        }
        AVUPLLB => {
            return (OP_VUPLL, 0, 0)
        }
        AVUPLLH => {
            return (OP_VUPLL, 1, 0)
        }
        AVUPLLF => {
            return (OP_VUPLL, 2, 0)
        }
        AVUPL => {
            return (OP_VUPL, 0, 0)
        }
        AVUPLB => {
            return (OP_VUPL, 0, 0)
        }
        AVUPLHW => {
            return (OP_VUPL, 1, 0)
        }
        AVUPLF => {
            return (OP_VUPL, 2, 0)
        }
        AVFMAXDB => {
            return (OP_VFMAX, 3, 0)
        }
        AWFMAXDB => {
            return (OP_VFMAX, 3, 0)
        }
        AVFMAXSB => {
            return (OP_VFMAX, 2, 0)
        }
        AWFMAXSB => {
            return (OP_VFMAX, 2, 0)
        }
        AVFMINDB => {
            return (OP_VFMIN, 3, 0)
        }
        AWFMINDB => {
            return (OP_VFMIN, 3, 0)
        }
        AVFMINSB => {
            return (OP_VFMIN, 2, 0)
        }
        AWFMINSB => {
            return (OP_VFMIN, 2, 0)
        }
        _ => {
            return (0, 0, 0)
        }
    }
}

// single_element_mask returns the single element mask bits required for the
// given instruction.
function single_element_mask(as: obj::As) -> uint32 {
    when as is {
        AWFADB | AWFK | AWFKDB | AWFCEDB | AWFCEDBS | AWFCHDB | AWFCHDBS | AWFCHEDB | AWFCHEDBS | AWFC | AWFCDB | AWCDGB | AWCDLGB | AWCGDB | AWCLGDB | AWFDDB | AWLDEB | AWLEDB | AWFMDB | AWFMADB | AWFMSDB | AWFPSODB | AWFLCDB | AWFLNDB | AWFLPDB | AWFSQDB | AWFSDB | AWFTCIDB | AWFIDB | AWFMAXDB | AWFMAXSB | AWFMINDB | AWFMINSB => {
            return 8
        }
    }
    return 0
}
