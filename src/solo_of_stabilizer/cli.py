from __future__ import annotations

import argparse

from .config import load_config
from .pipeline import run_stabilization


def main() -> None:
    parser = argparse.ArgumentParser(description="Stabilize Solar Orbiter EUI sequences using full-FOV sparse optical flow.")
    parser.add_argument("config", help="YAML configuration file")
    args = parser.parse_args()

    config = load_config(args.config)
    outputs = run_stabilization(config)
    print("Outputs:")
    for name, path in outputs.items():
        print(f"  {name}: {path}")


if __name__ == "__main__":
    main()
