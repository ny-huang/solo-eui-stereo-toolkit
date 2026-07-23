;+
; NAME:
;   EUI_HRI_FSI_POINTING_GIF
;
; PURPOSE:
;   Compare Solar Orbiter/EUI HRI_EUV 174 pointing against nearly simultaneous
;   EUI FSI 174.  The routine finds a closest-time HRI/FSI pair, reads both
;   files with EUI_READFITS, projects the HRI corners into the FSI WCS, and
;   writes a two-frame blinking GIF:
;
;       frame 1: HRI image
;       frame 2: rectangular FSI crop containing the projected HRI footprint
;
;   This v1 baseline deliberately does not de-rotate or reproject the FSI data.
;   It keeps the robust rectangular crop used before the small-rotation tests.
;
; PIXEL CONVENTION:
;   All pixels are IDL/SSW zero-based pixels.  WCS_GET_COORD and WCS_GET_PIXEL
;   use this convention.
;-

FUNCTION eui_hri_fsi__has_routine, name
  COMPILE_OPT idl2
  found = 0B
  CATCH, err
  IF err EQ 0 THEN BEGIN
    info = ROUTINE_INFO(name, /SOURCE)
    found = SIZE(info, /TYPE) EQ 8
    CATCH, /CANCEL
  ENDIF ELSE CATCH, /CANCEL
  IF found THEN RETURN, 1B

  CATCH, err2
  IF err2 EQ 0 THEN BEGIN
    src = FILE_WHICH(STRLOWCASE(name) + '.pro')
    CATCH, /CANCEL
    RETURN, STRLEN(src) GT 0
  ENDIF ELSE CATCH, /CANCEL
  RETURN, 0B
END

FUNCTION eui_hri_fsi__corr_score, a, b
  COMPILE_OPT idl2
  da = DOUBLE(a)
  db = DOUBLE(b)
  good = WHERE(FINITE(da) AND FINITE(db), ngood)
  IF ngood LT 20 THEN RETURN, -1.0D99
  va = da[good]
  vb = db[good]
  ma = TOTAL(va) / DOUBLE(ngood)
  mb = TOTAL(vb) / DOUBLE(ngood)
  va = va - ma
  vb = vb - mb
  sa = SQRT(TOTAL(va*va))
  sb = SQRT(TOTAL(vb*vb))
  IF (sa LE 0.0D0) OR (sb LE 0.0D0) THEN RETURN, -1.0D99
  RETURN, TOTAL(va*vb) / (sa*sb)
END

PRO eui_hri_fsi__best_shift, hri_cut, fsi_cut, max_shift, best_dx, best_dy, best_score, $
                             SCORE_MAP=score_map
  COMPILE_OPT idl2
  dims = SIZE(hri_cut, /DIMENSIONS)
  nx = LONG(dims[0])
  ny = LONG(dims[1])
  ms = LONG(max_shift) > 0L
  score_map = DBLARR(2L*ms+1L, 2L*ms+1L) - 1.0D99
  best_score = -1.0D99
  best_dx = 0L
  best_dy = 0L

  FOR dy = -ms, ms DO BEGIN
    IF dy GE 0 THEN BEGIN
      hy0 = dy & hy1 = ny-1L
      fy0 = 0L & fy1 = ny-1L-dy
    ENDIF ELSE BEGIN
      hy0 = 0L & hy1 = ny-1L+dy
      fy0 = -dy & fy1 = ny-1L
    ENDELSE
    IF hy1 LE hy0 THEN CONTINUE

    FOR dx = -ms, ms DO BEGIN
      IF dx GE 0 THEN BEGIN
        hx0 = dx & hx1 = nx-1L
        fx0 = 0L & fx1 = nx-1L-dx
      ENDIF ELSE BEGIN
        hx0 = 0L & hx1 = nx-1L+dx
        fx0 = -dx & fx1 = nx-1L
      ENDELSE
      IF hx1 LE hx0 THEN CONTINUE

      score = eui_hri_fsi__corr_score(hri_cut[hx0:hx1, hy0:hy1], $
                                      fsi_cut[fx0:fx1, fy0:fy1])
      score_map[dx+ms, dy+ms] = score
      IF score GT best_score THEN BEGIN
        best_score = score
        best_dx = dx
        best_dy = dy
      ENDIF
    ENDFOR
  ENDFOR
END

