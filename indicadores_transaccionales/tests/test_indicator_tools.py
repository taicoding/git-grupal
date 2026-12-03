import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import polars as pl

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src"))
from indicator_tools import (
    load_indicator_script,
    plot_indicator_selection,
    rank_indicators,
)


class FakeCursor:
    description = [("cod_cli",), ("indicador",)]

    def __init__(self):
        self.query = None

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False

    def execute(self, query):
        self.query = query

    def fetchall(self):
        return [(1, 2.5)]


class FakeConnection:
    def __init__(self):
        self.fake_cursor = FakeCursor()

    def cursor(self):
        return self.fake_cursor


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

    def test_plotly_indicator_chart_is_rendered(self):
        data = pl.DataFrame({"first": [0, 1, 3, 8, 12], "second": [2, 4, 3, 7, 9]})
        ranking, selected = rank_indicators(data)

        with patch("plotly.graph_objects.Figure.show") as show:
            plot_indicator_selection(data, ranking, selected, "test")

        show.assert_called_once()


class LoadIndicatorScriptTests(unittest.TestCase):
    def test_replaces_inclusive_date_bounds_and_returns_polars(self):
        sql = (
            "DECLARE @FechaInicio date = '2025-01-01';\n"
            "DECLARE @FechaFin date = '2025-03-31';\n"
            "SELECT cod_cli, indicador FROM fuente;\n"
        )
        connection = FakeConnection()
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "grupo.sql"
            path.write_text(sql, encoding="utf-8")
            result = load_indicator_script(
                connection, path, "2024-02-01", "2024-04-30"
            )

        self.assertEqual(result.columns, ["cod_cli", "indicador"])
        self.assertEqual(result.height, 1)
        self.assertIn("'2024-02-01'", connection.fake_cursor.query)
        self.assertIn("'2024-04-30'", connection.fake_cursor.query)

    def test_rejects_reversed_date_bounds(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "grupo.sql"
            path.write_text(
                "DECLARE @FechaInicio date = '2025-01-01';\n"
                "DECLARE @FechaFin date = '2025-03-31';\n",
                encoding="utf-8",
            )
            with self.assertRaises(ValueError):
                load_indicator_script(
                    FakeConnection(), path, "2025-04-01", "2025-03-01"
                )


if __name__ == "__main__":
    unittest.main()
