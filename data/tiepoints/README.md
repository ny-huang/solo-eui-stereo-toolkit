# 2022-10-29 HRIEUV-AIA tie points

[20221029_hrieuv_aia_tiepoints.csv](20221029_hrieuv_aia_tiepoints.csv)
archives **all 39 upstream rows**, including provenance and diagnostic columns.
The paper uses **37 rows with retained=True**, in seven epochs with counts
**3, 3, 6, 6, 9, 1, 9**. P05_point003 and P05_point004 are preserved but excluded.
The **six kernel=True rows** have median nominal radial height
**2.1712137509325644 Mm**, rounding to **2.17 Mm**. The 37-point median is
**2.2555361374948952 Mm**, not the kernel median. The median of all 39 archived
rows is 2.254640550252065 Mm. Original acceptance and later paper retention
are distinct selections.

## Source and export

The original 63 columns, row order, values, empty cells, and Boolean strings
were copied without numeric round-tripping from
`revision_20261019/data/09_stereo_all39.csv`.
Its SHA-256 is
`16c32471475376ec2e498d3ee4256c34a1ec474b5101358004974bcb473ea0bc`.
The frozen selections are those in `fig6_revision_20261201/build.py` and its
`tie_points.csv`: retain `retained_in_current_appendix`, then select retained
rows whose recorded feature class contains "kernel".

The original measurements reside in the analysis archive
`28R_stereo_remeasurement_model_blind_20260722_022606`.
Its `09_code_backup/finalize_28R_model_blind.py` assembles accepted raw trials,
without retriangulating them. Per-row trial paths and indices identify the
original measurement. Archived machine-specific file paths are provenance,
not portable download links; the raw FITS and external H-alpha/axis products
are not bundled here. No measurement, fit, or point selection was redone.

Six columns were appended: the two Boolean selections, explicit UTC epoch,
native EUI timestamp (also checked against FITS DATE-OBS), and Stonyhurst
longitude/latitude copied from each original trial CSV. No lon/lat was
newly calculated. Existing `epoch` identifiers E1--E7 were not overwritten;
`epoch_utc` gives their requested common-event UTC times.

## Selection, frames, ephemerides, and uncertainty

Points were identified manually in paired HRI 174 and AIA 171 images under
an epipolar constraint. The projected Solar Orbiter line of sight guides the
AIA counterpart choice; it is not a reconstructed strand trajectory.
The implementation is [eui_aia_stereo_height.pro](../../idl/eui_aia_stereo_height.pro).
The original campaign used its archived IDL implementation with SHA-256
`fb5266c34494f29bbd71249cbc75b834620e5db796f06ee8beebc7d10d53c1b1`;
this identifies the archived source, not a claim of byte identity with the
portable repository implementation.

- Pixels are IDL/SolarSoft zero-based full-image coordinates. EUI pixels are
  on the native image; AIA pixels are on the **aia_prep output**, not the
  unprepared Level-1 grid. Display cropping/resizing does not change them.
- EUI HPC Tx/Ty is seen from Solar Orbiter, AIA HPC Tx/Ty from SDO. Both are
  arcseconds with the respective FITS WCS, including PC/CDELT.
- The original solver uses heliocentric Cartesian **Stonyhurst**:
  observer vector proportional to
  [cos(latitude)cos(longitude), cos(latitude)sin(longitude), sin(latitude)].
  X points toward zero Stonyhurst longitude on the equator, Y toward positive
  longitude, and Z north. The closest approach of the two rays defines their
  midpoint as the reconstructed position.
- Original observer positions come from **DSUN_OBS, HGLN_OBS, HGLT_OBS in the
  observation FITS metadata**, using eui_readfits and read_sdo/aia_prep.
  The prepped AIA header is rebuilt from its prepped index. All seven original
  pairs have these observer keywords. The campaign did not set USE_SUNSPICE.
  This is not a Solar-MACH/JPL-Horizons triangulation.
- Photospheric radius is the mean of the two RSUN_REF values, with code
  fallback 695700000 m if a value is absent. The inspected input headers give
  EUI 695700000 m and AIA 696000000 m. Heights are radial above the adopted
  photosphere, not projected altitude.
- Native EUI DATE-OBS and Earth-arrival DATE_EAR are different clocks.
  Pairing uses the recorded Earth-arrival EUI time and actual AIA DATE-OBS;
  the native EUI time is separately preserved. All timestamp fields are UTC.
  Do not replace actual observations with requested epoch time or rounded times.
