;+
; NAME:
;   EUI_AIA_STEREO_HEIGHT
;
; PURPOSE:
;   Stereo tie-point / ray-triangulation height measurement for a solar
;   ejection feature observed nearly simultaneously by Solar Orbiter/EUI
;   174 A and SDO/AIA 171 A.
;
; CATEGORY:
;   SolarSoft/IDL, WCS, stereo reconstruction.
;
; CALLING SEQUENCE:
;   eui_aia_stereo_height, eui_file, aia_file, RESULTS=results, $
;       POINTS=points, INTERACTIVE=interactive, $
;       EUI_CROP=eui_crop, AIA_CROP=aia_crop, $
;       EUI_DRANGE=eui_drange, AIA_DRANGE=aia_drange, $
;       AIA_X_OFFSET=aia_x_offset, AIA_Y_OFFSET=aia_y_offset, $
;       EUI_HPC_X_OFFSET=eui_hpc_x_offset, EUI_HPC_Y_OFFSET=eui_hpc_y_offset, $
;       HRI_OF_SHIFT_CSV=hri_of_shift_csv, HRI_FITS_DIR=hri_fits_dir, $
;       HRI_OF_START_TIME=hri_of_start_time, HRI_OF_END_TIME=hri_of_end_time, $
;       HRI_OF_REF_FILE=hri_of_ref_file, $
;       RAY_SIGN_MODE=ray_sign_mode, $
;       OUT_CSV=out_csv, OUT_SAV=out_sav, $
;       SIGMA_PIX=sigma_pix, NMC=nmc, $
;       USE_SUNSPICE=use_sunspice, NO_AIA_PREP=no_aia_prep, $
;       VERBOSE=verbose
;
; INPUTS:
;   eui_file - Path to Solar Orbiter/EUI FITS file.
;   aia_file - Path to SDO/AIA FITS file.
;
; KEYWORDS:
;   POINTS      - Optional structure or numeric array containing tie points.
;                 Pixel coordinates are IDL zero-based coordinates:
;                 eui_x, eui_y, aia_x, aia_y.  If numeric, dimensions may be
;                 [4, n] or [n, 4] in that order.
;   INTERACTIVE - If set, and POINTS is absent, click point pairs.
;   EUI_CROP    - Optional display-only EUI crop [x0,y0,x1,y1] in original
;                 zero-based pixels.  Used only for interactive clicking.
;   AIA_CROP    - Optional display-only AIA crop [x0,y0,x1,y1] in original
;                 zero-based pixels.  Used only for interactive clicking.
;   EUI_DRANGE  - Optional display range [min,max] for EUI interactive
;                 display after exposure normalization.  If omitted, uses
;                 the 1.0 and 99.7 percentiles.
;   AIA_DRANGE  - Optional display range [min,max] for AIA interactive
;                 display after exposure normalization.  If omitted, uses
;                 the 1.0 and 99.7 percentiles.
;   AIA_X_OFFSET - Optional AIA pointing correction in pixels.  This value is
;                 subtracted from clicked/provided AIA X before ray calculation.
;   AIA_Y_OFFSET - Optional AIA pointing correction in pixels.  This value is
;                 subtracted from clicked/provided AIA Y before ray calculation.
;   EUI_HPC_X_OFFSET - Optional EUI/HRI pointing correction in arcsec, added
;                 to the EUI helioprojective X coordinate before ray calculation.
;   EUI_HPC_Y_OFFSET - Optional EUI/HRI pointing correction in arcsec, added
;                 to the EUI helioprojective Y coordinate before ray calculation.
;   HRI_OF_SHIFT_CSV - Optional optical-flow jitter CSV.  When supplied, the
;                 frame-specific fullfov_of_correction_x/y_pix values are mapped
;                 through the EUI CDELT/PC matrix and added to EUI_HPC_X/Y_OFFSET.
;   HRI_FITS_DIR - Directory used to rebuild the HRI 174 sequence for matching
;                 the input EUI file to the correct jitter CSV row.
;   HRI_OF_START_TIME, HRI_OF_END_TIME - Time range used when the jitter CSV
;                 was generated.  These are required with HRI_OF_SHIFT_CSV.
;   HRI_OF_REF_FILE - HRI FITS frame used for the absolute HRI-FSI pointing
;                 correction.  The applied jitter term is target minus this reference.
;   OUT_CSV     - Optional CSV output path.
;   OUT_SAV     - Optional IDL SAVE output path.
;   SIGMA_PIX   - 1-sigma pixel uncertainty for Monte Carlo, default 1.0.
;   NMC         - Number of Monte Carlo trials, default 500.  Set 0 to skip.
;   USE_SUNSPICE- If set, try SunSPICE fallback for missing observer metadata.
;   NO_AIA_PREP - If set, skip AIA_PREP and read the AIA FITS directly.
;                 Useful when comparing against raw READ_SDO Level 1 display.
;   VERBOSE     - Print metadata, timing, and quality messages.
;   RESULTS     - Returned array of result structures, one per tie point.
;
; EUI FITS READING:
;   The EUI image path first uses the Solar Orbiter/EUI helper
;   EUI_READFITS when available.  That routine tests whether the file is
;   tile-compressed and internally dispatches to MREADFITS_TILECOMP with
;   /USE_SHARED_LIB or to MREADFITS for uncompressed files.  Generic FITS
;   readers are retained only as fallbacks for installations without the EUI
;   helper.
;
; NOTES ON PIXELS:
;   This procedure uses IDL/SSW zero-based pixel coordinates.  This is the
;   convention expected by SolarSoft WCS routines such as WCS_GET_COORD and
;   WCS_GET_PIXEL.  Do not provide FITS one-based pixel coordinates unless
;   you have already subtracted 1 from both axes.
;
; GEOMETRY:
;   The common frame is heliocentric Cartesian Stonyhurst.  Observer
;   positions are built from DSUN_OBS, HGLN_OBS, HGLT_OBS.  Distances are in
;   units of the solar reference radius RSUN_REF unless otherwise stated.
;-

FUNCTION eui_aia__has_routine, name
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
  ENDIF ELSE BEGIN
    CATCH, /CANCEL
  ENDELSE
  RETURN, 0B
END

FUNCTION eui_aia__tag_exists, st, tag
  COMPILE_OPT idl2
  IF SIZE(st, /TYPE) NE 8 THEN RETURN, 0B
  names = TAG_NAMES(st)
  RETURN, TOTAL(STRUPCASE(names) EQ STRUPCASE(tag)) GT 0
END

FUNCTION eui_aia__sxpar_str, header, keys, FOUND=found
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

FUNCTION eui_aia__sxpar_dbl, header, keys, FOUND=found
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

FUNCTION eui_aia__deg2rad, x
  COMPILE_OPT idl2
  RETURN, DOUBLE(x) * !DPI / 180.0D0
END

FUNCTION eui_aia__rad2deg, x
  COMPILE_OPT idl2
  RETURN, DOUBLE(x) * 180.0D0 / !DPI
END

FUNCTION eui_aia__norm, v
  COMPILE_OPT idl2
  RETURN, SQRT(TOTAL(DOUBLE(v)^2))
END

FUNCTION eui_aia__unit, v
  COMPILE_OPT idl2
  n = eui_aia__norm(v)
  IF n LE 0D0 THEN RETURN, DOUBLE(v) * !VALUES.D_NAN
  RETURN, DOUBLE(v) / n
END

FUNCTION eui_aia__ang_to_rad, val, unit
  COMPILE_OPT idl2
  u = STRLOWCASE(STRTRIM(unit, 2))
  CASE 1 OF
    u EQ 'arcsec' OR u EQ 'arcseconds' OR u EQ 'arcsecond': RETURN, DOUBLE(val) * !DPI / (180.0D0 * 3600.0D0)
    u EQ 'arcmin' OR u EQ 'arcminutes' OR u EQ 'arcminute': RETURN, DOUBLE(val) * !DPI / (180.0D0 * 60.0D0)
    u EQ 'deg' OR u EQ 'degree' OR u EQ 'degrees': RETURN, DOUBLE(val) * !DPI / 180.0D0
    u EQ 'rad' OR u EQ 'radian' OR u EQ 'radians': RETURN, DOUBLE(val)
    ELSE: MESSAGE, 'Unsupported WCS angular unit "' + unit + '". Expected arcsec, arcmin, deg, or rad.'
  ENDCASE
END

FUNCTION eui_aia__rad_to_arcsec, val
  COMPILE_OPT idl2
  RETURN, DOUBLE(val) * 180.0D0 * 3600.0D0 / !DPI
END

FUNCTION eui_aia__arcsec_to_rad, val
  COMPILE_OPT idl2
  RETURN, DOUBLE(val) * !DPI / (180.0D0 * 3600.0D0)
END

FUNCTION eui_aia__rad_to_unit, val, unit
  COMPILE_OPT idl2
  u = STRLOWCASE(STRTRIM(unit, 2))
  CASE 1 OF
    u EQ 'arcsec' OR u EQ 'arcseconds' OR u EQ 'arcsecond': RETURN, eui_aia__rad_to_arcsec(val)
    u EQ 'arcmin' OR u EQ 'arcminutes' OR u EQ 'arcminute': RETURN, eui_aia__rad_to_arcsec(val) / 60.0D0
    u EQ 'deg' OR u EQ 'degree' OR u EQ 'degrees': RETURN, eui_aia__rad2deg(val)
    u EQ 'rad' OR u EQ 'radian' OR u EQ 'radians': RETURN, DOUBLE(val)
    ELSE: MESSAGE, 'Unsupported WCS angular unit "' + unit + '". Expected arcsec, arcmin, deg, or rad.'
  ENDCASE
END

FUNCTION eui_aia__deg_to_unit, val, unit
  COMPILE_OPT idl2
  u = STRLOWCASE(STRTRIM(unit, 2))
  CASE 1 OF
    u EQ 'arcsec' OR u EQ 'arcseconds' OR u EQ 'arcsecond': RETURN, DOUBLE(val) * 3600.0D0
    u EQ 'arcmin' OR u EQ 'arcminutes' OR u EQ 'arcminute': RETURN, DOUBLE(val) * 60.0D0
    u EQ 'deg' OR u EQ 'degree' OR u EQ 'degrees': RETURN, DOUBLE(val)
    u EQ 'rad' OR u EQ 'radian' OR u EQ 'radians': RETURN, eui_aia__deg2rad(val)
    ELSE: MESSAGE, 'Unsupported WCS angular unit "' + unit + '". Expected arcsec, arcmin, deg, or rad.'
  ENDCASE
END

FUNCTION eui_aia__parse_time_sec, tstr, OK=ok
  COMPILE_OPT idl2
  ok = 0B
  IF STRLEN(STRTRIM(tstr, 2)) EQ 0 THEN RETURN, !VALUES.D_NAN
  IF eui_aia__has_routine('anytim2tai') THEN BEGIN
    CATCH, err
    IF err EQ 0 THEN BEGIN
      tai = ANYTIM2TAI(tstr)
      ok = 1B
      CATCH, /CANCEL
      RETURN, DOUBLE(tai)
    ENDIF ELSE BEGIN
      CATCH, /CANCEL
    ENDELSE
  ENDIF
  IF eui_aia__has_routine('anytim2utc') THEN BEGIN
    CATCH, err2
    IF err2 EQ 0 THEN BEGIN
      utc = ANYTIM2UTC(tstr)
      mjd = utc.mjd + (utc.time / 86400000.0D0)
      ok = 1B
      CATCH, /CANCEL
      RETURN, mjd * 86400.0D0
    ENDIF ELSE BEGIN
      CATCH, /CANCEL
    ENDELSE
  ENDIF
  RETURN, !VALUES.D_NAN
