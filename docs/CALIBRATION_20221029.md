# 2022-10-29 Calibration Record

This file records the values that define the validated HRI pointing solution
for the worked EUI HRI 174 / AIA 171 event.  These values are an event-specific
calibration, not instrument-wide constants.

## Absolute HRI-FSI anchor

HRI reference frame:

```text
solo_L2_eui-hrieuv174-image_20221029T191050187_V01.fits
```

FSI reference frame:

```text
solo_L2_eui-fsi174-image_20221029T191050193_V01.fits
```

Time difference, HRI minus FSI:

```text
-0.0099999905 s
```

Registration crop in IDL zero-based HRI pixels:

```text
[1200, 1000, 1400, 1200]
```

Best shift to apply to the FSI image after WCS-resampling it onto the HRI grid:

```text
dx = -7 HRI pixels
dy = -13 HRI pixels
```

The equivalent correction to the HRI WCS is the opposite sign:

```text
dx = +7 HRI pixels
dy = +13 HRI pixels
```

After mapping through the HRI PC/CDELT matrix, the absolute helioprojective
correction used by the stereo routine is:

```text
EUI_HPC_X_OFFSET = +3.1837579 arcsec
EUI_HPC_Y_OFFSET = +6.5294439 arcsec
```

The normalized correlation score was:

```text
0.92143735
```

All 201 x 201 pixels in the chosen crop had valid FSI samples after WCS
resampling (`40401 / 40401`).  The final registration was also checked in an
alternating HRI/shifted-FSI GIF.

## Per-frame residual jitter

The optical-flow table was generated from the HRI 174 sequence selected over:

```text
19:00 to 19:30 UT
```

The source table in the worked project was:

```text
hrieuv174_fullfov_of_shifts.csv
```

The copy in this repository is:

```text
examples/data/hrieuv174_20221029_of_shifts.csv
```

Relevant columns:

```text
fullfov_of_correction_x_pix
fullfov_of_correction_y_pix
```

The correction used for a target HRI frame is relative to the absolute anchor:

```text
relative_pixel_correction = OF(target) - OF(reference)
relative_HPC_correction   = HRI_PC_CDELT * relative_pixel_correction
total_HPC_correction      = absolute_HRI_FSI_HPC + relative_HPC_correction
```

Subtracting the reference-frame OF value is essential.  Adding the absolute
registration and the target OF value directly would count the reference-frame
jitter twice and would move the epipolar line.

## Stereo settings

Validated ray convention:

```text
RAY_SIGN_MODE = 0
```

No empirical AIA shift is used in the final solution:

```text
AIA_X_OFFSET = 0
AIA_Y_OFFSET = 0
```

AIA Level-1 input is read with `read_sdo` and passed through `aia_prep` by
default.  The WCS header is regenerated from the prepped output structure.

## Optical-flow result summary

```text
full cube shape:                360 x 2048 x 2048
science cut shape:             360 x 301 x 301
cut origin in full FOV:        y=960, x=1180
template match score:          about 0.9846
median OF inliers per frame:   about 1122
median OF spread:              about 0.144 original HRI pixels
Y correction range:            about -1.9174 to +2.2028 pixels
X correction range:            about -1.9304 to +1.8188 pixels
```

## Values that must be archived with a measurement

For reproducibility, retain all of the following with each result set:

- EUI and AIA FITS basenames;
- the exact OF shift CSV and its time-selection interval;
- the HRI/FSI reference-frame basenames;
- absolute HRI HPC offsets;
- `RAY_SIGN_MODE`;
- EUI and AIA crop arrays;
- clicked/provided zero-based pixel coordinates;
- `SIGMA_PIX` and `NMC`;
- `RSUN_REF`, observer separation, emission-time mismatch, and miss distance;
- the registration and epipolar-guide screenshots/GIFs used for visual QA.
