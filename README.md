# Solar Orbiter EUI Jitter, Registration, and Stereo Toolkit

This repository packages the workflow developed for Solar Orbiter/EUI HRI 174
and SDO/AIA 171 observations on 2022-10-29.  It has three connected parts:

1. remove frame-to-frame HRI jitter with full-FOV sparse optical flow;
2. register HRI against nearly simultaneous EUI/FSI 174 images to establish an
   absolute pointing reference; and
3. measure three-dimensional feature positions and heights by EUI-AIA stereo
   tie-pointing and line-of-sight triangulation.

The worked event is included as a reproducibility example, but the reusable
code does not contain machine-specific paths.  It expects the user to supply
their own FITS data and pointing calibration.

The full technical handoff is in
[docs/HANDOFF.md](docs/HANDOFF.md).  The exact 2022-10-29 calibration
record is in [docs/CALIBRATION_20221029.md](docs/CALIBRATION_20221029.md).

The archived [2022-10-29 tie-point catalog](data/tiepoints/README.md) includes all 39 measured points and the frozen 37-point paper selection.

## Scientific workflow

```text
raw HRI 174 FITS sequence
  -> eui_readfits + SolarSoft common-FOV preprocessing
  -> full-FOV sparse optical-flow residual jitter correction
  -> per-frame correction CSV

nearly simultaneous HRI 174 + FSI 174
  -> WCS-resample FSI onto the HRI grid
  -> correlation registration in a stable crop
  -> absolute HRI pointing correction for a reference frame

HRI 174 + AIA 171 tie points
  -> eui_readfits for HRI
  -> read_sdo + aia_prep for AIA Level 1
  -> absolute HRI-FSI correction
  -> target-frame OF correction minus reference-frame OF correction
  -> SolarSoft WCS pixel-to-HPC conversion
  -> Stonyhurst observer rays and closest-ray triangulation
  -> height, miss distance, light-time diagnostics, and Monte Carlo uncertainty
```

## Requirements

### IDL/SolarSoft

- IDL with SolarSoft configured;
- the Solar Orbiter/EUI branch, including `eui_readfits`;
- the SDO/AIA branch, including `read_sdo` and `aia_prep`;
- SolarSoft WCS routines including `fitshead2wcs`, `wcs_get_coord`,
  `wcs_get_pixel`, `wcs_conv_hpc_hg`, and `wcs_conv_hg_hpc`;
- SunSPICE only when observer metadata is missing and `/USE_SUNSPICE` is used.

Add `idl/` and `idl/preprocess/` to the IDL path.  SolarSoft itself is not
vendored in this repository.

### Python optical-flow stage

Python 3.10 or later is recommended.

```bash
python -m venv .venv
python -m pip install -e .
```

The command-line entry point is:

```bash
solo-of-stabilize examples/tutorial_sample.yaml
```

## Quick start

### 1. Build a rough common-FOV HRI cube

Set `EUI_PROJECT_DIR` to a project directory containing `fits/`, edit the time
range in the templates, and run:

```idl
.run idl/preprocess/savs_template.pro
.run idl/preprocess/rough_wcs_preprocess_template.pro
```

This stage uses `eui_readfits`, `index2map`, and `sub_map` to remove large
header/pointing jumps.  It is intentionally retained before optical flow.

### 2. Estimate residual jitter

Edit a YAML configuration and run:

```bash
solo-of-stabilize examples/project_20221029.yaml
```

The important product for stereo pointing is `<prefix>_shifts.csv`, especially
the columns `fullfov_of_correction_x_pix` and
`fullfov_of_correction_y_pix`.

### 3. Establish an absolute HRI-FSI reference

```idl
eui_hri_fsi_offset, HRI_FILE=hri_file, FSI_FILE=fsi_file, $
  CROP_EUI=[1200L, 1000L, 1400L, 1200L], MAX_SHIFT=30L, $
  OUT_GIF=registration_gif, RESULTS=registration, /VERBOSE
```