END

FUNCTION eui_aia__index_to_header, index, file, data
  COMPILE_OPT idl2
  header = ''
  IF SIZE(index, /TYPE) EQ 8 THEN BEGIN
    IF eui_aia__has_routine('struct2fitshead') THEN BEGIN
      CATCH, herr
      IF herr EQ 0 THEN BEGIN
        IF N_ELEMENTS(data) GT 0 THEN header = STRUCT2FITSHEAD(index, data) ELSE header = STRUCT2FITSHEAD(index)
        CATCH, /CANCEL
        RETURN, header
      ENDIF ELSE CATCH, /CANCEL
    ENDIF
  ENDIF

  ; Fallback only.  For tile-compressed products the science-image WCS is
  ; best obtained from the EUI_READFITS/MREADFITS index above.
  IF eui_aia__has_routine('headfits') THEN BEGIN
    CATCH, ferr
    IF ferr EQ 0 THEN BEGIN
      header = HEADFITS(file)
      CATCH, /CANCEL
      RETURN, header
    ENDIF ELSE CATCH, /CANCEL
  ENDIF
  MESSAGE, 'Could not convert FITS index structure to a FITS header. STRUCT2FITSHEAD or HEADFITS is required.'
END

FUNCTION eui_aia__ensure_lvl_num, index, lvl
  COMPILE_OPT idl2
  IF SIZE(index, /TYPE) NE 8 THEN RETURN, index
  IF eui_aia__tag_exists(index, 'LVL_NUM') THEN RETURN, index

  n = N_ELEMENTS(index)
  IF n EQ 1 THEN RETURN, CREATE_STRUCT(index, 'LVL_NUM', DOUBLE(lvl))

  tmpl = CREATE_STRUCT(index[0], 'LVL_NUM', DOUBLE(lvl))
  out = REPLICATE(tmpl, n)
  FOR i = 0L, n-1L DO out[i] = CREATE_STRUCT(index[i], 'LVL_NUM', DOUBLE(lvl))
  RETURN, out
END

PRO eui_aia__read_fits_image, infile, image, header, IS_AIA=is_aia, IS_EUI=is_eui, $
                              NO_AIA_PREP=no_aia_prep, VERBOSE=verbose
  COMPILE_OPT idl2
  IF N_ELEMENTS(infile) EQ 0 THEN MESSAGE, 'Input FITS filename is undefined in EUI_AIA__READ_FITS_IMAGE.'
  read_file = STRTRIM(STRING(infile[0]), 2)
  image = 0
  header = ''

  IF KEYWORD_SET(is_eui) AND eui_aia__has_routine('eui_readfits') THEN BEGIN
    CATCH, euierr
    IF euierr EQ 0 THEN BEGIN
      IF KEYWORD_SET(verbose) THEN PRINT, 'Reading EUI with EUI_READFITS: ', read_file
      EUI_READFITS, read_file, eui_index, eui_cube, QUIET=(NOT KEYWORD_SET(verbose))
      dims = SIZE(eui_cube, /DIMENSIONS)
      IF N_ELEMENTS(dims) EQ 3 THEN image = eui_cube[*, *, 0] ELSE image = eui_cube
      IF N_ELEMENTS(eui_index) GT 1 THEN eui_index0 = eui_index[0] ELSE eui_index0 = eui_index
      header = eui_aia__index_to_header(eui_index0, read_file, image)
      CATCH, /CANCEL
      RETURN
    ENDIF ELSE BEGIN
      CATCH, /CANCEL
      IF KEYWORD_SET(verbose) THEN PRINT, 'EUI_READFITS failed; falling back to generic FITS readers.'
    ENDELSE
  ENDIF

  IF KEYWORD_SET(is_aia) THEN BEGIN
    hdr0 = HEADFITS(read_file)
    IF KEYWORD_SET(no_aia_prep) THEN BEGIN
      IF KEYWORD_SET(verbose) THEN PRINT, 'NO_AIA_PREP set; reading AIA directly without AIA_PREP.'
      IF eui_aia__has_routine('read_sdo') THEN BEGIN
        CATCH, noprep_err
        IF noprep_err EQ 0 THEN BEGIN
          READ_SDO, read_file, index_direct, data_direct
          image = data_direct
          header = hdr0
          IF SIZE(index_direct, /TYPE) EQ 8 THEN BEGIN
            IF eui_aia__has_routine('struct2fitshead') THEN BEGIN
              CATCH, dherr
              IF dherr EQ 0 THEN BEGIN
                header = STRUCT2FITSHEAD(index_direct, data_direct)
                CATCH, /CANCEL
              ENDIF ELSE CATCH, /CANCEL
            ENDIF
          ENDIF
          CATCH, /CANCEL
          RETURN
        ENDIF ELSE BEGIN
          CATCH, /CANCEL
          IF KEYWORD_SET(verbose) THEN PRINT, 'READ_SDO direct read failed; falling back to generic FITS read.'
        ENDELSE
      ENDIF
    ENDIF

    lvl = SXPAR(hdr0, 'LVL_NUM', COUNT=lcnt)
    IF lcnt EQ 0 THEN BEGIN
      lvl = 1.0D0
      IF KEYWORD_SET(verbose) THEN PRINT, 'AIA header has no LVL_NUM; assuming Level 1.0 and trying AIA_PREP.'
    ENDIF ELSE BEGIN
      lvl = DOUBLE(lvl)
    ENDELSE
    IF eui_aia__has_routine('read_sdo') AND eui_aia__has_routine('aia_prep') THEN BEGIN
      IF KEYWORD_SET(verbose) THEN PRINT, 'Reading AIA with READ_SDO and running AIA_PREP by default...'
      CATCH, prep_err
      IF prep_err EQ 0 THEN BEGIN
        READ_SDO, read_file, index, data
        ; Some AIA Level 1 FITS files lack LVL_NUM in the index returned by
        ; READ_SDO.  AIA2WCSMIN dereferences index.lvl_num directly, so add
        ; LVL_NUM=1.0 when the file is known/assumed to be Level 1.
        index = eui_aia__ensure_lvl_num(index, lvl)
        AIA_PREP, index, data, index_prep, data_prep
        image = TEMPORARY(data_prep)
        prep_header_ok = 0B
        IF SIZE(index_prep, /TYPE) EQ 8 THEN BEGIN
          ; Use the AIA_PREP output index to build a header matching data_prep.
          ; The original Level-1 header must not be used with prepped data.
          IF eui_aia__has_routine('struct2fitshead') THEN BEGIN
            CATCH, herr
            IF herr EQ 0 THEN BEGIN
              header = STRUCT2FITSHEAD(index_prep, data_prep)
              prep_header_ok = 1B
              IF KEYWORD_SET(verbose) THEN PRINT, 'Using AIA_PREP output WCS/header from STRUCT2FITSHEAD(index_prep, data_prep).'
              CATCH, /CANCEL
            ENDIF ELSE CATCH, /CANCEL
          ENDIF
        ENDIF
        IF NOT prep_header_ok THEN MESSAGE, $
          'AIA_PREP succeeded but STRUCT2FITSHEAD(index_prep,data_prep) failed; cannot safely use original Level-1 header with AIA_PREP data.'
        CATCH, /CANCEL
        RETURN
      ENDIF ELSE BEGIN
        CATCH, /CANCEL
        MESSAGE, 'AIA_PREP failed. Use /NO_AIA_PREP only if you intentionally want direct Level-1 WCS/data.'
      ENDELSE
    ENDIF
  ENDIF

  IF eui_aia__has_routine('mreadfits_tilecomp') THEN BEGIN
    CATCH, err
    IF err EQ 0 THEN BEGIN
      IF KEYWORD_SET(verbose) THEN PRINT, 'Trying MREADFITS_TILECOMP for ', read_file
      MREADFITS_TILECOMP, read_file, index_tc, data_tc, /USE_SHARED_LIB, SILENT=(NOT KEYWORD_SET(verbose))
      image = data_tc
      header = eui_aia__index_to_header(index_tc, read_file, image)
      CATCH, /CANCEL
      RETURN
    ENDIF ELSE BEGIN
      CATCH, /CANCEL
    ENDELSE
  ENDIF

  IF eui_aia__has_routine('mrdfits') THEN BEGIN
    IF KEYWORD_SET(verbose) THEN PRINT, 'Reading with MRDFITS: ', read_file
    image = MRDFITS(read_file, 0, header)
  ENDIF ELSE IF eui_aia__has_routine('mreadfits') THEN BEGIN
    IF KEYWORD_SET(verbose) THEN PRINT, 'Reading with MREADFITS: ', read_file
    MREADFITS, read_file, index_m, data_m, QUIET=(NOT KEYWORD_SET(verbose))
    image = data_m
    header = eui_aia__index_to_header(index_m, read_file, image)
  ENDIF ELSE BEGIN
    IF KEYWORD_SET(verbose) THEN PRINT, 'Reading with READFITS: ', read_file
    image = READFITS(read_file, header)
  ENDELSE
END

FUNCTION eui_aia__percentile, data, pct
  COMPILE_OPT idl2
  good = WHERE(FINITE(data), ngood)
  IF ngood EQ 0 THEN RETURN, !VALUES.D_NAN
  s = DOUBLE(data[good])
  s = s[SORT(s)]
  IF ngood EQ 1 THEN RETURN, s[0]
  pos = (DOUBLE(pct) / 100.0D0) * DOUBLE(ngood - 1L)
  i0 = LONG(FLOOR(pos))
  i1 = LONG(CEIL(pos))
  f = pos - DOUBLE(i0)
  RETURN, (1.0D0 - f) * s[i0] + f * s[i1]
END

FUNCTION eui_aia__display_image, img, header, DRANGE=drange, NO_EXPNORM=no_expnorm
  COMPILE_OPT idl2
  image_top = 239B
  exptime = eui_aia__sxpar_dbl(header, ['EXPTIME', 'XPOSURE'], FOUND=efound)
  d = DOUBLE(img)
  IF (NOT KEYWORD_SET(no_expnorm)) AND efound AND (exptime GT 0D0) THEN d = d / exptime
  finite = WHERE(FINITE(d), nfin)
  IF nfin EQ 0 THEN RETURN, BYTSCL(d, TOP=image_top)
  IF N_ELEMENTS(drange) EQ 2 THEN BEGIN
    lo = DOUBLE(drange[0])
    hi = DOUBLE(drange[1])
    IF hi LE lo THEN MESSAGE, 'DRANGE must be [min,max] with max > min.'
    RETURN, BYTSCL(d, MIN=lo, MAX=hi, TOP=image_top)
  ENDIF ELSE BEGIN
    lo = eui_aia__percentile(d[finite], 1.0D0)
    hi = eui_aia__percentile(d[finite], 99.7D0)
  ENDELSE
  d = (d > lo) < hi
  d = ALOG10(((d - lo) > 0D0) + 1D0)
  RETURN, BYTSCL(d, TOP=image_top)
