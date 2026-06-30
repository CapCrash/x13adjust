/**********************************************************************
Example: x13adjust
This example creates a synthetic monthly series and calls the external
U.S. Census Bureau X-13ARIMA-SEATS executable.

Before running, edit the global X13PATH to match your computer.
**********************************************************************/

clear all
set more off
set seed 12345

* EDIT THIS PATH.
* Windows example:
global X13PATH "C:/x13as/x13as.exe"
* Unix/Linux/Mac example if x13as is on PATH:
* global X13PATH "x13as"

set obs 120
generate mdate = ym(2010,1) + _n - 1
format mdate %tm
tsset mdate

generate month = month(dofm(mdate))
generate sf = cond(inlist(month,1,2),0.92, ///
              cond(inlist(month,3,4),0.98, ///
              cond(inlist(month,5,6),1.04, ///
              cond(inlist(month,7,8),1.08, ///
              cond(inlist(month,9,10),1.02,0.96)))))

generate y = (100 + 0.45*_n + rnormal(0,2))*sf
label var y "Synthetic monthly series"

x13adjust y, date(mdate) generate(y_sa) x13path("$X13PATH") ///
    method(x11) transform(auto) savecomponents graph replace keepfiles

return list

tsline y y_sa, title("Synthetic example: original and X-13 adjusted") ///
    legend(order(1 "Original" 2 "Seasonally adjusted"))
