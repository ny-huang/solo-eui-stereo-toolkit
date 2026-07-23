;+
; Small interactive crop tools for EUI/AIA stereo work.
;
; Main routines:
;   box = eui_aia_drag_square(image, DRANGE=drange, TITLE=title)
;   eui_aia_select_crops, eui_file, aia_file, CROP_EUI=crop_eui, $
;       CROP_AIA=crop_aia, /TV
;
; Coordinates returned are IDL zero-based pixel/subscript coordinates:
;   [x0, y0, x1, y1]
;
; For Solar Orbiter/HRI 2022-10-29 pointing tests, the default HRI WCS
; correction is the FSI-derived offset:
;   EUI_HPC_X_OFFSET, EUI_HPC_Y_OFFSET default to zero.  For calibrated HRI
;   work, pass the total frame-specific pointing correction explicitly.
; This is applied to the EUI/HRI header CRVAL before projecting the selected
; EUI square to the AIA photospheric crop.
;-

FUNCTION eui_aia_crop__has_routine, name
  COMPILE_OPT idl2
  found = 0B
  CATCH, err
  IF err EQ 0 THEN BEGIN
    found = (ROUTINE_INFO(name, /FUNCTIONS, /SOURCE) NE '') OR $
            (ROUTINE_INFO(name, /PROCEDURES, /SOURCE) NE '')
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

FUNCTION eui_aia_crop__sxpar_str, header, keys, FOUND=found
  COMPILE_OPT idl2
  found = 0B
  FOR i = 0, N_ELEMENTS(keys)-1 DO BEGIN
    v = SXPAR(header, keys[i], COUNT=count)
    IF count GT 0 THEN BEGIN
      found = 1B
      RETURN, STRTRIM(v, 2)
    ENDIF
  ENDFOR
  RETURN, ''
END

FUNCTION eui_aia_crop__sxpar_dbl, header, keys, FOUND=found
  COMPILE_OPT idl2
  found = 0B
  FOR i = 0, N_ELEMENTS(keys)-1 DO BEGIN
    v = SXPAR(header, keys[i], COUNT=count)
    IF count GT 0 THEN BEGIN
      found = 1B
      RETURN, DOUBLE(v)
    ENDIF
  ENDFOR
  RETURN, !VALUES.D_NAN
END

FUNCTION eui_aia_crop__arcsec_to_unit, value, unit
  COMPILE_OPT idl2
  u = STRLOWCASE(STRTRIM(unit, 2))
  CASE 1 OF
    u EQ 'arcsec' OR u EQ 'arcseconds' OR u EQ 'arcsecond': RETURN, DOUBLE(value)
    u EQ 'arcmin' OR u EQ 'arcminutes' OR u EQ 'arcminute': RETURN, DOUBLE(value) / 60.0D0
    u EQ 'deg' OR u EQ 'degree' OR u EQ 'degrees': RETURN, DOUBLE(value) / 3600.0D0
    u EQ 'rad' OR u EQ 'radian' OR u EQ 'radians': RETURN, DOUBLE(value) * !DPI / (180.0D0 * 3600.0D0)
    ELSE: MESSAGE, 'Unsupported WCS angular unit for HRI offset: ' + unit
  ENDCASE
END

PRO eui_aia_crop__addpar, header, key, value
  COMPILE_OPT idl2
  CATCH, err
  IF err EQ 0 THEN BEGIN
    SXADDPAR, header, key, value
    CATCH, /CANCEL
  ENDIF ELSE BEGIN
    CATCH, /CANCEL
    MESSAGE, 'SXADDPAR failed while updating FITS keyword ' + key
  ENDELSE
END

PRO eui_aia_crop__apply_hpc_offset, header, x_arcsec, y_arcsec, VERBOSE=verbose
  COMPILE_OPT idl2
  IF (DOUBLE(x_arcsec) EQ 0.0D0) AND (DOUBLE(y_arcsec) EQ 0.0D0) THEN RETURN
  crval1 = eui_aia_crop__sxpar_dbl(header, ['CRVAL1'], FOUND=c1)
  crval2 = eui_aia_crop__sxpar_dbl(header, ['CRVAL2'], FOUND=c2)
  cunit1 = eui_aia_crop__sxpar_str(header, ['CUNIT1'], FOUND=u1)
  cunit2 = eui_aia_crop__sxpar_str(header, ['CUNIT2'], FOUND=u2)
  IF (NOT c1) OR (NOT c2) OR (NOT u1) OR (NOT u2) THEN $
      MESSAGE, 'Cannot apply EUI/HRI HPC offset: missing CRVAL/CUNIT keywords.'
  eui_aia_crop__addpar, header, 'CRVAL1', crval1 + eui_aia_crop__arcsec_to_unit(x_arcsec, cunit1)
  eui_aia_crop__addpar, header, 'CRVAL2', crval2 + eui_aia_crop__arcsec_to_unit(y_arcsec, cunit2)
  IF KEYWORD_SET(verbose) THEN PRINT, 'Applied EUI/HRI crop WCS offset x,y arcsec: ', DOUBLE(x_arcsec), DOUBLE(y_arcsec)