END

FUNCTION eui_aia__display_scaled, img, header, MAX_SIZE=max_size, CROP=crop, DRANGE=drange
  COMPILE_OPT idl2
  IF N_ELEMENTS(max_size) EQ 0 THEN max_size = 2048L
  img_dims = SIZE(img, /DIMENSIONS)
  full_nx = LONG(img_dims[0])
  full_ny = LONG(img_dims[1])

  x0 = 0L
  y0 = 0L
  x1 = full_nx - 1L
  y1 = full_ny - 1L
  has_crop = N_ELEMENTS(crop) EQ 4
  IF has_crop THEN BEGIN
    x0 = LONG(ROUND(DOUBLE(crop[0]))) > 0L < (full_nx - 1L)
    y0 = LONG(ROUND(DOUBLE(crop[1]))) > 0L < (full_ny - 1L)
    x1 = LONG(ROUND(DOUBLE(crop[2]))) > 0L < (full_nx - 1L)
    y1 = LONG(ROUND(DOUBLE(crop[3]))) > 0L < (full_ny - 1L)
    IF x1 LT x0 THEN BEGIN
      tmp = x0 & x0 = x1 & x1 = tmp
    ENDIF
    IF y1 LT y0 THEN BEGIN
      tmp = y0 & y0 = y1 & y1 = tmp
    ENDIF
  ENDIF

  crop_data = DOUBLE(img[x0:x1, y0:y1])
  dims0 = SIZE(crop_data)
  nx = LONG(dims0[1])
  IF dims0[0] GE 2 THEN ny = LONG(dims0[2]) ELSE ny = 1L
  crop_data = REFORM(crop_data, nx, ny)

  ; For interactive clicking, always use the same display convention:
  ; preserve the image aspect ratio and scale so the longer display side is
  ; MAX_SIZE pixels.  The saved click coordinates are converted back through
  ; scale_x/scale_y, so triangulation still uses original image pixels.
  scale = DOUBLE(max_size) / DOUBLE(nx > ny)
  outnx = LONG(ROUND(DOUBLE(nx) * scale)) > 1L
  outny = LONG(ROUND(DOUBLE(ny) * scale)) > 1L
  scaled_data = CONGRID(crop_data, outnx, outny)
  scale_x = DOUBLE(outnx) / DOUBLE(nx)
  scale_y = DOUBLE(outny) / DOUBLE(ny)
  ; If a manual display range is supplied, match the common IDL workflow:
  ; TVSCL, CONGRID(data[x0:x1,y0:y1], ... ) > lo < hi.  In this explicit
  ; range mode, do not exposure-normalize or log-stretch the display.
  IF N_ELEMENTS(drange) EQ 2 THEN BEGIN
    lo = DOUBLE(drange[0])
    hi = DOUBLE(drange[1])
    IF hi LE lo THEN MESSAGE, 'DRANGE must be [min,max] with max > min.'
    disp = BYTSCL(scaled_data, MIN=lo, MAX=hi, TOP=239B)
  ENDIF ELSE BEGIN
    disp = eui_aia__display_image(scaled_data, header)
  ENDELSE

  RETURN, {image:disp, nx:outnx, ny:outny, scale_x:scale_x, scale_y:scale_y, $
           orig_nx:nx, orig_ny:ny, full_nx:full_nx, full_ny:full_ny, $
           x0:DOUBLE(x0), y0:DOUBLE(y0), x1:DOUBLE(x1), y1:DOUBLE(y1)}
END

PRO eui_aia__metadata, header, label, meta, USE_SUNSPICE=use_sunspice
  COMPILE_OPT idl2
  time = eui_aia__sxpar_str(header, ['DATE-AVG', 'DATE_AVG', 'T_OBS', 'DATE-OBS', 'DATE_OBS'], FOUND=tfound)
  dsun = eui_aia__sxpar_dbl(header, ['DSUN_OBS', 'DSUN-OBS'], FOUND=dfound)
  hgln = eui_aia__sxpar_dbl(header, ['HGLN_OBS', 'HGLN-OBS', 'CRLN_OBS', 'CRLN-OBS'], FOUND=lfound)
  hglt = eui_aia__sxpar_dbl(header, ['HGLT_OBS', 'HGLT-OBS', 'CRLT_OBS', 'CRLT-OBS'], FOUND=bfound)
  rsun = eui_aia__sxpar_dbl(header, ['RSUN_REF'], FOUND=rfound)
  IF NOT rfound THEN rsun = 695700000.0D0
  telescop = eui_aia__sxpar_str(header, ['TELESCOP'], FOUND=telFound)
  spice_observer = label
  IF telFound THEN spice_observer = telescop

  IF KEYWORD_SET(use_sunspice) AND ((NOT dfound) OR (NOT lfound) OR (NOT bfound)) THEN BEGIN
    IF eui_aia__has_routine('get_sunspice_lonlat') THEN BEGIN
      CATCH, serr
      IF serr EQ 0 THEN BEGIN
        GET_SUNSPICE_LONLAT, time, lon, lat, rad, OBSERVER=spice_observer
        IF NOT lfound THEN BEGIN & hgln = DOUBLE(lon) & lfound = 1B & ENDIF
        IF NOT bfound THEN BEGIN & hglt = DOUBLE(lat) & bfound = 1B & ENDIF
        IF NOT dfound THEN BEGIN & dsun = DOUBLE(rad) & dfound = 1B & ENDIF
        CATCH, /CANCEL
      ENDIF ELSE CATCH, /CANCEL
    ENDIF ELSE IF eui_aia__has_routine('get_sunspice_coord') THEN BEGIN
      CATCH, serr2
      IF serr2 EQ 0 THEN BEGIN
        coord = GET_SUNSPICE_COORD(time, OBSERVER=spice_observer)
        IF SIZE(coord, /TYPE) EQ 8 THEN BEGIN
          IF eui_aia__tag_exists(coord, 'lon') AND (NOT lfound) THEN BEGIN & hgln = coord.lon & lfound = 1B & ENDIF
          IF eui_aia__tag_exists(coord, 'lat') AND (NOT bfound) THEN BEGIN & hglt = coord.lat & bfound = 1B & ENDIF
          IF eui_aia__tag_exists(coord, 'radius') AND (NOT dfound) THEN BEGIN & dsun = coord.radius & dfound = 1B & ENDIF
        ENDIF
        CATCH, /CANCEL
      ENDIF ELSE CATCH, /CANCEL
    ENDIF
  ENDIF

  missing = ''
  IF NOT tfound THEN missing = missing + ' observation time'
  IF NOT dfound THEN missing = missing + ' DSUN_OBS'
  IF NOT lfound THEN missing = missing + ' HGLN_OBS'
  IF NOT bfound THEN missing = missing + ' HGLT_OBS'
  IF STRLEN(missing) GT 0 THEN MESSAGE, label + ' FITS metadata missing:' + missing + $
    '. Set USE_SUNSPICE if SunSPICE fallback is installed and appropriate.'

  meta = {label:label, time_str:time, dsun_m:DOUBLE(dsun), hgln_deg:DOUBLE(hgln), $
          hglt_deg:DOUBLE(hglt), rsun_ref_m:DOUBLE(rsun), $
          rsun_obs:eui_aia__sxpar_dbl(header, ['RSUN_OBS'], FOUND=rofound), $
          wav:eui_aia__sxpar_dbl(header, ['WAVELNTH'], FOUND=wfound), $
          instr:eui_aia__sxpar_str(header, ['INSTRUME'], FOUND=ifound), $
          telescop:telescop, $
          exptime:eui_aia__sxpar_dbl(header, ['EXPTIME', 'XPOSURE'], FOUND=exfound)}
END

FUNCTION eui_aia__observer, meta
  COMPILE_OPT idl2
  L = eui_aia__deg2rad(meta.hgln_deg)
  B = eui_aia__deg2rad(meta.hglt_deg)
  r = meta.dsun_m / meta.rsun_ref_m
  O = r * [COS(B)*COS(L), COS(B)*SIN(L), SIN(B)]
  ez = -eui_aia__unit(O)
  ex = [-SIN(L), COS(L), 0.0D0]
  ey = [-SIN(B)*COS(L), -SIN(B)*SIN(L), COS(B)]
  RETURN, {O:DOUBLE(O), ex:DOUBLE(ex), ey:DOUBLE(ey), ez:DOUBLE(ez), L:L, B:B}
END

FUNCTION eui_aia__pixel_shift_to_hpc_arcsec, header, dx_pix, dy_pix
  COMPILE_OPT idl2
  cdelt1 = eui_aia__sxpar_dbl(header, ['CDELT1'], FOUND=cd1found)
  cdelt2 = eui_aia__sxpar_dbl(header, ['CDELT2'], FOUND=cd2found)
  cunit1 = eui_aia__sxpar_str(header, ['CUNIT1'], FOUND=u1found)
  cunit2 = eui_aia__sxpar_str(header, ['CUNIT2'], FOUND=u2found)
  IF (NOT cd1found) OR (NOT cd2found) OR (NOT u1found) OR (NOT u2found) THEN $
      MESSAGE, 'Cannot convert HRI pixel jitter to HPC offset: missing CDELT/CUNIT.'

  pc11 = eui_aia__sxpar_dbl(header, ['PC1_1'], FOUND=p11)
  pc12 = eui_aia__sxpar_dbl(header, ['PC1_2'], FOUND=p12)
  pc21 = eui_aia__sxpar_dbl(header, ['PC2_1'], FOUND=p21)
  pc22 = eui_aia__sxpar_dbl(header, ['PC2_2'], FOUND=p22)
  IF NOT p11 THEN pc11 = 1.0D0
  IF NOT p12 THEN pc12 = 0.0D0
  IF NOT p21 THEN pc21 = 0.0D0
  IF NOT p22 THEN pc22 = 1.0D0

  dx_unit = DOUBLE(cdelt1) * (DOUBLE(pc11)*DOUBLE(dx_pix) + DOUBLE(pc12)*DOUBLE(dy_pix))
  dy_unit = DOUBLE(cdelt2) * (DOUBLE(pc21)*DOUBLE(dx_pix) + DOUBLE(pc22)*DOUBLE(dy_pix))
  RETURN, [eui_aia__rad_to_arcsec(eui_aia__ang_to_rad(dx_unit, cunit1)), $
           eui_aia__rad_to_arcsec(eui_aia__ang_to_rad(dy_unit, cunit2))]
END

FUNCTION eui_aia__csv_col, header, name
  COMPILE_OPT idl2
  w = WHERE(header EQ STRLOWCASE(name), n)
  IF n EQ 0 THEN RETURN, -1L
  RETURN, LONG(w[0])
END