PRO eui_hri_fsi_offset, FITS_DIR=fits_dir, HRI_FILE=hri_file, FSI_FILE=fsi_file, $
                        HRI_INDEX=hri_index, FSI_INDEX=fsi_index, TARGET_TIME=target_time, $
                        CROP_EUI=crop_eui, MAX_SHIFT=max_shift, $
                        OUT_GIF=out_gif, $
                        RESULTS=results, SCORE_MAP=score_map, $
                        HRI_CUT=hri_cut, FSI_CUT=fsi_cut, FSI_SHIFTED=fsi_shifted, $
                        VERBOSE=verbose
  COMPILE_OPT idl2
  IF N_ELEMENTS(fits_dir) EQ 0 THEN BEGIN
    IF N_ELEMENTS(hri_file) GT 0 THEN fits_dir = FILE_DIRNAME(hri_file) ELSE $ 
      MESSAGE, 'Supply FITS_DIR or both HRI_FILE and FSI_FILE.'
  ENDIF
  IF N_ELEMENTS(crop_eui) NE 4 THEN MESSAGE, $ 
    'CROP_EUI=[x0,y0,x1,y1] is required; choose a stable HRI region for registration.'
  IF N_ELEMENTS(max_shift) EQ 0 THEN max_shift = 30L

  IF (N_ELEMENTS(hri_file) EQ 0) OR (N_ELEMENTS(fsi_file) EQ 0) THEN BEGIN
    hri_files = FILE_SEARCH(fits_dir + '\solo_L2_eui-hrieuv174-image_*fits')
    fsi_files = FILE_SEARCH(fits_dir + '\solo_L2_eui-fsi174-image_*fits')
    hri_files = hri_files[SORT(hri_files)]
    fsi_files = fsi_files[SORT(fsi_files)]
    IF (N_ELEMENTS(hri_files) EQ 1) AND (STRLEN(hri_files[0]) EQ 0) THEN MESSAGE, 'No HRI 174 FITS files found.'
    IF (N_ELEMENTS(fsi_files) EQ 1) AND (STRLEN(fsi_files[0]) EQ 0) THEN MESSAGE, 'No FSI 174 FITS files found.'
    eui_hri_fsi__nearest_pair, hri_files, fsi_files, hi, fi, dt_sec, $
      HRI_INDEX=hri_index, FSI_INDEX=fsi_index, TARGET_TIME=target_time
    IF N_ELEMENTS(hri_file) EQ 0 THEN hri_file = hri_files[hi]
    IF N_ELEMENTS(fsi_file) EQ 0 THEN fsi_file = fsi_files[fi]
  ENDIF ELSE BEGIN
    dt_sec = eui_hri_fsi__file_time(hri_file) - eui_hri_fsi__file_time(fsi_file)
  ENDELSE

  eui_hri_fsi__read_eui, hri_file, hri_img, hri_hdr, VERBOSE=verbose
  eui_hri_fsi__read_eui, fsi_file, fsi_img, fsi_hdr, VERBOSE=verbose

  hdim = SIZE(hri_img, /DIMENSIONS)
  fdim = SIZE(fsi_img, /DIMENSIONS)
  hnx = LONG(hdim[0]) & hny = LONG(hdim[1])
  fnx = LONG(fdim[0]) & fny = LONG(fdim[1])
  x0 = LONG(crop_eui[0]) > 0L < (hnx-1L)
  y0 = LONG(crop_eui[1]) > 0L < (hny-1L)
  x1 = LONG(crop_eui[2]) > 0L < (hnx-1L)
  y1 = LONG(crop_eui[3]) > 0L < (hny-1L)
  IF x1 LT x0 THEN BEGIN
    tmp = x0 & x0 = x1 & x1 = tmp
  ENDIF
  IF y1 LT y0 THEN BEGIN
    tmp = y0 & y0 = y1 & y1 = tmp
  ENDIF
  nx = x1 - x0 + 1L
  ny = y1 - y0 + 1L

  wcs_hri = FITSHEAD2WCS(hri_hdr)
  wcs_fsi = FITSHEAD2WCS(fsi_hdr)
  hri_cut = DOUBLE(hri_img[x0:x1, y0:y1])
  fsi_cut = DBLARR(nx, ny)
  fsi_d = DOUBLE(fsi_img)
  fgood = WHERE(FINITE(fsi_d), nfgood)
  IF nfgood GT 0 THEN ffill = MIN(fsi_d[fgood]) ELSE ffill = 0.0D0
  fsi_cut[*, *] = ffill

  hxrow = DINDGEN(nx) + DOUBLE(x0)
  pix = DBLARR(2, nx)
  FOR ix = 0L, nx-1L DO pix[0, ix] = hxrow[ix]
  nvalid_total = 0L
  FOR iy = 0L, ny-1L DO BEGIN
    hy = DOUBLE(y0 + iy)
    FOR ix = 0L, nx-1L DO pix[1, ix] = hy
    hpc = WCS_GET_COORD(wcs_hri, pix)
    hpc = eui_hri_fsi__coord_to_target_units(hpc, hri_hdr, fsi_hdr)
    fp = WCS_GET_PIXEL(wcs_fsi, hpc)
    fx = REFORM(fp[0, *])
    fy = REFORM(fp[1, *])
    valid = WHERE(FINITE(fx) AND FINITE(fy) AND $
                  (fx GE 0.0D0) AND (fx LE DOUBLE(fnx-1L)) AND $
                  (fy GE 0.0D0) AND (fy LE DOUBLE(fny-1L)), nvalid)
    IF nvalid GT 0 THEN BEGIN
      row = DBLARR(nx) + ffill
      row[valid] = INTERPOLATE(fsi_d, fx[valid], fy[valid])
      fsi_cut[*, iy] = row
      nvalid_total = nvalid_total + LONG(nvalid)
    ENDIF
  ENDFOR

  eui_hri_fsi__best_shift, hri_cut, fsi_cut, LONG(max_shift), best_dx, best_dy, best_score, $
    SCORE_MAP=score_map

  ; Build a shifted copy of the FSI-resampled crop for visual verification.
  ; best_dx,best_dy are the integer shift to apply to FSI so it matches HRI.
  fsi_shifted = DBLARR(nx, ny) + ffill
  IF best_dx GE 0 THEN BEGIN
    sx0 = 0L & sx1 = nx-1L-best_dx
    tx0 = best_dx & tx1 = nx-1L
  ENDIF ELSE BEGIN
    sx0 = -best_dx & sx1 = nx-1L
    tx0 = 0L & tx1 = nx-1L+best_dx
  ENDELSE
  IF best_dy GE 0 THEN BEGIN
    sy0 = 0L & sy1 = ny-1L-best_dy
    ty0 = best_dy & ty1 = ny-1L
  ENDIF ELSE BEGIN
    sy0 = -best_dy & sy1 = ny-1L
    ty0 = 0L & ty1 = ny-1L+best_dy
  ENDELSE
  IF (sx1 GE sx0) AND (sy1 GE sy0) THEN $
      fsi_shifted[tx0:tx1, ty0:ty1] = fsi_cut[sx0:sx1, sy0:sy1]

  ; best_dx,best_dy are the integer pixel shift to apply to the FSI-resampled
  ; image to align it with HRI.  The corresponding HRI WCS pointing correction
  ; has the opposite sign in HRI pixel coordinates.
  hri_corr_dx_pix = -DOUBLE(best_dx)
  hri_corr_dy_pix = -DOUBLE(best_dy)
  cdelt1 = eui_hri_fsi__sxpar_dbl(hri_hdr, ['CDELT1'], FOUND=fc1)
  cdelt2 = eui_hri_fsi__sxpar_dbl(hri_hdr, ['CDELT2'], FOUND=fc2)
  pc11 = eui_hri_fsi__sxpar_dbl(hri_hdr, ['PC1_1'], FOUND=fp11)
  pc12 = eui_hri_fsi__sxpar_dbl(hri_hdr, ['PC1_2'], FOUND=fp12)
  pc21 = eui_hri_fsi__sxpar_dbl(hri_hdr, ['PC2_1'], FOUND=fp21)
  pc22 = eui_hri_fsi__sxpar_dbl(hri_hdr, ['PC2_2'], FOUND=fp22)
  cunit1 = eui_hri_fsi__sxpar_str(hri_hdr, ['CUNIT1'], FOUND=fcu1)
  cunit2 = eui_hri_fsi__sxpar_str(hri_hdr, ['CUNIT2'], FOUND=fcu2)
  IF NOT fp11 THEN pc11 = 1.0D0
  IF NOT fp12 THEN pc12 = 0.0D0
  IF NOT fp21 THEN pc21 = 0.0D0
  IF NOT fp22 THEN pc22 = 1.0D0
  IF fc1 AND fc2 THEN BEGIN
    hri_corr_x_unit = cdelt1 * (pc11*hri_corr_dx_pix + pc12*hri_corr_dy_pix)
    hri_corr_y_unit = cdelt2 * (pc21*hri_corr_dx_pix + pc22*hri_corr_dy_pix)
  ENDIF ELSE BEGIN
    hri_corr_x_unit = !VALUES.D_NAN
    hri_corr_y_unit = !VALUES.D_NAN
  ENDELSE
  IF fcu1 THEN hri_corr_x_arcsec = eui_hri_fsi__unit_to_deg(hri_corr_x_unit, cunit1) * 3600.0D0 ELSE hri_corr_x_arcsec = !VALUES.D_NAN
  IF fcu2 THEN hri_corr_y_arcsec = eui_hri_fsi__unit_to_deg(hri_corr_y_unit, cunit2) * 3600.0D0 ELSE hri_corr_y_arcsec = !VALUES.D_NAN

  results = {hri_file:STRTRIM(hri_file, 2), fsi_file:STRTRIM(fsi_file, 2), $
             dt_sec:DOUBLE(dt_sec), $
             hri_crop_x0:x0, hri_crop_y0:y0, hri_crop_x1:x1, hri_crop_y1:y1, $
             shift_fsi_to_hri_dx_pix:LONG(best_dx), $
             shift_fsi_to_hri_dy_pix:LONG(best_dy), $
             corr_score:DOUBLE(best_score), $
             hri_wcs_corr_dx_pix:DOUBLE(hri_corr_dx_pix), $
             hri_wcs_corr_dy_pix:DOUBLE(hri_corr_dy_pix), $
             hri_wcs_corr_x_arcsec:DOUBLE(hri_corr_x_arcsec), $
             hri_wcs_corr_y_arcsec:DOUBLE(hri_corr_y_arcsec), $
             nvalid_resampled:LONG(nvalid_total)}

  IF N_ELEMENTS(out_gif) EQ 0 THEN BEGIN
    tag = FILE_BASENAME(hri_file, '.fits')
    out_gif = FILE_DIRNAME(hri_file, /MARK_DIRECTORY) + 'hri_fsi_offset_' + $
      STRMID(tag, STRPOS(tag, '_202')+1L, 18L) + '.gif'
  ENDIF
  IF FILE_TEST(out_gif) THEN FILE_DELETE, out_gif

  hri_drange_use = [eui_hri_fsi__percentile(hri_cut, 1.0D0), $
                    eui_hri_fsi__percentile(hri_cut, 99.5D0)]
  fsi_drange_use = [eui_hri_fsi__percentile(fsi_cut, 1.0D0), $
                    eui_hri_fsi__percentile(fsi_cut, 99.5D0)]
  IF hri_drange_use[1] LE hri_drange_use[0] THEN hri_drange_use[1] = hri_drange_use[0] + 1.0D0
  IF fsi_drange_use[1] LE fsi_drange_use[0] THEN fsi_drange_use[1] = fsi_drange_use[0] + 1.0D0
  delay_time = 80
  eui_hri_fsi__write_frame, out_gif, hri_cut, DRANGE=hri_drange_use, DELAY_TIME=delay_time
  eui_hri_fsi__write_frame, out_gif, fsi_shifted, DRANGE=fsi_drange_use, DELAY_TIME=delay_time
  WRITE_GIF, out_gif, /CLOSE

  PRINT, 'HRI file: ', hri_file
  PRINT, 'FSI file: ', fsi_file
  PRINT, 'HRI - FSI time difference (s): ', DOUBLE(dt_sec)
  PRINT, 'HRI crop [x0,y0,x1,y1]: ', x0, y0, x1, y1
  PRINT, 'Best shift to apply to FSI-resampled image, dx,dy HRI pixels: ', best_dx, best_dy
  PRINT, 'Best normalized correlation score: ', best_score
  PRINT, 'Estimated HRI WCS correction, dx,dy HRI pixels: ', hri_corr_dx_pix, hri_corr_dy_pix
  PRINT, 'Estimated HRI WCS correction, x,y arcsec: ', hri_corr_x_arcsec, hri_corr_y_arcsec
  PRINT, 'FSI pixels resampled onto HRI crop grid: ', nvalid_total, ' / ', LONG(nx)*LONG(ny)
  PRINT, 'Wrote offset-check GIF: ', out_gif
  PRINT, 'GIF frames: HRI crop reference, shifted FSI-on-HRI crop.'
