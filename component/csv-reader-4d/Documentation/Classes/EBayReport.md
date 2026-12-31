# EBayReport

`cs.CSVReader.EBayReport.new().read(file; {options})` reads an eBay Seller Hub
transaction report. Options are those of [Reader](Reader.md) and override the
preset (`require`: `Transaction creation date`, `Type`, `Order number`;
`null`: `--`).

It adds `value.transactions`, objects keyed by column name, with date columns as
Date and amount columns as Number, and `value.warnings`
(`{line, column, text}`) for cells it could not convert.

## Examples

Read a report and inspect the typed rows:

```4d
var $result : Object
var $transaction; $warning : Object
$result:=cs.CSVReader.EBayReport.new().read(File("/DATA/eBay transactions.csv"))
If ($result.ok)
	For each ($transaction; $result.value.transactions)
		// $transaction["Transaction creation date"] is a Date (or Text if unreadable).
		// $transaction["Net amount"] is a Number (or Text if unreadable).
	End for each
	For each ($warning; $result.value.warnings)
		// $warning = {line; column; text}: the cell was left as Text.
	End for each
Else
	ALERT($result.error.code+": "+$result.error.message)
End if
```

Pass Reader options to override the preset, for example a Windows-1252 file:

```4d
$result:=cs.CSVReader.EBayReport.new().read($file; New object("encoding"; "windows-1252"))
```

Use another site language by naming its header columns:

```4d
$options:=New object("require"; New collection("Transaktionsdatum"; "Typ"; "Bestellnummer"))
$result:=cs.CSVReader.EBayReport.new().read($file; $options)
```

Limits: column names and dates in English; point decimal; identifiers stay Text.
One row is one financial event, not one order. Amounts may be in two
currencies (`Payout currency`, `Transaction currency`); do not add them blindly.
For another site language pass `require` with that site's column names; the
typed conversion will then mostly leave cells as Text.