Inspect the GIF before accepting the result.  The returned HRI WCS correction
must be converted through the HRI PC/CDELT matrix; the routine reports both
pixel and helioprojective arcsecond corrections.

### 4. Measure stereo heights

Use [examples/eui_aia_height_20221029.pro](examples/eui_aia_height_20221029.pro)
as a complete worked call.  The central call is:

```idl
eui_aia_stereo_height, eui_file, aia_file, RESULTS=results, $
  /INTERACTIVE, EUI_CROP=crop_eui, AIA_CROP=crop_aia, $
  EUI_HPC_X_OFFSET=absolute_hpc_x, EUI_HPC_Y_OFFSET=absolute_hpc_y, $
  HRI_OF_SHIFT_CSV=shift_csv, HRI_FITS_DIR=hri_fits_dir, $
  HRI_OF_START_TIME=of_start, HRI_OF_END_TIME=of_end, $
  HRI_OF_REF_FILE=reference_hri_file, RAY_SIGN_MODE=0, $
  SIGMA_PIX=1.0D0, NMC=500L, OUT_CSV=out_csv, OUT_SAV=out_sav, /VERBOSE
```

`RAY_SIGN_MODE=0` is the validated, unflipped convention.  Other sign modes
remain only for historical diagnostics and should not be used for science.

### 5. Inspect results

Open [notebooks/measurement_demo.ipynb](notebooks/measurement_demo.ipynb).  It
plots the included real OF shift series and can load any CSV written by
`eui_aia_stereo_height` to display heights, Monte Carlo intervals, miss
distances, and quality flags.

## Coordinate and calibration contract

- Pixel coordinates are IDL/SSW zero-based coordinates.
- Crop bounds are `[x0, y0, x1, y1]` and are inclusive.
- AIA Level-1 data are passed through `read_sdo + aia_prep` by default.
- The AIA WCS header used after prep is rebuilt from the prepped index; an
  original Level-1 header is never mixed with Level-1.5 pixels.
- HRI/FSI and HRI/AIA WCS use the complete PC/CDELT transform, so image roll is
  included.
- `HGLT_OBS` supplies the observer latitude/B0 geometry.  The image P/roll
  angle is carried by the FITS WCS PC matrix rather than applied manually.
- The total HRI correction for a target frame is:

```text
absolute HRI-FSI correction at reference frame
  + PC/CDELT * (OF correction[target] - OF correction[reference])
```

The crop tool defaults to zero pointing correction for portability.  Pass the
target frame's total HRI HPC correction explicitly when a tightly registered
crop is required.

- The stereo ray convention is `u = tan(theta_x) ex + tan(theta_y) ey + ez`.
- Height is `(|P| - 1) * RSUN_REF`, not distance from the solar center.
- Miss distance is the closest separation of the two sight lines and should be
  assessed together with morphology and Monte Carlo uncertainty.

## Repository layout

```text
idl/                         SolarSoft registration and stereo procedures
idl/preprocess/              FITS-to-SAV and rough common-FOV templates
src/solo_of_stabilizer/      Python full-FOV optical-flow stabilizer
examples/                    portable configs and 2022-10-29 calls
examples/data/               small shift/result examples
notebooks/                   measurement and diagnostic visualization
docs/                        detailed handoff and calibration record
tutorial_data/               small cubes for a Python smoke run
tests/                       lightweight package/schema tests
```

## Publication cautions

The 2022-10-29 absolute correction is not a universal HRI correction.  HRI
pointing varies with time, and each observing sequence needs its own absolute
HRI-FSI anchor plus frame-specific jitter series.  A visually plausible
epipolar line is necessary but not sufficient: report the correction inputs,
ray miss distance, Monte Carlo uncertainty, and tie-point selection method.

## License

The code in this repository is released under the MIT License.  SolarSoft and
instrument data remain subject to their own licenses and data policies.
