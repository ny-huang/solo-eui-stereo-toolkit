# Solar Orbiter EUI Jitter Correction, HRI-FSI Registration, and EUI-AIA Stereo Height Handoff

## 1. Project status

This project evolved from a routine that returned a plausible height into a
calibrated workflow with independent checks at every important coordinate
boundary. The current implementation includes:

- instrument-aware EUI HRI 174 FITS reading and metadata preservation;
- SDO/AIA 171 Level-1 reading through `read_sdo` and `aia_prep`;
- rough WCS/common-FOV preprocessing of the HRI sequence;
- frame-specific residual jitter correction from full-FOV sparse optical flow;
- absolute HRI pointing registration against nearly simultaneous FSI 174;
- combination of the absolute reference correction and relative OF correction;
- interactive or table-based EUI/AIA stereo tie-pointing;
- an epipolar guide projected with the same geometry as the measured rays;
- closest-ray 3D triangulation, light-time checks, quality flags, and Monte
  Carlo pixel uncertainty propagation;
- crop, GIF, WCS round-trip, and photospheric control diagnostics.

For the 2022-10-29 data, image registration and epipolar placement were checked
repeatedly against real solar structures. The central conclusion is that HRI
pointing cannot be represented by one fixed offset for all frames. An FSI
observation establishes an absolute pointing solution for one trusted HRI
reference frame. The full-FOV OF correction then propagates that solution to
each target HRI frame.

## 2. Final data flow

```text
raw HRI 174 FITS sequence
  -> eui_readfits
  -> IDL index2map/sub_map rough common-FOV correction
  -> Python full-FOV sparse optical flow
  -> frame-specific OF correction CSV

HRI 174 reference frame + nearly simultaneous FSI 174
  -> eui_readfits for both images
  -> FITSHEAD2WCS
  -> resample FSI onto the HRI pixel grid
  -> normalized-correlation shift search in a stable HRI crop
  -> absolute HRI pointing correction for the reference frame

target HRI 174 frame + AIA 171 Level 1
  -> HRI: eui_readfits
  -> AIA: read_sdo + aia_prep + STRUCT2FITSHEAD(prepped index)
  -> total target-frame HRI pointing correction
  -> pixel -> HPC -> observer line of sight
  -> closest points on the EUI and AIA rays
  -> 3D position, height, miss distance, timing, and uncertainty
```

## 3. Why absolute registration and relative jitter are separate

Optical flow provides a strong estimate of how a target HRI frame moved
relative to other HRI frames. It does not determine where the complete HRI
sequence belongs in an absolute solar coordinate system.

FSI 174 provides full-disk context and is therefore suitable for establishing
an absolute anchor. Its spatial resolution is lower than HRI, so it is better
suited to an overall pointing reference than to frame-by-frame subpixel
tracking of small coronal structures.

The final correction is therefore:

```text
C_total(target)
  = C_absolute_HRI_FSI(reference)
  + M_HRI(target) * [C_OF(target) - C_OF(reference)]
```

where:

- `C_absolute_HRI_FSI(reference)` is the reference HRI frame's absolute HPC
  correction;
- `C_OF` is the correction in HRI pixels from the optical-flow CSV;
- `M_HRI(target)` is the target header's PC/CDELT pixel-to-HPC transform;
- `C_OF(target) - C_OF(reference)` is the target correction relative to the
  absolute anchor.

Do not apply the same fixed HRI offset to every frame. Also do not use
`C_absolute + C_OF(target)` without subtracting the reference OF value. That
would count the reference-frame jitter twice.

## 4. HRI jitter removal

### 4.1 IDL rough correction

The first stage removes large WCS/header jumps before optical flow:

1. `savs_template.pro` finds HRI 174 FITS files in the selected time interval.
2. Every frame is read with `eui_readfits`, preserving `index1` and `data1`.
3. `rough_wcs_preprocess_template.pro` builds a SolarSoft map with `index2map`.
4. `sub_map` extracts a common physical FOV from every frame.
5. The result is saved as a rough common-FOV SAV cube.

This stage should not be removed. Asking optical flow to handle discontinuous
header jumps makes feature tracking less stable and increases the risk that
real solar evolution is interpreted as spacecraft jitter.

### 4.2 Full-FOV sparse optical flow

The Python stage estimates motion from a large FOV rather than only from the
small eruption crop:

1. Read the rough-corrected 2048 x 2048 HRI cube.
2. Read the 301 x 301 science cut.
3. Locate the science cut in the full FOV by template matching.
4. Downsample the full FOV for sparse Lucas-Kanade optical flow.
5. Mask the eruptive region and image borders.
6. Track many quiet-region features between adjacent frames.
7. Use robust median consensus to obtain one global translation per frame
   pair.
