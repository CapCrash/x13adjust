# x13adjust

`x13adjust` is a first-draft Stata wrapper for the U.S. Census Bureau X-13ARIMA-SEATS program.

It does not implement X-11 or SEATS internally. It creates an X-13 `.spc` file, runs the external executable, and imports the saved output tables back into Stata.

## Minimal installation for local testing

Copy these files to a directory on your Stata `adopath`:

- `x13adjust.ado`
- `x13adjust.sthlp`

Then run in Stata:

```stata
which x13adjust
help x13adjust
```

## Minimal use

```stata
tsset mdate
x13adjust y, date(mdate) generate(y_sa) x13path("C:/x13as/x13as.exe") method(x11) transform(auto) savecomponents replace
```

## Notes

This package is a development version. Before public release, validate results against direct X-13 runs and test on Windows, macOS, and Linux.