FUNCTION eui_aia__hri_sequence_index, eui_file, fits_dir, start_time, end_time, OK=ok
  COMPILE_OPT idl2
  ok = 0B
  fl = FILE_SEARCH(fits_dir + '*hrieuv174*fits')
  IF N_ELEMENTS(fl) EQ 0 THEN RETURN, -1L
  IF NOT eui_aia__has_routine('n_name2date') THEN MESSAGE, 'N_NAME2DATE is required to map HRI FITS file to jitter CSV row.'
  IF NOT eui_aia__has_routine('nnearest_frame') THEN MESSAGE, 'NNEAREST_FRAME is required to map HRI FITS file to jitter CSV row.'
  dts = n_name2date(fl, /timeonly)
  tt1 = LONG(nnearest_frame(dts, start_time))
  tt2 = LONG(nnearest_frame(dts, end_time))
  base = STRLOWCASE(FILE_BASENAME(eui_file))
  FOR j = LONG(tt1), LONG(tt2) DO BEGIN
    IF STRLOWCASE(FILE_BASENAME(fl[j])) EQ base THEN BEGIN
      ok = 1B
      RETURN, LONG(j - tt1)
    ENDIF
  ENDFOR
  target_time = n_name2date(eui_file, /timeonly)
  rel = LONG(nnearest_frame(dts[tt1:tt2], target_time))
  ok = 1B
  RETURN, LONG(rel)
END

FUNCTION eui_aia__hri_of_jitter_arcsec, eui_file, eui_header, shift_csv, fits_dir, start_time, end_time, $
    PIX_SHIFT=pix_shift, FRAME_INDEX=frame_index, OK=ok
  COMPILE_OPT idl2
  ok = 0B
  pix_shift = [0.0D0, 0.0D0]
  frame_index = -1L
  IF N_ELEMENTS(shift_csv) EQ 0 THEN RETURN, [0.0D0, 0.0D0]
  IF STRLEN(STRTRIM(shift_csv, 2)) EQ 0 THEN RETURN, [0.0D0, 0.0D0]

  frame_index = eui_aia__hri_sequence_index(eui_file, fits_dir, start_time, end_time, OK=sok)
  IF NOT sok THEN MESSAGE, 'Could not map EUI/HRI FITS file to optical-flow jitter CSV row.'

  OPENR, lun, shift_csv, /GET_LUN
  line = ''
  READF, lun, line
  header = STRLOWCASE(STRTRIM(STRSPLIT(line, ',', /EXTRACT), 2))
  ix = eui_aia__csv_col(header, 'fullfov_of_correction_x_pix')
  iy = eui_aia__csv_col(header, 'fullfov_of_correction_y_pix')
  IF (ix LT 0) OR (iy LT 0) THEN BEGIN
    FREE_LUN, lun
    MESSAGE, 'HRI_OF_SHIFT_CSV must contain fullfov_of_correction_x_pix and fullfov_of_correction_y_pix.'
  ENDIF

  row_index = 0L
  found = 0B
  WHILE NOT EOF(lun) DO BEGIN
    READF, lun, line
    IF STRLEN(STRTRIM(line, 2)) EQ 0 THEN CONTINUE
    IF row_index EQ frame_index THEN BEGIN
      cols = STRTRIM(STRSPLIT(line, ',', /EXTRACT), 2)
      pix_shift = [DOUBLE(cols[ix]), DOUBLE(cols[iy])]
      found = 1B
      BREAK
    ENDIF
    row_index = row_index + 1L
  ENDWHILE
  FREE_LUN, lun
  IF NOT found THEN MESSAGE, 'Optical-flow jitter CSV does not contain the requested HRI frame row.'

  ok = 1B
  RETURN, eui_aia__pixel_shift_to_hpc_arcsec(eui_header, pix_shift[0], pix_shift[1])
END

FUNCTION eui_aia__coord_pair_rad, wcs, header, xy, ARCSEC=arcsec, HPC_OFFSET_ARCSEC=hpc_offset_arcsec
  COMPILE_OPT idl2
  coord = WCS_GET_COORD(wcs, DOUBLE(xy))
  sx = SIZE(coord, /DIMENSIONS)
  IF N_ELEMENTS(coord) LT 2 THEN MESSAGE, 'WCS_GET_COORD did not return two coordinates.'
  x = DOUBLE(coord[0])
  y = DOUBLE(coord[1])
  cunit1 = eui_aia__sxpar_str(header, ['CUNIT1'], FOUND=u1)
  cunit2 = eui_aia__sxpar_str(header, ['CUNIT2'], FOUND=u2)
  IF NOT u1 THEN MESSAGE, 'Missing CUNIT1; cannot safely convert helioprojective X.'
  IF NOT u2 THEN MESSAGE, 'Missing CUNIT2; cannot safely convert helioprojective Y.'
  xr = eui_aia__ang_to_rad(x, cunit1)
  yr = eui_aia__ang_to_rad(y, cunit2)
  IF N_ELEMENTS(hpc_offset_arcsec) EQ 2 THEN BEGIN
    xr = xr + eui_aia__arcsec_to_rad(DOUBLE(hpc_offset_arcsec[0]))
    yr = yr + eui_aia__arcsec_to_rad(DOUBLE(hpc_offset_arcsec[1]))
  ENDIF
  arcsec = [eui_aia__rad_to_arcsec(xr), eui_aia__rad_to_arcsec(yr)]
  RETURN, [xr, yr]
END

PRO eui_aia__set_ray_sign_mode, mode
  COMPILE_OPT idl2
  COMMON eui_aia_ray_signs, hpc_src_xsign, hpc_src_ysign, hpc_proj_xsign, hpc_proj_ysign

  ; Diagnostic sign modes for testing.  Mode 0 is the original unflipped
  ; helioprojective sign convention.  The remaining modes are retained only
  ; for old diagnostics.
  IF N_ELEMENTS(mode) EQ 0 THEN mode = 0L
  hpc_src_xsign = -1.0D0
  hpc_src_ysign = -1.0D0
  hpc_proj_xsign = -1.0D0
  hpc_proj_ysign = -1.0D0
  CASE LONG(mode) OF
    0: BEGIN
      hpc_src_xsign = 1.0D0 & hpc_src_ysign = 1.0D0
      hpc_proj_xsign = 1.0D0 & hpc_proj_ysign = 1.0D0
    END
    1: BEGIN
    END
    2: BEGIN
      hpc_proj_xsign = 1.0D0 & hpc_proj_ysign = 1.0D0
    END
    3: BEGIN
      hpc_src_xsign = 1.0D0 & hpc_src_ysign = 1.0D0
    END
    4: BEGIN
      hpc_src_xsign = 1.0D0
      hpc_proj_xsign = 1.0D0 & hpc_proj_ysign = 1.0D0
    END
    5: BEGIN
      hpc_src_xsign = -1.0D0 & hpc_src_ysign = 1.0D0
      hpc_proj_xsign = 1.0D0 & hpc_proj_ysign = 1.0D0
    END
    ELSE: MESSAGE, 'RAY_SIGN_MODE must be 0, 1, 2, 3, 4, or 5.'
  ENDCASE
END
FUNCTION eui_aia__ray, obs, theta
  COMPILE_OPT idl2
  COMMON eui_aia_ray_signs, hpc_src_xsign, hpc_src_ysign, hpc_proj_xsign, hpc_proj_ysign
  IF N_ELEMENTS(hpc_src_xsign) EQ 0 THEN eui_aia__set_ray_sign_mode, 0L
  ; Direct line-of-sight convention.  The signs here are controlled by
  ; RAY_SIGN_MODE for diagnostics; mode 0 is the original unflipped convention.
  u = hpc_src_xsign * TAN(theta[0]) * obs.ex + hpc_src_ysign * TAN(theta[1]) * obs.ey + obs.ez
  RETURN, eui_aia__unit(u)
END

FUNCTION eui_aia__hg_cart, lon_deg, lat_deg, radius_rsun
  COMPILE_OPT idl2
  lon = eui_aia__deg2rad(lon_deg)
  lat = eui_aia__deg2rad(lat_deg)
  r = DOUBLE(radius_rsun)
  RETURN, r * [COS(lat)*COS(lon), COS(lat)*SIN(lon), SIN(lat)]
END

FUNCTION eui_aia__ray_from_wcs, wcs, header, xy, obs, rsun_ref_m, HPC_OFFSET_ARCSEC=hpc_offset_arcsec
  COMPILE_OPT idl2
  ; For stereo rays, keep the direct line-of-sight convention that was tested
  ; against the EUI/AIA epipolar guide.  The SolarSoft HG surface converters are
  ; excellent for photospheric crop registration, but using them to construct an
  ; arbitrary off-surface ray reintroduces the sign/projection mismatch seen in
  ; the guide line.
  theta = eui_aia__coord_pair_rad(wcs, header, xy, HPC_OFFSET_ARCSEC=hpc_offset_arcsec)
  RETURN, eui_aia__ray(obs, theta)
END

FUNCTION eui_aia__project_stonyhurst_pixel, P, wcs, header, rsun_ref_m
  COMPILE_OPT idl2
  COMMON eui_aia_ray_signs, hpc_src_xsign, hpc_src_ysign, hpc_proj_xsign, hpc_proj_ysign
  IF N_ELEMENTS(hpc_proj_xsign) EQ 0 THEN eui_aia__set_ray_sign_mode, 0L
  ; Project an arbitrary 3-D Stonyhurst point into an observer image using the
  ; same local observer basis/sign convention as eui_aia__ray.
  L = eui_aia__deg2rad(eui_aia__sxpar_dbl(header, ['HGLN_OBS', 'HGLN-OBS', 'CRLN_OBS', 'CRLN-OBS'], FOUND=lfound))
  B = eui_aia__deg2rad(eui_aia__sxpar_dbl(header, ['HGLT_OBS', 'HGLT-OBS', 'CRLT_OBS', 'CRLT-OBS'], FOUND=bfound))
  dsun = eui_aia__sxpar_dbl(header, ['DSUN_OBS', 'DSUN-OBS'], FOUND=dfound)
  IF (NOT lfound) OR (NOT bfound) OR (NOT dfound) THEN $
      MESSAGE, 'Missing observer metadata for 3-D point projection.'
  O = (DOUBLE(dsun) / DOUBLE(rsun_ref_m)) * [COS(B)*COS(L), COS(B)*SIN(L), SIN(B)]
  ex = [-SIN(L), COS(L), 0.0D0]
  ey = [-SIN(B)*COS(L), -SIN(B)*SIN(L), COS(B)]
  ez = -eui_aia__unit(O)
  v = DOUBLE(P) - O
  vx = TOTAL(v * ex)
  vy = TOTAL(v * ey)
  vz = TOTAL(v * ez)
  IF vz LE 0D0 THEN RETURN, [!VALUES.D_NAN, !VALUES.D_NAN]
  hpln = eui_aia__rad2deg(hpc_proj_xsign * ATAN(vx, vz))
  hplt = eui_aia__rad2deg(hpc_proj_ysign * ATAN(vy, vz))
  cunit1 = eui_aia__sxpar_str(header, ['CUNIT1'], FOUND=u1)
  cunit2 = eui_aia__sxpar_str(header, ['CUNIT2'], FOUND=u2)
  IF NOT u1 THEN MESSAGE, 'Missing CUNIT1; cannot safely project point.'
  IF NOT u2 THEN MESSAGE, 'Missing CUNIT2; cannot safely project point.'
  RETURN, WCS_GET_PIXEL(wcs, [eui_aia__deg_to_unit(hpln, cunit1), $
                              eui_aia__deg_to_unit(hplt, cunit2)])
END

