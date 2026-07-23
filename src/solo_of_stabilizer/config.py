from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import yaml


@dataclass
class EventMaskConfig:
    """Event mask in science-cut pixel coordinates."""

    rectangle_xyxy: list[int] | None = None
    ellipse_xyrr: list[float] | None = None


@dataclass
class StabilizerConfig:
    full_input: Path
    full_var: str
    output_dir: Path
    output_prefix: str
    cut_input: Path | None = None
    cut_var: str | None = None
    reference_frame_index: int = 259
    downsample: int = 4
    border_full: int = 32
    event_mask: EventMaskConfig = field(default_factory=EventMaskConfig)
    max_correction_pix: float = 3.0
    trend_sigma_frames: float = 18.0
    diagnostic_fractions: list[float] = field(default_factory=lambda: [0.10, 0.30, 0.70, 0.90])


def _path(value: str | None, base_dir: Path) -> Path | None:
    if value is None:
        return None
    path = Path(value).expanduser()
    return path if path.is_absolute() else (base_dir / path).resolve()


def load_config(path: str | Path) -> StabilizerConfig:
    config_path = Path(path).expanduser().resolve()
    raw = yaml.safe_load(config_path.read_text(encoding="utf-8"))
    base_dir = config_path.parent
    event_raw: dict[str, Any] = raw.get("event_mask") or {}
    return StabilizerConfig(
        full_input=_path(raw["full_input"], base_dir),
        full_var=str(raw["full_var"]),
        cut_input=_path(raw.get("cut_input"), base_dir),
        cut_var=raw.get("cut_var"),
        output_dir=_path(raw["output_dir"], base_dir),
        output_prefix=str(raw.get("output_prefix", "of_stabilized")),
        reference_frame_index=int(raw.get("reference_frame_index", 259)),
        downsample=int(raw.get("downsample", 4)),
        border_full=int(raw.get("border_full", 32)),
        event_mask=EventMaskConfig(
            rectangle_xyxy=event_raw.get("rectangle_xyxy"),
            ellipse_xyrr=event_raw.get("ellipse_xyrr"),
        ),
        max_correction_pix=float(raw.get("max_correction_pix", 3.0)),
        trend_sigma_frames=float(raw.get("trend_sigma_frames", 18.0)),
        diagnostic_fractions=[float(v) for v in raw.get("diagnostic_fractions", [0.10, 0.30, 0.70, 0.90])],
    )