END

FUNCTION eui_aia_crop__percentile, data, pct
  COMPILE_OPT idl2
  good = WHERE(FINITE(data), ngood)
  IF ngood EQ 0 THEN RETURN, !VALUES.D_NAN
  s = DOUBLE(data[good])
  s = s[SORT(s)]
  IF ngood EQ 1 THEN RETURN, s[0]
  pos = (DOUBLE(pct)/100.0D0) * DOUBLE(ngood-1L)
  i0 = LONG(FLOOR(pos))
  i1 = LONG(CEIL(pos))
  f = pos - DOUBLE(i0)
  RETURN, (1.0D0 - f)*s[i0] + f*s[i1]
END

FUNCTION eui_aia_crop__display, img, DRANGE=drange
  COMPILE_OPT idl2
  d = DOUBLE(img)
  good = WHERE(FINITE(d), ngood)
  IF ngood EQ 0 THEN RETURN, BYTSCL(d)
  IF N_ELEMENTS(drange) EQ 2 THEN BEGIN
    lo = DOUBLE(drange[0])
    hi = DOUBLE(drange[1])
  ENDIF ELSE BEGIN
    lo = eui_aia_crop__percentile(d[good], 1.0D0)
    hi = eui_aia_crop__percentile(d[good], 99.7D0)
  ENDELSE
  IF hi LE lo THEN hi = lo + 1.0D0
  RETURN, BYTSCL(d, MIN=lo, MAX=hi, TOP=239B)
END

FUNCTION eui_aia_crop__view, img, MAX_SIZE=max_size, DRANGE=drange
  COMPILE_OPT idl2
  IF N_ELEMENTS(max_size) EQ 0 THEN max_size = 2048L
  dims = SIZE(img, /DIMENSIONS)
  nx = LONG(dims[0])
  ny = LONG(dims[1])
  scale = DOUBLE(max_size) / DOUBLE(nx > ny)
  outnx = LONG(ROUND(nx * scale)) > 1L
  outny = LONG(ROUND(ny * scale)) > 1L
  disp = CONGRID(eui_aia_crop__display(img, DRANGE=drange), outnx, outny)
  RETURN, {image:disp, nx:outnx, ny:outny, scale_x:DOUBLE(outnx)/DOUBLE(nx), $
           scale_y:DOUBLE(outny)/DOUBLE(ny), orig_nx:nx, orig_ny:ny}
END

FUNCTION eui_aia_crop__index_to_header, index, data, file
  COMPILE_OPT idl2
  IF eui_aia_crop__has_routine('struct2fitshead') THEN BEGIN
    CATCH, err
    IF err EQ 0 THEN BEGIN
      header = STRUCT2FITSHEAD(index, data)
      CATCH, /CANCEL
      RETURN, header
    ENDIF ELSE CATCH, /CANCEL
  ENDIF
  RETURN, HEADFITS(file)
END

PRO eui_aia_crop__read_eui, file, image, header, VERBOSE=verbose
  COMPILE_OPT idl2
  IF eui_aia_crop__has_routine('eui_readfits') THEN BEGIN
    IF KEYWORD_SET(verbose) THEN PRINT, 'Reading EUI with EUI_READFITS: ', file
    EUI_READFITS, file, index, cube, QUIET=(NOT KEYWORD_SET(verbose))
    dims = SIZE(cube, /DIMENSIONS)
    IF N_ELEMENTS(dims) EQ 3 THEN image = cube[*,*,0] ELSE image = cube
    IF N_ELEMENTS(index) GT 1 THEN index0 = index[0] ELSE index0 = index
    header = eui_aia_crop__index_to_header(index0, image, file)
  ENDIF ELSE BEGIN
    MESSAGE, 'EUI_READFITS is required but was not found on the IDL path.'
  ENDELSE
