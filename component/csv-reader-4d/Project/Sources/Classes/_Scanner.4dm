// Walks a Text once. It jumps between special characters with Position
// instead of testing every character. Positions are 1-based.
property text : Text
property size; pos; line : Integer
property delimiter : Text
property _delimiter; _quote; _cr; _lf : Integer  // next known position of each

Class constructor($text : Text; $delimiter : Text)
	This.text:=$text
	This.size:=Length($text)
	This.delimiter:=$delimiter
	This.line:=1
	This.rewind(1; 1)

Function rewind($pos : Integer; $line : Integer)
	This.pos:=$pos
	This.line:=$line
	// Going back invalidates the cached positions.
	This._delimiter:=0
	This._quote:=0
	This._cr:=0
	This._lf:=0

Function done()->$done : Boolean
	$done:=This.pos>This.size

Function skipLine()->$skipped : Text
	var $end : Integer
	$end:=This._lineEnd()
	$skipped:=Substring(This.text; This.pos; $end-This.pos)
	This.pos:=$end
	This._newline()

// {fields; blank; error}. blank means a completely empty line.
Function record($lenient : Boolean)->$record : Object
	var $fields : Collection
	var $field : Object
	var $start : Integer
	var $blank : Boolean
	$fields:=New collection
	$start:=This.pos
	While (True)
		If (This._code(This.pos)=34)
			$field:=This._quoted($lenient)
		Else
			$field:=This._bare($lenient)
		End if
		If ($field.error#Null)
			return New object("error"; $field.error)
		End if
		$fields.push($field.value)
		If (This._code(This.pos)=Character code(This.delimiter))
			This.pos+=1
		Else
			$blank:=($fields.length=1) && (This.pos=$start)
			This._newline()
			return New object("fields"; $fields; "blank"; $blank; "error"; Null)
		End if
	End while

Function _code($pos : Integer)->$code : Integer
	// -1 past the end
	If ($pos>This.size)
		return -1
	End if
	$code:=Character code(Substring(This.text; $pos; 1))

Function _find($token : Text; $cached : Integer)->$found : Integer
	// Searching again only once the cached hit is behind us keeps the scan linear,
	// even when a character (CR, say) never occurs in the file.
	var $length : Integer
	If ($cached>=This.pos)
		return $cached
	End if
	$found:=Position($token; This.text; This.pos; $length; *)
	If ($found=0)
		$found:=This.size+1
	End if

Function _lineEnd()->$end : Integer
	This._cr:=This._find("\r"; This._cr)
	This._lf:=This._find("\n"; This._lf)
	$end:=Choose(This._cr<This._lf; This._cr; This._lf)

Function _newline()
	// CRLF, LF or a lone CR
	Case of
		: (This._code(This.pos)=13)
			If (This._code(This.pos+1)=10)
				This.pos+=1
			End if
			This.pos+=1
			This.line+=1
		: (This._code(This.pos)=10)
			This.pos+=1
			This.line+=1
	End case

Function _atSeparator()->$is : Boolean
	var $code : Integer
	$code:=This._code(This.pos)
	$is:=($code=-1) || ($code=13) || ($code=10) || ($code=Character code(This.delimiter))

Function _bare($lenient : Boolean)->$field : Object
	var $end; $lineEnd : Integer
	var $value : Text
	This._delimiter:=This._find(This.delimiter; This._delimiter)
	$lineEnd:=This._lineEnd()
	$end:=Choose(This._delimiter<$lineEnd; This._delimiter; $lineEnd)
	If (Not($lenient))
		This._quote:=This._find("\""; This._quote)
		If (This._quote<$end)
			return This._fail("bare_quote"; "quote inside an unquoted field"; This.line)
		End if
	End if
	$value:=Substring(This.text; This.pos; $end-This.pos)
	This.pos:=$end
	$field:=New object("value"; $value; "error"; Null)

Function _quoted($lenient : Boolean)->$field : Object
	var $opened : Integer
	var $value; $chunk : Text
	$opened:=This.line
	$value:=""
	This.pos+=1  // opening quote
	While (True)
		This._quote:=This._find("\""; This._quote)
		If (This._quote>This.size)
			return This._fail("unterminated_quote"; "quoted field is never closed"; $opened)
		End if
		$chunk:=Substring(This.text; This.pos; This._quote-This.pos)
		$value+=$chunk  // line breaks are kept as they are
		This.line+=This._breaks($chunk)
		This.pos:=This._quote+1
		Case of
			: (This._code(This.pos)=34)
				$value+="\""  // "" is one literal quote
				This.pos+=1
			: (This._atSeparator())
				return New object("value"; $value; "error"; Null)
			: (Not($lenient))
				return This._fail("text_after_quote"; "text follows a closing quote"; This.line)
			Else
				$value+="\""
		End case
	End while

Function _breaks($chunk : Text)->$count : Integer
	If (Length($chunk)=0)
		return 0
	End if
	$chunk:=Replace string($chunk; "\r\n"; "\n"; *)
	$chunk:=Replace string($chunk; "\r"; "\n"; *)
	$count:=Split string($chunk; "\n").length-1

Function _fail($code : Text; $message : Text; $line : Integer)->$field : Object
	$field:=New object("error"; New object("code"; $code; "message"; $message; "line"; $line))
