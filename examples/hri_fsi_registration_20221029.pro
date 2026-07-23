; Reproduce the absolute HRI-FSI pointing anchor used for 2022-10-29.
;
; Set EUI_FITS_DIR and EUI_STEREO_RESULTS_DIR before running.

COMPILE_OPT idl2

RESOLVE_ROUTINE, 'eui_hri_fsi_offset', /COMPILE_FULL_FILE

fits_dir = GETENV('EUI_FITS_DIR')
results_dir = GETENV('EUI_STEREO_RESULTS_DIR')
IF STRLEN(STRTRIM(fits_dir, 2)) EQ 0 THEN MESSAGE, 'Set EUI_FITS_DIR.'
IF STRLEN(STRTRIM(results_dir, 2)) EQ 0 THEN MESSAGE, 'Set EUI_STEREO_RESULTS_DIR.'
IF NOT FILE_TEST(results_dir, /DIRECTORY) THEN FILE_MKDIR, results_dir

hri_file = fits_dir + '/solo_L2_eui-hrieuv174-image_20221029T191050187_V01.fits'
fsi_file = fits_dir + '/solo_L2_eui-fsi174-image_20221029T191050193_V01.fits'
out_gif = results_dir + '/hri_fsi_offset_20221029T191050.gif'

eui_hri_fsi_offset, HRI_FILE=hri_file, FSI_FILE=fsi_file, $
  CROP_EUI=[1200L, 1000L, 1400L, 1200L], MAX_SHIFT=30L, $
  OUT_GIF=out_gif, RESULTS=registration, SCORE_MAP=score_map, /VERBOSE

PRINT, registration
END