END

FUNCTION eui_hri_fsi__sxpar_str, header, keys, FOUND=found
  COMPILE_OPT idl2
  found = 0B
  FOR i = 0L, N_ELEMENTS(keys)-1L DO BEGIN
    v = SXPAR(header, keys[i], COUNT=count)
    IF count GT 0 THEN BEGIN
      found = 1B
      RETURN, STRTRIM(v, 2)
    ENDIF
  ENDFOR
  RETURN, ''
END

FUNCTION eui_hri_fsi__sxpar_dbl, header, keys, FOUND=found
  COMPILE_OPT idl2
  found = 0B
  FOR i = 0L, N_ELEMENTS(keys)-1L DO BEGIN
    v = SXPAR(header, keys[i], COUNT=count)
    IF count GT 0 THEN BEGIN
      found = 1B
      RETURN, DOUBLE(v)
    ENDIF
  ENDFOR
  RETURN, !VALUES.D_NAN
END

FUNCTION eui_hri_fsi__index_to_header, index0, image, file
  COMPILE_OPT idl2
  IF eui_hri_fsi__has_routine('struct2fitshead') THEN BEGIN
    CATCH, err
    IF err EQ 0 THEN BEGIN
      header = STRUCT2FITSHEAD(index0, image)
      CATCH, /CANCEL
      RETURN, header
    ENDIF ELSE CATCH, /CANCEL
  ENDIF

  IF eui_hri_fsi__has_routine('headfits') THEN BEGIN
    CATCH, err2
    IF err2 EQ 0 THEN BEGIN
      header = HEADFITS(file)
      CATCH, /CANCEL
      RETURN, header
    ENDIF ELSE CATCH, /CANCEL
  ENDIF
  MESSAGE, 'Could not build FITS header from EUI_READFITS index.'
END

PRO eui_hri_fsi__read_eui, file, image, header, VERBOSE=verbose
  COMPILE_OPT idl2
  IF NOT eui_hri_fsi__has_routine('eui_readfits') THEN $
      MESSAGE, 'EUI_READFITS is required but was not found on the IDL path.'
  IF KEYWORD_SET(verbose) THEN PRINT, 'Reading EUI with EUI_READFITS: ', file
  EUI_READFITS, file, index, cube, QUIET=(NOT KEYWORD_SET(verbose))
  dims = SIZE(cube, /DIMENSIONS)
  IF N_ELEMENTS(dims) EQ 3 THEN image = cube[*, *, 0] ELSE image = cube
  IF N_ELEMENTS(index) GT 1 THEN index0 = index[0] ELSE index0 = index
  header = eui_hri_fsi__index_to_header(index0, image, file)
END

FUNCTION eui_hri_fsi__file_time, file
  COMPILE_OPT idl2
  base = FILE_BASENAME(file)
  p = STRPOS(base, '_20')
  IF p LT 0 THEN MESSAGE, 'Could not find timestamp in filename: ' + base
  stamp = STRMID(base, p+1L, 18L)
  yr = STRMID(stamp, 0, 4)
  mo = STRMID(stamp, 4, 2)
  dd = STRMID(stamp, 6, 2)
  hh = STRMID(stamp, 9, 2)
  mm = STRMID(stamp, 11, 2)
  ss = STRMID(stamp, 13, 2)
  ms = STRMID(stamp, 15, 3)
  datestr = yr + '-' + mo + '-' + dd + 'T' + hh + ':' + mm + ':' + ss + '.' + ms
  RETURN, ANYTIM(datestr)
END

FUNCTION eui_hri_fsi__percentile, data, pct
  COMPILE_OPT idl2
  d = DOUBLE(data)
  good = WHERE(FINITE(d), ngood)
  IF ngood LE 0 THEN RETURN, 0.0D0
  vals = d[good]
  vals = vals[SORT(vals)]
  idx = LONG(ROUND((DOUBLE(ngood)-1.0D0) * DOUBLE(pct) / 100.0D0)) > 0L < (ngood-1L)
  RETURN, vals[idx]
END

FUNCTION eui_hri_fsi__unit_to_deg, value, unit
  COMPILE_OPT idl2
  u = STRLOWCASE(STRTRIM(unit, 2))
  CASE u OF
    'arcsec': RETURN, DOUBLE(value) / 3600.0D0
    'arcmin': RETURN, DOUBLE(value) / 60.0D0
    'degree': RETURN, DOUBLE(value)
    'degrees': RETURN, DOUBLE(value)
    'deg': RETURN, DOUBLE(value)
    'rad': RETURN, DOUBLE(value) * 180.0D0 / !DPI
    ELSE: MESSAGE, 'Unsupported CUNIT value: ' + unit
  ENDCASE
END