FUNCTION eui_aia__project_photosphere_pixel_ssw, P, wcs, header
  COMPILE_OPT idl2
  ; For r=1 photospheric checks, use the same SolarSoft surface conversion
  ; used by the crop tool.  This is a diagnostic of the WCS photospheric
  ; registration, separate from the arbitrary-height epipolar projection.
  IF NOT eui_aia__has_routine('wcs_conv_hg_hpc') THEN $
      MESSAGE, 'WCS_CONV_HG_HPC is required for photosphere projection.'
  radius = eui_aia__norm(P)
  IF radius LE 0D0 THEN RETURN, [!VALUES.D_NAN, !VALUES.D_NAN]
  lon = eui_aia__rad2deg(ATAN(P[1], P[0]))
  lat = eui_aia__rad2deg(ASIN((P[2] / radius) > (-1D0) < 1D0))
  WCS_CONV_HG_HPC, lon, lat, hpln, hplt, distance, WCS=wcs
  cunit1 = eui_aia__sxpar_str(header, ['CUNIT1'], FOUND=u1)
  cunit2 = eui_aia__sxpar_str(header, ['CUNIT2'], FOUND=u2)
  IF NOT u1 THEN MESSAGE, 'Missing CUNIT1; cannot safely project photosphere point.'
  IF NOT u2 THEN MESSAGE, 'Missing CUNIT2; cannot safely project photosphere point.'
  RETURN, WCS_GET_PIXEL(wcs, [eui_aia__deg_to_unit(hpln, cunit1), $
                              eui_aia__deg_to_unit(hplt, cunit2)])
END

FUNCTION eui_aia__photosphere_match_pixel_ssw, wcs_from, from_xy, wcs_to, to_header, GOOD=good
  COMPILE_OPT idl2
  ; Full SolarSoft photospheric registration path, matching the crop tool:
  ;   source pixel -> source HPC -> Stonyhurst HG at r=1 -> target HPC -> target pixel.
  ; Do not mix this diagnostic with the manual off-surface stereo ray.
  good = 0B
  IF NOT eui_aia__has_routine('wcs_conv_hpc_hg') THEN $
      MESSAGE, 'WCS_CONV_HPC_HG is required for photosphere diagnostic.'
  IF NOT eui_aia__has_routine('wcs_conv_hg_hpc') THEN $
      MESSAGE, 'WCS_CONV_HG_HPC is required for photosphere diagnostic.'
  coord = WCS_GET_COORD(wcs_from, DOUBLE(from_xy))
  CATCH, err
  IF err EQ 0 THEN BEGIN
    WCS_CONV_HPC_HG, DOUBLE(coord[0]), DOUBLE(coord[1]), hgln, hglt, hecr, WCS=wcs_from
    WCS_CONV_HG_HPC, DOUBLE(hgln), DOUBLE(hglt), hpln, hplt, distance, WCS=wcs_to
    CATCH, /CANCEL
    cunit1 = eui_aia__sxpar_str(to_header, ['CUNIT1'], FOUND=u1)
    cunit2 = eui_aia__sxpar_str(to_header, ['CUNIT2'], FOUND=u2)
    IF NOT u1 THEN MESSAGE, 'Missing CUNIT1; cannot safely project photosphere diagnostic.'
    IF NOT u2 THEN MESSAGE, 'Missing CUNIT2; cannot safely project photosphere diagnostic.'
    ap = WCS_GET_PIXEL(wcs_to, [eui_aia__deg_to_unit(hpln, cunit1), $
                                eui_aia__deg_to_unit(hplt, cunit2)])
    IF FINITE(ap[0]) AND FINITE(ap[1]) THEN BEGIN
      good = 1B
      RETURN, DOUBLE(ap)
    ENDIF
  ENDIF ELSE CATCH, /CANCEL
  RETURN, [!VALUES.D_NAN, !VALUES.D_NAN]
END

FUNCTION eui_aia__ray_sphere_intersect, O, u, radius, GOOD=good
  COMPILE_OPT idl2
  ; Closest forward intersection of observer ray O+s*u with a sphere centered
  ; on Sun center.  Used to ask: where should this EUI pixel fall in AIA if the
  ; clicked feature were exactly on the reference photosphere?
  good = 0B
  odotu = TOTAL(DOUBLE(O) * DOUBLE(u))
  o2 = TOTAL(DOUBLE(O)^2)
  disc = odotu^2 - (o2 - DOUBLE(radius)^2)
  IF disc LT 0D0 THEN RETURN, [!VALUES.D_NAN, !VALUES.D_NAN, !VALUES.D_NAN]
  s = -odotu - SQRT(disc)
  IF s LT 0D0 THEN s = -odotu + SQRT(disc)
  IF s LT 0D0 THEN RETURN, [!VALUES.D_NAN, !VALUES.D_NAN, !VALUES.D_NAN]
  good = 1B
  RETURN, DOUBLE(O) + s * DOUBLE(u)
END

FUNCTION eui_aia__triangulate, O1, u1, O2, u2, PARALLEL=parallel
  COMPILE_OPT idl2
  w0 = O1 - O2
  a = TOTAL(u1*u1)
  b = TOTAL(u1*u2)
  c = TOTAL(u2*u2)
  d = TOTAL(u1*w0)
  e = TOTAL(u2*w0)
  denom = a*c - b*b
  parallel = ABS(denom) LT 1.0D-10
  IF parallel THEN BEGIN
    nan3 = [!VALUES.D_NAN, !VALUES.D_NAN, !VALUES.D_NAN]
    RETURN, {P:nan3, P1:nan3, P2:nan3, s:!VALUES.D_NAN, t:!VALUES.D_NAN, $
             miss:!VALUES.D_NAN, denom:denom}
  ENDIF
  s = (b*e - c*d) / denom
  t = (a*e - b*d) / denom
  P1 = O1 + s*u1
  P2 = O2 + t*u2
  P = 0.5D0 * (P1 + P2)
  RETURN, {P:P, P1:P1, P2:P2, s:s, t:t, miss:eui_aia__norm(P1-P2), denom:denom}
END

FUNCTION eui_aia__points_from_input, points
  COMPILE_OPT idl2
  typ = SIZE(points, /TYPE)
  IF typ EQ 7 THEN BEGIN
    file = STRTRIM(points, 2)
    OPENR, lun, file, /GET_LUN
    line = ''
    READF, lun, line
    header = STRLOWCASE(STRTRIM(STRSPLIT(line, ',', /EXTRACT), 2))
    ix = WHERE(header EQ 'eui_x', nx)
    iy = WHERE(header EQ 'eui_y', ny)
    iax = WHERE(header EQ 'aia_x', nax)
    iay = WHERE(header EQ 'aia_y', nay)
    IF (nx EQ 0) OR (ny EQ 0) OR (nax EQ 0) OR (nay EQ 0) THEN BEGIN
      FREE_LUN, lun
      MESSAGE, 'POINTS CSV must contain columns: eui_x,eui_y,aia_x,aia_y'
    ENDIF
    nrow = 0L
    WHILE NOT EOF(lun) DO BEGIN
      READF, lun, line
      IF STRLEN(STRTRIM(line, 2)) EQ 0 THEN CONTINUE
      cols = STRTRIM(STRSPLIT(line, ',', /EXTRACT), 2)
      row = [DOUBLE(cols[ix[0]]), DOUBLE(cols[iy[0]]), DOUBLE(cols[iax[0]]), DOUBLE(cols[iay[0]])]
      IF nrow EQ 0 THEN arr = REFORM(row, 4, 1) ELSE arr = [[arr], REFORM(row, 4, 1)]
      nrow = nrow + 1L
    ENDWHILE
    FREE_LUN, lun
    IF nrow EQ 0 THEN MESSAGE, 'POINTS CSV did not contain any data rows.'
    RETURN, arr
  ENDIF

  IF typ EQ 8 THEN BEGIN
    tags = STRUPCASE(TAG_NAMES(points))
    needed = ['EUI_X', 'EUI_Y', 'AIA_X', 'AIA_Y']
    FOR i = 0, 3 DO IF TOTAL(tags EQ needed[i]) EQ 0 THEN MESSAGE, 'POINTS structure missing tag ' + needed[i]
    n = N_ELEMENTS(points)
    arr = DBLARR(4, n)
    FOR i = 0, n-1 DO BEGIN
      arr[0,i] = points[i].eui_x
      arr[1,i] = points[i].eui_y
      arr[2,i] = points[i].aia_x
      arr[3,i] = points[i].aia_y
    ENDFOR
    RETURN, arr
  ENDIF

  d = DOUBLE(points)
  dims = SIZE(d, /DIMENSIONS)
  IF N_ELEMENTS(dims) EQ 1 THEN BEGIN
    IF dims[0] NE 4 THEN MESSAGE, 'POINTS vector must contain exactly four values.'
    RETURN, REFORM(d, 4, 1)
  ENDIF
  IF dims[0] EQ 4 THEN RETURN, d
  IF dims[1] EQ 4 THEN RETURN, TRANSPOSE(d)
  MESSAGE, 'POINTS numeric array must be [4,n] or [n,4]: eui_x,eui_y,aia_x,aia_y.'
END

