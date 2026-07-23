from __future__ import annotations

from pathlib import Path
from typing import Any

import numpy as np
from scipy.io import readsav


def load_cube(path: str | Path, var_name: str) -> tuple[np.ndarray, dict[str, Any]]:
    """Load a cube from IDL .sav or .npz.

    The returned cube is always frame-first: (n_frame, ny, nx).
    """

    path = Path(path)
    metadata: dict[str, Any] = {"source": str(path), "var_name": var_name}
    if path.suffix.lower() == ".sav":
        data = readsav(str(path), python_dict=True, verbose=False)
        cube = np.asarray(data[var_name], dtype=np.float32)
        if "index1" in data:
            metadata["index1"] = data["index1"]
    elif path.suffix.lower() == ".npz":
        data = np.load(path, allow_pickle=True)
        cube = np.asarray(data[var_name], dtype=np.float32)
        if "index1" in data.files:
            metadata["index1"] = data["index1"]
    else:
        raise ValueError(f"Unsupported input format: {path}")

    if cube.ndim != 3:
        raise ValueError(f"{var_name} must be 3-D, got shape {cube.shape}")
    if cube.shape[0] > cube.shape[-1] and cube.shape[-1] < 1000:
        # Common IDL order can appear as (nx, ny, n_frame).
        cube = np.moveaxis(cube, -1, 0)
    return np.asarray(cube, dtype=np.float32), metadata


def robust_scale_from_sample(cube: np.ndarray) -> tuple[float, float]:
    sample = cube[:: max(1, cube.shape[0] // 12), ::8, ::8].astype(np.float32, copy=False)
    lo, hi = np.percentile(sample, (1.0, 99.7))
    return float(lo), float(hi)