FUNCTION eui_hri_fsi__deg_to_unit, value, unit
  COMPILE_OPT idl2
  u = STRLOWCASE(STRTRIM(unit, 2))
  CASE u OF
    'arcsec': RETURN, DOUBLE(value) * 3600.0D0
    'arcmin': RETURN, DOUBLE(value) * 60.0D0
    'degree': RETURN, DOUBLE(value)
    'degrees': RETURN, DOUBLE(value)
    'deg': RETURN, DOUBLE(value)
    'rad': RETURN, DOUBLE(value) * !DPI / 180.0D0
    ELSE: MESSAGE, 'Unsupported CUNIT value: ' + unit
  ENDCASE
END

FUNCTION eui_hri_fsi__coord_to_target_units, coord, hdr_from, hdr_to
  COMPILE_OPT idl2
  u1_from = eui_hri_fsi__sxpar_str(hdr_from, ['CUNIT1'], FOUND=f1)
  u2_from = eui_hri_fsi__sxpar_str(hdr_from, ['CUNIT2'], FOUND=f2)
  u1_to = eui_hri_fsi__sxpar_str(hdr_to, ['CUNIT1'], FOUND=t1)
  u2_to = eui_hri_fsi__sxpar_str(hdr_to, ['CUNIT2'], FOUND=t2)
  IF (NOT f1) OR (NOT f2) OR (NOT t1) OR (NOT t2) THEN $
      MESSAGE, 'Missing CUNIT keywords; cannot convert WCS coordinates safely.'
  out = DOUBLE(coord)
  ncoord = N_ELEMENTS(out) / 2L
  FOR ii = 0L, ncoord-1L DO BEGIN
    out[0, ii] = eui_hri_fsi__deg_to_unit(eui_hri_fsi__unit_to_deg(coord[0, ii], u1_from), u1_to)
    out[1, ii] = eui_hri_fsi__deg_to_unit(eui_hri_fsi__unit_to_deg(coord[1, ii], u2_from), u2_to)
  ENDFOR
  RETURN, out
END

PRO eui_hri_fsi__nearest_pair, hri_files, fsi_files, hri_i, fsi_i, dt_sec, $
                              HRI_INDEX=hri_index, FSI_INDEX=fsi_index, $
                              TARGET_TIME=target_time
  COMPILE_OPT idl2
  nh = N_ELEMENTS(hri_files)
  nf = N_ELEMENTS(fsi_files)
  IF eui_hri_fsi__has_routine('n_name2date') THEN BEGIN
    hri_date = N_NAME2DATE(hri_files)
    fsi_date = N_NAME2DATE(fsi_files)
  ENDIF ELSE BEGIN
    hri_date = STRARR(nh)
    fsi_date = STRARR(nf)
    FOR i = 0L, nh-1L DO hri_date[i] = ANYTIM(eui_hri_fsi__file_time(hri_files[i]), /STIME)
    FOR j = 0L, nf-1L DO fsi_date[j] = ANYTIM(eui_hri_fsi__file_time(fsi_files[j]), /STIME)
  ENDELSE
  hri_t = DBLARR(nh)
  fsi_t = DBLARR(nf)
  FOR i = 0L, nh-1L DO hri_t[i] = ANYTIM(hri_date[i])
  FOR j = 0L, nf-1L DO fsi_t[j] = ANYTIM(fsi_date[j])

  IF N_ELEMENTS(hri_index) GT 0 THEN BEGIN
    hri_i = LONG(hri_index) > 0L < (nh-1L)
    IF eui_hri_fsi__has_routine('nnearest_frame') THEN BEGIN
      fsi_i = NNEAREST_FRAME(fsi_date, hri_date[hri_i])
    ENDIF ELSE BEGIN
      mindiff = MIN(ABS(fsi_t - hri_t[hri_i]), fsi_i)
    ENDELSE
  ENDIF ELSE IF N_ELEMENTS(fsi_index) GT 0 THEN BEGIN
    fsi_i = LONG(fsi_index) > 0L < (nf-1L)
    IF eui_hri_fsi__has_routine('nnearest_frame') THEN BEGIN
      hri_i = NNEAREST_FRAME(hri_date, fsi_date[fsi_i])
    ENDIF ELSE BEGIN
      mindiff = MIN(ABS(hri_t - fsi_t[fsi_i]), hri_i)
    ENDELSE
  ENDIF ELSE IF N_ELEMENTS(target_time) GT 0 THEN BEGIN
    IF eui_hri_fsi__has_routine('nnearest_frame') THEN BEGIN
      hri_i = NNEAREST_FRAME(hri_date, target_time)
      fsi_i = NNEAREST_FRAME(fsi_date, target_time)
    ENDIF ELSE BEGIN
      tt = ANYTIM(target_time)
      mindiff = MIN(ABS(hri_t - tt), hri_i)
      mindiff = MIN(ABS(fsi_t - tt), fsi_i)
    ENDELSE
  ENDIF ELSE BEGIN
    best = 1.0D99
    hri_i = 0L
    fsi_i = 0L
    FOR i = 0L, nh-1L DO BEGIN
      IF eui_hri_fsi__has_routine('nnearest_frame') THEN BEGIN
        j = NNEAREST_FRAME(fsi_date, hri_date[i])
      ENDIF ELSE BEGIN
        mindiff = MIN(ABS(fsi_t - hri_t[i]), j)
      ENDELSE
      dt = ABS(fsi_t[j] - hri_t[i])
      IF dt LT best THEN BEGIN
        best = dt
        hri_i = i
        fsi_i = j
      ENDIF
    ENDFOR
  ENDELSE
  dt_sec = hri_t[hri_i] - fsi_t[fsi_i]
END