END

FUNCTION eui_aia_crop__tag_exists, st, tag
  COMPILE_OPT idl2
  IF SIZE(st, /TYPE) NE 8 THEN RETURN, 0B
  RETURN, TOTAL(STRUPCASE(TAG_NAMES(st)) EQ STRUPCASE(tag)) GT 0
END

FUNCTION eui_aia_crop__ensure_lvl_num, index, lvl
  COMPILE_OPT idl2
  IF SIZE(index, /TYPE) NE 8 THEN RETURN, index
  IF eui_aia_crop__tag_exists(index, 'LVL_NUM') THEN RETURN, index
  n = N_ELEMENTS(index)
  IF n EQ 1 THEN RETURN, CREATE_STRUCT(index, 'LVL_NUM', DOUBLE(lvl))
  tmpl = CREATE_STRUCT(index[0], 'LVL_NUM', DOUBLE(lvl))
  out = REPLICATE(tmpl, n)
  FOR i = 0L, n-1L DO out[i] = CREATE_STRUCT(index[i], 'LVL_NUM', DOUBLE(lvl))
  RETURN, out
END

PRO eui_aia_crop__read_aia, file, image, header, VERBOSE=verbose
  COMPILE_OPT idl2
  IF (NOT eui_aia_crop__has_routine('read_sdo')) OR $
     (NOT eui_aia_crop__has_routine('aia_prep')) THEN $
     MESSAGE, 'READ_SDO and AIA_PREP are required but were not found on the IDL path.'
  IF NOT eui_aia_crop__has_routine('struct2fitshead') THEN $
      MESSAGE, 'STRUCT2FITSHEAD is required to build the AIA_PREP output WCS header.'

  hdr0 = HEADFITS(file)
  lvl = SXPAR(hdr0, 'LVL_NUM', COUNT=lcnt)
  IF lcnt EQ 0 THEN lvl = 1.0D0 ELSE lvl = DOUBLE(lvl)

  IF KEYWORD_SET(verbose) THEN PRINT, 'Reading AIA with READ_SDO + AIA_PREP: ', file
  READ_SDO, file, index, data
  index = eui_aia_crop__ensure_lvl_num(index, lvl)
  AIA_PREP, index, data, index_prep, data_prep
  image = TEMPORARY(data_prep)
  CATCH, herr
  IF herr EQ 0 THEN BEGIN
    header = STRUCT2FITSHEAD(index_prep, image)
    CATCH, /CANCEL
  ENDIF ELSE BEGIN
    CATCH, /CANCEL
    MESSAGE, 'AIA_PREP succeeded, but STRUCT2FITSHEAD(index_prep,data_prep) failed; cannot safely compute AIA coordinates.'
  ENDELSE
END

FUNCTION eui_aia_crop__unit, v
  COMPILE_OPT idl2
  n = SQRT(TOTAL(DOUBLE(v)^2))
  IF n LE 0.0D0 THEN RETURN, DOUBLE(v)*!VALUES.D_NAN
  RETURN, DOUBLE(v)/n
END

FUNCTION eui_aia_crop__observer, header
  COMPILE_OPT idl2
  rsun = eui_aia_crop__sxpar_dbl(header, ['RSUN_REF'], FOUND=rfound)
  IF NOT rfound THEN rsun = 695700000.0D0
  dsun = eui_aia_crop__sxpar_dbl(header, ['DSUN_OBS', 'DSUN-OBS'], FOUND=dfound)
  lon = eui_aia_crop__sxpar_dbl(header, ['HGLN_OBS', 'HGLN-OBS', 'CRLN_OBS', 'CRLN-OBS'], FOUND=lfound)
  lat = eui_aia_crop__sxpar_dbl(header, ['HGLT_OBS', 'HGLT-OBS', 'CRLT_OBS', 'CRLT-OBS'], FOUND=bfound)
  IF (NOT dfound) OR (NOT lfound) OR (NOT bfound) THEN MESSAGE, 'Missing observer metadata.'
  L = lon * !DPI / 180.0D0
  B = lat * !DPI / 180.0D0
  r = dsun / rsun
  O = r * [COS(B)*COS(L), COS(B)*SIN(L), SIN(B)]
  ez = -eui_aia_crop__unit(O)
  ex = [-SIN(L), COS(L), 0.0D0]
  ey = [-SIN(B)*COS(L), -SIN(B)*SIN(L), COS(B)]
  RETURN, {O:DOUBLE(O), ex:DOUBLE(ex), ey:DOUBLE(ey), ez:DOUBLE(ez), rsun:DOUBLE(rsun)}