8. Accumulate frame-to-frame motion and isolate residual jitter from the smooth
   trend.
9. Apply the same global subpixel correction to the science cut.

Dense optical flow is not used to warp local solar morphology. Optical flow is
used only to estimate a global rigid translation.

The columns used by the stereo pointing routine are:

```text
fullfov_of_correction_x_pix
fullfov_of_correction_y_pix
```

CSV row ordering must exactly match the FITS sequence, start time, end time,
and sorting used to build the rough cube.

### 4.3 Worked optical-flow result

For the final 2022-10-29 run:

```text
full cube shape:              360 x 2048 x 2048
science cut shape:           360 x 301 x 301
cut origin in full FOV:      y=960, x=1180
template match score:        about 0.9846
median OF inliers:           about 1122 per frame
median OF spread:            about 0.144 original HRI pixels
Y correction range:          about -1.9174 to +2.2028 pixels
X correction range:          about -1.9304 to +1.8188 pixels
```

The corrected science cube is stored in FITS, NPZ, and TIFF formats. The FITS
cube has `NAXIS1=301`, `NAXIS2=301`, and `NAXIS3=360`. The 2048 x 2048 sequence
was used to estimate motion; the final pipeline applied and saved that motion
for the 301 x 301 science cut.

## 5. Absolute HRI-FSI registration

### 5.1 Reading and WCS construction

HRI and FSI are both read with the EUI team routine `eui_readfits`. This keeps
tile-compression handling, EUI index metadata, and instrument WCS treatment in
the supported SolarSoft path.

The WCS objects are built as:

```idl
wcs_hri = fitshead2wcs(hri_header)
wcs_fsi = fitshead2wcs(fsi_header)
```

### 5.2 Resampling FSI onto the HRI grid

For every zero-based pixel `(x_hri, y_hri)` in the chosen HRI crop:

```text
HRI pixel
  -> WCS_GET_COORD(wcs_hri)
  -> helioprojective coordinate
  -> WCS_GET_PIXEL(wcs_fsi)
  -> subpixel FSI coordinate
  -> interpolated FSI intensity
```

The resampled FSI image therefore has the HRI crop's pixel grid and shape.
CRPIX, CRVAL, CDELT, and the PC matrices from both instruments participate in
the transformation.

### 5.3 Roll and rotation

An early implementation compared scale and crops without consistently using
the full image rotation. It left a residual FOV difference and rotation. The
final method lets `FITSHEAD2WCS`, `WCS_GET_COORD`, and `WCS_GET_PIXEL` use each
instrument's complete PC matrix.

For the worked pair:

```text
FSI CROTA: about 3.0567 deg
HRI CROTA: about 2.3069 deg
```

The approximately 0.75 deg difference is included automatically during WCS
resampling. No separate manual `ROT` is applied.

### 5.4 Correlation search

After WCS resampling, the code searches integer translations in the stable HRI
crop `[1200,1000,1400,1200]`. The score for each candidate `(dx,dy)` is the
normalized correlation over the valid overlap:

```text
score = sum[(HRI-mean(HRI)) (FSI-mean(FSI))]
        / sqrt(sum(HRI-mean(HRI))^2 sum(FSI-mean(FSI))^2)
```

The best 2022-10-29 result was:

```text
shift applied to FSI on the HRI grid: dx=-7, dy=-13 HRI pixels
equivalent HRI WCS correction:        dx=+7, dy=+13 HRI pixels
normalized correlation score:         0.92143735
```

The pixel correction is mapped through the HRI PC/CDELT matrix:

```text
dHPC_x = CDELT1 * (PC1_1*dx + PC1_2*dy)
dHPC_y = CDELT2 * (PC2_1*dx + PC2_2*dy)
```

giving:

```text
dHPC_x = +3.1837579 arcsec
dHPC_y = +6.5294439 arcsec
```

This absolute correction belongs only to the HRI reference frame at
19:10:50.187 UT.

### 5.5 Why FSI is the reference

FSI is a full-disk telescope and provides direct disk-center and limb context.
HRI is a limited-FOV high-resolution telescope whose local WCS is more
sensitive to pointing and jitter. The project therefore uses FSI as the
absolute reference and corrects HRI.

This does not mean that FSI has zero pointing uncertainty. FSI absolute
pointing, its lower spatial resolution, PSF differences, and morphology matching
remain systematic uncertainties. The conclusion is only that FSI provides a
more reliable absolute anchor than the raw HRI pointing for this event.