FUNCTION eui_aia__click_points, eui_img, eui_hdr, aia_img, aia_hdr, wcs_eui, wcs_aia, obs_eui, obs_aia, $
                                EUI_CROP=eui_crop, AIA_CROP=aia_crop, $
                                EUI_DRANGE=eui_drange, AIA_DRANGE=aia_drange, $
                                RSUN_REF=rsun_ref, AIA_X_OFFSET=aia_x_offset, AIA_Y_OFFSET=aia_y_offset, $
                                EUI_HPC_OFFSET_ARCSEC=eui_hpc_offset_arcsec
  COMPILE_OPT idl2
  
  COMMON eui_aia_ray_signs, hpc_src_xsign, hpc_src_ysign, hpc_proj_xsign, hpc_proj_ysign
  IF N_ELEMENTS(rsun_ref) EQ 0 THEN rsun_ref = 695700000.0D0
  IF N_ELEMENTS(aia_x_offset) EQ 0 THEN aia_x_offset = 0.0D0
  IF N_ELEMENTS(aia_y_offset) EQ 0 THEN aia_y_offset = 0.0D0
  IF N_ELEMENTS(eui_hpc_offset_arcsec) NE 2 THEN eui_hpc_offset_arcsec = [0.0D0, 0.0D0]
  eui_view = eui_aia__display_scaled(eui_img, eui_hdr, MAX_SIZE=2048L, CROP=eui_crop, $
                                     DRANGE=eui_drange)
  aia_view = eui_aia__display_scaled(aia_img, aia_hdr, MAX_SIZE=2048L, CROP=aia_crop, $
                                     DRANGE=aia_drange)

  CATCH, lcterr
  IF lcterr EQ 0 THEN BEGIN
    AIA_LCT, WAVELNTH='171', /LOAD
    CATCH, /CANCEL
  ENDIF ELSE BEGIN
    CATCH, /CANCEL
    LOADCT, 0, /SILENT
  ENDELSE
  TVLCT, 0, 0, 255, 250
  TVLCT, 255, 0, 0, 251
  TVLCT, 255, 255, 255, 255

  WINDOW, /FREE, TITLE='EUI: left click feature, right click to finish', XSIZE=eui_view.nx, YSIZE=eui_view.ny
  eui_win = !D.WINDOW
  TV, eui_view.image
  WINDOW, /FREE, TITLE='AIA: click corresponding feature', XSIZE=aia_view.nx, YSIZE=aia_view.ny
  aia_win = !D.WINDOW
  TV, aia_view.image
  cunit1_aia = eui_aia__sxpar_str(aia_hdr, ['CUNIT1'], FOUND=cu1)
  cunit2_aia = eui_aia__sxpar_str(aia_hdr, ['CUNIT2'], FOUND=cu2)
  npts = 0L

  PRINT, 'Interactive tie-pointing: click EUI point, then AIA point. Right click in EUI to finish.'
  PRINT, 'Displayed coordinates are scaled for viewing; saved tie points are converted back to original image pixels.'
  IF (aia_x_offset NE 0.0D0) OR (aia_y_offset NE 0.0D0) THEN $
      PRINT, 'AIA offset correction applied to ray calculation: subtract dx,dy = ', $
             STRTRIM(STRING(aia_x_offset), 2), ', ', STRTRIM(STRING(aia_y_offset), 2)
  IF (eui_hpc_offset_arcsec[0] NE 0.0D0) OR (eui_hpc_offset_arcsec[1] NE 0.0D0) THEN $
      PRINT, 'EUI/HRI HPC offset correction applied to ray calculation: add x,y arcsec = ', $
             STRTRIM(STRING(eui_hpc_offset_arcsec[0]), 2), ', ', $
             STRTRIM(STRING(eui_hpc_offset_arcsec[1]), 2)
  PRINT, 'EUI display origin in original pixels: ', STRTRIM(STRING(eui_view.x0), 2), ', ', $
         STRTRIM(STRING(eui_view.y0), 2)
  PRINT, 'AIA display origin in original pixels: ', STRTRIM(STRING(aia_view.x0), 2), ', ', $
         STRTRIM(STRING(aia_view.y0), 2)
  WHILE 1 DO BEGIN
    WSET, eui_win
    CURSOR, ex, ey, /DEVICE, /DOWN
    IF !MOUSE.BUTTON EQ 4 THEN BREAK
    point_index = npts
    label = STRTRIM(point_index, 2)
    PLOTS, [ex], [ey], PSYM=1, /DEVICE, COLOR=0, SYMSIZE=4.4, THICK=2
    PLOTS, [ex], [ey], PSYM=1, /DEVICE, COLOR=255, SYMSIZE=2.2, THICK=2
    XYOUTS, ex + 9, ey + 7, label, /DEVICE, COLOR=0, CHARSIZE=2.4
    XYOUTS, ex + 7, ey + 9, label, /DEVICE, COLOR=255, CHARSIZE=2.4
    ex0 = eui_view.x0 + DOUBLE(ex) / eui_view.scale_x
    ey0 = eui_view.y0 + DOUBLE(ey) / eui_view.scale_y

    ; Epipolar guide: sample distances along the EUI ray and project into AIA.
    CATCH, epierr
    IF epierr EQ 0 THEN BEGIN
      theta = eui_aia__coord_pair_rad(wcs_eui, eui_hdr, [ex0, ey0], ARCSEC=arc, $
                                      HPC_OFFSET_ARCSEC=eui_hpc_offset_arcsec)
      u = eui_aia__ray_from_wcs(wcs_eui, eui_hdr, [ex0, ey0], obs_eui, rsun_ref, $
                                HPC_OFFSET_ARCSEC=eui_hpc_offset_arcsec)
      ; Distance parameter s is measured from the observer in Rsun.  The
      ; feature is near the Sun, so sample around the observer-Sun distance
      ; rather than near the spacecraft.
      s0 = eui_aia__norm(obs_eui.O)
      ss = (s0 - 4.0D0) + DINDGEN(250) / 249.0D0 * 8.0D0
      xy = DBLARR(2, N_ELEMENTS(ss))
      height_line = DBLARR(N_ELEMENTS(ss))
      FOR k = 0, N_ELEMENTS(ss)-1 DO BEGIN
        P = obs_eui.O + ss[k] * u
        xy[*, k] = eui_aia__project_stonyhurst_pixel(P, wcs_aia, aia_hdr, rsun_ref)
        height_line[k] = eui_aia__norm(P) - 1.0D0
      ENDFOR
      WSET, aia_win
      xguide = (xy[0,*] - aia_view.x0) * aia_view.scale_x
      yguide = (xy[1,*] - aia_view.y0) * aia_view.scale_y
      FOR k = 0, N_ELEMENTS(ss)-2 DO BEGIN
        IF FINITE(xguide[k]) AND FINITE(yguide[k]) AND FINITE(xguide[k+1]) AND FINITE(yguide[k+1]) THEN BEGIN
          IF FINITE(height_line[k]) AND FINITE(height_line[k+1]) AND (height_line[k] GE 0D0) AND (height_line[k+1] GE 0D0) THEN BEGIN
            PLOTS, xguide[k:k+1], yguide[k:k+1], /DEVICE, LINESTYLE=1, COLOR=251, THICK=2
          ENDIF ELSE IF FINITE(height_line[k]) AND FINITE(height_line[k+1]) AND (height_line[k] LT 0D0) AND (height_line[k+1] LT 0D0) THEN BEGIN
            PLOTS, xguide[k:k+1], yguide[k:k+1], /DEVICE, LINESTYLE=1, COLOR=250, THICK=2
          ENDIF ELSE BEGIN
            PLOTS, xguide[k:k+1], yguide[k:k+1], /DEVICE, LINESTYLE=1, COLOR=0, THICK=2
          ENDELSE
        ENDIF
      ENDFOR
      CATCH, /CANCEL
    ENDIF ELSE CATCH, /CANCEL

    WSET, aia_win
    CURSOR, ax, ay, /DEVICE, /DOWN
    IF !MOUSE.BUTTON EQ 4 THEN BREAK
    PLOTS, [ax], [ay], PSYM=1, /DEVICE, COLOR=0, SYMSIZE=4.4, THICK=2
    PLOTS, [ax], [ay], PSYM=1, /DEVICE, COLOR=255, SYMSIZE=2.2, THICK=2
    XYOUTS, ax + 9, ay + 7, label, /DEVICE, COLOR=0, CHARSIZE=2.4
    XYOUTS, ax + 7, ay + 9, label, /DEVICE, COLOR=255, CHARSIZE=2.4
    ax0 = aia_view.x0 + DOUBLE(ax) / aia_view.scale_x
    ay0 = aia_view.y0 + DOUBLE(ay) / aia_view.scale_y
    ax_calc = ax0 - DOUBLE(aia_x_offset)
    ay_calc = ay0 - DOUBLE(aia_y_offset)
    row = [ex0, ey0, ax0, ay0]
    IF npts EQ 0 THEN pts = REFORM(row, 4, 1) ELSE pts = [[pts], REFORM(row, 4, 1)]
    npts = npts + 1L
    PRINT, 'Added point ', STRTRIM(STRING(point_index), 2), ' original pixels: ', $
           STRTRIM(STRING(ex0), 2), ', ', STRTRIM(STRING(ey0), 2), ', ', $
           STRTRIM(STRING(ax0), 2), ', ', STRTRIM(STRING(ay0), 2)
    CATCH, quick_err
    IF quick_err EQ 0 THEN BEGIN
      th_eui_q = eui_aia__coord_pair_rad(wcs_eui, eui_hdr, [ex0, ey0], ARCSEC=eui_arc_q, $
                                         HPC_OFFSET_ARCSEC=eui_hpc_offset_arcsec)
      th_aia_q = eui_aia__coord_pair_rad(wcs_aia, aia_hdr, [ax_calc, ay_calc], ARCSEC=aia_arc_q)
      u_eui_q = eui_aia__ray_from_wcs(wcs_eui, eui_hdr, [ex0, ey0], obs_eui, rsun_ref, $
                                      HPC_OFFSET_ARCSEC=eui_hpc_offset_arcsec)
      u_aia_q = eui_aia__ray_from_wcs(wcs_aia, aia_hdr, [ax_calc, ay_calc], obs_aia, rsun_ref)
      tri_q = eui_aia__triangulate(obs_eui.O, u_eui_q, obs_aia.O, u_aia_q, PARALLEL=parallel_q)
      radius_q = eui_aia__norm(tri_q.P)
      height_Mm_q = (radius_q - 1.0D0) * DOUBLE(rsun_ref) / 1.0D6
      miss_Mm_q = tri_q.miss * DOUBLE(rsun_ref) / 1.0D6
      IF parallel_q THEN BEGIN
        PRINT, 'Quick point ', STRTRIM(STRING(point_index), 2), ': rays nearly parallel; nominal height unavailable.'
      ENDIF ELSE BEGIN
        PRINT, 'Quick point ', STRTRIM(STRING(point_index), 2), ': height Mm=', $
               STRTRIM(STRING(height_Mm_q), 2), ' miss Mm=', STRTRIM(STRING(miss_Mm_q), 2)
      ENDELSE
      CATCH, /CANCEL
    ENDIF ELSE BEGIN
      CATCH, /CANCEL
      PRINT, 'Quick point ', STRTRIM(STRING(point_index), 2), ': nominal triangulation failed.'
    ENDELSE
  ENDWHILE
  IF npts EQ 0 THEN MESSAGE, 'No interactive tie points were selected.'
  RETURN, pts
END

FUNCTION eui_aia__quality, tri, radius, height, miss, delta_emit, rsun_ref
  COMPILE_OPT idl2
  flag = 'OK'
  note = 'OK'
  IF NOT FINITE(radius) THEN BEGIN & flag='OUTSIDE_SOLAR_LIMB_OR_BAD_WCS' & note='Non-finite triangulation result.' & RETURN, {flag:flag, note:note} & ENDIF
  IF ABS(tri.denom) LT 1.0D-10 THEN BEGIN & flag='NEAR_PARALLEL_RAYS' & note='Line-of-sight rays are nearly parallel.' & RETURN, {flag:flag, note:note} & ENDIF
  IF miss GT 0.05D0 THEN BEGIN & flag='LARGE_MISS_DISTANCE' & note='Closest approach distance exceeds 0.05 Rsun.' & ENDIF
  IF height LT 0D0 THEN BEGIN & flag='NEGATIVE_HEIGHT' & note='Triangulated point lies below reference photosphere.' & ENDIF
  IF ABS(delta_emit) GT 30D0 THEN BEGIN & flag='LARGE_LIGHT_TIME_MISMATCH' & note='Emission-time mismatch exceeds 30 s.' & ENDIF
  RETURN, {flag:flag, note:note}
END

