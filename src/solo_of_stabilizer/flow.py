from __future__ import annotations

import cv2
import numpy as np
from scipy import ndimage


def robust_translation(vectors_xy: np.ndarray) -> tuple[np.ndarray, int, float]:
    if len(vectors_xy) == 0:
        return np.zeros(2, dtype=np.float64), 0, np.nan
    med = np.median(vectors_xy, axis=0)
    dist = np.linalg.norm(vectors_xy - med, axis=1)
    mad = np.median(np.abs(dist - np.median(dist))) + 1e-6
    inliers = dist <= max(0.22, np.median(dist) + 3.0 * mad)
    if np.count_nonzero(inliers) < 20:
        order = np.argsort(dist)
        inliers = np.zeros_like(dist, dtype=bool)
        inliers[order[: min(60, len(order))]] = True
    selected = vectors_xy[inliers]
    shift = np.median(selected, axis=0)
    spread = float(np.median(np.linalg.norm(selected - shift, axis=1)))
    return shift.astype(np.float64), int(len(selected)), spread


def estimate_pair_flow(prev_img: np.ndarray, next_img: np.ndarray, valid_mask: np.ndarray) -> tuple[np.ndarray, int, float, int]:
    features = cv2.goodFeaturesToTrack(
        prev_img,
        maxCorners=2200,
        qualityLevel=0.004,
        minDistance=8,
        blockSize=7,
        mask=(valid_mask * 255).astype(np.uint8),
    )
    if features is None or len(features) < 20:
        return np.zeros(2, dtype=np.float64), 0, np.nan, 0

    lk = dict(
        winSize=(31, 31),
        maxLevel=4,
        criteria=(cv2.TERM_CRITERIA_EPS | cv2.TERM_CRITERIA_COUNT, 45, 0.01),
    )
    next_pts, status, err = cv2.calcOpticalFlowPyrLK(prev_img, next_img, features, None, **lk)
    back_pts, back_status, _ = cv2.calcOpticalFlowPyrLK(next_img, prev_img, next_pts, None, **lk)

    p0 = features.reshape(-1, 2)
    p1 = next_pts.reshape(-1, 2)
    pb = back_pts.reshape(-1, 2)
    ok = (status.reshape(-1) == 1) & (back_status.reshape(-1) == 1)
    ok &= np.linalg.norm(pb - p0, axis=1) < 0.35

    h, w = valid_mask.shape
    x = np.clip(np.round(p1[:, 0]).astype(int), 0, w - 1)
    y = np.clip(np.round(p1[:, 1]).astype(int), 0, h - 1)
    ok &= valid_mask[y, x] > 0
    if err is not None and np.any(np.isfinite(err)):
        errv = err.reshape(-1)
        ok &= errv <= np.percentile(errv[np.isfinite(errv)], 80.0)

    vectors = p1[ok] - p0[ok]
    shift_xy, n_inliers, spread = robust_translation(vectors)
    return shift_xy, n_inliers, spread, int(np.count_nonzero(ok))


def estimate_jitter(
    work_cube: np.ndarray,
    valid_mask: np.ndarray,
    downsample: int,
    trend_sigma_frames: float,
    max_correction_pix: float,
) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    n = work_cube.shape[0]
    steps_xy_small = np.zeros((n, 2), dtype=np.float64)
    inliers = np.zeros(n, dtype=np.int32)
    tracked = np.zeros(n, dtype=np.int32)
    spread_small = np.zeros(n, dtype=np.float64)

    for i in range(1, n):
        steps_xy_small[i], inliers[i], spread_small[i], tracked[i] = estimate_pair_flow(work_cube[i - 1], work_cube[i], valid_mask)
        if i % 60 == 0:
            print(f"Estimated OF frame-pair {i}/{n - 1}", flush=True)

    steps_yx = steps_xy_small[:, ::-1] * downsample
    spread = spread_small * downsample
    median_steps = ndimage.median_filter(steps_yx, size=(11, 1), mode="nearest")
    deviation = np.linalg.norm(steps_yx - median_steps, axis=1)
    bad = (inliers < 30) | (spread > 1.2) | (deviation > 1.2)
    bad[0] = False
    steps_yx[bad] = median_steps[bad]

    cumulative = np.cumsum(steps_yx, axis=0)
    slow_trend = ndimage.gaussian_filter1d(cumulative, sigma=trend_sigma_frames, axis=0, mode="reflect")
    jitter = cumulative - slow_trend
    jitter -= np.median(jitter, axis=0, keepdims=True)
    correction = np.clip(-jitter, -max_correction_pix, max_correction_pix)
    diagnostics = np.column_stack([inliers, tracked, spread])
    return steps_yx, cumulative, correction, diagnostics


def apply_rigid_shifts(cube: np.ndarray, shifts_yx: np.ndarray) -> np.ndarray:
    corrected = np.empty_like(cube, dtype=np.float32)
    for i, frame in enumerate(cube):
        corrected[i] = ndimage.shift(
            frame.astype(np.float32, copy=False),
            shift=shifts_yx[i],
            order=3,
            mode="nearest",
            prefilter=True,
        )
    return corrected
