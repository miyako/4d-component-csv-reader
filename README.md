# 4d-component-csv-reader

RFC 4180 CSV reader and eBay transaction report preset in plain 4D: no
executable, plug-in or build step. Targets 4D 20 LTS or later.

```4d
$result:=cs.CSVReader.Reader.new().readFile(File("/DATA/customers.csv"))
$result:=cs.CSVReader.EBayReport.new().read(File("/DATA/ebay.csv"))
```

Options and rules: [Reader](component/csv-reader-4d/Documentation/Classes/Reader.md),
[EBayReport](component/csv-reader-4d/Documentation/Classes/EBayReport.md).
The namespace is `CSVReader`, as in the CLI-backed [`csv-reader`](https://github.com/miyako/go-csv-reader), so install one
of the two, not both.

## Install

Copy `component/csv-reader-4d` into the host's `Components` folder and name it
`csv-reader.4dbase`.

## Test

From this folder:

```sh
mkdir -p tests/host/Components
cp -R component/csv-reader-4d tests/host/Components/csv-reader.4dbase
tool4d "$PWD/tests/host/Project/Host.4DProject" --skip-onstartup --startup-method=Smoke --dataless
```

Or open the host project in 4D and run the `Smoke` method. It replays 36 cases
whose expected values come from a Go parser, adds 6 component checks (rows as
objects, delimiter case, file errors, option validation, a one column table and
Text BOM), checks the eBay preset, and times a 20,000 row file.

## Status

Tested with tool4d 21.3 LTS on macOS: 44/44 checks pass. A line-for-line Python
port of the parsing logic also agreed with the Go parser on 12,000 random
inputs.

## Two things to know about 4D

* `=` treats `@` as a wildcard and ignores case, so cells such as e-mail
  addresses are compared with `Position(...; *)` and a length check.
* The whole file is held in memory, then the result. `maxBytes` caps the input
  at 64 MB by default.