- The recorded campaign parameters were SIGMA_PIX=1.0, NMC=500,
  RAY_SIGN_MODE=0, AIA_X/Y_OFFSET=0. EUI absolute HPC corrections were
  (+3.1837579, +6.5294439) arcsec, plus target-minus-reference optical-flow
  jitter correction. The reference is
  solo_L2_eui-hrieuv174-image_20221029T191050187_V01.fits.
- Monte Carlo perturbs each of the four pixel coordinates with independent
  1-pixel Gaussian noise. The archived height_sigma_Mm is IDL STDDEV of finite
  trial heights; height_p16/p84 are percentiles, not a symmetric error bar.
  These are statistical tie-point uncertainties, not total systematic errors.
  A rerun need not reproduce identical Monte Carlo numbers.

**Not recorded:** original installed IDL, SolarSoft, eui_readfits, read_sdo,
aia_prep and WCS package versions; the upstream ephemeris/kernel version used
to populate the FITS observer keywords; the original Monte Carlo random seed.
These are not replaced by current software versions.

**Separate observer-geometry context only:** Solar-MACH **0.5.3** at
2022-10-29 19:12:00 UTC gives Solar Orbiter radius **0.460503640 AU** and absolute
longitude separation from Earth **38.004612 degrees**. These later contextual
values did not generate the archived heights.

## Column dictionary

All original fields are retained. Empty fields mean unavailable/not applicable;
do not interpret them as zero. Upstream annotation strings are historical
descriptions, not new physical claims.

| Column(s) | Meaning and units |
|---|---|
| time_group | Original campaign group P01--P07. |
| point_id | Unique group and one-based point label. |
| requested_event_time_UT | Requested common-event timestamp, UTC ISO-like string. |
| selected_EUI_DATE_EAR | Actual paired EUI Earth-arrival UTC. |
| selected_AIA_DATE_OBS | Actual paired AIA observation UTC. |
| EUI_file, AIA_file | Historical input FITS paths; AIA path is the input to aia_prep. |
| EUI_pixel_x, EUI_pixel_y | Full EUI image zero-based pixel coordinates. |
| AIA_pixel_x, AIA_pixel_y | Full prepped AIA zero-based pixel coordinates. |
| EUI_HPC_x_arcsec, EUI_HPC_y_arcsec | Solar Orbiter-view Tx, Ty, arcsec. |
| AIA_HPC_x_arcsec, AIA_HPC_y_arcsec | SDO-view Tx, Ty, arcsec. |
| point_3D_x_Mm, point_3D_y_Mm, point_3D_z_Mm | Reconstructed Stonyhurst Cartesian position, Mm. |
| height_Mm | Nominal two-ray radial height above adopted photosphere, Mm. |
| height_median_Mm | Median Monte Carlo height, Mm; distinct from nominal height. |
| height_sigma_Mm | Monte Carlo height standard deviation, Mm. |
| height_p16_Mm, height_p84_Mm | Monte Carlo height percentiles, Mm. |
| miss_distance_Mm | Minimum distance between the two rays, Mm. |
| delta_emission_time_sec | EUI minus AIA inferred emission time after light propagation correction, seconds. |
| observer_separation_deg | Original solver observer-vector angular separation, degrees; not the later Solar-MACH longitude separation. |
| quality_flag | Original triangulation quality string. |
| accepted | Original manual trial acceptance Boolean. |
| technical_comment | Original acceptance/review comment. |
| Earth_HPC_x_arcsec, Earth_HPC_y_arcsec | Reconstructed point projected into the Earth-side view, arcsec. |
| Halpha_paper_x_pixel, Halpha_paper_y_pixel | Coordinates in the 1016 by 1016 common H-alpha paper crop, zero-based pixels. |
| Halpha_inside_FOV | Whether the projected point lies within that crop. |
| Halpha_alignment_status | Recorded common-frame coverage/alignment status. |
| selected_Halpha_nominal_time | Chosen H-alpha nominal UTC time. |
| profile_start_time, profile_end_time | H-alpha profile acquisition start/end UTC. |
| profile_span_seconds | H-alpha acquisition span, seconds. |
| Halpha_time_difference_seconds | Archived H-alpha timing difference, seconds; see original frame audit for reference time. |
| local_Halpha_centroid_velocity_proxy_km_s | Local centroid pseudo-Doppler diagnostic, km/s; not a direct bulk speed. |
| local_Halpha_reliable_pixel_fraction | Fraction of reliable pixels in the local sample, dimensionless. |
| local_Halpha_sign | Recorded red/blue sign classification. |
| projection_click_residual_arcsec | Separation of projected and clicked Earth-side coordinates, arcsec. |
| accepted_trial | Accepted campaign trial number. |
| point_index_zero_based | Point index within the original trial, zero-based. |
| trial_csv_path | Historical path of original triangulation CSV. |
| s_arcsec | Along-axis curvilinear coordinate, arcsec. |
| s_over_L | Along-axis coordinate divided by full axis length, dimensionless. |
| signed_n_arcsec | Signed normal coordinate relative to the frozen axis, arcsec; sign convention belongs to that axis product. |
| nearest_axis_distance_arcsec | Distance to nearest frozen axis sample, arcsec. |
| nearest_axis_index | Index of the nearest frozen axis sample. |
| distance_to_target_s035_040_n1p8_arcsec | Archived distance to the named target region, arcsec; diagnostic only. |
| common_frame_x_arcsec, common_frame_y_arcsec | Empirically registered common-frame solar coordinates, arcsec. |
| analysis_role | Recorded role in downstream interpretation. |
| record_type | Original record category. |
| intersection_ellipse_semi_major_arcsec_68, intersection_ellipse_semi_minor_arcsec_68 | Optional 68% intersection-ellipse axes, arcsec; blank for these point rows. |
| intersection_ellipse_position_angle_deg | Optional ellipse angle, degrees; blank for these point rows. |
| epoch | Frozen epoch identifier E1--E7. |
| retained_in_current_appendix | Original frozen retention flag; preserved verbatim. |
| strand_group | Author-recorded feature/group description. |
| retained | Added Boolean, equal to frozen paper retention. |
| kernel | Added Boolean for the six retained recurrent-kernel measurements. |
| epoch_utc | Added requested common-event UTC timestamp with explicit Z suffix; not native EUI time. |
| EUI_DATE_OBS | Added native EUI observation UTC from figure metadata and verified FITS headers. |
| stonyhurst_lon_deg, stonyhurst_lat_deg | Added original trial longitude/latitude in Stonyhurst degrees. |

