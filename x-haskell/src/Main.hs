-- | Command line driver for the Haskell X compiler.
--
-- Usage:
--   xhaskell compile <file.x> [-o <output>] [--emit-c <file.c>] [--cc <compiler>]
--   xhaskell check <file.x>
--   xhaskell emit-c <file.x> [--emit-c <file.c>]
--
-- `compile` generates C (with the runtime prelude from runtime/xrt.c) and
-- invokes a C compiler (-O3) to produce a native executable.  The C
-- compiler defaults to $CC or `cc`; pass --cc zig-cc / gcc / clang as needed.
module Main (main) where

import System.Environment (getArgs, lookupEnv, getExecutablePath)
import System.Exit (exitFailure, ExitCode(..))
import System.FilePath ((</>), takeDirectory)
import System.Directory (doesFileExist, createDirectoryIfMissing)
import System.Process (rawSystem)
import Control.Monad (when)
import Lexer (tokenize)
import Parser (parseProgram)
import CodegenC (generateC)
import Ast (Program(..))

main :: IO ()
main = do
  args <- getArgs
  case args of
    ("compile" : rest) -> doCmd rest True
    ("check" : rest) -> doCheck rest
    ("emit-c" : rest) -> doCmd rest False
    ("--help" : _) -> usage
    _ -> usage >> exitFailure
  where
    usage = putStrLn $ unlines
      [ "xhaskell - a parallel X compiler implemented in Haskell"
      , ""
      , "Usage:"
      , "  xhaskell compile <file.x> [-o <output>] [--emit-c <file.c>] [--cc <compiler>]"
      , "  xhaskell check   <file.x>"
      , "  xhaskell emit-c  <file.x> [--emit-c <file.c>]"
      ]

doCheck :: [String] -> IO ()
doCheck args =
  case filter (\a -> not (take 2 a == "--")) args of
    (file : _) -> do
      src <- readFile file
      case compileSource file src of
        Left err -> putStrLn ("error: " ++ err) >> exitFailure
        Right _ -> putStrLn "ok"
    [] -> putStrLn "check: missing input file" >> exitFailure

doCmd :: [String] -> Bool -> IO ()
doCmd args linkIt = do
  let (file, out, emitC, ccFlag) = parseOpts args
  case file of
    Nothing -> putStrLn "missing input file" >> exitFailure
    Just f -> do
      src <- readFile f
      runtime <- findRuntime
      prog <- case compileSource f src of
                Left err -> do putStrLn ("error: " ++ err); exitFailure
                Right p -> return p
      let cSrc = generateC runtime prog
          cFile = case emitC of
                    Just p -> p
                    Nothing -> outFileBase (maybe f id out) ++ ".c"
      createDirectoryIfMissing True (takeDirectory cFile)
      writeFile cFile cSrc
      putStrLn ("wrote " ++ cFile)
      when linkIt $ do
        let exe = maybe (outFileBase f) id out
        ccEnv <- lookupEnv "CC"
        let cc = maybe (maybe "cc" id ccFlag) id ccEnv
        createDirectoryIfMissing True (takeDirectory exe)
        -- strip a trailing .exe from the C file name collision handling
        code <- rawSystem cc ["-O3", "-std=c11", "-o", exe, cFile, "-lm"]
        case code of
          ExitSuccess -> return ()
          ExitFailure n -> do
            putStrLn ("error: C compiler (" ++ cc ++ ") failed with exit code " ++ show n)
            exitFailure
        putStrLn ("wrote " ++ exe)
  where
    outFileBase p
      | reverse (take 2 (reverse p)) == ".x" = reverse (drop 2 (reverse p))
      | otherwise = p
    parseOpts args = go args Nothing Nothing Nothing Nothing
      where
        go [] file out ec cc = (file, out, ec, cc)
        go ("-o" : v : r) file _ ec cc = go r file (Just v) ec cc
        go ("--emit-c" : v : r) file out _ cc = go r file out (Just v) cc
        go ("--cc" : v : r) file out ec _ = go r file out ec (Just v)
        go (v : r) Nothing out ec cc = go r (Just v) out ec cc
        go (_ : r) file out ec cc = go r file out ec cc

compileSource :: String -> String -> Either String Program
compileSource file src =
  case tokenize src of
    Left e -> Left (file ++ ": " ++ e)
    Right toks ->
      case parseProgram toks of
        Left e -> Left (file ++ ": parse error: " ++ e)
        Right prog -> Right prog

-- | Locate runtime/xrt.c: $XHASKELL_RUNTIME, ./runtime, exe-dir relative
-- layouts, and ./x-haskell/runtime when run from the repository root.
findRuntime :: IO String
findRuntime = do
  env <- lookupEnv "XHASKELL_RUNTIME"
  exe <- getExecutablePath
  let exeDir = takeDirectory exe
      candidates =
        [ p | Just p <- [env] ]
        ++ [ "runtime" </> "xrt.c"
           , exeDir </> "runtime" </> "xrt.c"
           , exeDir </> ".." </> "runtime" </> "xrt.c"
           , exeDir </> ".." </> ".." </> "x-haskell" </> "runtime" </> "xrt.c"
           , "x-haskell" </> "runtime" </> "xrt.c"
           , "src" </> ".." </> "runtime" </> "xrt.c"
           ]
  found <- firstExisting candidates
  case found of
    Just p -> readFile p
    Nothing -> do
      putStrLn "error: cannot find runtime/xrt.c (set XHASKELL_RUNTIME or run from x-haskell/)"
      exitFailure
  where
    firstExisting [] = return Nothing
    firstExisting (p : ps) = do
      ok <- doesFileExist p
      if ok then return (Just p) else firstExisting ps
