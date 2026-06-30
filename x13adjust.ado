*! version 0.1.0 29jun2026
*! x13adjust: Stata wrapper for U.S. Census Bureau X-13ARIMA-SEATS

program define x13adjust, rclass
    version 15.1

    syntax varname(numeric) [if] [in], DATE(varname numeric) GENERate(name) X13PATH(string asis) ///
        [ METHOD(string) TRANSform(string) SAVECOMPONENTS GRAPH REPLACE ///
          TREND(name) SEASONAL(name) IRREGULAR(name) WORKDIR(string asis) KEEPFILES ]

    marksample touse

    /* ----------------------------------------------------------------------
       1. Defaults and option validation
       ---------------------------------------------------------------------- */

    if `"`method'"' == "" local method "x11"
    local method = lower(`"`method'"')
    if !inlist(`"`method'"', "x11", "seats") {
        di as err "method() must be x11 or seats"
        exit 198
    }

    if `"`transform'"' == "" local transform "auto"
    local transform = lower(`"`transform'"')
    if !inlist(`"`transform'"', "auto", "log", "none") {
        di as err "transform() must be auto, log, or none"
        exit 198
    }

    local x13path = trim(`"`x13path'"')
    if `"`x13path'"' == "" {
        di as err "x13path() is required"
        exit 198
    }

    if `"`workdir'"' == "" local workdir `"`c(tmpdir)'"'
    local workdir = trim(`"`workdir'"')

    /* If x13path is a full path, confirm that it exists.  If it is only a
       command name such as x13as, leave the final check to shell/PATH. */
    if strpos(`"`x13path'"', "/") | strpos(`"`x13path'"', "\") | strpos(`"`x13path'"', ":") {
        capture confirm file `"`x13path'"'
        if _rc {
            di as err "x13path() does not point to an existing file: `x13path'"
            exit 601
        }
    }

    capture confirm dir `"`workdir'"'
    if _rc {
        di as err "workdir() does not point to an existing directory: `workdir'"
        exit 601
    }

    /* ----------------------------------------------------------------------
       2. Validate tsset status and time variable
       ---------------------------------------------------------------------- */

    capture quietly tsset
    if _rc {
        di as err "data must be declared as time series before using x13adjust"
        di as txt "Example:  tsset `date'"
        exit 459
    }

    local ts_time  `"`r(timevar)'"'
    local ts_panel `"`r(panelvar)'"'

    if `"`ts_time'"' == "" {
        di as err "data must be declared as time series before using x13adjust"
        di as txt "Example:  tsset `date'"
        exit 459
    }

    if `"`ts_panel'"' != "" {
        di as err "panel time-series data are not supported in this first version"
        di as txt "Run x13adjust on one series at a time, or subset to one panel."
        exit 459
    }

    if `"`date'"' != `"`ts_time'"' {
        di as err "date() must match the time variable declared by tsset"
        di as txt "tsset time variable: `ts_time'"
        di as txt "date() variable:      `date'"
        exit 198
    }

    local fmt : format `date'
    local freq ""
    local period .
    if strpos(`"`fmt'"', "%tm") {
        local freq "monthly"
        local period 12
    }
    else if strpos(`"`fmt'"', "%tq") {
        local freq "quarterly"
        local period 4
    }
    else {
        di as err "x13adjust currently supports only monthly (%tm) or quarterly (%tq) time variables"
        di as txt "Current display format of `date': `fmt'"
        exit 198
    }

    /* ----------------------------------------------------------------------
       3. Validate target variable names
       ---------------------------------------------------------------------- */

    capture confirm name `generate'
    if _rc {
        di as err "generate() does not contain a valid Stata variable name"
        exit 198
    }

    local want_components 0
    if `"`savecomponents'"' != "" local want_components 1
    if `"`trend'"'       != "" local want_components 1
    if `"`seasonal'"'    != "" local want_components 1
    if `"`irregular'"'   != "" local want_components 1

    if `want_components' {
        if `"`trend'"'     == "" local trend     `"`generate'_tc"'
        if `"`seasonal'"'  == "" local seasonal  `"`generate'_sf"'
        if `"`irregular'"' == "" local irregular `"`generate'_ir"'
    }

    local targets `"`generate' `trend' `seasonal' `irregular'"'
    foreach v of local targets {
        if `"`v'"' != "" {
            capture confirm name `v'
            if _rc {
                di as err "`v' is not a valid Stata variable name"
                di as txt "Use shorter explicit component names in trend(), seasonal(), or irregular()."
                exit 198
            }
            capture confirm new variable `v'
            if _rc & `"`replace'"' == "" {
                di as err "variable `v' already exists"
                di as txt "Specify replace to overwrite it."
                exit 110
            }
        }
    }

    if `"`replace'"' != "" {
        foreach v of local targets {
            if `"`v'"' != "" capture drop `v'
        }
    }

    /* ----------------------------------------------------------------------
       4. Validate sample, missing values, gaps, and length
       ---------------------------------------------------------------------- */

    preserve
        quietly keep if `touse'
        quietly keep `date' `varlist'
        quietly sort `date'

        capture isid `date'
        if _rc {
            restore
            di as err "duplicate time observations were found in the selected sample"
            exit 459
        }

        quietly count
        local N = r(N)
        if `N' < 3*`period' {
            restore
            di as err "not enough observations for seasonal adjustment"
            di as txt "At least `=3*`period'' observations are required in this first version."
            exit 2001
        }

        quietly count if missing(`varlist') | missing(`date')
        if r(N) > 0 {
            restore
            di as err "missing values were found in the selected series or date variable"
            di as txt "This first version requires a complete, contiguous series."
            exit 416
        }

        quietly generate double __x13_gap = `date' - `date'[_n-1] if _n > 1
        quietly count if _n > 1 & __x13_gap != 1
        if r(N) > 0 {
            restore
            di as err "gaps were found in the selected time series"
            di as txt "This first version requires a complete monthly or quarterly sequence."
            exit 459
        }

        if `"`transform'"' == "log" {
            quietly count if `varlist' <= 0
            if r(N) > 0 {
                restore
                di as err "transform(log) requires strictly positive values"
                exit 411
            }
        }
    restore

    /* ----------------------------------------------------------------------
       5. Create input data file in X-13 DATEVALUE format
       ---------------------------------------------------------------------- */

    tempname stub
    local last = substr(`"`workdir'"', strlen(`"`workdir'"'), 1)
    if `"`last'"' == "/" | `"`last'"' == "\" local base `"`workdir'`stub'"'
    else local base `"`workdir'/`stub'"'

    local datfile `"`base'.dat"'
    local spcfile `"`base'.spc"'

    preserve
        quietly keep if `touse'
        quietly keep `date' `varlist'
        quietly sort `date'

        if `period' == 12 {
            quietly generate int  __x13_year   = year(dofm(`date'))
            quietly generate byte __x13_period = month(dofm(`date'))
        }
        else {
            quietly generate int  __x13_year   = year(dofq(`date'))
            quietly generate byte __x13_period = quarter(dofq(`date'))
        }
        quietly generate double __x13_value = `varlist'
        format __x13_value %21.12g
        quietly keep __x13_year __x13_period __x13_value
        quietly rename __x13_year year
        quietly rename __x13_period period
        quietly rename __x13_value value
        quietly outfile year period value using `"`datfile'"', replace wide
    restore

    local datspc `"`datfile'"'
    local datspc : subinstr local datspc "\" "/", all

    /* ----------------------------------------------------------------------
       6. Create X-13 specification file
       ---------------------------------------------------------------------- */

    tempname spc
    file open `spc' using `"`spcfile'"', write replace text
    file write `spc' "series{" _n
    file write `spc' `"  title = "x13adjust `varlist'""' _n
    file write `spc' "  period = `period'" _n
    file write `spc' `"  file = "`datspc'""' _n
    file write `spc' "  format = datevalue" _n
    file write `spc' "}" _n _n

    if `"`transform'"' != "none" {
        file write `spc' "transform{" _n
        file write `spc' "  function = `transform'" _n
        file write `spc' "}" _n _n
    }

    file write `spc' "automdl{}" _n _n
    file write `spc' "outlier{}" _n _n

    if `"`method'"' == "x11" {
        file write `spc' "x11{" _n
        file write `spc' "  save = (d10 d11 d12 d13)" _n
        file write `spc' "}" _n
        local saext "d11"
        local sfext "d10"
        local tcext "d12"
        local irext "d13"
    }
    else {
        file write `spc' "seats{" _n
        file write `spc' "  save = (s10 s11 s12 s13)" _n
        file write `spc' "}" _n
        local saext "s11"
        local sfext "s10"
        local tcext "s12"
        local irext "s13"
    }
    file close `spc'

    /* ----------------------------------------------------------------------
       7. Run X-13ARIMA-SEATS
       ---------------------------------------------------------------------- */

    local cmd `""`x13path'" "`base'""'
    capture noisily shell `cmd'

    if _rc {
        di as err "X-13ARIMA-SEATS could not be executed"
        di as txt "Command attempted: `cmd'"
        capture noisily type `"`base'.err"'
        exit 601
    }

    capture confirm file `"`base'.`saext'"'
    if _rc {
        di as err "X-13ARIMA-SEATS did not create the expected output file `base'.`saext'"
        di as txt "Review the specification, output, and error files."
        capture noisily type `"`base'.err"'
        exit 498
    }

    /* ----------------------------------------------------------------------
       8. Read saved X-13 output back into Stata and merge components
       ---------------------------------------------------------------------- */

    tempfile x13_sa
    quietly _x13adjust_readsave using `"`base'.`saext'"', ///
        saveas(`"`x13_sa'"') timevar(`date') freq(`period')

    merge 1:1 `date' using `"`x13_sa'"', keep(master match) nogen
    rename __x13_value `generate'
    label var `generate' "X-13 `method' seasonally adjusted `varlist'"

    if `"`seasonal'"' != "" {
        tempfile x13_sf
        quietly _x13adjust_readsave using `"`base'.`sfext'"', ///
            saveas(`"`x13_sf'"') timevar(`date') freq(`period')
        merge 1:1 `date' using `"`x13_sf'"', keep(master match) nogen
        rename __x13_value `seasonal'
        label var `seasonal' "X-13 `method' seasonal component/factor for `varlist'"
    }

    if `"`trend'"' != "" {
        tempfile x13_tc
        quietly _x13adjust_readsave using `"`base'.`tcext'"', ///
            saveas(`"`x13_tc'"') timevar(`date') freq(`period')
        merge 1:1 `date' using `"`x13_tc'"', keep(master match) nogen
        rename __x13_value `trend'
        label var `trend' "X-13 `method' trend-cycle for `varlist'"
    }

    if `"`irregular'"' != "" {
        tempfile x13_ir
        quietly _x13adjust_readsave using `"`base'.`irext'"', ///
            saveas(`"`x13_ir'"') timevar(`date') freq(`period')
        merge 1:1 `date' using `"`x13_ir'"', keep(master match) nogen
        rename __x13_value `irregular'
        label var `irregular' "X-13 `method' irregular component for `varlist'"
    }

    quietly sort `date'

    /* ----------------------------------------------------------------------
       9. Optional graph and cleanup
       ---------------------------------------------------------------------- */

    if `"`graph'"' != "" {
        tsline `varlist' `generate', ///
            title("X-13 seasonal adjustment") ///
            legend(order(1 "Original" 2 "Seasonally adjusted"))
    }

    if `"`keepfiles'"' == "" {
        capture erase `"`base'.dat"'
        capture erase `"`base'.spc"'
        capture erase `"`base'.out"'
        capture erase `"`base'.err"'
        capture erase `"`base'.log"'
        capture erase `"`base'.html"'
        foreach ext in d10 d11 d12 d13 s10 s11 s12 s13 {
            capture erase `"`base'.`ext'"'
        }
    }

    return local method    `"`method'"'
    return local transform `"`transform'"'
    return local frequency `"`freq'"'
    return scalar N = `N'
    if `"`keepfiles'"' != "" {
        return local workdir  `"`workdir'"'
        return local spcfile  `"`spcfile'"'
        return local datfile  `"`datfile'"'
        return local basename `"`base'"'
    }
end

program define _x13adjust_readsave
    version 15.1
    syntax using/, SAVEAS(string asis) TIMEVAR(name) FREQ(integer)

    preserve
        clear
        set obs 0
        generate double __x13_time = .
        generate double __x13_value = .

        tempname fh
        file open `fh' using `"`using'"', read text
        local tab = char(9)
        file read `fh' line
        while r(eof) == 0 {
            local L = strtrim(`"`line'"')
            local L : subinstr local L "," " ", all
            local L : subinstr local L "`tab'" " ", all

            local got 0
            local yy .
            local pp .
            local vv .

            /* Case 1: DATEVALUE style: 2013 1 14838 */
            if regexm(`"`L'"', "^([0-9][0-9][0-9][0-9])[ ]+([0-9][0-9]?)[ ]+([-+0-9.DEded]+)") {
                local yy = real(regexs(1))
                local pp = real(regexs(2))
                local valstr = regexs(3)
                local valstr : subinstr local valstr "D" "E", all
                local valstr : subinstr local valstr "d" "E", all
                local vv = real(`"`valstr'"')
                local got 1
            }

            /* Case 2: X-13 saved style with a compact date token: 2013.Jan 14838 */
            else if regexm(`"`L'"', "^([0-9][0-9][0-9][0-9])[\./-]([A-Za-z][A-Za-z][A-Za-z]|[Qq][1-4]|[0-9][0-9]?)[ ]+([-+0-9.DEded]+)") {
                local yy = real(regexs(1))
                local ptxt = lower(regexs(2))
                local valstr = regexs(3)
                local valstr : subinstr local valstr "D" "E", all
                local valstr : subinstr local valstr "d" "E", all
                local vv = real(`"`valstr'"')

                if real(`"`ptxt'"') < . local pp = real(`"`ptxt'"')
                else if substr(`"`ptxt'"',1,1) == "q" local pp = real(substr(`"`ptxt'"',2,1))
                else if substr(`"`ptxt'"',1,3) == "jan" local pp = 1
                else if substr(`"`ptxt'"',1,3) == "feb" local pp = 2
                else if substr(`"`ptxt'"',1,3) == "mar" local pp = 3
                else if substr(`"`ptxt'"',1,3) == "apr" local pp = 4
                else if substr(`"`ptxt'"',1,3) == "may" local pp = 5
                else if substr(`"`ptxt'"',1,3) == "jun" local pp = 6
                else if substr(`"`ptxt'"',1,3) == "jul" local pp = 7
                else if substr(`"`ptxt'"',1,3) == "aug" local pp = 8
                else if substr(`"`ptxt'"',1,3) == "sep" local pp = 9
                else if substr(`"`ptxt'"',1,3) == "oct" local pp = 10
                else if substr(`"`ptxt'"',1,3) == "nov" local pp = 11
                else if substr(`"`ptxt'"',1,3) == "dec" local pp = 12
                local got 1
            }

            if `got' == 1 & `yy' < . & `pp' < . & `vv' < . {
                if (`freq' == 12 & inrange(`pp',1,12)) | (`freq' == 4 & inrange(`pp',1,4)) {
                    quietly set obs `=_N + 1'
                    if `freq' == 12 quietly replace __x13_time = ym(`yy',`pp') in L
                    else quietly replace __x13_time = yq(`yy',`pp') in L
                    quietly replace __x13_value = `vv' in L
                }
            }

            file read `fh' line
        }
        file close `fh'

        quietly count
        if r(N) == 0 {
            restore
            di as err "could not parse X-13 saved output file: `using'"
            exit 498
        }

        quietly duplicates drop __x13_time, force
        quietly rename __x13_time `timevar'
        quietly sort `timevar'
        quietly save `"`saveas'"', replace
    restore
end