END

FUNCTION eui_aia_crop__ang_to_rad, val, unit
  COMPILE_OPT idl2
  u = STRLOWCASE(STRTRIM(unit, 2))
  CASE 1 OF
    u EQ 'arcsec': RETURN, DOUBLE(val) * !DPI / (180.0D0*3600.0D0)
    u EQ 'arcmin': RETURN, DOUBLE(val) * !DPI / (180.0D0*60.0D0)
    (u EQ 'deg') OR (u EQ 'degree'): RETURN, DOUBLE(val) * !DPI / 180.0D0
    u EQ 'rad': RETURN, DOUBLE(val)
    ELSE: MESSAGE, 'Unsupported angular unit: ' + unit
  ENDCASE
END

FUNCTION eui_aia_crop__rad_to_unit, val, unit
  COMPILE_OPT idl2
  u = STRLOWCASE(STRTRIM(unit, 2))
  CASE 1 OF
    u EQ 'arcsec': RETURN, DOUBLE(val) * 180.0D0*3600.0D0 / !DPI
    u EQ 'arcmin': RETURN, DOUBLE(val) * 180.0D0*60.0D0 / !DPI
    (u EQ 'deg') OR (u EQ 'degree'): RETURN, DOUBLE(val) * 180.0D0 / !DPI
    u EQ 'rad': RETURN, DOUBLE(val)
    ELSE: MESSAGE, 'Unsupported angular unit: ' + unit
  ENDCASE
END

FUNCTION eui_aia_crop__deg_to_unit, val, unit
  COMPILE_OPT idl2
  u = STRLOWCASE(STRTRIM(unit, 2))
  CASE 1 OF
    u EQ 'arcsec': RETURN, DOUBLE(val) * 3600.0D0
    u EQ 'arcmin': RETURN, DOUBLE(val) * 60.0D0
    (u EQ 'deg') OR (u EQ 'degree') OR (u EQ 'degrees'): RETURN, DOUBLE(val)
    u EQ 'rad': RETURN, DOUBLE(val) * !DPI / 180.0D0
    ELSE: MESSAGE, 'Unsupported angular unit: ' + unit
  ENDCASE
END

FUNCTION eui_aia_crop__coord_rad, wcs, header, xy
  COMPILE_OPT idl2
  coord = WCS_GET_COORD(wcs, DOUBLE(xy))
  cunit1 = eui_aia_crop__sxpar_str(header, ['CUNIT1'], FOUND=u1)
  cunit2 = eui_aia_crop__sxpar_str(header, ['CUNIT2'], FOUND=u2)
  IF (NOT u1) OR (NOT u2) THEN MESSAGE, 'Missing CUNIT1/CUNIT2.'
  RETURN, [eui_aia_crop__ang_to_rad(coord[0], cunit1), $
           eui_aia_crop__ang_to_rad(coord[1], cunit2)]
END

FUNCTION eui_aia_crop__ray, obs, theta
  COMPILE_OPT idl2
  u = -TAN(theta[0])*obs.ex - TAN(theta[1])*obs.ey + obs.ez
  RETURN, eui_aia_crop__unit(u)
END

FUNCTION eui_aia_crop__pixel_to_photosphere, wcs, header, obs, xy, GOOD=good
  COMPILE_OPT idl2
  ; Convert one IDL zero-based pixel coordinate in an observer image to a
  ; Stonyhurst Cartesian point on the reference photosphere.  This is the
  ; explicit version of:
  ;   pixel -> helioprojective angle -> observer ray -> r=1 sphere.
  good = 0B
  theta = eui_aia_crop__coord_rad(wcs, header, xy)
  u = eui_aia_crop__ray(obs, theta)
  odotu = TOTAL(obs.O*u)
  o2 = TOTAL(obs.O*obs.O)
  disc = odotu^2 - (o2 - 1.0D0)
  IF disc LT 0.0D0 THEN RETURN, [!VALUES.D_NAN, !VALUES.D_NAN, !VALUES.D_NAN]
  s = -odotu - SQRT(disc)
  P = obs.O + s*u
  good = 1B
  RETURN, DOUBLE(P)
END