## 6. AIA reading and preparation

AIA Level-1 data follow this default path:

```idl
read_sdo, aia_file, index, data
index = ensure_lvl_num(index, 1.0)
aia_prep, index, data, index_prep, data_prep
header_prep = struct2fitshead(index_prep, data_prep)
```

Some Level-1 files produced an index structure without `LVL_NUM`, while
`AIA2WCSMIN` dereferenced `index.lvl_num` directly. The routine now adds
`LVL_NUM=1.0` when the file is known or assumed to be Level 1, then calls
`aia_prep`.

The WCS header used after preparation is regenerated from `index_prep`. Mixing
Level-1 pixels or metadata with Level-1.5 pixels can produce a small but
scientifically important coordinate displacement. `/NO_AIA_PREP` is retained
only for intentional diagnostic comparisons.

## 7. Crop selection

`eui_aia_select_crops.pro` lets the user drag a square in EUI and computes the
corresponding AIA crop. Pixels are IDL/SSW zero-based. Crop bounds are inclusive
and use `[x0,y0,x1,y1]`.

EUI corners are mapped to AIA under a photospheric assumption:

```text
EUI pixel
  -> EUI HPC
  -> WCS_CONV_HPC_HG at r=1
  -> Stonyhurst longitude and latitude
  -> WCS_CONV_HG_HPC for AIA
  -> AIA pixel
```

The crop routine does not assume a coronal feature height. It only establishes
a useful display FOV; it does not determine the final 3D height.

The public crop tool defaults to zero pointing correction. For strict crop
registration, pass the target frame's complete HRI HPC correction explicitly.
Do not pass only the 2022-10-29 reference-frame offset for a different frame.

For display, the longer image dimension is scaled to at most 2048 pixels. Click
positions are converted back to original image coordinates before WCS use.

## 8. Stereo geometry

### 8.1 Pixel to helioprojective angle

Selected positions are original-image zero-based pixels. The routine calls:

```idl
coord = wcs_get_coord(wcs, [x, y])
```

`CUNIT1` and `CUNIT2` are inspected explicitly. Arcsec, arcmin, degree/deg, and
rad are supported and converted to radians.

The target frame's complete HRI correction is added to EUI helioprojective X
and Y before ray construction. The final solution does not use an empirical
AIA pixel offset.

### 8.2 Observer position and local basis

Observer geometry uses `DSUN_OBS`, `HGLN_OBS`, and `HGLT_OBS`:

```text
O  = (DSUN_OBS/RSUN_REF) [cos(B)cos(L), cos(B)sin(L), sin(B)]
ez = -O/|O|
ex = [-sin(L), cos(L), 0]
ey = [-sin(B)cos(L), -sin(B)sin(L), cos(B)]
```

`HGLT_OBS` supplies observer latitude and B0 geometry. Image P angle and
instrument roll are already included in pixel-to-HPC WCS through the PC matrix;
they must not be applied again manually.

### 8.3 Validated ray convention

The final unflipped convention is:

```text
u = tan(theta_x) ex + tan(theta_y) ey + ez
u = u / |u|
```

Use:

```text
RAY_SIGN_MODE=0
```

Modes 1 through 5 were retained only as historical sign diagnostics. They are
not scientific alternatives. The final investigation showed that the residual
displacement was primarily frame-dependent HRI pointing error, not a reason to
keep a flipped helioprojective sign.

### 8.4 Closest-ray triangulation

The two sight lines are:

```text
r1(s) = O_EUI + s u_EUI
r2(t) = O_AIA + t u_AIA
```

The code computes the closest points `P1` and `P2`, then uses:

```text
P = (P1 + P2)/2
miss_distance = |P1 - P2|
```

Height is:

```text
height_Mm = (|P| - 1) * RSUN_REF / 1e6
```

`height_Mm` is height above the reference photosphere. It is not distance from
the solar center. The solar-center distance is `radius_rsun = |P|`.

### 8.5 Epipolar guide

After an EUI click, the routine samples trial 3D points along the EUI ray and
projects them into AIA. The curve in the AIA window is the epipolar locus for
that EUI point.

Arbitrary-height guide projection and stereo ray construction use the same
observer basis and sign convention. Earlier guide displacements were diagnosed
through:

- pixel -> HPC -> pixel WCS round trips;
- matching AIA-prepped pixels with the prepped WCS header;
- checking `tan(theta)` and HPC signs;
- checking point-array orientation and x/y ordering;
- projecting EUI photospheric intersections into AIA;
- using FSI to establish that raw HRI pointing had frame-dependent offsets.

After sign consistency and HRI pointing calibration were fixed, the epipolar
guide consistently crossed visually corresponding structures.

