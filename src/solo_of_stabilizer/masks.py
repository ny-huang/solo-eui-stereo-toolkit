from __future__ import annotations

import cv2
import numpy as np

from .config import EventMaskConfig


def locate_cut_in_full(
    full_ref_u8: np.ndarray,
    cut_ref_u8: np.ndarray,
) -> tuple[int, int, float]:
    result = cv2.matchTemplate(full_ref_u8, cut_ref_u8, cv2.TM_CCOEFF_NORMED)
    _, max_val, _, max_loc = cv2.minMaxLoc(result)
    x0, y0 = max_loc
    return int(y0), int(x0), float(max_val)


def make_full_valid_mask(
    shape: tuple[int, int],
    border_full: int,
    event_mask: EventMaskConfig,
    cut_origin_yx: tuple[int, int] = (0, 0),
) -> np.ndarray:
    ny, nx = shape
    yy, xx = np.mgrid[:ny, :nx]
    valid = np.ones((ny, nx), dtype=np.uint8)
    valid[:border_full, :] = 0
    valid[-border_full:, :] = 0
    valid[:, :border_full] = 0
    valid[:, -border_full:] = 0

    y0, x0 = cut_origin_yx
    if event_mask.rectangle_xyxy is not None:
        xmin, ymin, xmax, ymax = event_mask.rectangle_xyxy
        rect = (xx >= x0 + xmin) & (xx <= x0 + xmax) & (yy >= y0 + ymin) & (yy <= y0 + ymax)
        valid[rect] = 0

    if event_mask.ellipse_xyrr is not None:
        cx, cy, rx, ry = event_mask.ellipse_xyrr
        ellipse = ((xx - (x0 + cx)) / rx) ** 2 + ((yy - (y0 + cy)) / ry) ** 2 <= 1.0
        valid[ellipse] = 0

    return valid


def downsample_mask(mask: np.ndarray, shape: tuple[int, int]) -> np.ndarray:
    small = cv2.resize(mask.astype(np.uint8), (shape[1], shape[0]), interpolation=cv2.INTER_NEAREST)
    return (small > 0).astype(np.uint8)