FUNCTION eui_aia_crop__lonlat_deg, P
  COMPILE_OPT idl2
  r = SQRT(TOTAL(DOUBLE(P)^2))
  IF r LE 0.0D0 THEN RETURN, [!VALUES.D_NAN, !VALUES.D_NAN]
  lon = ATAN(P[1], P[0]) * 180.0D0 / !DPI
  lat = ASIN((P[2]/r) > (-1.0D0) < 1.0D0) * 180.0D0 / !DPI
  RETURN, [lon, lat]
END

FUNCTION eui_aia_crop__stonyhurst_to_pixel, P, obs, wcs, cunit1, cunit2, GOOD=good
  COMPILE_OPT idl2
  ; Project a Stonyhurst Cartesian point into an observer image:
  ;   photosphere lon/lat point -> observer viewing angle -> image pixel.
  good = 0B
  v = DOUBLE(P) - obs.O
  vx = TOTAL(v*obs.ex)
  vy = TOTAL(v*obs.ey)
  vz = TOTAL(v*obs.ez)
  IF vz LE 0.0D0 THEN RETURN, [!VALUES.D_NAN, !VALUES.D_NAN]
  hpc = [-ATAN(vx, vz), -ATAN(vy, vz)]
  ap = WCS_GET_PIXEL(wcs, [eui_aia_crop__rad_to_unit(hpc[0], cunit1), $
                           eui_aia_crop__rad_to_unit(hpc[1], cunit2)])
  IF FINITE(ap[0]) AND FINITE(ap[1]) THEN good = 1B
  RETURN, DOUBLE(ap)
END

FUNCTION eui_aia_crop__pixel_to_hg_ssw, wcs, xy, GOOD=good
  COMPILE_OPT idl2
  ; SolarSoft-native conversion:
  ;   IDL pixel -> HPC from WCS_GET_COORD -> Stonyhurst HG on r=1 surface.
  ; WCS_CONV_HPC_HG uses DSUN/B0/L0 and the angular units in the WCS.
  good = 0B
  coord = WCS_GET_COORD(wcs, DOUBLE(xy))
  CATCH, err
  IF err EQ 0 THEN BEGIN
    WCS_CONV_HPC_HG, DOUBLE(coord[0]), DOUBLE(coord[1]), hgln, hglt, hecr, WCS=wcs
    CATCH, /CANCEL
    IF FINITE(hgln) AND FINITE(hglt) THEN BEGIN
      good = 1B
      RETURN, [DOUBLE(hgln), DOUBLE(hglt)]
    ENDIF
  ENDIF ELSE CATCH, /CANCEL
  RETURN, [!VALUES.D_NAN, !VALUES.D_NAN]
END

FUNCTION eui_aia_crop__hg_to_pixel_ssw, wcs, header, hg, GOOD=good
  COMPILE_OPT idl2
  ; SolarSoft-native conversion:
  ;   Stonyhurst HG on r=1 surface -> AIA/SolO HPC -> IDL pixel.
  ; WCS_CONV_HG_HPC returns degrees by default; convert those degrees to the
  ; actual CUNIT values expected by WCS_GET_PIXEL for this WCS.
  good = 0B
  cunit1 = eui_aia_crop__sxpar_str(header, ['CUNIT1'], FOUND=cu1)
  cunit2 = eui_aia_crop__sxpar_str(header, ['CUNIT2'], FOUND=cu2)
  IF (NOT cu1) OR (NOT cu2) THEN MESSAGE, 'Missing CUNIT1/CUNIT2.'
  CATCH, err
  IF err EQ 0 THEN BEGIN
    WCS_CONV_HG_HPC, DOUBLE(hg[0]), DOUBLE(hg[1]), hpln, hplt, distance, WCS=wcs
    CATCH, /CANCEL
    IF FINITE(hpln) AND FINITE(hplt) THEN BEGIN
      ap = WCS_GET_PIXEL(wcs, [eui_aia_crop__deg_to_unit(hpln, cunit1), $
                               eui_aia_crop__deg_to_unit(hplt, cunit2)])
      IF FINITE(ap[0]) AND FINITE(ap[1]) THEN BEGIN
        good = 1B
        RETURN, DOUBLE(ap)
      ENDIF
    ENDIF
  ENDIF ELSE CATCH, /CANCEL
  RETURN, [!VALUES.D_NAN, !VALUES.D_NAN]
END

