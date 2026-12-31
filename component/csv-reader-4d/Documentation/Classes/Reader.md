# Reader

`cs.CSVReader.Reader.new()` reads delimited text in plain 4D. There is
no executable and no `target` argument.

| Function | Result `value` |
| --- | --- |
| `readFile(file; {options})` | `headers`, `keys`, `rows`, `lines`, `preamble`, `headerLine`, `delimiter`, `encoding`, `raggedLines` |
| `readText(text; {options})` | the same, without touching the disk |
| `toObjects(value)` | a Collection of objects, one per row |

Every read returns `{ok, value}` or `{ok:false, error:{code, message, line}}`.

| Option | Meaning | Default |
| --- | --- | --- |
| `delimiter` | `auto`, `comma`, `semicolon`, `tab`, `pipe` or one ASCII character | `auto` |
| `encoding` | `utf-8` or `windows-1252`; a BOM (UTF-8, UTF-16) wins | `utf-8` |
| `require` | Collection of column names that identify the header row | first non-blank line |
| `skipLines` | physical lines to discard first | 0 |
| `null` | a cell equal to this text becomes Null | none |
| `noHeader` | every record is data | False |
| `keepRagged` | accept uneven rows: pad short ones, keep long ones, list them in `raggedLines` | False |
| `lenient` | treat misplaced quotes as ordinary characters | False |
| `maxBytes` | input size limit | 67108864 |

## Examples

Read a file and turn its rows into objects:

```4d
var $reader : cs.CSVReader.Reader
var $result : Object
var $customers : Collection
$reader:=cs.CSVReader.Reader.new()
$result:=$reader.readFile(File("/DATA/customers.csv"))
If ($result.ok)
	$customers:=$reader.toObjects($result.value)
	// $customers[0].name is the cell under the "name" header.
Else
	ALERT($result.error.code+": "+$result.error.message)
End if
```

Read Text with explicit options (no file involved):

```4d
var $result : Object
$result:=$reader.readText("id;name\n1;Ada\n"; New object("delimiter"; "semicolon"; "null"; "--"))
// $result.value.headers = ["id"; "name"]
// $result.value.rows    = [["1"; "Ada"]]
```

Find a table below free-form notes and keep the notes:

```4d
$result:=$reader.readFile(File("/DATA/report.csv"); New object("require"; New collection("Order number"; "Item title")))
// $result.value.preamble holds the notes, $result.value.headerLine the header line.
```

Accept uneven rows instead of failing:

```4d
$result:=$reader.readFile(File("/DATA/export.csv"); New object("keepRagged"; True))
// Short rows are padded with ""; long rows keep their extra cells.
// Lines that differ from the header width are listed in $result.value.raggedLines.
// toObjects() uses only the keys, so extra cells are visible in rows, not in objects.
```

## Parsing rules

RFC 4180, with these choices:

* Line breaks inside quoted fields are kept byte for byte.
* CRLF, LF and lone CR all end a record. Spaces belong to the field.
* Blank lines are skipped, except in a one column table.
* Errors: `unterminated_quote`, `bare_quote`, `text_after_quote`,
  `field_count`, `header_not_found`, `invalid_encoding`, `resource_limit`, `io`, `invalid_arguments`.
* `lenient` never excuses an unterminated quote.
* With `require`, lines above the header are free form and end up in `preamble`.

Calls are synchronous, in the calling process, with no timeout.
`keys` are the headers made unique (`name`, `name_2`, `column_3`), which is
what `toObjects` uses as property names.
