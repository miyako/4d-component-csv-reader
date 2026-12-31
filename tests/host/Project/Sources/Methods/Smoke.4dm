// Replays Resources/vectors.json (expected values come from the Go parser),
// then an eBay sample and a timing run. Result goes to the system output.
var $reader : cs.CSVReader.Reader
var $vector; $result; $value; $sale : Object
var $failed : Collection
var $name; $code : Text
var $file : 4D.File
var $blob : Blob
var $ok : Boolean
var $i; $dates; $start; $count : Integer
var $lines; $objects : Collection
$reader:=cs.CSVReader.Reader.new()
$failed:=New collection
$count:=0
// Keep "2026-01-05" in vectors.json as Text while loading it.
$dates:=Get database parameter(Dates inside objects)
SET DATABASE PARAMETER(Dates inside objects; String type without time zone)
$lines:=JSON Parse(File("/RESOURCES/vectors.json").getText())
SET DATABASE PARAMETER(Dates inside objects; $dates)

For each ($vector; $lines)
	$count+=1
	If ($vector.base64#Null)
		BASE64 DECODE($vector.base64; $blob)
		$file:=Folder(Temporary folder; fk platform path).file("csv-"+Generate UUID+".csv")
		$file.setContent($blob)
		$result:=$reader.readFile($file; $vector.options)
		$file.delete()
	Else
		$result:=$reader.readText($vector.text; $vector.options)
	End if
	If ($vector.expect.error#Null)
		$ok:=Not($result.ok)
		If ($ok)
			$ok:=($result.error.code=$vector.expect.error.code) && (Num($result.error.line)=$vector.expect.error.line)
		End if
	Else
		$ok:=$result.ok
		If ($ok)
			For each ($name; OB Keys($vector.expect))
				// Digests compare exactly; = would ignore case and expand "@".
				$ok:=$ok && (Generate digest(JSON Stringify(New collection($result.value[$name])); SHA256 digest)=Generate digest(JSON Stringify(New collection($vector.expect[$name])); SHA256 digest))
			End for each
		End if
	End if
	If (Not($ok))
		$failed.push($vector.name+" -> "+JSON Stringify($result))
	End if
End for each

// Behaviour not covered by the Go vectors.

// toObjects uses the unique keys.
$result:=$reader.readText("a,a,\n1,2,3\n")
$ok:=$result.ok
If ($ok)
	$objects:=$reader.toObjects($result.value)
	$ok:=($objects.length=1) && ($objects[0].a="1") && ($objects[0].a_2="2") && ($objects[0].column_3="3")
End if
If (Not($ok))
	$failed.push("toObjects -> "+JSON Stringify($result))
End if
$count+=1

// A delimiter is case sensitive: lowercase a is not the delimiter A.
$result:=$reader.readText("xay\n1a2\n"; New object("delimiter"; "A"))
$ok:=$result.ok && ($result.value.headers.length=1) && ($result.value.headers[0]="xay") && ($result.value.rows.length=1) && ($result.value.rows[0][0]="1a2")
If (Not($ok))
	$failed.push("letter delimiter -> "+JSON Stringify($result))
End if
$count+=1

// readText with no options, and a BOM in a Text.
$result:=$reader.readText(Char(65279)+"a,b\n1,2\n")
$ok:=$result.ok && ($result.value.headers.length=2) && ($result.value.headers[0]="a")
If (Not($ok))
	$failed.push("readText BOM -> "+JSON Stringify($result))
End if
$count+=1

// Missing file and the size limit.
$file:=Folder(Temporary folder; fk platform path).file("missing-"+Generate UUID+".csv")
$result:=$reader.readFile($file)
$ok:=Not($result.ok) && ($result.error.code="io")
If ($ok)
	$file.setText("a,b\n1,2\n"; "UTF-8"; Document unchanged)
	$result:=$reader.readFile($file; New object("maxBytes"; 3))
	$file.delete()
	$ok:=Not($result.ok) && ($result.error.code="resource_limit")
End if
If (Not($ok))
	$failed.push("file errors -> "+JSON Stringify($result))
End if
$count+=1

// Option validation.
$result:=$reader.readText("a,b\n1,2\n"; New object("delimiter"; "ab"))
$ok:=Not($result.ok) && ($result.error.code="invalid_arguments")
If ($ok)
	$result:=$reader.readText("a,b\n1,2\n"; New object("bogus"; True))
	$ok:=Not($result.ok) && ($result.error.code="invalid_arguments")
End if
If (Not($ok))
	$failed.push("invalid options -> "+JSON Stringify($result))
End if
$count+=1

// A blank line means an empty value in a one column table.
$result:=$reader.readText("a\n1\n\n2\n"; New object("delimiter"; "comma"))
$ok:=$result.ok && ($result.value.rows.length=3) && ($result.value.rows[1][0]="")
If (Not($ok))
	$failed.push("one column blank -> "+JSON Stringify($result))
End if
$count+=1

// eBay preset
$file:=Folder(Temporary folder; fk platform path).file("ebay-"+Generate UUID+".csv")
$file.setText("--,--\nNotes, with a 5\" stray quote\n\nTransaction creation date,Type,Order number,Quantity,Net amount,Payout date,Item title\n\"Jun 23, 2026\",Order,01-2,2,\"1,234.50\",3 Jul 2026,\"Lamp, 12\"\" brass\"\nJun-23,Payout,--,--,-5,--,--\n"; "UTF-8"; Document unchanged)
$result:=cs.CSVReader.EBayReport.new().read($file)
$file.delete()
$count+=1
$ok:=$result.ok
If ($ok)
	$ok:=$result.value.transactions.length=2
End if
If ($ok)
	$sale:=$result.value.transactions[0]
	$ok:=($sale["Transaction creation date"]=!2026-06-23!) && ($sale["Payout date"]=!2026-07-03!) && ($sale["Net amount"]=1234.5) && ($sale.Quantity=2) && ($sale["Order number"]="01-2") && ($sale["Item title"]="Lamp, 12\" brass") && ($result.value.transactions[1].Quantity=Null) && ($result.value.warnings.length=1)
End if
If (Not($ok))
	$failed.push("eBay preset -> "+JSON Stringify($result))
End if

// Timing: 20,000 rows, each with a two line cell
$lines:=New collection("id,text,amount")
For ($i; 1; 20000)
	$lines.push(String($i)+",\"line one\nline, \"\"two\"\"\",12.50")
End for
$start:=Milliseconds
$result:=$reader.readText($lines.join("\n"))
$start:=Milliseconds-$start
$count+=1
$ok:=$result.ok
If ($ok)
	$ok:=$result.value.rows.length=20000
End if
If (Not($ok))
	$failed.push("20000 rows")
End if

$code:=String($count-$failed.length)+"/"+String($count)+" passed; 20,000 rows in "+String($start)+" ms\n"+$failed.join("\n")
LOG EVENT(Into system standard outputs; $code+"\n")
If (Application info.headless)
	QUIT 4D
Else
	ALERT($code)
End if