PRO eui_hri_fsi__cut_fsi_from_hri_wcs, hri_img, hri_hdr, fsi_img, fsi_hdr, $
                                    out_hri, out_fsi, fsi_crop, OUT_SIZE=out_size, $
                                    PAD=pad, VERBOSE=verbose
  COMPILE_OPT idl2
  IF NOT eui_hri_fsi__has_routine('fitshead2wcs') THEN MESSAGE, 'FITSHEAD2WCS is required.'
  IF NOT eui_hri_fsi__has_routine('wcs_get_coord') THEN MESSAGE, 'WCS_GET_COORD is required.'
  IF NOT eui_hri_fsi__has_routine('wcs_get_pixel') THEN MESSAGE, 'WCS_GET_PIXEL is required.'

  hdim = SIZE(hri_img, /DIMENSIONS)
  fdim = SIZE(fsi_img, /DIMENSIONS)
  hnx = LONG(hdim[0])
  hny = LONG(hdim[1])
  fnx = LONG(fdim[0])
  fny = LONG(fdim[1])
  IF N_ELEMENTS(out_size) EQ 0 THEN out_size = 1024L
  IF N_ELEMENTS(pad) EQ 0 THEN pad = 10.0D0
  scale = MIN([DOUBLE(out_size)/DOUBLE(hnx), DOUBLE(out_size)/DOUBLE(hny), 1.0D0])
  onx = LONG(ROUND(DOUBLE(hnx) * scale)) > 1L
  ony = LONG(ROUND(DOUBLE(hny) * scale)) > 1L

  wcs_hri = FITSHEAD2WCS(hri_hdr)
  wcs_fsi = FITSHEAD2WCS(fsi_hdr)

  corners = DBLARR(2, 4)
  corners[*, 0] = [0.0D0, 0.0D0]
  corners[*, 1] = [DOUBLE(hnx-1L), 0.0D0]
  corners[*, 2] = [DOUBLE(hnx-1L), DOUBLE(hny-1L)]
  corners[*, 3] = [0.0D0, DOUBLE(hny-1L)]
  c_hpc = WCS_GET_COORD(wcs_hri, corners)
  c_hpc = eui_hri_fsi__coord_to_target_units(c_hpc, hri_hdr, fsi_hdr)
  c_fsi = WCS_GET_PIXEL(wcs_fsi, c_hpc)
  x0_nom = FLOOR(MIN(c_fsi[0, *]))
  x1_nom = CEIL(MAX(c_fsi[0, *]))
  y0_nom = FLOOR(MIN(c_fsi[1, *]))
  y1_nom = CEIL(MAX(c_fsi[1, *]))
  x0 = LONG(x0_nom - pad) > 0L < (fnx-1L)
  x1 = LONG(x1_nom + pad) > 0L < (fnx-1L)
  y0 = LONG(y0_nom - pad) > 0L < (fny-1L)
  y1 = LONG(y1_nom + pad) > 0L < (fny-1L)
  fsi_crop = [x0, y0, x1, y1]

  IF KEYWORD_SET(verbose) THEN BEGIN
    PRINT, 'Projected HRI corners in FSI pixels:'
    PRINT, c_fsi
    PRINT, 'FSI crop before padding [x0,y0,x1,y1] = ', x0_nom, y0_nom, x1_nom, y1_nom
    PRINT, 'FSI crop padding in FSI pixels = ', pad
    PRINT, 'FSI crop [x0,y0,x1,y1] = ', fsi_crop
  ENDIF

  out_hri = CONGRID(DOUBLE(hri_img), onx, ony, CUBIC=-0.5)

  ; Build the FSI comparison frame on the displayed HRI pixel grid.  This is
  ; the important step for the HRI/FSI roll difference: each output pixel is
  ; first interpreted as an HRI pixel, converted to helioprojective WCS, then
  ; projected into the FSI image and interpolated there.  The PC/CROTA terms in
  ; both FITS headers are therefore used by the SSW WCS routines.
  fsi_d = DOUBLE(fsi_img)
  fgood = WHERE(FINITE(fsi_d), nfgood)
  IF nfgood GT 0 THEN ffill = MIN(fsi_d[fgood]) ELSE ffill = 0.0D0
  out_fsi = DBLARR(onx, ony) + ffill
  hxrow = (DINDGEN(onx) + 0.5D0) / scale - 0.5D0
  pix = DBLARR(2, onx)
  FOR ix = 0L, onx-1L DO pix[0, ix] = hxrow[ix]
  nvalid_total = 0L

  FOR iy = 0L, ony-1L DO BEGIN
    hy = (DOUBLE(iy) + 0.5D0) / scale - 0.5D0
    FOR ix = 0L, onx-1L DO pix[1, ix] = hy
    hpc = WCS_GET_COORD(wcs_hri, pix)
    hpc = eui_hri_fsi__coord_to_target_units(hpc, hri_hdr, fsi_hdr)
    fp = WCS_GET_PIXEL(wcs_fsi, hpc)
    fx = REFORM(fp[0, *])
    fy = REFORM(fp[1, *])
    valid = WHERE(FINITE(fx) AND FINITE(fy) AND $
                  (fx GE 0.0D0) AND (fx LE DOUBLE(fnx-1L)) AND $
                  (fy GE 0.0D0) AND (fy LE DOUBLE(fny-1L)), nvalid)
    IF nvalid GT 0 THEN BEGIN
      row = DBLARR(onx) + ffill
      row[valid] = INTERPOLATE(fsi_d, fx[valid], fy[valid])
      out_fsi[*, iy] = row
      nvalid_total = nvalid_total + LONG(nvalid)
    ENDIF
  ENDFOR
  IF KEYWORD_SET(verbose) THEN PRINT, 'FSI pixels resampled onto HRI grid: ', $
      nvalid_total, ' / ', LONG(onx)*LONG(ony)
END

PRO eui_hri_fsi__write_frame, out_gif, img, FIRST=first, DRANGE=drange, $
                              DELAY_TIME=delay_time
  COMPILE_OPT idl2
  IF N_ELEMENTS(delay_time) EQ 0 THEN delay_time = 100
  loadct, 0
  window, 0, xs=600, ys=600
  IF N_ELEMENTS(drange) EQ 2 THEN BEGIN
    tvscl, congrid(img, 600, 600, cubic=-0.5) > drange[0] < drange[1]
  ENDIF ELSE BEGIN
    tvscl, congrid(img, 600, 600, cubic=-0.5)
  ENDELSE
  im = tvrd()
  WRITE_GIF, out_gif, im, DELAY_TIME=delay_time, /MULTIPLE, REPEAT_COUNT=0
END

