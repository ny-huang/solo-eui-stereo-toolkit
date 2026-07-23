from __future__ import annotations

import cv2
import numpy as np


def frame_to_uint8(
    frame: np.ndarray,
    lo: float,
    hi: float,
    out_shape: tuple[int, int] | None,
    downsample: int,
) -> np.ndarray:
    arr = np.clip(frame.astype(np.float32, copy=False), lo, hi)
    arr = np.log1p(arr - lo)
    scale = np.percentile(arr[::4, ::4], 99.0)
    if scale > 0:
        arr = arr / scale
    if out_shape is not None:
        arr = cv2.resize(arr, (out_shape[1], out_shape[0]), interpolation=cv2.INTER_AREA)
    sigma = 8.0 / downsample if out_shape else 8.0
    arr = arr - cv2.GaussianBlur(arr, (0, 0), sigmaX=sigma)
    p1, p99 = np.percentile(arr, (1.0, 99.0))
    if p99 <= p1:
        p1, p99 = float(arr.min()), float(arr.max())
    arr = np.clip((arr - p1) / (p99 - p1), 0, 1)
    return (arr * 255).astype(np.uint8)


def build_downsampled_work_cube(cube: np.ndarray, lo: float, hi: float, downsample: int) -> np.ndarray:
    n, ny, nx = cube.shape
    out_shape = (ny // downsample, nx // downsample)
    work = np.empty((n, out_shape[0], out_shape[1]), dtype=np.uint8)
    for i in range(n):
        work[i] = frame_to_uint8(cube[i], lo, hi, out_shape, downsample)
        if i % 60 == 0:
            print(f"Prepared downsampled frame {i}/{n - 1}", flush=True)
    return work