FUNCTION eui_aia_drag_square, img, BOX=box, DRANGE=drange, TITLE=title, MAX_SIZE=max_size
  COMPILE_OPT idl2
  view = eui_aia_crop__view(img, MAX_SIZE=max_size, DRANGE=drange)
  IF N_ELEMENTS(title) EQ 0 THEN title = 'Drag square ROI'
  WINDOW, /FREE, TITLE=title, XSIZE=view.nx, YSIZE=view.ny
  TV, view.image
  PRINT, 'Drag a square ROI: press left mouse button, drag, release.'
  PRINT, 'Then adjust the box with BOX_CURSOR; right mouse button accepts the final box.'
  CURSOR, x0, y0, /DEVICE, /DOWN
  CURSOR, x1, y1, /DEVICE, /UP
  dx = DOUBLE(x1) - DOUBLE(x0)
  dy = DOUBLE(y1) - DOUBLE(y0)
  side = MIN([ABS(dx), ABS(dy)])
  IF side LT 1.0D0 THEN MESSAGE, 'Selected square is too small.'
  IF dx GE 0.0D0 THEN x1s = DOUBLE(x0) + side ELSE x1s = DOUBLE(x0) - side
  IF dy GE 0.0D0 THEN y1s = DOUBLE(y0) + side ELSE y1s = DOUBLE(y0) - side
  xs = [DOUBLE(x0), x1s]
  ys = [DOUBLE(y0), y1s]
  xx0 = MIN(xs) & xx1 = MAX(xs)
  yy0 = MIN(ys) & yy1 = MAX(ys)
  PLOTS, [xx0, xx1, xx1, xx0, xx0], [yy0, yy0, yy1, yy1, yy0], /DEVICE, COLOR=255, THICK=2

  ; Let SolarSoft's interactive BOX_CURSOR do the careful adjustment step.
  ; BOX_CURSOR itself is rectangular while dragging; after it returns we force
  ; the final side length back to a square before converting to original pixels.
  IF eui_aia_crop__has_routine('box_cursor') THEN BEGIN
    bx0 = LONG(ROUND(xx0))
    by0 = LONG(ROUND(yy0))
    bnx = LONG(ROUND(xx1 - xx0)) > 1L
    bny = LONG(ROUND(yy1 - yy0)) > 1L
    BOX_CURSOR, bx0, by0, bnx, bny, /INIT, $
        MESSAGE='Adjust ROI with mouse; right button accepts.', COLOR=255
    side2 = LONG(MIN([bnx, bny])) > 1L
    bx0 = bx0 > 0L < (view.nx - 1L)
    by0 = by0 > 0L < (view.ny - 1L)
    IF bx0 + side2 GT view.nx - 1L THEN bx0 = (view.nx - 1L - side2) > 0L
    IF by0 + side2 GT view.ny - 1L THEN by0 = (view.ny - 1L - side2) > 0L
    xx0 = DOUBLE(bx0)
    yy0 = DOUBLE(by0)
    xx1 = DOUBLE(bx0 + side2)
    yy1 = DOUBLE(by0 + side2)
    TV, view.image
    PLOTS, [xx0, xx1, xx1, xx0, xx0], [yy0, yy0, yy1, yy1, yy0], /DEVICE, COLOR=255, THICK=2
  ENDIF ELSE BEGIN
    PRINT, 'BOX_CURSOR was not found; using the initial dragged square.'
  ENDELSE

  ox0 = LONG(ROUND(xx0 / view.scale_x)) > 0L < (view.orig_nx-1L)
  ox1 = LONG(ROUND(xx1 / view.scale_x)) > 0L < (view.orig_nx-1L)
  oy0 = LONG(ROUND(yy0 / view.scale_y)) > 0L < (view.orig_ny-1L)
  oy1 = LONG(ROUND(yy1 / view.scale_y)) > 0L < (view.orig_ny-1L)
  box = [ox0, oy0, ox1, oy1]
  PRINT, 'Selected square in original pixels: ', box
  RETURN, box
END

