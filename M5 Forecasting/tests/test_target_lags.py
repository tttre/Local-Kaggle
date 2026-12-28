import unittest
from contextlib import redirect_stdout
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

import pandas as pd

from ablation import CALENDAR_TYPES, EXPERIMENTS, feature_columns, model_path, prepare_data, run_ablation
from feature_engineering import constructXy, preprocess
from single_day_model import make_model, scores


class TargetLagTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        dates = pd.date_range("2019-02-28", "2020-04-01")
        calendar = pd.DataFrame({
            "date": dates, "d": [f"d_{i + 1}" for i in range(len(dates))],
            "weekday": dates.day_name(), "month": dates.month, "year": dates.year,
            "event_name_1": dates.strftime("%Y-%m-%d"), "event_type_1": "test",
            "event_name_2": None, "event_type_2": None,
            "wm_yr_wk": 1, "wday": dates.dayofweek,
            "snap_CA": 0, "snap_TX": 0, "snap_WI": 0,
        })
        # Distinct daily values let us trace each lookup back to its source date.
        sales = calendar.assign(
            store_id="CA_1", item_id="A", sales=calendar.index, sell_price=calendar.index + 0.5
        )
        cls.dates = dates
        cls.calendar = calendar
        cls.X, cls.y, train, validation, test = prepare_data(sales.iloc[::-1], calendar)
        cls.splits = [train, validation, test]

    def test_offsets_are_measured_from_tomorrow(self):
        row = self.X.iloc[self.dates.get_loc("2020-03-30")]
        expected = {
            "days_lag_3": "2020-03-28",
            "weeks_lag_1": "2020-03-24",
            "weeks_lag_2": "2020-03-17",
            "weeks_lag_3": "2020-03-10",
            "months_lag_1": "2020-02-29",
            "years_lag_1": "2019-03-31",
        }
        for suffix, date in expected.items():
            with self.subTest(suffix=suffix):
                self.assertEqual(row[f"sales_{suffix}"], self.dates.get_loc(date))
                self.assertEqual(row[f"sell_price_{suffix}"], self.dates.get_loc(date) + 0.5)
                self.assertEqual(row[f"event_name_1_{suffix}"], date)

    def test_splits_cover_each_next_day_once_in_order(self):
        targets = pd.concat(self.splits)
        self.assertTrue(all(len(split) > 0 for split in self.splits))
        self.assertEqual(targets["d"].tolist(), [f"d_{i}" for i in range(2, len(self.dates) + 1)])
        self.assertTrue(targets.index.equals(self.X.index))
        pd.testing.assert_series_equal(self.y, self.X["sales"] + 1, check_dtype=False)

    def test_changing_tomorrows_sales_cannot_change_todays_features(self):
        sales = self.calendar.iloc[:8].assign(
            store_id="CA_1", item_id="A", sales=[0, 5, 0, 2, 1, 0, 3, 9], sell_price=1.0
        )
        sales["date"] = sales["date"].astype(str).astype("category")
        lags = [("sales", [{"days": 3}, {"weeks": 1}])]
        before, y_before = constructXy(preprocess(sales, self.calendar, lags, CALENDAR_TYPES))
        sales.loc[7, "sales"] = 0
        after, y_after = constructXy(preprocess(sales, self.calendar, lags, CALENDAR_TYPES))

        self.assertEqual((y_before.iloc[-1], y_after.iloc[-1]), (9, 0))
        self.assertAlmostEqual(before["rolling_zero_freq_7days"].iloc[-1], 3 / 7)
        pd.testing.assert_frame_equal(before, after)

    def test_eight_supported_combinations_select_distinct_feature_sets(self):
        combinations = ["A", "B", "C", "D", "AB", "AD", "BC", "CD"]
        selections = set()
        for groups in combinations:
            with self.subTest(groups=groups):
                columns = feature_columns(self.X, groups)
                for split in self.splits[:2]:
                    self.assertTrue(self.X.loc[split.index, columns].columns.is_unique)
                selections.add(frozenset(columns))
        self.assertEqual(len(selections), 8)

    def test_configured_experiments_are_distinct(self):
        self.assertTrue(EXPERIMENTS)
        selections = {frozenset(feature_columns(self.X, groups)) for groups in EXPERIMENTS}
        self.assertEqual(len(selections), len(EXPERIMENTS))

    def test_saved_model_reproduces_validation_scores(self):
        groups = ("B", "C")
        calendar = self.calendar.iloc[:60].copy()
        # XGBoost needs at least one category even for rare events.
        calendar.loc[0, ["event_name_2", "event_type_2"]] = ["holiday", "test"]
        sales = calendar.assign(store_id="CA_1", item_id="A", sales=calendar.index % 5, sell_price=1.0)
        for column in sales.select_dtypes(include=["object", "string"]):
            sales[column] = sales[column].astype("category")

        with (
            TemporaryDirectory() as tmp,
            patch("ablation.ROOT", Path(tmp)),
            patch("ablation.EXPERIMENTS", [groups]),
            redirect_stdout(None),
        ):
            report = run_ablation(sales, calendar).set_index("variant")
            path = model_path(groups)
            self.assertEqual(path.parent, Path(tmp) / "models")
            model = make_model()
            model.load_model(path)

        X, y, _, validation, _ = prepare_data(sales, calendar)
        columns = feature_columns(X, groups)
        self.assertEqual(model.feature_names_in_.tolist(), columns)
        predictions = model.predict(X.loc[validation.index, columns])
        for metric, value in scores(y.loc[validation.index], predictions).items():
            self.assertEqual(value, report.loc["B+C", metric])

    def test_overlapping_groups_select_shared_features_once(self):
        for subset, full in (("A", "C"), ("B", "D")):
            with self.subTest(subset=subset, full=full):
                combined = feature_columns(self.X, (subset, full))
                self.assertCountEqual(combined, feature_columns(self.X, (full,)))

    def test_group_c_selects_each_lag_once(self):
        columns = feature_columns(self.X, ("C",))
        self.assertEqual(len(columns), len(set(columns)))
        self.assertTrue(set(columns).issubset(self.X.columns))
        self.assertFalse({"date", "d"}.intersection(columns))
        lag_columns = [name for name in columns if "_lag_" in name]
        for feature in ("sales", "sell_price", *CALENDAR_TYPES):
            self.assertEqual(sum(name.startswith(f"{feature}_") for name in lag_columns), 6)

    def test_group_d_adds_only_known_calendar_values_from_target_day_onward(self):
        row = self.X.iloc[self.dates.get_loc("2020-01-30")]
        expected = {
            "days_lag_0": "2020-01-31",
            **{f"days_lag_-{day}": f"2020-02-{day:02d}" for day in range(1, 7)},
            "weeks_lag_-1": "2020-02-07",
            "months_lag_-1": "2020-02-29",
        }
        base = feature_columns(self.X, ("C",))
        combined = feature_columns(self.X, ("C", "D"))
        added = [f"{name}_{suffix}" for name in CALENDAR_TYPES for suffix in expected]
        self.assertEqual(len(combined) - len(base), 63)
        self.assertCountEqual(combined, base + added)
        self.assertTrue(set(added).issubset(self.X.columns))
        for suffix, date in expected.items():
            with self.subTest(suffix=suffix):
                self.assertEqual(row[f"event_name_1_{suffix}"], date)