The short black segment sometimes seen between colored sections of a guide is
not missing data. The plotting logic colors trial segments above and below the
reference photosphere separately. Black marks the segment crossing
`height=0`.

## 9. Time and light travel

Solar Orbiter was much closer to the Sun than Earth, so the EUI filename time
must not be compared naively with AIA `DATE_OBS`. For this event, EUI
`DATE_EAR` is compared with AIA `DATE_OBS` to represent when the same solar
emission reaches the Earth vicinity.

The worked pair had:

```text
EUI DATE_EAR - AIA DATE_OBS: about 1.569 s
```

For each triangulated point, the code also uses observer-to-point distance to
estimate emission times. A mismatch larger than 30 seconds is flagged as
`LARGE_LIGHT_TIME_MISMATCH`.

## 10. Monte Carlo uncertainty and ray miss

The default settings are `SIGMA_PIX=1` and `NMC=500`. Each trial perturbs all
four coordinates independently:

```text
eui_x, eui_y, aia_x, aia_y
```

The outputs include:

- `height_median_Mm`;
- `height_sigma_Mm`;
- `height_p16_Mm`;
- `height_p84_Mm`;
- an internal median miss distance.

The public package fixes an old output-unit bug. Monte Carlo heights had been
converted from meters with `/1e9`, making the reported statistics 1000 times
too small. The correct conversion is `/1e6`. The nominal `height_Mm`
calculation was already correct.

`miss_distance_Mm` is the closest 3D separation of the two raw clicked rays.
It is not the simple 2D distance between a displayed guide and an AIA click. A
small miss indicates geometric consistency but cannot prove that both clicks
identify the same physical plasma element. Morphology, passband response,
timing, and the epipolar constraint must still be considered.

## 11. Quality flags

The stereo routine can return:

- `OK`;
- `NEAR_PARALLEL_RAYS`;
- `LARGE_MISS_DISTANCE`;
- `NEGATIVE_HEIGHT`;
- `OUTSIDE_SOLAR_LIMB_OR_BAD_WCS`;
- `LARGE_LIGHT_TIME_MISMATCH`;
- `MISSING_METADATA`.

A scientific selection should not use `quality_flag` alone. Archive and inspect
at least:

```text
height_Mm
height_p16_Mm and height_p84_Mm
miss_distance_Mm
delta_emission_time_sec
observer_separation_deg
original clicked pixels
registration and epipolar QA images
```

## 12. Major problems resolved during development

1. Tile-compressed EUI FITS: use `eui_readfits` first so EUI-supported
   compression and metadata paths are preserved.
2. Missing AIA `LVL_NUM`: add the Level-1 tag before `aia_prep` when required.
3. AIA WCS mismatch: use only the header rebuilt from the prepped index with
   prepped pixels.
4. Small interactive windows: scale the longer side to 2048 and convert clicks
   back to original pixels.
5. Full-disk AIA context: support independent EUI/AIA crops and display ranges.
6. Tie-point labels: use black/white concentric symbols and labels that survive
   grayscale color tables.
7. Point ordering: standardize `[eui_x,eui_y,aia_x,aia_y]` with `[4,n]` or
   `[n,4]` input support.
8. Epipolar signs: use the same local observer basis for rays and 3D projection;
   retain mode 0 as the final unflipped convention.
9. B0, P, and roll: use observer latitude in the Stonyhurst basis and the PC
   matrix in WCS without applying an extra rotation.
10. HRI/FSI FOV and rotation: resample each HRI pixel through both complete WCS
    objects.
11. Absolute HRI pointing: correlation registration gave a +7,+13 HRI-pixel WCS
    correction for the reference frame.
12. Frame-dependent HRI jitter: use the full-FOV OF CSV instead of one offset
    for all frames.
13. Anchor combination: subtract reference OF correction from target OF
    correction to avoid double counting.
14. Solar emission timing: use EUI `DATE_EAR` and AIA `DATE_OBS`.
15. Monte Carlo units: change meter-to-Mm conversion from `/1e9` to `/1e6`.
16. CSV formatting: match the writer format to the 30-field output schema.

## 13. Validated scope

The most thoroughly tested configuration is:

- date: 2022-10-29;
- EUI HRI 174 sequence around 19:00-19:30 UT;
- absolute HRI-FSI anchor from the nearly simultaneous 19:10:50 UT pair;
- AIA 171 Level 1 processed through `aia_prep`;
- observer separation around 37.9 deg;
- active-region limb structures, the ejection, moss, and small-loop footpoint
  controls.