PRO eui_aia__mc, base_pt, sigma_pix, nmc, wcs_eui, eui_hdr, wcs_aia, aia_hdr, obs_eui, obs_aia, meta, stats, $
                EUI_HPC_OFFSET_ARCSEC=eui_hpc_offset_arcsec
  COMPILE_OPT idl2
  IF nmc LE 0 THEN BEGIN
    stats = {median:!VALUES.D_NAN, sigma:!VALUES.D_NAN, p16:!VALUES.D_NAN, p84:!VALUES.D_NAN, miss_med:!VALUES.D_NAN}
    RETURN
  ENDIF
  h = DBLARR(nmc)
  m = DBLARR(nmc)
  FOR j = 0L, nmc-1L DO BEGIN
    p = DOUBLE(base_pt) + RANDOMN(seed, 4) * sigma_pix
    CATCH, err
    IF err EQ 0 THEN BEGIN
      th1 = eui_aia__coord_pair_rad(wcs_eui, eui_hdr, p[0:1], ARCSEC=a1, $
                                    HPC_OFFSET_ARCSEC=eui_hpc_offset_arcsec)
      th2 = eui_aia__coord_pair_rad(wcs_aia, aia_hdr, p[2:3], ARCSEC=a2)
      u1 = eui_aia__ray_from_wcs(wcs_eui, eui_hdr, p[0:1], obs_eui, meta.rsun_ref_m, $
                                 HPC_OFFSET_ARCSEC=eui_hpc_offset_arcsec)
      u2 = eui_aia__ray_from_wcs(wcs_aia, aia_hdr, p[2:3], obs_aia, meta.rsun_ref_m)
      tri = eui_aia__triangulate(obs_eui.O, u1, obs_aia.O, u2, PARALLEL=par)
      r = eui_aia__norm(tri.P)
      ; RSUN_REF is in metres.  Divide by 1e6 to return megametres (Mm).
      h[j] = (r - 1.0D0) * meta.rsun_ref_m / 1.0D6
      m[j] = tri.miss
      CATCH, /CANCEL
    ENDIF ELSE BEGIN
      CATCH, /CANCEL
      h[j] = !VALUES.D_NAN
      m[j] = !VALUES.D_NAN
    ENDELSE
  ENDFOR
  good = WHERE(FINITE(h), ngood)
  IF ngood EQ 0 THEN BEGIN
    stats = {median:!VALUES.D_NAN, sigma:!VALUES.D_NAN, p16:!VALUES.D_NAN, p84:!VALUES.D_NAN, miss_med:!VALUES.D_NAN}
  ENDIF ELSE BEGIN
    hg = h[good]
    mgood = WHERE(FINITE(m), nmg)
    IF nmg GT 0 THEN miss_med = MEDIAN(m[mgood]) ELSE miss_med = !VALUES.D_NAN
    stats = {median:MEDIAN(hg), sigma:STDDEV(hg), p16:eui_aia__percentile(hg, 16.0D0), $
             p84:eui_aia__percentile(hg, 84.0D0), miss_med:miss_med}
  ENDELSE
END

PRO eui_aia__write_csv, file, results
  COMPILE_OPT idl2
  OPENW, lun, file, /GET_LUN
  PRINTF, lun, 'index,eui_x,eui_y,aia_x,aia_y,eui_hpc_x_arcsec,eui_hpc_y_arcsec,aia_hpc_x_arcsec,aia_hpc_y_arcsec,x_rsun,y_rsun,z_rsun,lon_deg,lat_deg,radius_rsun,height_rsun,height_km,height_Mm,miss_distance_rsun,miss_distance_km,miss_distance_Mm,observer_separation_deg,delta_observation_time_sec,delta_emission_time_sec,height_median_Mm,height_sigma_Mm,height_p16_Mm,height_p84_Mm,quality_flag,quality_note'
  FOR i = 0, N_ELEMENTS(results)-1 DO BEGIN
    r = results[i]
    PRINTF, lun, r.index, r.eui_x, r.eui_y, r.aia_x, r.aia_y, $
      r.eui_hpc_x_arcsec, r.eui_hpc_y_arcsec, r.aia_hpc_x_arcsec, r.aia_hpc_y_arcsec, $
      r.x_rsun, r.y_rsun, r.z_rsun, r.lon_deg, r.lat_deg, r.radius_rsun, r.height_rsun, $
      r.height_km, r.height_Mm, r.miss_distance_rsun, r.miss_distance_km, r.miss_distance_Mm, $
      r.observer_separation_deg, r.delta_observation_time_sec, r.delta_emission_time_sec, $
      r.height_median_Mm, r.height_sigma_Mm, r.height_p16_Mm, r.height_p84_Mm, $
      '"' + STRTRIM(r.quality_flag, 2) + '"', '"' + STRTRIM(r.quality_note, 2) + '"', $
      FORMAT='(I0,27(",",G0.16),2(",",A))'
  ENDFOR
  FREE_LUN, lun
END