PRO eui_hri_fsi__print_wcs_diagnostics, hri_img, hri_hdr, fsi_img, fsi_hdr, fsi_crop
  COMPILE_OPT idl2
  hdim = SIZE(hri_img, /DIMENSIONS)
  fdim = SIZE(fsi_img, /DIMENSIONS)
  hnx = LONG(hdim[0]) & hny = LONG(hdim[1])
  fnx = LONG(fdim[0]) & fny = LONG(fdim[1])
  hcd1 = eui_hri_fsi__sxpar_dbl(hri_hdr, ['CDELT1'], FOUND=hf1)
  hcd2 = eui_hri_fsi__sxpar_dbl(hri_hdr, ['CDELT2'], FOUND=hf2)
  fcd1 = eui_hri_fsi__sxpar_dbl(fsi_hdr, ['CDELT1'], FOUND=ff1)
  fcd2 = eui_hri_fsi__sxpar_dbl(fsi_hdr, ['CDELT2'], FOUND=ff2)
  hc1 = eui_hri_fsi__sxpar_str(hri_hdr, ['CUNIT1'], FOUND=hcu1)
  hc2 = eui_hri_fsi__sxpar_str(hri_hdr, ['CUNIT2'], FOUND=hcu2)
  fc1 = eui_hri_fsi__sxpar_str(fsi_hdr, ['CUNIT1'], FOUND=fcu1)
  fc2 = eui_hri_fsi__sxpar_str(fsi_hdr, ['CUNIT2'], FOUND=fcu2)
  IF hf1 AND hcu1 THEN hscale1 = ABS(eui_hri_fsi__unit_to_deg(hcd1, hc1)) * 3600.0D0 ELSE hscale1 = !VALUES.D_NAN
  IF hf2 AND hcu2 THEN hscale2 = ABS(eui_hri_fsi__unit_to_deg(hcd2, hc2)) * 3600.0D0 ELSE hscale2 = !VALUES.D_NAN
  IF ff1 AND fcu1 THEN fscale1 = ABS(eui_hri_fsi__unit_to_deg(fcd1, fc1)) * 3600.0D0 ELSE fscale1 = !VALUES.D_NAN
  IF ff2 AND fcu2 THEN fscale2 = ABS(eui_hri_fsi__unit_to_deg(fcd2, fc2)) * 3600.0D0 ELSE fscale2 = !VALUES.D_NAN

  PRINT, '--- HRI/FSI WCS pointing diagnostics ---'
  PRINT, 'HRI image size nx,ny: ', hnx, hny
  PRINT, 'FSI image size nx,ny: ', fnx, fny
  PRINT, 'HRI CDELT arcsec/pix x,y: ', hscale1, hscale2
  PRINT, 'FSI CDELT arcsec/pix x,y: ', fscale1, fscale2
  PRINT, 'HRI nominal angular FOV arcsec x,y: ', hscale1*hnx, hscale2*hny
  PRINT, 'FSI crop size pix x,y: ', LONG(fsi_crop[2]-fsi_crop[0]+1L), LONG(fsi_crop[3]-fsi_crop[1]+1L)
  PRINT, 'FSI crop angular FOV arcsec x,y: ', fscale1*DOUBLE(fsi_crop[2]-fsi_crop[0]+1L), $
                                        fscale2*DOUBLE(fsi_crop[3]-fsi_crop[1]+1L)
  PRINT, 'HRI RSUN_OBS, RSUN_REF, DSUN_OBS: ', $
    eui_hri_fsi__sxpar_dbl(hri_hdr, ['RSUN_OBS'], FOUND=t1), $
    eui_hri_fsi__sxpar_dbl(hri_hdr, ['RSUN_REF'], FOUND=t2), $
    eui_hri_fsi__sxpar_dbl(hri_hdr, ['DSUN_OBS'], FOUND=t3)
  PRINT, 'FSI RSUN_OBS, RSUN_REF, DSUN_OBS: ', $
    eui_hri_fsi__sxpar_dbl(fsi_hdr, ['RSUN_OBS'], FOUND=t4), $
    eui_hri_fsi__sxpar_dbl(fsi_hdr, ['RSUN_REF'], FOUND=t5), $
    eui_hri_fsi__sxpar_dbl(fsi_hdr, ['DSUN_OBS'], FOUND=t6)
  PRINT, 'HRI HGLN_OBS,HGLT_OBS: ', $
    eui_hri_fsi__sxpar_dbl(hri_hdr, ['HGLN_OBS', 'HGLN-OBS'], FOUND=t7), $
    eui_hri_fsi__sxpar_dbl(hri_hdr, ['HGLT_OBS', 'HGLT-OBS'], FOUND=t8)
  PRINT, 'FSI HGLN_OBS,HGLT_OBS: ', $
    eui_hri_fsi__sxpar_dbl(fsi_hdr, ['HGLN_OBS', 'HGLN-OBS'], FOUND=t9), $
    eui_hri_fsi__sxpar_dbl(fsi_hdr, ['HGLT_OBS', 'HGLT-OBS'], FOUND=t10)
  PRINT, 'HRI CRPIX1,CRPIX2,CRVAL1,CRVAL2: ', $
    eui_hri_fsi__sxpar_dbl(hri_hdr, ['CRPIX1'], FOUND=t11), $
    eui_hri_fsi__sxpar_dbl(hri_hdr, ['CRPIX2'], FOUND=t12), $
    eui_hri_fsi__sxpar_dbl(hri_hdr, ['CRVAL1'], FOUND=t13), $
    eui_hri_fsi__sxpar_dbl(hri_hdr, ['CRVAL2'], FOUND=t14)
  PRINT, 'FSI CRPIX1,CRPIX2,CRVAL1,CRVAL2: ', $
    eui_hri_fsi__sxpar_dbl(fsi_hdr, ['CRPIX1'], FOUND=t15), $
    eui_hri_fsi__sxpar_dbl(fsi_hdr, ['CRPIX2'], FOUND=t16), $
    eui_hri_fsi__sxpar_dbl(fsi_hdr, ['CRVAL1'], FOUND=t17), $
    eui_hri_fsi__sxpar_dbl(fsi_hdr, ['CRVAL2'], FOUND=t18)
  PRINT, '----------------------------------------'
END