The framework can be used on other dates, but the 2022-10-29 absolute offset,
OF table, crop, and reference frame must not be reused without a new
calibration.

## 14. Recommended workflow for a new data set

1. Download HRI 174, FSI 174, and AIA 171 FITS covering the same interval.
2. Read HRI and FSI with `eui_readfits` and inspect PC/CDELT, CRPIX/CRVAL,
   DSUN_OBS, HGLN_OBS, and HGLT_OBS.
3. Build a rough common-FOV HRI sequence in SolarSoft.
4. Run full-FOV OF with a generous transient mask; inspect correction curves,
   GIFs, and time slices.
5. Select a nearly simultaneous HRI/FSI pair with clear shared morphology.
6. Run `eui_hri_fsi_offset` and inspect the score map and alternating GIF.
7. Record reference files, pixel correction, HPC correction, and reference CSV
   row.
8. Run the stereo routine for the target HRI frame with every jitter keyword
   supplied explicitly.
9. Check epipolar placement and near-zero-height controls such as moss or loop
   footpoints.
10. Repeat clicks to estimate operator scatter; do not rely only on one
    `SIGMA_PIX=1` Monte Carlo run.
11. Export CSV and SAV results and preserve the call script and QA products.

## 15. Constraints for future development

- Do not change the scientific default away from `RAY_SIGN_MODE=0`.
- Do not reintroduce an empirical AIA X offset without an independent AIA
  pointing calibration.
- Do not apply the reference HRI-FSI offset as the complete correction for all
  HRI frames.
- Do not add target OF directly to the absolute correction; subtract reference
  OF first.
- Do not mix AIA-prepped pixels with an original Level-1 header.
- Do not bypass `eui_readfits` except in an explicit fallback-reader test.
- Do not assume a coronal height in the crop tool; crop mapping is photospheric.
- Do not accept a height solely because the epipolar guide looks plausible;
  also check miss, uncertainty, timing, and low-height controls.
- Preserve the PC/CDELT transform and CUNIT handling in every pixel/HPC change.
- Compile modified IDL in the user's SSWIDL environment before scientific use.

## 16. Repository file responsibilities

```text
idl/eui_aia_stereo_height.pro
  Final interactive or table-based EUI-AIA stereo triangulation.

idl/eui_aia_select_crops.pro
  EUI square selection and photospheric AIA crop projection.

idl/eui_hri_fsi_offset.pro
  HRI-FSI WCS resampling, correlation registration, GIFs, and diagnostics.

idl/eui_hri_fsi_pointing_gif.pro
  Full-FOV HRI/FSI WCS comparison GIF.

idl/eui_hri_fsi_crop_gif.pro
  Selected HRI crop and corresponding resampled FSI visual QA.

idl/preprocess/*.pro
  Raw FITS -> SAV -> rough common-FOV cube.

src/solo_of_stabilizer/
  Full-FOV sparse-OF residual jitter package.

examples/eui_aia_height_20221029.pro
  Complete call template for the worked event.

notebooks/measurement_demo.ipynb
  OF correction and stereo CSV visualization and summary.
```

## 17. Remaining systematic uncertainties

- HRI and FSI share a 174 channel but differ in resolution and PSF. Correlation
  peak width should contribute to registration uncertainty.
- HRI 174 and AIA 171 have different temperature responses. The brightest
  pixel in each image may not identify the same plasma element.
- Feature evolution can affect thin, fast structures even when the corrected
  emission-time difference is small.
- FSI absolute pointing is not error-free; it is used as the more reliable
  reference, not as a perfect reference.
- A one-pixel Monte Carlo describes click uncertainty but not absolute
  pointing, OF model, FSI registration, PSF, or feature-identification
  systematics.
- `RSUN_REF` affects the conversion to Mm linearly. Values of 6.95508e8 m and
  6.95700e8 m differ by 0.192 Mm in solar radius and should not be mixed
  silently.
- Closest-ray triangulation uses infinite lines. The solution should remain in
  the forward geometry and physically near the Sun.
- Low-height control features are an important test for any remaining
  systematic pointing bias.

## 18. Final conclusion

The initial plausible heights were not sufficient evidence that the geometry
was correct. Confidence came from the combined checks: WCS round trips, AIA
prep/header consistency, epipolar projection, HRI-FSI roll and scale,
absolute pointing, frame-specific jitter, photospheric controls, 3D ray miss,
and light travel.

For the 2022-10-29 measurements, use the recorded FSI reference correction and
add the target HRI frame's OF correction relative to the reference frame. For a
new event, repeat both absolute HRI-FSI registration and frame-specific jitter
calibration before measuring heights.
