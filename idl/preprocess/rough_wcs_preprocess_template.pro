; Build a roughly co-aligned common-FOV SAV before optical-flow stabilization.
;
; This is a cleaned, portable template based on the 2022-10-29 workflow.
;
; The purpose is not the final subpixel stabilization. It removes the large
; header/pointing jumps first, so the later optical-flow stage sees only small
; residual jitter.
;
; Requirements:
;   - SolarSoft / EUI IDL routines available on the IDL path
;   - index2map
;   - sub_map
;
; Set EUI_PROJECT_DIR, edit the parameters below, then run in IDL:
;   .run rough_wcs_preprocess_template

base_dir = getenv('EUI_PROJECT_DIR')
if strlen(strtrim(base_dir, 2)) eq 0 then message, $ 
  'Set environment variable EUI_PROJECT_DIR to the project directory.'
savfile = base_dir + '/_hrieuv174_19.sav'
outfile = base_dir + '/hrieuv174_rough_common_fov.sav'

; Reference frame for defining the common map. Human frame 260 is IDL index 259.
ref_index = 259

; Optional pixel box in the reference image. Leave use_box=0 to keep the largest
; common map that sub_map can provide from the requested WCS range.
use_box = 0
x0 = 0
y0 = 0
x1 = 2047
y1 = 2047

restore, savfile
sz = size(data1)
nframe = sz[3]

index2map, index1[ref_index], data1[*, *, ref_index], ref_map

if use_box ne 0 then begin
  xr = ref_map.xc - index1[ref_index].dcrval1 - 1024 * ref_map.dx + ref_map.dx * [x0, x1]
  yr = ref_map.yc - index1[ref_index].dcrval2 - 1024 * ref_map.dy + ref_map.dy * [y0, y1]
endif else begin
  xr = ref_map.xrange
  yr = ref_map.yrange
endelse

data_corr = []

for i = 0, nframe - 1 do begin
  index2map, index1[i], data1[*, *, i], map1

  ; sub_map uses the per-frame WCS/header information to extract the same
  ; physical FOV from every image. This is the rough correction stage.
  sub_map, map1, smap1, xrange=xr, yrange=yr, irange=ir

  data_corr = [[[data_corr]], [[smap1.data]]]
endfor

; Save with variable name data1 so the Python OF config can use full_var: data1.
data1 = data_corr
save, filename=outfile, index1, data1
print, 'Saved rough WCS/common-FOV cube: ', outfile

end
