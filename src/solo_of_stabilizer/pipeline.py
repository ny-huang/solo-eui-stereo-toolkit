from __future__ import annotations

import csv
from pathlib import Path

import numpy as np
from astropy.io import fits

from .config import StabilizerConfig
from .diagnostics import save_before_after_gif, save_mask_preview, save_summary_plot, save_time_slice_diagnostics
from .flow import apply_rigid_shifts, estimate_jitter
from .io import load_cube, robust_scale_from_sample
from .masks import downsample_mask, locate_cut_in_full, make_full_valid_mask
from .preprocess import build_downsampled_work_cube, frame_to_uint8


def _write_shift_csv(path: Path, steps_yx: np.ndarray, cumulative_yx: np.ndarray, correction_yx: np.ndarray, diagnostics: np.ndarray) -> None:
    with path.open("w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(
            [
                "frame",
                "frame_number",
                "of_step_y_pix",
                "of_step_x_pix",
                "of_cumulative_y_pix",
                "of_cumulative_x_pix",
                "of_correction_y_pix",
                "of_correction_x_pix",
                "flow_inliers",
                "flow_tracked",
                "flow_spread_pix",
            ]
        )
        for i in range(len(correction_yx)):
            writer.writerow(
                [
                    i,
                    i + 1,
                    steps_yx[i, 0],
                    steps_yx[i, 1],
                    cumulative_yx[i, 0],
                    cumulative_yx[i, 1],
                    correction_yx[i, 0],
                    correction_yx[i, 1],
                    int(diagnostics[i, 0]),
                    int(diagnostics[i, 1]),
                    diagnostics[i, 2],
                ]
            )


def _write_fits(path: Path, corrected: np.ndarray, config: StabilizerConfig, correction_yx: np.ndarray, steps_yx: np.ndarray, diagnostics: np.ndarray) -> None:
    hdu = fits.PrimaryHDU(corrected.astype(np.float32, copy=False))
    hdr = hdu.header
    hdr["BUNIT"] = "DN"
    hdr["STABMTH"] = "fullfov_sparse_lk_of"
    hdr["DSFACT"] = config.downsample
    hdr["MAXCORR"] = config.max_correction_pix
    cols = [
        fits.Column(name="FRAME", format="J", array=np.arange(corrected.shape[0], dtype=np.int32)),
        fits.Column(name="OF_CORR_Y", format="D", array=correction_yx[:, 0]),
        fits.Column(name="OF_CORR_X", format="D", array=correction_yx[:, 1]),
        fits.Column(name="OF_STEP_Y", format="D", array=steps_yx[:, 0]),
        fits.Column(name="OF_STEP_X", format="D", array=steps_yx[:, 1]),
        fits.Column(name="FLOW_IN", format="J", array=diagnostics[:, 0].astype(np.int32)),
        fits.Column(name="FLOW_SPR", format="D", array=diagnostics[:, 2]),
    ]
    fits.HDUList([hdu, fits.BinTableHDU.from_columns(cols, name="OF_SHIFTS")]).writeto(path, overwrite=True)


