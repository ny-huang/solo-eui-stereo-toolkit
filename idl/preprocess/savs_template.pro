; Read an EUI FITS time range and save an IDL cube for later preprocessing.
;
; This is a cleaned, portable template based on the 2022-10-29 workflow.
;
; Requirements:
;   - SolarSoft / EUI IDL routines available on the IDL path
;   - eui_readfits
;   - n_name2date
;   - nnearest_frame
;
; Set EUI_PROJECT_DIR to a directory containing fits/, edit the time range,
; then run in IDL:
;   .run savs_template

base_dir = getenv('EUI_PROJECT_DIR')
if strlen(strtrim(base_dir, 2)) eq 0 then message, $ 
  'Set environment variable EUI_PROJECT_DIR to the project directory containing fits/.'
fits_dir = base_dir + '/fits/'
tele = 'hrieuv174'
hh1 = '19:00'
hh2 = '19:30'

fl = file_search(fits_dir + '*' + tele + '*fits')
dts = n_name2date(fl, /timeonly)
tt1 = nnearest_frame(dts, hh1)
tt2 = nnearest_frame(dts, hh2)
n = tt2 - tt1 + 1

index1 = []
data1 = []

for i = 0, n - 1 do begin
  eui_readfits, fl[tt1 + i], index1_, data1_, /quiet

  ; The HISTORY field can be large and is not needed by the later steps.
  struct_delete_field, index1_, 'history'

  index1 = [index1, index1_]
  data1 = [[[data1]], [[data1_]]]
endfor

outfile = base_dir + '/_' + tele + '_' + strmid(hh1, 0, 2) + '.sav'
save, filename=outfile, index1, data1
print, 'Saved raw EUI cube: ', outfile

end