PRO eui_hri_fsi_pointing_gif, FITS_DIR=fits_dir, OUT_GIF=out_gif, $
                              HRI_FILE=hri_file, FSI_FILE=fsi_file, $
                              HRI_INDEX=hri_index, FSI_INDEX=fsi_index, $
                              TARGET_TIME=target_time, OUT_SIZE=out_size, $
                              PAD_PIX=pad_pix, $
                              HRI_DRANGE=hri_drange, FSI_DRANGE=fsi_drange, $
                              RESULTS=results, VERBOSE=verbose, DEBUG_TV=debug_tv
  COMPILE_OPT idl2
  IF N_ELEMENTS(fits_dir) EQ 0 THEN BEGIN
    IF N_ELEMENTS(hri_file) GT 0 THEN fits_dir = FILE_DIRNAME(hri_file) ELSE $ 
      MESSAGE, 'Supply FITS_DIR or both HRI_FILE and FSI_FILE.'
  ENDIF
  IF N_ELEMENTS(out_size) EQ 0 THEN out_size = 1024L
  IF N_ELEMENTS(pad_pix) EQ 0 THEN pad_pix = 0.0D0

  IF (N_ELEMENTS(hri_file) EQ 0) OR (N_ELEMENTS(fsi_file) EQ 0) THEN BEGIN
    hri_files = FILE_SEARCH(fits_dir + '\solo_L2_eui-hrieuv174-image_*fits')
    fsi_files = FILE_SEARCH(fits_dir + '\solo_L2_eui-fsi174-image_*fits')
    hri_files = hri_files[SORT(hri_files)]
    fsi_files = fsi_files[SORT(fsi_files)]
    IF (N_ELEMENTS(hri_files) EQ 1) AND (STRLEN(hri_files[0]) EQ 0) THEN MESSAGE, 'No HRI 174 FITS files found.'
    IF (N_ELEMENTS(fsi_files) EQ 1) AND (STRLEN(fsi_files[0]) EQ 0) THEN MESSAGE, 'No FSI 174 FITS files found.'

    ; Interactive default: list FSI frames and let the user choose the
    ; full-Sun context image.  The nearest HRI frame is then selected from
    ; that FSI timestamp.  Supplying FSI_INDEX, FSI_FILE, HRI_INDEX, or
    ; TARGET_TIME bypasses this prompt.
    IF (N_ELEMENTS(fsi_file) EQ 0) AND (N_ELEMENTS(fsi_index) EQ 0) AND $
       (N_ELEMENTS(hri_index) EQ 0) AND (N_ELEMENTS(target_time) EQ 0) THEN BEGIN
      IF eui_hri_fsi__has_routine('n_name2date') THEN BEGIN
        fsi_date_list = N_NAME2DATE(fsi_files)
      ENDIF ELSE BEGIN
        fsi_date_list = STRARR(N_ELEMENTS(fsi_files))
        FOR kk = 0L, N_ELEMENTS(fsi_files)-1L DO $
            fsi_date_list[kk] = ANYTIM(eui_hri_fsi__file_time(fsi_files[kk]), /STIME)
      ENDELSE
      PRINT, 'Available EUI/FSI 174 files:'
      FOR kk = 0L, N_ELEMENTS(fsi_files)-1L DO BEGIN
        PRINT, kk, '  ', fsi_date_list[kk], '  ', FILE_BASENAME(fsi_files[kk])
      ENDFOR
      PRINT, 'Enter FSI index to use: '
      chosen_fsi = 0L
      READ, chosen_fsi
      fsi_index = LONG(chosen_fsi) > 0L < (N_ELEMENTS(fsi_files)-1L)
      PRINT, 'Selected FSI index: ', fsi_index
    ENDIF

    eui_hri_fsi__nearest_pair, hri_files, fsi_files, hi, fi, dt_sec, $
      HRI_INDEX=hri_index, FSI_INDEX=fsi_index, TARGET_TIME=target_time
    IF N_ELEMENTS(hri_file) EQ 0 THEN hri_file = hri_files[hi]
    IF N_ELEMENTS(fsi_file) EQ 0 THEN fsi_file = fsi_files[fi]
  ENDIF ELSE BEGIN
    dt_sec = eui_hri_fsi__file_time(hri_file) - eui_hri_fsi__file_time(fsi_file)
  ENDELSE

  IF N_ELEMENTS(out_gif) EQ 0 THEN BEGIN
    tag = FILE_BASENAME(hri_file, '.fits')
    out_dir = FILE_DIRNAME(hri_file)
    out_gif = out_dir + '\hri_fsi_pointing_' + STRMID(tag, STRPOS(tag, '_202')+1L, 18L) + '.gif'
  ENDIF

  eui_hri_fsi__read_eui, hri_file, hri_img, hri_hdr, VERBOSE=verbose
  eui_hri_fsi__read_eui, fsi_file, fsi_img, fsi_hdr, VERBOSE=verbose

  eui_hri_fsi__cut_fsi_from_hri_wcs, hri_img, hri_hdr, fsi_img, fsi_hdr, $
    hri_out, fsi_out, fsi_crop, OUT_SIZE=out_size, PAD=pad_pix, VERBOSE=verbose
  IF KEYWORD_SET(verbose) THEN $
      eui_hri_fsi__print_wcs_diagnostics, hri_img, hri_hdr, fsi_img, fsi_hdr, fsi_crop

  IF KEYWORD_SET(debug_tv) THEN BEGIN
    hd = SIZE(hri_out, /DIMENSIONS)
    fd = SIZE(fsi_out, /DIMENSIONS)
    dhri = DOUBLE(hri_out)
    dfsi = DOUBLE(fsi_out)
    hgood = WHERE(FINITE(dhri), nhgood)
    fgood = WHERE(FINITE(dfsi), nfgood)
    PRINT, 'DEBUG_TV: HRI output size nx,ny = ', LONG(hd[0]), LONG(hd[1])
    IF nhgood GT 0 THEN PRINT, 'DEBUG_TV: HRI output min,max = ', MIN(dhri[hgood]), MAX(dhri[hgood])
    PRINT, 'DEBUG_TV: FSI crop output size nx,ny = ', LONG(fd[0]), LONG(fd[1])
    IF nfgood GT 0 THEN PRINT, 'DEBUG_TV: FSI crop output min,max = ', MIN(dfsi[fgood]), MAX(dfsi[fgood])
    PRINT, 'DEBUG_TV: stopped before display/GIF writing.'
    PRINT, 'DEBUG_TV: useful variables include hri_img, fsi_img, hri_out, fsi_out, hri_hdr, fsi_hdr, fsi_crop.'
    PRINT, 'DEBUG_TV: example manual display commands:'
    PRINT, '  window,0,xs=1024,ys=1024 & tvscl,hri_out'
    PRINT, '  window,1,xs=1024,ys=1024 & tvscl,fsi_out'
    STOP
  ENDIF

  IF N_ELEMENTS(hri_drange) EQ 2 THEN BEGIN
    hri_drange_use = DOUBLE(hri_drange)
  ENDIF ELSE BEGIN
    hri_drange_use = [eui_hri_fsi__percentile(hri_out, 1.0D0), $
                      eui_hri_fsi__percentile(hri_out, 99.5D0)]
  ENDELSE
  IF N_ELEMENTS(fsi_drange) EQ 2 THEN BEGIN
    fsi_drange_use = DOUBLE(fsi_drange)
  ENDIF ELSE BEGIN
    fsi_drange_use = [eui_hri_fsi__percentile(fsi_out, 1.0D0), $
                      eui_hri_fsi__percentile(fsi_out, 99.5D0)]
  ENDELSE
  IF hri_drange_use[1] LE hri_drange_use[0] THEN hri_drange_use[1] = hri_drange_use[0] + 1.0D0
  IF fsi_drange_use[1] LE fsi_drange_use[0] THEN fsi_drange_use[1] = fsi_drange_use[0] + 1.0D0
  IF KEYWORD_SET(verbose) THEN BEGIN
    PRINT, 'HRI GIF display range: ', hri_drange_use
    PRINT, 'FSI GIF display range: ', fsi_drange_use
  ENDIF

  IF FILE_TEST(out_gif) THEN BEGIN
    CATCH, delerr
    IF delerr EQ 0 THEN BEGIN
      FILE_DELETE, out_gif
      CATCH, /CANCEL
    ENDIF ELSE BEGIN
      CATCH, /CANCEL
      PRINT, 'Warning: could not delete existing GIF before writing: ', out_gif
    ENDELSE
  ENDIF

  delay_time = 80
  eui_hri_fsi__write_frame, out_gif, hri_out, DRANGE=hri_drange_use, $
    DELAY_TIME=delay_time
  eui_hri_fsi__write_frame, out_gif, fsi_out, DRANGE=fsi_drange_use, $
    DELAY_TIME=delay_time
  WRITE_GIF, out_gif, /CLOSE

  results = {hri_file:STRTRIM(hri_file, 2), fsi_file:STRTRIM(fsi_file, 2), $
             out_gif:STRTRIM(out_gif, 2), dt_sec:DOUBLE(dt_sec), $
             fsi_crop_x0:LONG(fsi_crop[0]), fsi_crop_y0:LONG(fsi_crop[1]), $
             fsi_crop_x1:LONG(fsi_crop[2]), fsi_crop_y1:LONG(fsi_crop[3])}
  PRINT, 'HRI file: ', hri_file
  PRINT, 'FSI file: ', fsi_file
  PRINT, 'HRI - FSI time difference (s): ', DOUBLE(dt_sec)
  PRINT, 'FSI crop [x0,y0,x1,y1]: ', fsi_crop
  PRINT, 'Wrote GIF: ', out_gif
END