def run_stabilization(config: StabilizerConfig) -> dict[str, Path]:
    config.output_dir.mkdir(parents=True, exist_ok=True)
    print(f"Reading full-FOV cube: {config.full_input}", flush=True)
    full_cube, full_meta = load_cube(config.full_input, config.full_var)
    lo, hi = robust_scale_from_sample(full_cube)
    out_shape = (full_cube.shape[1] // config.downsample, full_cube.shape[2] // config.downsample)

    if config.cut_input is not None:
        if not config.cut_var:
            raise ValueError("cut_var is required when cut_input is set")
        print(f"Reading science-cut cube: {config.cut_input}", flush=True)
        cut_cube, cut_meta = load_cube(config.cut_input, config.cut_var)
        full_ref = frame_to_uint8(full_cube[config.reference_frame_index], lo, hi, None, config.downsample)
        cut_ref = frame_to_uint8(cut_cube[config.reference_frame_index], lo, hi, None, config.downsample)
        cut_origin_yx = locate_cut_in_full(full_ref, cut_ref)
        cut_origin = cut_origin_yx[:2]
        template_score = cut_origin_yx[2]
        print(f"Located cut at y={cut_origin[0]}, x={cut_origin[1]} (score={template_score:.4f})", flush=True)
        output_cube = cut_cube
        index1 = cut_meta.get("index1")
    else:
        cut_origin = (0, 0)
        template_score = np.nan
        output_cube = full_cube
        index1 = full_meta.get("index1")

    full_mask = make_full_valid_mask(full_cube.shape[1:], config.border_full, config.event_mask, cut_origin)
    valid_mask_small = downsample_mask(full_mask, out_shape)
    work_cube = build_downsampled_work_cube(full_cube, lo, hi, config.downsample)
    mask_preview_frame = work_cube[work_cube.shape[0] // 2].copy()
    del full_cube

    steps_yx, cumulative_yx, correction_yx, diagnostics = estimate_jitter(
        work_cube,
        valid_mask_small,
        config.downsample,
        config.trend_sigma_frames,
        config.max_correction_pix,
    )
    del work_cube

    corrected = apply_rigid_shifts(output_cube, correction_yx)
    prefix = config.output_prefix
    npz_path = config.output_dir / f"{prefix}_cube.npz"
    np.savez_compressed(
        npz_path,
        corrected=corrected,
        of_correction_yx=correction_yx,
        of_steps_yx=steps_yx,
        of_cumulative_yx=cumulative_yx,
        flow_inliers=diagnostics[:, 0].astype(np.int32),
        flow_tracked=diagnostics[:, 1].astype(np.int32),
        flow_spread_pix=diagnostics[:, 2],
        cut_origin_yx=np.array(cut_origin, dtype=np.int32),
        template_match_score=np.array(template_score, dtype=np.float32),
        valid_mask_downsampled=valid_mask_small.astype(bool),
        index1=index1,
    )

    fits_path = config.output_dir / f"{prefix}_cube.fits"
    _write_fits(fits_path, corrected, config, correction_yx, steps_yx, diagnostics)

    csv_path = config.output_dir / f"{prefix}_shifts.csv"
    _write_shift_csv(csv_path, steps_yx, cumulative_yx, correction_yx, diagnostics)

    summary_plot = config.output_dir / f"{prefix}_diagnostics.png"
    save_summary_plot(summary_plot, output_cube, corrected, correction_yx, diagnostics)

    mask_plot = config.output_dir / f"{prefix}_mask.png"
    save_mask_preview(mask_plot, mask_preview_frame, valid_mask_small)

    gif_path = config.output_dir / f"{prefix}_before_after.gif"
    save_before_after_gif(gif_path, output_cube, corrected)

    timeslice_paths = save_time_slice_diagnostics(config.output_dir, prefix, output_cube, corrected, config.diagnostic_fractions)

    summary_path = config.output_dir / f"{prefix}_summary.txt"
    summary_path.write_text(
        "\n".join(
            [
                "Sparse Lucas-Kanade optical-flow stabilization",
                f"full_input: {config.full_input}",
                f"cut_input: {config.cut_input}",
                f"downsample: {config.downsample}",
                f"cut_origin_yx: {cut_origin}",
                f"template_score: {template_score}",
                f"median_flow_inliers: {float(np.median(diagnostics[:, 0])):.1f}",
                f"median_flow_spread_pix: {float(np.nanmedian(diagnostics[:, 2])):.4f}",
                f"correction_y_range: {correction_yx[:, 0].min():.4f} .. {correction_yx[:, 0].max():.4f}",
                f"correction_x_range: {correction_yx[:, 1].min():.4f} .. {correction_yx[:, 1].max():.4f}",
            ]
        )
        + "\n",
        encoding="utf-8",
    )

    return {
        "npz": npz_path,
        "fits": fits_path,
        "csv": csv_path,
        "diagnostics": summary_plot,
        "mask": mask_plot,
        "gif": gif_path,
        "summary": summary_path,
        "frame_x_timeslices": timeslice_paths[0],
        "frame_y_timeslices": timeslice_paths[1],
    }
