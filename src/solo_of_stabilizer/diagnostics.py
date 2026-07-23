from __future__ import annotations

from pathlib import Path

import imageio.v3 as iio
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from PIL import Image, ImageDraw, ImageFont


def save_summary_plot(
    output_path: Path,
    original: np.ndarray,
    corrected: np.ndarray,
    correction_yx: np.ndarray,
    diagnostics: np.ndarray,
) -> None:
    vmin, vmax = np.percentile(original, (1.0, 99.7))
    raw_slice = original[:, original.shape[1] // 2, :]
    corr_slice = corrected[:, corrected.shape[1] // 2, :]

    fig, axes = plt.subplots(2, 2, figsize=(11, 8), constrained_layout=True)
    axes[0, 0].plot(correction_yx[:, 0], label="Y")
    axes[0, 0].plot(correction_yx[:, 1], label="X")
    axes[0, 0].set_title("Full-FOV OF correction")
    axes[0, 0].set_xlabel("Frame")
    axes[0, 0].set_ylabel("Original pixels")
    axes[0, 0].legend()

    axes[0, 1].plot(diagnostics[:, 0], label="inliers")
    axes[0, 1].plot(diagnostics[:, 2], label="spread px")
    axes[0, 1].set_title("Optical-flow tracking diagnostics")
    axes[0, 1].set_xlabel("Frame")
    axes[0, 1].legend()

    axes[1, 0].imshow(raw_slice, aspect="auto", cmap="gray", vmin=vmin, vmax=vmax)
    axes[1, 0].set_title("Before center-row time slice")
    axes[1, 0].set_xlabel("X pixel")
    axes[1, 0].set_ylabel("Frame")

    axes[1, 1].imshow(corr_slice, aspect="auto", cmap="gray", vmin=vmin, vmax=vmax)
    axes[1, 1].set_title("After center-row time slice")
    axes[1, 1].set_xlabel("X pixel")
    axes[1, 1].set_ylabel("Frame")

    fig.suptitle("Full-FOV sparse optical-flow jitter estimate")
    fig.savefig(output_path, dpi=160)
    plt.close(fig)


def save_before_after_gif(output_path: Path, original: np.ndarray, corrected: np.ndarray) -> None:
    lo, hi = np.percentile(original, (1.0, 99.7))
    try:
        font = ImageFont.truetype("arial.ttf", 15)
        small = ImageFont.truetype("arial.ttf", 12)
    except Exception:
        font = ImageFont.load_default()
        small = ImageFont.load_default()

    def scale(frame: np.ndarray) -> np.ndarray:
        return np.clip((frame - lo) / (hi - lo), 0, 1)

    frames = []
    separator = 5
    label_h = 26
    h, w = original.shape[1:]
    for i in range(original.shape[0]):
        left = (scale(original[i]) * 255).astype(np.uint8)
        right = (scale(corrected[i]) * 255).astype(np.uint8)
        canvas = np.full((h + label_h, w * 2 + separator, 3), 18, dtype=np.uint8)
        canvas[label_h:, :w, :] = left[:, :, None]
        canvas[label_h:, w + separator:, :] = right[:, :, None]
        im = Image.fromarray(canvas)
        draw = ImageDraw.Draw(im)
        draw.text((8, 5), "Before OF", fill=(245, 245, 245), font=font)
        draw.text((w + separator + 8, 5), "After OF", fill=(245, 245, 245), font=font)
        draw.text((canvas.shape[1] - 74, 7), f"{i+1:03d}/{original.shape[0]}", fill=(210, 210, 210), font=small)
        frames.append(np.asarray(im))
    iio.imwrite(output_path, frames, duration=0.045, loop=0)


def save_time_slice_diagnostics(output_dir: Path, prefix: str, original: np.ndarray, corrected: np.ndarray, fractions: list[float]) -> list[Path]:
    paths: list[Path] = []
    ny, nx = original.shape[1:]
    vmin, vmax = np.percentile(original, (1.0, 99.7))

    y_positions = [int(round((ny - 1) * f)) for f in fractions]
    row_path = output_dir / f"{prefix}_frame_x_timeslices.png"
    fig, axes = plt.subplots(len(y_positions), 2, figsize=(10, 3 * len(y_positions)), constrained_layout=True)
    if len(y_positions) == 1:
        axes = np.asarray([axes])
    for row, (frac, y) in enumerate(zip(fractions, y_positions)):
        axes[row, 0].imshow(original[:, y, :], aspect="auto", cmap="gray", vmin=vmin, vmax=vmax)
        axes[row, 0].set_title(f"Before: y={y} ({frac*100:.0f}%)")
        axes[row, 1].imshow(corrected[:, y, :], aspect="auto", cmap="gray", vmin=vmin, vmax=vmax)
        axes[row, 1].set_title(f"After: y={y} ({frac*100:.0f}%)")
        for ax in axes[row]:
            ax.set_xlabel("X pixel")
            ax.set_ylabel("Frame")
    fig.savefig(row_path, dpi=170)
    plt.close(fig)
    paths.append(row_path)

    x_positions = [int(round((nx - 1) * f)) for f in fractions]
    col_path = output_dir / f"{prefix}_frame_y_timeslices.png"
    fig, axes = plt.subplots(len(x_positions), 2, figsize=(10, 3 * len(x_positions)), constrained_layout=True)
    if len(x_positions) == 1:
        axes = np.asarray([axes])
    for row, (frac, x) in enumerate(zip(fractions, x_positions)):
        axes[row, 0].imshow(original[:, :, x], aspect="auto", cmap="gray", vmin=vmin, vmax=vmax)
        axes[row, 0].set_title(f"Before: x={x} ({frac*100:.0f}%)")
        axes[row, 1].imshow(corrected[:, :, x], aspect="auto", cmap="gray", vmin=vmin, vmax=vmax)
        axes[row, 1].set_title(f"After: x={x} ({frac*100:.0f}%)")
        for ax in axes[row]:
            ax.set_xlabel("Y pixel")
            ax.set_ylabel("Frame")
    fig.savefig(col_path, dpi=170)
    plt.close(fig)
    paths.append(col_path)
    return paths


def save_mask_preview(output_path: Path, frame: np.ndarray, valid_mask_small: np.ndarray) -> None:
    vmin, vmax = np.percentile(frame, (1.0, 99.7))
    fig, ax = plt.subplots(figsize=(6, 6), constrained_layout=True)
    ax.imshow(frame, cmap="gray", vmin=vmin, vmax=vmax, origin="upper")
    ax.imshow(np.ma.array(np.ones_like(valid_mask_small), mask=valid_mask_small.astype(bool)), cmap="Reds", alpha=0.35)
    ax.set_title("Downsampled OF mask")
    ax.set_xlabel("X pixel")
    ax.set_ylabel("Y pixel")
    fig.savefig(output_path, dpi=160)
    plt.close(fig)
