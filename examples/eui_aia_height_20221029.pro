; Worked 2022-10-29 HRI 174 / AIA 171 stereo-height call.
;
; Before running, set these environment variables:
;   EUI_FITS_DIR          directory containing EUI HRI/FSI FITS files
;   AIA_FITS_DIR          directory containing AIA 171 Level-1 FITS files
;   EUI_OF_SHIFT_CSV      full path to the OF shifts CSV
;   EUI_STEREO_RESULTS_DIR output directory for CSV/SAV results
;
; Run with:
;   .run examples/eui_aia_height_20221029.pro

COMPILE_OPT idl2

RESOLVE_ROUTINE, 'eui_aia_stereo_height', /COMPILE_FULL_FILE

hri_fits_dir = GETENV('EUI_FITS_DIR')
aia_fits_dir = GETENV('AIA_FITS_DIR')
shift_csv = GETENV('EUI_OF_SHIFT_CSV')
results_dir = GETENV('EUI_STEREO_RESULTS_DIR')

IF STRLEN(STRTRIM(hri_fits_dir, 2)) EQ 0 THEN MESSAGE, 'Set EUI_FITS_DIR.'
IF STRLEN(STRTRIM(aia_fits_dir, 2)) EQ 0 THEN MESSAGE, 'Set AIA_FITS_DIR.'
IF STRLEN(STRTRIM(shift_csv, 2)) EQ 0 THEN MESSAGE, 'Set EUI_OF_SHIFT_CSV.'
IF STRLEN(STRTRIM(results_dir, 2)) EQ 0 THEN MESSAGE, 'Set EUI_STEREO_RESULTS_DIR.'
IF NOT FILE_TEST(results_dir, /DIRECTORY) THEN FILE_MKDIR, results_dir

eui_file = hri_fits_dir + '/solo_L2_eui-hrieuv174-image_20221029T190420186_V01.fits'
aia_file = aia_fits_dir + '/aia.lev1_euv_12s.2022-10-29T190846Z.171.image_lev1.fits'
reference_hri = hri_fits_dir + '/solo_L2_eui-hrieuv174-image_20221029T191050187_V01.fits'

crop_eui = [1200L, 1000L, 1400L, 1200L]
crop_aia = [1680L, 2640L, 1750L, 2710L]

out_csv = results_dir + '/eui_aia_stereo_results_20221029T190420.csv'
out_sav = results_dir + '/eui_aia_stereo_results_20221029T190420.sav'

; Absolute HRI-FSI correction measured at REFERENCE_HRI.
absolute_hpc_x_arcsec = 3.1837579D0
absolute_hpc_y_arcsec = 6.5294439D0

eui_aia_stereo_height, eui_file, aia_file, RESULTS=results, $
  /INTERACTIVE, EUI_CROP=crop_eui, AIA_CROP=crop_aia, $
  EUI_DRANGE=[1000.0D0, 3000.0D0], AIA_DRANGE=[100.0D0, 1200.0D0], $
  AIA_X_OFFSET=0.0D0, AIA_Y_OFFSET=0.0D0, $
  EUI_HPC_X_OFFSET=absolute_hpc_x_arcsec, $
  EUI_HPC_Y_OFFSET=absolute_hpc_y_arcsec, $
  HRI_OF_SHIFT_CSV=shift_csv, HRI_FITS_DIR=hri_fits_dir + '/', $
  HRI_OF_START_TIME='19:00', HRI_OF_END_TIME='19:30', $
  HRI_OF_REF_FILE=reference_hri, RAY_SIGN_MODE=0L, $
  SIGMA_PIX=1.0D0, NMC=500L, OUT_CSV=out_csv, OUT_SAV=out_sav, /VERBOSE

PRINT, 'Stereo CSV: ', out_csv
PRINT, 'Stereo SAV: ', out_sav

END