FUNCTION eui_aia_crop__aia_from_eui, crop_eui, eui_hdr, aia_hdr, HEIGHT_RANGE_Mm=height_range, $
                                   PAD_PIX=pad_pix, AIA_DIMS=aia_dims, VERBOSE=verbose
  COMPILE_OPT idl2
  ; Estimate the matching AIA crop by projecting the EUI crop boundary onto
  ; the reference photosphere only.  This intentionally makes no assumption
  ; about feature height; it is just a photospheric sub-FOV registration aid.
  IF N_ELEMENTS(height_range) EQ 2 THEN $
      PRINT, 'HEIGHT_RANGE_Mm is ignored by eui_aia_select_crops; using photosphere only.'
  IF N_ELEMENTS(pad_pix) EQ 0 THEN pad_pix = 30.0D0
  IF (NOT eui_aia_crop__has_routine('wcs_conv_hpc_hg')) OR $
     (NOT eui_aia_crop__has_routine('wcs_conv_hg_hpc')) THEN $
      MESSAGE, 'WCS_CONV_HPC_HG and WCS_CONV_HG_HPC are required for photosphere crop projection.'
  wcs_eui = FITSHEAD2WCS(eui_hdr)
  wcs_aia = FITSHEAD2WCS(aia_hdr)
  nax1 = LONG(eui_aia_crop__sxpar_dbl(aia_hdr, ['NAXIS1'], FOUND=n1))
  nax2 = LONG(eui_aia_crop__sxpar_dbl(aia_hdr, ['NAXIS2'], FOUND=n2))
  IF N_ELEMENTS(aia_dims) GE 2 THEN BEGIN
    nax1 = LONG(aia_dims[0])
    nax2 = LONG(aia_dims[1])
  ENDIF

  x0 = DOUBLE(crop_eui[0]) & y0 = DOUBLE(crop_eui[1])
  x1 = DOUBLE(crop_eui[2]) & y1 = DOUBLE(crop_eui[3])
  ns = 8L
  pix = DBLARR(2, 4*(ns+1))
  idx = 0L
  FOR i = 0L, ns DO BEGIN
    f = DOUBLE(i)/DOUBLE(ns)
    pix[*,idx] = [x0 + f*(x1-x0), y0] & idx = idx + 1L
    pix[*,idx] = [x0 + f*(x1-x0), y1] & idx = idx + 1L
    pix[*,idx] = [x0, y0 + f*(y1-y0)] & idx = idx + 1L
    pix[*,idx] = [x1, y0 + f*(y1-y0)] & idx = idx + 1L
  ENDFOR

  nxy = 0L
  nll = 0L
  FOR ip = 0L, N_ELEMENTS(pix[0,*])-1L DO BEGIN
    lonlat = eui_aia_crop__pixel_to_hg_ssw(wcs_eui, pix[*,ip], GOOD=pgood)
    IF pgood THEN BEGIN
      IF nll EQ 0 THEN BEGIN
        lons = [lonlat[0]]
        lats = [lonlat[1]]
      ENDIF ELSE BEGIN
        lons = [lons, lonlat[0]]
        lats = [lats, lonlat[1]]
      ENDELSE
      nll = nll + 1L

      ap = eui_aia_crop__hg_to_pixel_ssw(wcs_aia, aia_hdr, lonlat, GOOD=agood)
      IF agood THEN BEGIN
        IF nxy EQ 0 THEN BEGIN
          xs = [DOUBLE(ap[0])]
          ys = [DOUBLE(ap[1])]
        ENDIF ELSE BEGIN
          xs = [xs, DOUBLE(ap[0])]
          ys = [ys, DOUBLE(ap[1])]
        ENDELSE
        nxy = nxy + 1L
      ENDIF
    ENDIF
  ENDFOR
  IF nxy EQ 0 THEN MESSAGE, 'Could not project EUI crop into AIA.'
  ax0 = LONG(FLOOR(MIN(xs)-pad_pix)) > 0L < (nax1-1L)
  ax1 = LONG(CEIL(MAX(xs)+pad_pix)) > 0L < (nax1-1L)
  ay0 = LONG(FLOOR(MIN(ys)-pad_pix)) > 0L < (nax2-1L)
  ay1 = LONG(CEIL(MAX(ys)+pad_pix)) > 0L < (nax2-1L)
  IF KEYWORD_SET(verbose) THEN BEGIN
    PRINT, 'AIA crop projection: SolarSoft WCS_CONV_HPC_HG -> WCS_CONV_HG_HPC, photosphere only'
    PRINT, 'EUI observer lon,lat deg: ', eui_aia_crop__sxpar_dbl(eui_hdr, ['HGLN_OBS', 'HGLN-OBS'], FOUND=tmp1), $
          eui_aia_crop__sxpar_dbl(eui_hdr, ['HGLT_OBS', 'HGLT-OBS'], FOUND=tmp2)
    PRINT, 'AIA observer lon,lat deg: ', eui_aia_crop__sxpar_dbl(aia_hdr, ['HGLN_OBS', 'HGLN-OBS'], FOUND=tmp3), $
          eui_aia_crop__sxpar_dbl(aia_hdr, ['HGLT_OBS', 'HGLT-OBS'], FOUND=tmp4)
    IF nll GT 0 THEN BEGIN
      PRINT, 'Photosphere Stonyhurst lon range deg: ', MIN(lons), MAX(lons)
      PRINT, 'Photosphere Stonyhurst lat range deg: ', MIN(lats), MAX(lats)
    ENDIF
    PRINT, 'AIA projected x range before padding: ', MIN(xs), MAX(xs)
    PRINT, 'AIA projected y range before padding: ', MIN(ys), MAX(ys)
    PRINT, 'AIA crop width,height pixels after padding: ', ax1-ax0+1L, ay1-ay0+1L
  ENDIF
  RETURN, [ax0, ay0, ax1, ay1]
