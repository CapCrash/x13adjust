{smcl}
{* *! version 0.1.0 29jun2026}{...}
{title:Title}

{p 4 8}{cmd:x13adjust} {hline 2} Stata wrapper for the U.S. Census Bureau X-13ARIMA-SEATS seasonal adjustment program{p_end}

{title:Syntax}

{p 8 17 2}
{cmd:x13adjust} {it:varname} {ifin},
{cmd:date(}{it:timevar}{cmd:)}
{cmd:generate(}{it:newvar}{cmd:)}
{cmd:x13path(}{it:string}{cmd:)}
[{it:options}]

{synoptset 24 tabbed}{...}
{synopthdr}
{synoptline}
{synopt:{cmd:method(}{cmd:x11}|{cmd:seats}{cmd:)}}seasonal adjustment method; default is {cmd:method(x11)}{p_end}
{synopt:{cmd:transform(}{cmd:auto}|{cmd:log}|{cmd:none}{cmd:)}}transformation passed to X-13; default is {cmd:transform(auto)}{p_end}
{synopt:{cmd:savecomponents}}save default component variables{p_end}
{synopt:{cmd:trend(}{it:newvar}{cmd:)}}name for trend-cycle component{p_end}
{synopt:{cmd:seasonal(}{it:newvar}{cmd:)}}name for seasonal component/factor{p_end}
{synopt:{cmd:irregular(}{it:newvar}{cmd:)}}name for irregular component{p_end}
{synopt:{cmd:graph}}plot original and seasonally adjusted series{p_end}
{synopt:{cmd:replace}}replace existing target variables{p_end}
{synopt:{cmd:workdir(}{it:path}{cmd:)}}directory for temporary X-13 files; default is {cmd:c(tmpdir)}{p_end}
{synopt:{cmd:keepfiles}}keep generated .dat, .spc, and X-13 output files{p_end}
{synoptline}

{title:Description}

{pstd}
{cmd:x13adjust} does not implement X-11 or SEATS internally. It writes an
X-13ARIMA-SEATS specification file, executes the external X-13ARIMA-SEATS
program, reads the saved output tables, and merges the requested components
back into the current Stata dataset.

{pstd}
This first version is intentionally conservative. It supports one monthly or
quarterly series at a time. Panel time-series data are rejected. The selected
sample must be complete and contiguous, with no missing values.

{title:Requirements}

{pstd}
The dataset must already be declared with {cmd:tsset}. The variable specified
in {cmd:date()} must be the same time variable used in {cmd:tsset}. The time
variable must have a monthly ({cmd:%tm}) or quarterly ({cmd:%tq}) display
format.

{pstd}
X-13ARIMA-SEATS must be installed separately. Use {cmd:x13path()} to provide
the path to the executable, or a command name available on the system PATH.

{title:Options}

{phang}
{cmd:generate(}{it:newvar}{cmd:)} creates the seasonally adjusted series.
This option is required.

{phang}
{cmd:x13path(}{it:string}{cmd:)} supplies the path to the X-13ARIMA-SEATS
executable. Examples are {cmd:x13path("C:/x13as/x13as.exe")} on Windows or
{cmd:x13path("/usr/local/bin/x13as")} on Unix/Linux.

{phang}
{cmd:method(x11)} saves X-11 tables {cmd:d10}, {cmd:d11}, {cmd:d12}, and
{cmd:d13}. {cmd:method(seats)} saves SEATS tables {cmd:s10}, {cmd:s11},
{cmd:s12}, and {cmd:s13}.

{phang}
{cmd:transform(auto)}, the default, writes {cmd:transform{ function = auto }}
in the X-13 specification. {cmd:transform(log)} writes a log transformation and
requires strictly positive values. {cmd:transform(none)} omits the transform
block.

{phang}
{cmd:savecomponents} creates default component names based on the generated
series name: {it:newvar}{cmd:_tc}, {it:newvar}{cmd:_sf}, and
{it:newvar}{cmd:_ir}. Use {cmd:trend()}, {cmd:seasonal()}, and
{cmd:irregular()} to choose shorter or clearer names.

{phang}
{cmd:graph} produces a simple {cmd:tsline} plot of the original and adjusted
series.

{phang}
{cmd:keepfiles} keeps temporary X-13 files. This is useful for debugging and
validation. The command returns the generated specification file path in
{cmd:r(spcfile)}.

{title:Examples}

{pstd}Monthly example with an external X-13 executable:{p_end}

{phang2}{cmd:. tsset mdate}{p_end}
{phang2}{cmd:. x13adjust y, date(mdate) generate(y_sa) x13path("C:/x13as/x13as.exe") method(x11) transform(auto) savecomponents graph replace}{p_end}

{pstd}Quarterly example using SEATS:{p_end}

{phang2}{cmd:. tsset qdate}{p_end}
{phang2}{cmd:. x13adjust investment, date(qdate) generate(inv_sa) x13path("/usr/local/bin/x13as") method(seats) transform(log) trend(inv_tc) seasonal(inv_sf) irregular(inv_ir) replace}{p_end}

{title:Saved tables}

{pstd}
For {cmd:method(x11)}, the command reads:

{p2colset 9 18 20 2}{...}
{p2col:{cmd:d10}}seasonal component/factors{p_end}
{p2col:{cmd:d11}}final seasonally adjusted series{p_end}
{p2col:{cmd:d12}}final trend-cycle{p_end}
{p2col:{cmd:d13}}final irregular component{p_end}

{pstd}
For {cmd:method(seats)}, the command reads:

{p2colset 9 18 20 2}{...}
{p2col:{cmd:s10}}final SEATS seasonal component{p_end}
{p2col:{cmd:s11}}final SEATS seasonally adjusted series{p_end}
{p2col:{cmd:s12}}final SEATS trend component{p_end}
{p2col:{cmd:s13}}final SEATS irregular component{p_end}

{title:Limitations}

{pstd}
This command is a wrapper. It depends on the installed X-13ARIMA-SEATS
executable and on the standard saved table files created by X-13. It does not
try to reproduce the X-11 or SEATS algorithms in Stata.

{pstd}
This first release does not support panels, batch adjustment, custom regARIMA
specifications, trading-day regressors, Easter effects, custom outlier settings,
or automatic download of the X-13 binary.

{title:Stored results}

{pstd}{cmd:x13adjust} stores the following in {cmd:r()}:

{synoptset 20 tabbed}{...}
{synopt:{cmd:r(method)}}selected method{p_end}
{synopt:{cmd:r(transform)}}selected transform option{p_end}
{synopt:{cmd:r(frequency)}}monthly or quarterly{p_end}
{synopt:{cmd:r(N)}}number of observations sent to X-13{p_end}
{synopt:{cmd:r(spcfile)}}specification file path, if {cmd:keepfiles} is used{p_end}
{synopt:{cmd:r(datfile)}}data file path, if {cmd:keepfiles} is used{p_end}
{synopt:{cmd:r(basename)}}base name used for X-13, if {cmd:keepfiles} is used{p_end}

{title:Author}

{pstd}
Initial package draft prepared for Gerardo Trejo. This is a development version
intended for testing and validation before public distribution.