PRO eui_hri_fsi_crop_gif, FITS_DIR=fits_dir, OUT_GIF=out_gif, $
                           HRI_FILE=hri_file, FSI_FILE=fsi_file, $
                           HRI_INDEX=hri_index, FSI_INDEX=fsi_index, $
                           TARGET_TIME=target_time, CROP_EUI=crop_eui, $
                           HRI_DRANGE=hri_drange, FSI_DRANGE=fsi_drange, $
                           RESULTS=results, VERBOSE=verbose
  COMPILE_OPT idl2
  IF N_ELEMENTS(fits_dir) EQ 0 THEN BEGIN
    IF N_ELEMENTS(hri_file) GT 0 THEN fits_dir = FILE_DIRNAME(hri_file) ELSE $ 
      MESSAGE, 'Supply FITS_DIR or both HRI_FILE and FSI_FILE.'
  ENDIF
  IF N_ELEMENTS(crop_eui) NE 4 THEN MESSAGE, $ 
    'CROP_EUI=[x0,y0,x1,y1] is required.'

  IF (N_ELEMENTS(hri_file) EQ 0) OR (N_ELEMENTS(fsi_file) EQ 0) THEN BEGIN
    hri_files = FILE_SEARCH(fits_dir + '\solo_L2_eui-hrieuv174-image_*fits')
    fsi_files = FILE_SEARCH(fits_dir + '\solo_L2_eui-fsi174-image_*fits')
    hri_files = hri_files[SORT(hri_files)]
    fsi_files = fsi_files[SORT(fsi_files)]
    IF (N_ELEMENTS(hri_files) EQ 1) AND (STRLEN(hri_files[0]) EQ 0) THEN MESSAGE, 'No HRI 174 FITS files found.'
    IF (N_ELEMENTS(fsi_files) EQ 1) AND (STRLEN(fsi_files[0]) EQ 0) THEN MESSAGE, 'No FSI 174 FITS files found.'
    eui_hri_fsi__nearest_pair, hri_files, fsi_files, hi, fi, dt_sec, $
      HRI_INDEX=hri_index, FSI_INDEX=fsi_index, TARGET_TIME=target_time
    IF N_ELEMENTS(hri_file) EQ 0 THEN hri_file = hri_files[hi]
    IF N_ELEMENTS(fsi_file) EQ 0 THEN fsi_file = fsi_files[fi]
  ENDIF ELSE BEGIN
    dt_sec = eui_hri_fsi__file_time(hri_file) - eui_hri_fsi__file_time(fsi_file)
  ENDELSE

  eui_hri_fsi__read_eui, hri_file, hri_img, hri_hdr, VERBOSE=verbose
  eui_hri_fsi__read_eui, fsi_file, fsi_img, fsi_hdr, VERBOSE=verbose

  hdim = SIZE(hri_img, /DIMENSIONS)
  fdim = SIZE(fsi_img, /DIMENSIONS)
  hnx = LONG(hdim[0]) & hny = LONG(hdim[1])
  fnx = LONG(fdim[0]) & fny = LONG(fdim[1])
  x0 = LONG(crop_eui[0]) > 0L < (hnx-1L)
  y0 = LONG(crop_eui[1]) > 0L < (hny-1L)
  x1 = LONG(crop_eui[2]) > 0L < (hnx-1L)
  y1 = LONG(crop_eui[3]) > 0L < (hny-1L)
  IF x1 LT x0 THEN BEGIN
    tmp = x0 & x0 = x1 & x1 = tmp
  ENDIF
  IF y1 LT y0 THEN BEGIN
    tmp = y0 & y0 = y1 & y1 = tmp
  ENDIF
  nx = x1 - x0 + 1L
  ny = y1 - y0 + 1L

  wcs_hri = FITSHEAD2WCS(hri_hdr)
  wcs_fsi = FITSHEAD2WCS(fsi_hdr)
  hri_cut = DOUBLE(hri_img[x0:x1, y0:y1])
  fsi_cut = DBLARR(nx, ny)
  fsi_d = DOUBLE(fsi_img)
  fgood = WHERE(FINITE(fsi_d), nfgood)
  IF nfgood GT 0 THEN ffill = MIN(fsi_d[fgood]) ELSE ffill = 0.0D0
  fsi_cut[*, *] = ffill

  hxrow = DINDGEN(nx) + DOUBLE(x0)
  pix = DBLARR(2, nx)
  FOR ix = 0L, nx-1L DO pix[0, ix] = hxrow[ix]
  nvalid_total = 0L
  fsi_x_min = 1.0D99 & fsi_x_max = -1.0D99
  fsi_y_min = 1.0D99 & fsi_y_max = -1.0D99

  FOR iy = 0L, ny-1L DO BEGIN
    hy = DOUBLE(y0 + iy)
    FOR ix = 0L, nx-1L DO pix[1, ix] = hy
    hpc = WCS_GET_COORD(wcs_hri, pix)
    hpc = eui_hri_fsi__coord_to_target_units(hpc, hri_hdr, fsi_hdr)
    fp = WCS_GET_PIXEL(wcs_fsi, hpc)
    fx = REFORM(fp[0, *])
    fy = REFORM(fp[1, *])
    valid = WHERE(FINITE(fx) AND FINITE(fy) AND $
                  (fx GE 0.0D0) AND (fx LE DOUBLE(fnx-1L)) AND $
                  (fy GE 0.0D0) AND (fy LE DOUBLE(fny-1L)), nvalid)
    IF nvalid GT 0 THEN BEGIN
      row = DBLARR(nx) + ffill
      row[valid] = INTERPOLATE(fsi_d, fx[valid], fy[valid])
      fsi_cut[*, iy] = row
      nvalid_total = nvalid_total + LONG(nvalid)
      fsi_x_min = fsi_x_min < MIN(fx[valid])
      fsi_x_max = fsi_x_max > MAX(fx[valid])
      fsi_y_min = fsi_y_min < MIN(fy[valid])
      fsi_y_max = fsi_y_max > MAX(fy[valid])
    ENDIF
  ENDFOR

  IF N_ELEMENTS(hri_drange) EQ 2 THEN BEGIN
    hri_drange_use = DOUBLE(hri_drange)
  ENDIF ELSE BEGIN
    hri_drange_use = [eui_hri_fsi__percentile(hri_cut, 1.0D0), $
                      eui_hri_fsi__percentile(hri_cut, 99.5D0)]
  ENDELSE
  IF N_ELEMENTS(fsi_drange) EQ 2 THEN BEGIN
    fsi_drange_use = DOUBLE(fsi_drange)
  ENDIF ELSE BEGIN
    fsi_drange_use = [eui_hri_fsi__percentile(fsi_cut, 1.0D0), $
                      eui_hri_fsi__percentile(fsi_cut, 99.5D0)]
  ENDELSE
  IF hri_drange_use[1] LE hri_drange_use[0] THEN hri_drange_use[1] = hri_drange_use[0] + 1.0D0
  IF fsi_drange_use[1] LE fsi_drange_use[0] THEN fsi_drange_use[1] = fsi_drange_use[0] + 1.0D0

  IF N_ELEMENTS(out_gif) EQ 0 THEN BEGIN
    tag = FILE_BASENAME(hri_file, '.fits')
    out_gif = FILE_DIRNAME(hri_file, /MARK_DIRECTORY) + 'hri_fsi_crop_' + $
      STRMID(tag, STRPOS(tag, '_202')+1L, 18L) + '.gif'
  ENDIF
  IF FILE_TEST(out_gif) THEN FILE_DELETE, out_gif

  delay_time = 80
  eui_hri_fsi__write_frame, out_gif, hri_cut, DRANGE=hri_drange_use, DELAY_TIME=delay_time
  eui_hri_fsi__write_frame, out_gif, fsi_cut, DRANGE=fsi_drange_use, DELAY_TIME=delay_time
  WRITE_GIF, out_gif, /CLOSE

  IF nvalid_total LE 0L THEN BEGIN
    fsi_x_min = !VALUES.D_NAN & fsi_x_max = !VALUES.D_NAN
    fsi_y_min = !VALUES.D_NAN & fsi_y_max = !VALUES.D_NAN
  ENDIF
  results = {hri_file:STRTRIM(hri_file, 2), fsi_file:STRTRIM(fsi_file, 2), $
             out_gif:STRTRIM(out_gif, 2), dt_sec:DOUBLE(dt_sec), $
             hri_crop_x0:x0, hri_crop_y0:y0, hri_crop_x1:x1, hri_crop_y1:y1, $
             fsi_sample_xmin:fsi_x_min, fsi_sample_xmax:fsi_x_max, $
             fsi_sample_ymin:fsi_y_min, fsi_sample_ymax:fsi_y_max}

  PRINT, 'HRI file: ', hri_file
  PRINT, 'FSI file: ', fsi_file
  PRINT, 'HRI - FSI time difference (s): ', DOUBLE(dt_sec)
  PRINT, 'HRI crop [x0,y0,x1,y1]: ', x0, y0, x1, y1
  PRINT, 'FSI sampled pixel range x: ', fsi_x_min, fsi_x_max
  PRINT, 'FSI sampled pixel range y: ', fsi_y_min, fsi_y_max
  PRINT, 'FSI pixels resampled onto HRI crop grid: ', nvalid_total, ' / ', LONG(nx)*LONG(ny)
  PRINT, 'HRI crop GIF display range: ', hri_drange_use
  PRINT, 'FSI crop GIF display range: ', fsi_drange_use
  PRINT, 'Wrote crop GIF: ', out_gif
END