## Reading and reproducing

The CSV starts with comment lines. For example:

```python
import pandas as pd
d = pd.read_csv("data/tiepoints/20221029_hrieuv_aia_tiepoints.csv", comment="#")
paper = d[d.retained]
assert len(d) == 39 and len(paper) == 37
assert paper.groupby("epoch").size().tolist() == [3, 3, 6, 6, 9, 1, 9]
assert d.kernel.sum() == 6
assert round(d.loc[d.kernel, "height_Mm"].median(), 2) == 2.17
print(paper.height_Mm.median())
```

To reproduce nominal heights, obtain the exact FITS basenames listed in the
catalog and the optical-flow shift series described in
[CALIBRATION_20221029.md](../../docs/CALIBRATION_20221029.md).
Set up IDL/SolarSoft as in the repository README. For each time_group, supply
its recorded pair and a [4,n] DOUBLE array of EUI_pixel_x, EUI_pixel_y,
AIA_pixel_x, AIA_pixel_y to `POINTS=points` instead of `/INTERACTIVE` in
[the worked example](../../examples/eui_aia_height_20221029.pro).
Use the recorded absolute corrections, OF series/time window 19:00--19:30,
reference FITS, zero AIA offsets and RAY_SIGN_MODE=0 shown above. Keep
aia_prep enabled. Original campaign display crops were EUI [1170,970,1430,1230]
and AIA [1640,2600,1810,2770]; these do not affect supplied full-image points.

The routine's `eui_aia__ray_from_wcs`, `eui_aia__triangulate`, and
`eui_aia__mc` perform WCS-ray construction, closest-ray reconstruction, and
statistical uncertainty propagation. A direct CSV input to POINTS expects
`eui_x,eui_y,aia_x,aia_y`, not this archive's mixed metadata columns: construct
the numeric array or a separate four-column input. Do not add the pointing
correction twice to coordinates already reported as corrected HPC.

This publication is an export, not a new numerical reproduction run. Exact
Monte Carlo bitwise reproduction is unavailable without the historical seed.
Reproducing downstream H-alpha/Frenet diagnostics also requires their external
frozen products; the stereo routine alone does not generate those columns.