END

PRO eui_aia_select_crops, eui_file, aia_file, CROP_EUI=crop_eui, CROP_AIA=crop_aia, $
    TV=tv, EUI_DRANGE=eui_drange, AIA_DRANGE=aia_drange, HEIGHT_RANGE_Mm=height_range, $
    PAD_PIX=pad_pix, MAX_SIZE=max_size, $
    EUI_HPC_X_OFFSET=eui_hpc_x_offset, EUI_HPC_Y_OFFSET=eui_hpc_y_offset, $
    VERBOSE=verbose

  COMPILE_OPT idl2

  IF N_ELEMENTS(max_size) EQ 0 THEN max_size = 2048L
  IF N_ELEMENTS(eui_hpc_x_offset) EQ 0 THEN eui_hpc_x_offset = 0.0D0
  IF N_ELEMENTS(eui_hpc_y_offset) EQ 0 THEN eui_hpc_y_offset = 0.0D0
  eui_aia_crop__read_eui, eui_file, eui_img, eui_hdr, VERBOSE=verbose
  eui_aia_crop__read_aia, aia_file, aia_img, aia_hdr, VERBOSE=verbose
  eui_aia_crop__apply_hpc_offset, eui_hdr, DOUBLE(eui_hpc_x_offset), DOUBLE(eui_hpc_y_offset), $
                                  VERBOSE=verbose

  crop_eui = eui_aia_drag_square(eui_img, DRANGE=eui_drange, TITLE='EUI: drag square crop', MAX_SIZE=max_size)
  adims = SIZE(aia_img, /DIMENSIONS)
  crop_aia = eui_aia_crop__aia_from_eui(crop_eui, eui_hdr, aia_hdr, HEIGHT_RANGE_Mm=height_range, $
                                        PAD_PIX=pad_pix, AIA_DIMS=adims, VERBOSE=verbose)
  crop_eui_line = 'CROP_EUI = [' + STRTRIM(crop_eui[0], 2) + 'D, ' + $
                  STRTRIM(crop_eui[1], 2) + 'D, ' + $
                  STRTRIM(crop_eui[2], 2) + 'D, ' + $
                  STRTRIM(crop_eui[3], 2) + 'D]'
  crop_aia_line = 'CROP_AIA = [' + STRTRIM(crop_aia[0], 2) + 'D, ' + $
                  STRTRIM(crop_aia[1], 2) + 'D, ' + $
                  STRTRIM(crop_aia[2], 2) + 'D, ' + $
                  STRTRIM(crop_aia[3], 2) + 'D]'
  PRINT, crop_eui_line
  PRINT, crop_aia_line

  IF KEYWORD_SET(tv) THEN BEGIN
    eview = eui_aia_crop__view(eui_img[crop_eui[0]:crop_eui[2], crop_eui[1]:crop_eui[3]], $
                               MAX_SIZE=max_size, DRANGE=eui_drange)
    aview = eui_aia_crop__view(aia_img[crop_aia[0]:crop_aia[2], crop_aia[1]:crop_aia[3]], $
                               MAX_SIZE=max_size, DRANGE=aia_drange)
    WINDOW, /FREE, TITLE='EUI crop', XSIZE=eview.nx, YSIZE=eview.ny
    TV, eview.image
    WINDOW, /FREE, TITLE='AIA calculated crop', XSIZE=aview.nx, YSIZE=aview.ny
    TV, aview.image
  ENDIF
END