PRO eui_aia_stereo_height, eui_file, aia_file, RESULTS=results, $
    POINTS=points, INTERACTIVE=interactive, $
    EUI_CROP=eui_crop, AIA_CROP=aia_crop, $
    EUI_DRANGE=eui_drange, AIA_DRANGE=aia_drange, $
    AIA_X_OFFSET=aia_x_offset, AIA_Y_OFFSET=aia_y_offset, $
    EUI_HPC_X_OFFSET=eui_hpc_x_offset, EUI_HPC_Y_OFFSET=eui_hpc_y_offset, $
    HRI_OF_SHIFT_CSV=hri_of_shift_csv, HRI_FITS_DIR=hri_fits_dir, $
    HRI_OF_START_TIME=hri_of_start_time, HRI_OF_END_TIME=hri_of_end_time, $
    HRI_OF_REF_FILE=hri_of_ref_file, $
    RAY_SIGN_MODE=ray_sign_mode, $
    OUT_CSV=out_csv, OUT_SAV=out_sav, $
    SIGMA_PIX=sigma_pix, NMC=nmc, $
    USE_SUNSPICE=use_sunspice, NO_AIA_PREP=no_aia_prep, VERBOSE=verbose

  COMPILE_OPT idl2

  IF N_PARAMS() LT 2 THEN MESSAGE, 'Usage: eui_aia_stereo_height, eui_file, aia_file, RESULTS=results'
  IF N_ELEMENTS(sigma_pix) EQ 0 THEN sigma_pix = 1.0D0
  IF N_ELEMENTS(nmc) EQ 0 THEN nmc = 500L
  IF N_ELEMENTS(aia_x_offset) EQ 0 THEN aia_x_offset = 0.0D0
  IF N_ELEMENTS(aia_y_offset) EQ 0 THEN aia_y_offset = 0.0D0
  IF N_ELEMENTS(eui_hpc_x_offset) EQ 0 THEN eui_hpc_x_offset = 0.0D0
  IF N_ELEMENTS(eui_hpc_y_offset) EQ 0 THEN eui_hpc_y_offset = 0.0D0
  IF N_ELEMENTS(hri_fits_dir) EQ 0 THEN hri_fits_dir = FILE_DIRNAME(eui_file, /MARK_DIRECTORY)
  eui_hpc_offset_arcsec = [DOUBLE(eui_hpc_x_offset), DOUBLE(eui_hpc_y_offset)]

  IF N_ELEMENTS(ray_sign_mode) EQ 0 THEN ray_sign_mode = 0L
  eui_aia__set_ray_sign_mode, ray_sign_mode
  c_mps = 299792458.0D0

  eui_aia__read_fits_image, eui_file, eui_img, eui_hdr, /IS_EUI, VERBOSE=verbose
  eui_aia__read_fits_image, aia_file, aia_img, aia_hdr, /IS_AIA, $
                            NO_AIA_PREP=no_aia_prep, VERBOSE=verbose

  IF (N_ELEMENTS(hri_of_shift_csv) GT 0) AND (STRLEN(STRTRIM(hri_of_shift_csv, 2)) GT 0) THEN BEGIN
    IF N_ELEMENTS(hri_of_start_time) EQ 0 THEN MESSAGE, $ 
      'HRI_OF_START_TIME is required with HRI_OF_SHIFT_CSV; it must match the first frame used to build the CSV.'
    IF N_ELEMENTS(hri_of_end_time) EQ 0 THEN MESSAGE, $ 
      'HRI_OF_END_TIME is required with HRI_OF_SHIFT_CSV; it must match the last frame used to build the CSV.'
    IF N_ELEMENTS(hri_of_ref_file) EQ 0 THEN MESSAGE, $ 
      'HRI_OF_REF_FILE is required with HRI_OF_SHIFT_CSV; it must be the HRI frame used for the absolute HRI-FSI registration.'
    target_jitter_arcsec = eui_aia__hri_of_jitter_arcsec(eui_file, eui_hdr, hri_of_shift_csv, hri_fits_dir, $
      hri_of_start_time, hri_of_end_time, PIX_SHIFT=target_jitter_pix, FRAME_INDEX=target_jitter_frame, OK=jitter_ok)
    ref_jitter_arcsec = eui_aia__hri_of_jitter_arcsec(hri_of_ref_file, eui_hdr, hri_of_shift_csv, hri_fits_dir, $
      hri_of_start_time, hri_of_end_time, PIX_SHIFT=ref_jitter_pix, FRAME_INDEX=ref_jitter_frame, OK=ref_jitter_ok)
    jitter_arcsec = target_jitter_arcsec - ref_jitter_arcsec
    jitter_pix = target_jitter_pix - ref_jitter_pix
    eui_hpc_offset_arcsec = eui_hpc_offset_arcsec + jitter_arcsec
    IF KEYWORD_SET(verbose) THEN BEGIN
      PRINT, 'HRI OF target/ref frame rows: ', STRTRIM(STRING(target_jitter_frame), 2), ' ', STRTRIM(STRING(ref_jitter_frame), 2)
      PRINT, 'HRI OF relative correction pix x,y: ', STRTRIM(STRING(jitter_pix[0]), 2), ' ', STRTRIM(STRING(jitter_pix[1]), 2)
      PRINT, 'HRI OF relative correction arcsec x,y: ', STRTRIM(STRING(jitter_arcsec[0]), 2), ' ', STRTRIM(STRING(jitter_arcsec[1]), 2)
      PRINT, 'Total EUI/HRI HPC offset arcsec x,y: ', STRTRIM(STRING(eui_hpc_offset_arcsec[0]), 2), ' ', STRTRIM(STRING(eui_hpc_offset_arcsec[1]), 2)
    ENDIF
  ENDIF

  IF NOT eui_aia__has_routine('fitshead2wcs') THEN MESSAGE, 'FITSHEAD2WCS is required from SolarSoft WCS.'
  IF NOT eui_aia__has_routine('wcs_get_coord') THEN MESSAGE, 'WCS_GET_COORD is required from SolarSoft WCS.'
  wcs_eui = FITSHEAD2WCS(eui_hdr)
  wcs_aia = FITSHEAD2WCS(aia_hdr)

  eui_aia__metadata, eui_hdr, 'EUI', meta_eui, USE_SUNSPICE=use_sunspice
  eui_aia__metadata, aia_hdr, 'AIA', meta_aia, USE_SUNSPICE=use_sunspice
  rsun_ref = meta_eui.rsun_ref_m
  IF FINITE(meta_aia.rsun_ref_m) THEN rsun_ref = 0.5D0 * (meta_eui.rsun_ref_m + meta_aia.rsun_ref_m)
  meta_common = meta_eui
  meta_common.rsun_ref_m = rsun_ref

  obs_eui = eui_aia__observer(meta_common)
  meta_aia_common = meta_aia
  meta_aia_common.rsun_ref_m = rsun_ref
  obs_aia = eui_aia__observer(meta_aia_common)

  sep = eui_aia__rad2deg(ACOS((TOTAL(obs_eui.O*obs_aia.O) / (eui_aia__norm(obs_eui.O)*eui_aia__norm(obs_aia.O))) > (-1D0) < 1D0))

  teui = eui_aia__parse_time_sec(meta_eui.time_str, OK=tok1)
  taia = eui_aia__parse_time_sec(meta_aia.time_str, OK=tok2)
  IF NOT (tok1 AND tok2) THEN MESSAGE, 'Could not parse EUI/AIA observation times with ANYTIM2TAI or ANYTIM2UTC.'

  eui_date_ear_str = eui_aia__sxpar_str(eui_hdr, ['DATE_EAR', 'DATE-EAR'], FOUND=eui_date_ear_found)
  aia_date_obs_str = eui_aia__sxpar_str(aia_hdr, ['DATE-OBS', 'DATE_OBS'], FOUND=aia_date_obs_found)
  IF eui_date_ear_found THEN BEGIN
    teui_date_ear = eui_aia__parse_time_sec(eui_date_ear_str, OK=eui_date_ear_ok)
  ENDIF ELSE BEGIN
    teui_date_ear = teui
    eui_date_ear_ok = 0B
  ENDELSE
  IF aia_date_obs_found THEN BEGIN
    taia_date_obs = eui_aia__parse_time_sec(aia_date_obs_str, OK=aia_date_obs_ok)
  ENDIF ELSE BEGIN
    taia_date_obs = taia
    aia_date_obs_ok = 0B
  ENDELSE
  IF eui_date_ear_ok AND aia_date_obs_ok THEN BEGIN
    delta_obs = teui_date_ear - taia_date_obs
  ENDIF ELSE BEGIN
    delta_obs = teui - taia
  ENDELSE

  approx_emit_eui = teui - meta_eui.dsun_m / c_mps
  approx_emit_aia = taia - meta_aia.dsun_m / c_mps
  IF KEYWORD_SET(verbose) THEN BEGIN
    PRINT, 'EUI: ', STRTRIM(meta_eui.telescop, 2), ' ', STRTRIM(meta_eui.instr, 2), $
           ' wave=', STRTRIM(STRING(meta_eui.wav), 2), ' exptime=', STRTRIM(STRING(meta_eui.exptime), 2)
    PRINT, 'AIA: ', STRTRIM(meta_aia.telescop, 2), ' ', STRTRIM(meta_aia.instr, 2), $
           ' wave=', STRTRIM(STRING(meta_aia.wav), 2), ' exptime=', STRTRIM(STRING(meta_aia.exptime), 2)
    PRINT, 'Observer separation (deg): ', STRTRIM(STRING(sep), 2)
    IF eui_date_ear_ok AND aia_date_obs_ok THEN BEGIN
      PRINT, 'Emission time difference EUI DATE_EAR - AIA DATE_OBS (s): ', STRTRIM(STRING(delta_obs), 2)
    ENDIF ELSE BEGIN
      PRINT, 'Emission time difference fallback EUI metadata time - AIA metadata time (s): ', STRTRIM(STRING(delta_obs), 2)
    ENDELSE
    PRINT, 'Approx solar emission time difference EUI-AIA (s): ', STRTRIM(STRING(approx_emit_eui - approx_emit_aia), 2)
    PRINT, 'RAY_SIGN_MODE = ', STRTRIM(STRING(LONG(ray_sign_mode)), 2), ' (0 is original unflipped convention)'
    IF (aia_x_offset NE 0.0D0) OR (aia_y_offset NE 0.0D0) THEN $
        PRINT, 'AIA pointing offset correction: subtract dx,dy pixels = ', $
               STRTRIM(STRING(aia_x_offset), 2), ', ', STRTRIM(STRING(aia_y_offset), 2)
    IF (eui_hpc_offset_arcsec[0] NE 0.0D0) OR (eui_hpc_offset_arcsec[1] NE 0.0D0) THEN $
        PRINT, 'EUI/HRI pointing offset correction: add x,y arcsec = ', $
               STRTRIM(STRING(eui_hpc_offset_arcsec[0]), 2), ', ', $
               STRTRIM(STRING(eui_hpc_offset_arcsec[1]), 2)
  ENDIF

  IF N_ELEMENTS(points) GT 0 THEN BEGIN
    pts = eui_aia__points_from_input(points)
  ENDIF ELSE IF KEYWORD_SET(interactive) THEN BEGIN
    pts = eui_aia__click_points(eui_img, eui_hdr, aia_img, aia_hdr, wcs_eui, wcs_aia, obs_eui, obs_aia, $
                                EUI_CROP=eui_crop, AIA_CROP=aia_crop, $
                                EUI_DRANGE=eui_drange, AIA_DRANGE=aia_drange, RSUN_REF=rsun_ref, $
                                AIA_X_OFFSET=aia_x_offset, AIA_Y_OFFSET=aia_y_offset, $
                                EUI_HPC_OFFSET_ARCSEC=eui_hpc_offset_arcsec)
  ENDIF ELSE BEGIN
    MESSAGE, 'No POINTS supplied. Set /INTERACTIVE to click corresponding EUI/AIA points.'
  ENDELSE

  nvals = N_ELEMENTS(pts)
  IF (nvals MOD 4) NE 0 THEN MESSAGE, 'Tie-point array must contain 4 values per point: eui_x,eui_y,aia_x,aia_y.'
  npt = LONG(nvals / 4)
  pts = REFORM(DOUBLE(pts), 4, npt)
  IF npt LE 0 THEN MESSAGE, 'No tie points were provided or selected.'

  flag_blank = STRING(REPLICATE(32B, 64))
  note_blank = STRING(REPLICATE(32B, 192))
  template = {index:0L, eui_x:0D0, eui_y:0D0, aia_x:0D0, aia_y:0D0, $
    eui_hpc_x_arcsec:0D0, eui_hpc_y_arcsec:0D0, aia_hpc_x_arcsec:0D0, aia_hpc_y_arcsec:0D0, $
    x_rsun:0D0, y_rsun:0D0, z_rsun:0D0, lon_deg:0D0, lat_deg:0D0, radius_rsun:0D0, $
    height_rsun:0D0, height_km:0D0, height_Mm:0D0, miss_distance_rsun:0D0, $
    miss_distance_km:0D0, miss_distance_Mm:0D0, observer_separation_deg:0D0, $
    delta_observation_time_sec:0D0, delta_emission_time_sec:0D0, height_median_Mm:0D0, $
    height_sigma_Mm:0D0, height_p16_Mm:0D0, height_p84_Mm:0D0, $
    quality_flag:flag_blank, quality_note:note_blank}
  results = REPLICATE(template, npt)

  FOR i = 0L, npt-1L DO BEGIN
    p = pts[*, i]
    p_calc = p
    p_calc[2] = p_calc[2] - DOUBLE(aia_x_offset)
    p_calc[3] = p_calc[3] - DOUBLE(aia_y_offset)
    CATCH, perr
    IF perr EQ 0 THEN BEGIN
      th_eui = eui_aia__coord_pair_rad(wcs_eui, eui_hdr, p_calc[0:1], ARCSEC=eui_arc, $
                                       HPC_OFFSET_ARCSEC=eui_hpc_offset_arcsec)
      th_aia = eui_aia__coord_pair_rad(wcs_aia, aia_hdr, p_calc[2:3], ARCSEC=aia_arc)
      u_eui = eui_aia__ray_from_wcs(wcs_eui, eui_hdr, p_calc[0:1], obs_eui, rsun_ref, $
                                    HPC_OFFSET_ARCSEC=eui_hpc_offset_arcsec)
      u_aia = eui_aia__ray_from_wcs(wcs_aia, aia_hdr, p_calc[2:3], obs_aia, rsun_ref)
      tri = eui_aia__triangulate(obs_eui.O, u_eui, obs_aia.O, u_aia, PARALLEL=parallel)
      radius = eui_aia__norm(tri.P)
      height_rsun = radius - 1.0D0
      height_km = height_rsun * rsun_ref / 1000.0D0
      miss_km = tri.miss * rsun_ref / 1000.0D0
      lon_deg = eui_aia__rad2deg(ATAN(tri.P[1], tri.P[0]))
      lat_deg = eui_aia__rad2deg(ASIN((tri.P[2] / radius) > (-1D0) < 1D0))
      emit_eui = teui - eui_aia__norm(obs_eui.O - tri.P) * rsun_ref / c_mps
      emit_aia = taia - eui_aia__norm(obs_aia.O - tri.P) * rsun_ref / c_mps
      delta_emit = emit_eui - emit_aia
      q = eui_aia__quality(tri, radius, height_rsun, tri.miss, delta_emit, rsun_ref)
      eui_aia__mc, p_calc, sigma_pix, LONG(nmc), wcs_eui, eui_hdr, wcs_aia, aia_hdr, $
        obs_eui, obs_aia, meta_common, stats, EUI_HPC_OFFSET_ARCSEC=eui_hpc_offset_arcsec

      results[i] = {index:i, eui_x:p[0], eui_y:p[1], aia_x:p[2], aia_y:p[3], $
        eui_hpc_x_arcsec:eui_arc[0], eui_hpc_y_arcsec:eui_arc[1], $
        aia_hpc_x_arcsec:aia_arc[0], aia_hpc_y_arcsec:aia_arc[1], $
        x_rsun:tri.P[0], y_rsun:tri.P[1], z_rsun:tri.P[2], $
        lon_deg:lon_deg, lat_deg:lat_deg, radius_rsun:radius, height_rsun:height_rsun, $
        height_km:height_km, height_Mm:height_km/1000.0D0, miss_distance_rsun:tri.miss, $
        miss_distance_km:miss_km, miss_distance_Mm:miss_km/1000.0D0, $
        observer_separation_deg:sep, delta_observation_time_sec:delta_obs, $
        delta_emission_time_sec:delta_emit, height_median_Mm:stats.median, $
        height_sigma_Mm:stats.sigma, height_p16_Mm:stats.p16, height_p84_Mm:stats.p84, $
        quality_flag:q.flag, quality_note:q.note}
      CATCH, /CANCEL
    ENDIF ELSE BEGIN
      CATCH, /CANCEL
      results[i] = template
      results[i].index = i
      results[i].eui_x = p[0]
      results[i].eui_y = p[1]
      results[i].aia_x = p[2]
      results[i].aia_y = p[3]
      results[i].quality_flag = 'OUTSIDE_SOLAR_LIMB_OR_BAD_WCS'
      results[i].quality_note = 'WCS conversion or triangulation failed for this point.'
    ENDELSE
    IF KEYWORD_SET(verbose) THEN BEGIN
      PRINT, 'Point ', STRTRIM(STRING(i), 2), ': height Mm=', $
             STRTRIM(STRING(results[i].height_Mm), 2), ' miss Mm=', $
             STRTRIM(STRING(results[i].miss_distance_Mm), 2), ' flag=', $
             STRTRIM(results[i].quality_flag, 2)
    ENDIF
  ENDFOR

  IF N_ELEMENTS(out_csv) GT 0 THEN eui_aia__write_csv, out_csv, results
  IF N_ELEMENTS(out_sav) GT 0 THEN SAVE, results, pts, eui_file, aia_file, FILENAME=out_sav
END



