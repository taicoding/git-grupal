import sys
import unittest
from pathlib import Path

import polars as pl

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src"))
from indicator_tools import rank_indicators


class RankIndicatorsTests(unittest.TestCase):
    def test_excludes_identifier_constant_and_high_missingness(self):
        data = pl.DataFrame(
            {
                "cod_cli": [1, 2, 3, 4],
                "variable": [0, 1, 3, 8],
                "constant": [5, 5, 5, 5],
                "sparse": [1, None, None, None],
            }
        )

        ranking, selected = rank_indicators(data)

        self.assertEqual(selected, ["variable"])
        self.assertNotIn("cod_cli", ranking["indicador"].to_list())

    def test_prunes_perfectly_correlated_duplicate(self):
        data = pl.DataFrame(
            {
                "first": [0, 1, 3, 8, 12],
                "duplicate": [0, 2, 6, 16, 24],
                "independent": [3, 1, 4, 2, 8],
            }
        )

        _, selected = rank_indicators(data)

        self.assertEqual(len(selected), 2)
        self.assertEqual(sum(name in selected for name in ("first", "duplicate")), 1)
        self.assertIn("independent", selected)


if __name__ == "__main__":
    unittest.main()
