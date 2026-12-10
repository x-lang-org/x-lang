-- | Hand-written lexer for X. Emits newline-significant tokens only
-- where the parser needs them (statements are otherwise terminated by
-- structure), so newlines are kept as TokNewline and mostly skipped.
module Lexer (Token(..), tokenize) where

import Data.Char (isAlpha, isAlphaNum, isDigit)

data Token
  = TokIdent String
  | TokInt Integer
  | TokFloat Double
  | TokString String
  | TokChar Char
  | TokSym String
  | TokNewline
  | TokEOF
  deriving (Eq, Show)

isIdentStart :: Char -> Bool
isIdentStart c = isAlpha c || c == '_'

isIdentChar :: Char -> Bool
isIdentChar c = isAlphaNum c || c == '_'

tokenize :: String -> Either String [Token]
tokenize src = go 1 src
  where
    go _ [] = Right [TokEOF]
    go _ ('\r' : '\n' : rest) = (TokNewline :) <$> go 1 rest
    go _ ('\n' : rest) = (TokNewline :) <$> go 1 rest
    go line (c : rest)
      | c == ' ' || c == '\t' = go line rest
      | c == '/' && startsWith "//" (c : rest) =
          go line (dropWhile (/= '\n') rest)
      | c == '/' && startsWith "/*" (c : rest) = case blockComment 1 rest of
          Nothing -> Left ("unterminated block comment at line " ++ show line)
          Just (txt, rest') -> go (line + countNewlines txt) rest'
      | isIdentStart c =
          let (w, r) = span isIdentChar (c : rest)
          in (TokIdent w :) <$> go line r
      | isDigit c = number (c : rest) line
      | c == '"' = stringLit line rest
      | c == '\'' = charLit line rest
      | c == '`' = let (s, r) = span (/= '`') rest
                   in (TokString s :) <$> go line (drop 1 r)
      | otherwise =
          let (sym, r) = multiSym (c : rest)
          in (TokSym sym :) <$> go line r

    startsWith pat str = take (length pat) str == pat
    countNewlines = length . filter (== '\n')

    blockComment :: Int -> String -> Maybe (String, String)
    blockComment _ [] = Nothing
    blockComment _ ('*' : '/' : rest) = Just ("*/", rest)
    blockComment _ ('/' : '*' : rest) = case blockComment 0 rest of
      Nothing -> Nothing
      Just (_, rest1) -> case blockComment 0 rest1 of
        Nothing -> Nothing
        Just (t2, rest2) -> Just ("nested" ++ t2, rest2)
    blockComment _ (c : rest) = (\(t, r) -> (c : t, r)) <$> blockComment 0 rest

    number :: String -> Int -> Either String [Token]
    number s line =
      let (intPart, r1) = span (\c -> isDigit c || c == '_') s
      in if startsWith "0x" s || startsWith "0X" s
           then let (h, r2) = span (\c -> isDigit c || c `elem` "abcdefABCDEF_") (drop 2 r1)
                    clean = concatMap (\c -> if c == '_' then "" else [c]) h
                in (TokInt (readHex clean) :) <$> go line r2
           else if startsWith "0o" intPart || startsWith "0O" intPart
           then let (o, r2) = span (\c -> c `elem` "01234567_") (drop 2 r1)
                    clean = concatMap (\c -> if c == '_' then "" else [c]) o
                in (TokInt (readOct clean) :) <$> go line r2
           else if startsWith "0b" intPart || startsWith "0B" intPart
           then let (b, r2) = span (\c -> c == '0' || c == '1' || c == '_') (drop 2 r1)
                    clean = concatMap (\c -> if c == '_' then "" else [c]) b
                in (TokInt (readBin clean) :) <$> go line r2
           else case r1 of
             ('.' : c2 : _) | isDigit c2 ->
               let (frac, r2) = span (\c -> isDigit c || c == '_') (drop 1 r1)
                   (expPart, r3) = exponent r2
                   txt = filter (/= '_') (intPart ++ "." ++ frac ++ expPart)
                   (txt2, r4) = suffixFloat txt r3
               in (TokFloat (read txt2) :) <$> go line r4
             ('e' : _) -> let (expPart, r2) = exponent r1
                              txt = filter (/= '_') (intPart ++ expPart)
                              (txt2, r3) = suffixFloat txt r2
                          in (TokFloat (read txt2) :) <$> go line r3
             ('E' : _) -> let (expPart, r2) = exponent r1
                              txt = filter (/= '_') (intPart ++ expPart)
                              (txt2, r3) = suffixFloat txt r2
                          in (TokFloat (read txt2) :) <$> go line r3
             _ ->
               let (txt2, r2) = suffixInt intPart r1
                   clean = filter (/= '_') txt2
               in (TokInt (read clean) :) <$> go line r2
      where
        exponent (c : rest) | c == 'e' || c == 'E' =
          case rest of
            (s : rest') | s == '+' || s == '-' ->
              let (d, r) = span (\ch -> isDigit ch || ch == '_') rest'
              in ([c, s] ++ d, r)
            _ -> let (d, r) = span (\ch -> isDigit ch || ch == '_') rest
                 in (c : d, r)
        exponent s = ("", s)
        -- strip type suffixes such as i64, u8, f64, signed ... (word kept minimal)
        suffixInt txt r = let (suf, r') = span (\c -> isAlpha c || isDigit c) r
                              in if suf `elem` knownSuffixes then (txt, r') else (txt, r)
        suffixFloat txt r = let (suf, r') = span (\c -> isAlpha c || isDigit c) r
                            in if suf `elem` knownSuffixes then (txt, r') else (txt, r)
        knownSuffixes = ["i8","i16","i32","i64","i128","u8","u16","u32","u64","u128",
                         "f16","f32","f64","f128","d32","d64","d128","L"]
        readHex = foldl (\acc c -> acc * 16 + val c) 0
          where val c | isDigit c = fromIntegral (fromEnum c - fromEnum '0')
                      | c >= 'a' && c <= 'f' = fromIntegral (fromEnum c - fromEnum 'a' + 10)
                      | c >= 'A' && c <= 'F' = fromIntegral (fromEnum c - fromEnum 'A' + 10)
                      | otherwise = 0
        readOct = foldl (\acc c -> acc * 8 + fromIntegral (fromEnum c - fromEnum '0')) 0
        readBin = foldl (\acc c -> acc * 2 + fromIntegral (fromEnum c - fromEnum '0')) 0

    stringLit :: Int -> String -> Either String [Token]
    stringLit line s = goStr "" s
      where
        goStr _ [] = Left ("unterminated string literal near line " ++ show line)
        goStr acc ('"' : r) = (TokString acc :) <$> go line r
        goStr acc ('\\' : c : r) = case escapeTok c r of
          Just (e, r') -> goStr (acc ++ e) r'
          Nothing -> Left "bad escape in string"
        goStr acc (c : r) = goStr (acc ++ [c]) r
        escapeTok 'n' r = Just ("\n", r)
        escapeTok 't' r = Just ("\t", r)
        escapeTok 'r' r = Just ("\r", r)
        escapeTok '0' r = Just ("\0", r)
        escapeTok '\\' r = Just ("\\", r)
        escapeTok '"' r = Just ("\"", r)
        escapeTok '\'' r = Just ("'", r)
        escapeTok 'u' ('{' : r) =
          let (h, r1) = span (/= '}') r
          in if null h || null r1 then Nothing
             else Just ([toEnum (readHexTok h)], drop 1 r1)
        escapeTok c r = Just ([c], r)
        readHexTok = foldl (\acc c -> acc * 16 + val c) 0
        val c | c >= '0' && c <= '9' = fromEnum c - fromEnum '0'
              | c >= 'a' && c <= 'f' = fromEnum c - fromEnum 'a' + 10
              | c >= 'A' && c <= 'F' = fromEnum c - fromEnum 'A' + 10
              | otherwise = 0

    charLit :: Int -> String -> Either String [Token]
    charLit _ [] = Left "unterminated char literal"
    charLit line s = case s of
      ('\\' : rest) -> case escapeSeq ('\\' : rest) of
        Just (e, '\'' : r) -> (TokChar (head e) :) <$> go line r
        _ -> Left "bad char literal"
      (c : '\'' : r) -> (TokChar c :) <$> go line r
      _ -> Left ("bad char literal near line " ++ show line)

    escapeSeq :: String -> Maybe (String, String)
    escapeSeq ('\\' : c : rest) = case c of
      'n' -> Just ("\n", rest)
      't' -> Just ("\t", rest)
      'r' -> Just ("\r", rest)
      '0' -> Just ("\0", rest)
      '\\' -> Just ("\\", rest)
      '"' -> Just ("\"", rest)
      '\'' -> Just ("'", rest)
      'u' -> case rest of
        ('{' : rest1) -> let (h, r) = span (/= '}') rest1
                         in if null h || null r then Nothing
                            else Just ([toEnum (readHex h)], drop 1 r)
        _ -> Nothing
      _ -> Just ([c], rest)
    escapeSeq _ = Nothing

    readHex :: String -> Int
    readHex = foldl (\acc c -> acc * 16 + hv c) 0
      where
        hv c | c >= '0' && c <= '9' = fromEnum c - fromEnum '0'
             | c >= 'a' && c <= 'f' = fromEnum c - fromEnum 'a' + 10
             | c >= 'A' && c <= 'F' = fromEnum c - fromEnum 'A' + 10
             | otherwise = 0

multiSym :: String -> (String, String)
multiSym s =
  case filter (\p -> take (length p) s == p) candidates of
    (p : _) -> (p, drop (length p) s)
    [] -> ([head s], tail s)
  where
    candidates = ["..=", "...", "->", "=>", "==", "!=", "<=", ">=", "&&", "||",
                  "+=", "-=", "*=", "/=", "%=", "|>", "?.", "??", "..", "<<", ">>"]
