// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package cfg holds configuration shared by the Go command and internal/testenv.
// Definitions that don't need to be exposed outside of cmd/go should be in
// cmd/go/internal/cfg instead of this package.

// X 0.0.3 — src/internal/cfg/cfg.x
module cfg

// KNOWN_ENV is a list of environment variables that affect the operation
// of the Go command.
export const KNOWN_ENV = "\n\tAR\n\tCC\n\tCX_CFLAGS\n\tCX_CFLAGS_ALLOW\n\tCX_CFLAGS_DISALLOW\n\tCX_CPPFLAGS\n\tCX_CPPFLAGS_ALLOW\n\tCX_CPPFLAGS_DISALLOW\n\tCX_CXXFLAGS\n\tCX_CXXFLAGS_ALLOW\n\tCX_CXXFLAGS_DISALLOW\n\tCX_ENABLED\n\tCX_FFLAGS\n\tCX_FFLAGS_ALLOW\n\tCX_FFLAGS_DISALLOW\n\tCX_LDFLAGS\n\tCX_LDFLAGS_ALLOW\n\tCX_LDFLAGS_DISALLOW\n\tCXX\n\tFC\n\tGCCGO\n\tGO111MODULE\n\tGO386\n\tGOAMD64\n\tGOARCH\n\tGOARM\n\tGOARM64\n\tGOAUTH\n\tGOBIN\n\tGOCACHE\n\tGOCACHEPROG\n\tGOENV\n\tGOEXE\n\tGOEXPERIMENT\n\tGOFIPS140\n\tGOFLAGS\n\tGOGCCFLAGS\n\tGOHOSTARCH\n\tGOHOSTOS\n\tGOINSECURE\n\tGOMIPS\n\tGOMIPS64\n\tGOMODCACHE\n\tGONOPROXY\n\tGONOSUMDB\n\tGOOS\n\tGOPATH\n\tGOPPC64\n\tGOPRIVATE\n\tGOPROXY\n\tGORISCV64\n\tGOROOT\n\tGOSUMDB\n\tGOTMPDIR\n\tGOTOOLCHAIN\n\tGOTOOLDIR\n\tGOVCS\n\tGOWASM\n\tGOWORK\n\tGO_EXTLINK_ENABLED\n\tPKG_CONFIG\n"
