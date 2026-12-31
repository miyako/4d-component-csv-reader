// RFC 4180 reader in plain 4D. Host: cs.CSVReader.Reader.new().readFile($file)
// Note: 4D's = treats "@" as a wildcard and ignores case, so cell contents are
// only compared through _same().

Function readFile($file : 4D.File; $options : Object)->$result : Object
	var $settings; $decoded : Object
	var $content : 4D.Blob
	var $previous : Text
	var CSV_LastErrors : Collection
	If ($file=Null)
		return This._error("invalid_arguments"; "A File is required")
	End if
	$settings:=This._settings($options)
	If (Not($settings.ok))
		return $settings
	End if
	If (Not($file.exists))
		return This._error("io"; "File not found: "+$file.path)
	End if
	If ($file.size>$settings.maxBytes)
		return This._error("resource_limit"; "input exceeds maxBytes")
	End if
	$previous:=Method called on error(ek local)
	CSV_LastErrors:=Null
	ON ERR CALL("_CaptureError"; ek local)
	$content:=$file.getContent()
	ON ERR CALL($previous; ek local)
	If (CSV_LastErrors#Null)
		CSV_LastErrors:=Null
		return This._error("io"; "Cannot read: "+$file.path)
	End if
	$decoded:=This._decodeBytes($content; $settings.encoding)
	If (Not($decoded.ok))
		return $decoded
	End if
	$result:=This._parse($decoded.text; $decoded.encoding; $settings)

Function readText($text : Text; $options : Object)->$result : Object
	var $settings : Object
	$settings:=This._settings($options)
	If (Not($settings.ok))
		return $settings
	End if
	If (Length($text)>0)
		If (Character code(Substring($text; 1; 1))=65279)  // byte order mark
			$text:=Substring($text; 2)
		End if
	End if
	$result:=This._parse($text; "utf-8"; $settings)

Function toObjects($value : Object)->$objects : Collection
	// One object per row, one property per column. Null cells stay Null.
	var $row : Collection
	var $object : Object
	var $i : Integer
	$objects:=New collection
	For each ($row; $value.rows)
		$object:=New object
		For ($i; 0; $value.keys.length-1)
			$object[$value.keys[$i]]:=$row[$i]
		End for
		$objects.push($object)
	End for each

Function _error($code : Text; $message : Text)->$result : Object
	$result:=New object("ok"; False; "error"; New object("code"; $code; "message"; $message; "line"; 0))

Function _same($a : Text; $b : Text)->$same : Boolean
	// Exact comparison: case sensitive, "@" is an ordinary character.
	Case of
		: (Length($a)#Length($b))
			$same:=False
		: (Length($a)=0)
			$same:=True
		Else
			$same:=Position($a; $b; 1; *)=1
	End case

Function _trim($text : Text)->$trimmed : Text
	var $from; $to : Integer
	$from:=1
	$to:=Length($text)
	While (($from<=$to) && This._isSpace($text; $from))
		$from+=1
	End while
	While (($to>=$from) && This._isSpace($text; $to))
		$to-=1
	End while
	$trimmed:=Substring($text; $from; $to-$from+1)

Function _isSpace($text : Text; $pos : Integer)->$is : Boolean
	var $code : Integer
	$code:=Character code(Substring($text; $pos; 1))
	$is:=($code=32) || (($code>=9) && ($code<=13)) || ($code=160)

Function _settings($options : Object)->$settings : Object
	var $key; $name : Text
	var $value; $item : Variant
	$settings:=New object("ok"; True; "delimiter"; ""; "encoding"; "utf-8"; "require"; New collection; "skipLines"; 0; "hasNull"; False; "null"; ""; "noHeader"; False; "keepRagged"; False; "lenient"; False; "maxBytes"; 67108864)
	If ($options=Null)
		return 
	End if
	For each ($key; OB Keys($options))
		$value:=$options[$key]
		Case of
			: (($key="delimiter") | ($key="encoding") | ($key="null"))
				If (Value type($value)#Is text)
					return This._error("invalid_arguments"; $key+" must be Text")
				End if
				Case of
					: ($key="null")
						$settings.hasNull:=True
						$settings.null:=$value
					: ($key="encoding")
						If (Not(This._same($value; "utf-8") || This._same($value; "windows-1252")))
							return This._error("invalid_arguments"; "unsupported encoding")
						End if
						$settings.encoding:=$value
					Else
						Case of
							: (This._same($value; "auto"))
								$settings.delimiter:=""
							: (This._same($value; "comma"))
								$settings.delimiter:=","
							: (This._same($value; "semicolon"))
								$settings.delimiter:=";"
							: (This._same($value; "tab"))
								$settings.delimiter:="\t"
							: (This._same($value; "pipe"))
								$settings.delimiter:="|"
							Else
								If (Length($value)#1)
									return This._error("invalid_arguments"; "delimiter must be one ASCII character")
								End if
								If ((Character code($value)=34) | (Character code($value)=13) | (Character code($value)=10) | (Character code($value)=0) | (Character code($value)>127))
									return This._error("invalid_arguments"; "delimiter must be ASCII, not quote, CR or LF")
								End if
								$settings.delimiter:=$value
						End case
				End case
			: (($key="skipLines") | ($key="maxBytes"))
				If ((Value type($value)#Is real) & (Value type($value)#Is longint))
					return This._error("invalid_arguments"; $key+" must be a Number")
				End if
				If ($value<0)
					return This._error("invalid_arguments"; $key+" must not be negative")
				End if
				$settings[$key]:=$value
			: (($key="noHeader") | ($key="keepRagged") | ($key="lenient"))
				If (Value type($value)#Is boolean)
					return This._error("invalid_arguments"; $key+" must be Boolean")
				End if
				$settings[$key]:=$value
			: ($key="require")
				If (Value type($value)#Is collection)
					return This._error("invalid_arguments"; "require must be a Collection of Text")
				End if
				For each ($item; $value)
					If (Value type($item)#Is text)
						return This._error("invalid_arguments"; "require must be a Collection of Text")
					End if
				End for each
				$settings.require:=$value
			Else
				return This._error("invalid_arguments"; "Unknown option: "+$key)
		End case
	End for each
	If ($settings.noHeader && ($settings.require.length>0))
		return This._error("invalid_arguments"; "noHeader and require exclude each other")
	End if

Function _decodeBytes($content : 4D.Blob; $encoding : Text)->$result : Object
	// A byte order mark overrides the requested encoding.
	var $size; $first; $second : Integer
	var $bytes; $again : Blob
	var $text : Text
	$size:=$content.size
	If ($size>=2)
		$first:=$content[0]
		$second:=$content[1]
		If ((($first=255) & ($second=254)) | (($first=254) & ($second=255)))
			If (Mod($size; 2)#0)
				return This._error("invalid_encoding"; "truncated UTF-16 input")
			End if
			$bytes:=$content.slice(2)
			$text:=Convert to text($bytes; Choose($first=255; "UTF-16LE"; "UTF-16BE"))
			return New object("ok"; True; "text"; $text; "encoding"; "utf-16")
		End if
	End if
	$bytes:=$content
	If ($size>=3)
		If (($content[0]=239) & ($content[1]=187) & ($content[2]=191))
			$bytes:=$content.slice(3)
			$encoding:="utf-8"
		End if
	End if
	If (BLOB size($bytes)=0)
		return New object("ok"; True; "text"; ""; "encoding"; $encoding)
	End if
	$text:=Convert to text($bytes; $encoding)
	If ($encoding="utf-8")
		// Valid UTF-8 encodes back to the same bytes; anything else was altered.
		CONVERT FROM TEXT($text; "UTF-8"; $again)
		If (Generate digest($again; SHA256 digest)#Generate digest($bytes; SHA256 digest))
			return This._error("invalid_encoding"; "input is not UTF-8; try the windows-1252 encoding")
		End if
	End if
	$result:=New object("ok"; True; "text"; $text; "encoding"; $encoding)

Function _scanner($text : Text; $delimiter : Text; $skipLines : Integer)->$scanner : cs._Scanner
	var $i : Integer
	$scanner:=cs._Scanner.new($text; $delimiter)
	For ($i; 1; $skipLines)
		If ($scanner.done())
			break
		End if
		$scanner.skipLine()
	End for

Function _hasAll($fields : Collection; $required : Collection)->$all : Boolean
	var $name; $field : Text
	var $found : Boolean
	For each ($name; $required)
		$found:=False
		For each ($field; $fields)
			If (This._same(This._trim($field); $name))
				$found:=True
				break
			End if
		End for each
		If (Not($found))
			return False
		End if
	End for each
	$all:=True

// The first record holding every required name, or the first non-blank record.
// With require, the lines above the table are free form: a malformed one is
// taken as one line of text, so a stray quote there cannot swallow the header.
Function _findHeader($scanner : cs._Scanner; $settings : Object)->$found : Object
	var $preamble : Collection
	var $record : Object
	var $count; $pos; $line : Integer
	var $free : Boolean
	$preamble:=New collection
	$free:=$settings.require.length>0
	$count:=0
	While (Not($scanner.done()) && ($count<200))
		$count+=1
		$pos:=$scanner.pos
		$line:=$scanner.line
		$record:=$scanner.record($settings.lenient && Not($free))
		Case of
			: ($record.error#Null)
				If (Not($free))
					return New object("ok"; False; "error"; $record.error)
				End if
				$scanner.rewind($pos; $line)
				$preamble.push(New collection($scanner.skipLine()))
			: ($record.blank)
				// nothing
			: (This._hasAll($record.fields; $settings.require))
				return New object("ok"; True; "preamble"; $preamble; "headers"; $record.fields; "line"; $line)
			Else
				$preamble.push($record.fields)
		End case
	End while
	If (Not($free))
		return New object("ok"; True; "preamble"; $preamble; "headers"; New collection; "line"; 0)
	End if
	$found:=This._error("header_not_found"; "no record contains: "+$settings.require.join(", "))

// The delimiter that finds the required header, or else the one giving the most
// records as wide as the first one. Ties go to the comma.
Function _detect($text : Text; $settings : Object)->$delimiter : Text
	var $candidate : Text
	var $scanner : cs._Scanner
	var $record : Object
	var $best; $score; $width; $count : Integer
	$delimiter:=","
	$best:=0
	For each ($candidate; New collection(","; ";"; "\t"; "|"))
		$scanner:=This._scanner($text; $candidate; $settings.skipLines)
		If ($settings.require.length>0)
			If (This._findHeader($scanner; $settings).ok)
				return $candidate
			End if
		Else
			$width:=0
			$score:=0
			$count:=0
			While (Not($scanner.done()) && ($count<50))
				$record:=$scanner.record(True)
				If ($record.error#Null)
					break
				End if
				If (Not($record.blank))
					$count+=1
					If ($width=0)
						$width:=$record.fields.length
					End if
					If (($width>1) && ($record.fields.length=$width))
						$score+=1
					End if
				End if
			End while
			If ($score>$best)
				$best:=$score
				$delimiter:=$candidate
			End if
		End if
	End for each

Function _uniqueKeys($headers : Collection)->$keys : Collection
	// Object property names: unique (they are case sensitive) and never empty.
	var $used : Object
	var $header; $base; $key : Text
	var $i; $n : Integer
	$keys:=New collection
	$used:=New object
	$i:=0
	For each ($header; $headers)
		$i+=1
		$base:=Substring(This._trim($header); 1; 240)
		If (Length($base)=0)
			$base:="column_"+String($i)
		End if
		$key:=$base
		$n:=2
		While ($used[$key]#Null)
			$key:=$base+"_"+String($n)
			$n+=1
		End while
		$used[$key]:=True
		$keys.push($key)
	End for each

Function _parse($text : Text; $encoding : Text; $settings : Object)->$result : Object
	var $delimiter; $cell : Text
	var $scanner : cs._Scanner
	var $value; $header; $record : Object
	var $fields; $row; $names : Collection
	var $width; $line; $i; $columns : Integer
	$delimiter:=$settings.delimiter
	If (Length($delimiter)=0)
		$delimiter:=This._detect($text; $settings)
	End if
	$scanner:=This._scanner($text; $delimiter; $settings.skipLines)
	$value:=New object("delimiter"; $delimiter; "encoding"; $encoding; "headerLine"; 0; "preamble"; New collection; "headers"; New collection; "keys"; New collection; "rows"; New collection; "lines"; New collection; "raggedLines"; New collection)
	$width:=0
	If (Not($settings.noHeader))
		$header:=This._findHeader($scanner; $settings)
		If (Not($header.ok))
			return $header
		End if
		$value.preamble:=$header.preamble
		$value.headers:=$header.headers
		$value.headerLine:=$header.line
		$width:=$header.headers.length
	End if
	While (Not($scanner.done()))
		$line:=$scanner.line
		$record:=$scanner.record($settings.lenient)
		If ($record.error#Null)
			return New object("ok"; False; "error"; $record.error)
		End if
		// In a one column table an empty line is a legitimate empty value.
		If (Not($record.blank) || ($width=1))
			$fields:=$record.fields
			If ($width=0)
				$width:=$fields.length
			End if
			If ($fields.length#$width)
				If (Not($settings.keepRagged))
					return New object("ok"; False; "error"; New object("code"; "field_count"; "message"; "expected "+String($width)+" fields, found "+String($fields.length); "line"; $line))
				End if
				$value.raggedLines.push($line)
			End if
			$row:=New collection
			$columns:=Choose($fields.length>$width; $fields.length; $width)
			For ($i; 0; $columns-1)
				$cell:=""
				If ($i<$fields.length)
					$cell:=$fields[$i]
				End if
				If ($settings.hasNull && This._same($cell; $settings.null))
					$row.push(Null)
				Else
					$row.push($cell)
				End if
			End for
			$value.rows.push($row)
			$value.lines.push($line)
		End if
	End while
	$names:=$value.headers
	If ($settings.noHeader)
		$names:=New collection
		For ($i; 1; $width)
			$names.push("")
		End for
	End if
	$value.keys:=This._uniqueKeys($names)
	$result:=New object("ok"; True; "value"; $value)
