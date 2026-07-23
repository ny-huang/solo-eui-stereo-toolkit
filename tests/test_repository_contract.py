import csv
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


class RepositoryContractTests(unittest.TestCase):
    def test_jitter_csv_has_required_columns(self):
        path = ROOT / "examples" / "data" / "hrieuv174_20221029_of_shifts.csv"
        with path.open(newline="", encoding="utf-8") as handle:
            reader = csv.DictReader(handle)
            rows = list(reader)
        self.assertIn("fullfov_of_correction_x_pix", reader.fieldnames)
        self.assertIn("fullfov_of_correction_y_pix", reader.fieldnames)
        self.assertEqual(len(rows), 360)

    def test_stereo_demo_matches_public_csv_schema(self):
        path = ROOT / "examples" / "data" / "stereo_results_demo_synthetic.csv"
        with path.open(newline="", encoding="utf-8") as handle:
            reader = csv.DictReader(handle)
            rows = list(reader)
        self.assertEqual(len(reader.fieldnames), 30)
        self.assertGreater(len(rows), 0)
        self.assertIn("height_Mm", reader.fieldnames)
        self.assertIn("miss_distance_Mm", reader.fieldnames)
        self.assertIn("height_p16_Mm", reader.fieldnames)
        self.assertIn("height_p84_Mm", reader.fieldnames)

    def test_idl_monte_carlo_uses_megametres(self):
        source = (ROOT / "idl" / "eui_aia_stereo_height.pro").read_text(encoding="utf-8")
        self.assertIn("meta.rsun_ref_m / 1.0D6", source)
        self.assertNotIn("meta.rsun_ref_m / 1.0D9", source)

    def test_core_idl_has_no_local_drive_paths(self):
        for path in (ROOT / "idl").rglob("*.pro"):
            source = path.read_text(encoding="utf-8")
            self.assertNotIn("E:\\", source, path.name)
            self.assertNotIn("C:\\Users\\", source, path.name)

    def test_public_crop_tool_has_no_event_specific_default_offset(self):
        source = (ROOT / "idl" / "eui_aia_select_crops.pro").read_text(encoding="utf-8")
        self.assertIn("eui_hpc_x_offset = 0.0D0", source)
        self.assertIn("eui_hpc_y_offset = 0.0D0", source)


if __name__ == "__main__":
    unittest.main()
