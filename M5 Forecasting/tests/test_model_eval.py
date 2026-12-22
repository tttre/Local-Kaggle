import unittest
from contextlib import redirect_stdout
from io import StringIO
from unittest.mock import Mock, patch

import pandas as pd

from src import model
from src.model_eval import prepare_data, run_evaluation


def sample_data():
    # Calendar information extends beyond the last observed sale.
    days = pd.date_range("2020-01-01", periods=123)
    calendar = pd.DataFrame({
        "date": days,
        "d": [f"d_{i}" for i in range(1, 124)],
        "wm_yr_wk": 1,
        "wday": days.dayofweek,
        "weekday": days.day_name(),
        "month": days.month,
        "year": days.year,
        "snap_CA": 0, "snap_TX": 1, "snap_WI": 0,
    })
    calendar.loc[100, ["event_name_1", "event_type_1"]] = ["Game", "Sport"]
    calendar.loc[121, ["event_name_2", "event_type_2"]] = ["Festival", "Cultural"]

    # Identical product in two stores. Sales rise by one each day in each store.
    df = calendar.iloc[:101].assign(item_id="A", sales=range(1, 102))
    stores = [df.assign(store_id="CA_1"), df.assign(store_id="CA_2", sales=df.sales + 1000)]
    data = pd.concat(stores, ignore_index=True)
    for column in data.select_dtypes(include="object"):
        data[column] = data[column].astype("category")
    return data.sample(frac=1, random_state=42), calendar


class EvaluationTest(unittest.TestCase):
    def test_model_and_persistence_use_the_same_targets(self):
        X = pd.DataFrame({"sales": [2, 6]})
        y = pd.Series([5, 2])
        fitted = Mock()
        fitted.predict.return_value = [4, 3]

        scores, [baseline] = model.test_against_baseline(fitted, [model.persistence(X)], X, y)

        # Absolute errors are [1, 1] for the model and [3, 4] for persistence.
        self.assertEqual(scores, {"RMSE": 1, "MAE": 1})
        self.assertAlmostEqual(baseline["RMSE"], 12.5 ** 0.5)
        self.assertEqual(baseline["MAE"], 3.5)
        fitted.fit.assert_not_called()

    def test_splits_preserve_history_and_store_boundaries(self):
        X, y, train, validation, test = prepare_data(*sample_data())
        self.assertTrue(X.index.equals(y.index))
        self.assertFalse({"d", "date", "target"} & set(X))
        for split, first, last in [(train, 2, 91), (validation, 92, 96), (test, 97, 101)]:
            # Sales in this fixture encode the target day and store.
            days = list(range(first, last + 1))
            self.assertEqual(y.loc[split.index].tolist(), days + [day + 1000 for day in days])
            self.assertEqual(X.loc[split.index, "sales"].tolist(), (y.loc[split.index] - 1).tolist())

        self.assertEqual(X.loc[train.index, "sales_lag_20"].isna().sum(), 2 * 20)
        for split in (validation, test):
            # Even the first forecast in each store has its full history.
            self.assertEqual(X.loc[split.index, "sales_lag_20"].tolist(), (y.loc[split.index] - 21).tolist())

    def test_ab_features_and_calendar_timing(self):
        data, calendar = sample_data()
        X, _, _, _, test = prepare_data(data, calendar.sample(frac=1, random_state=7))
        self.assertEqual(X.shape[1], 102)
        self.assertEqual(set(X.filter(like="sales_lag_")),
                         {f"sales_lag_{k}" for k in (1, 2, 3, 4, 5, 6, 13, 20)})
        # Both stores forecast d_101 from d_100. A 22-day lead reaches d_122.
        last = X.loc[test.index[test.d == "d_101"]]
        self.assertEqual(last["event_name_1_lag_-1"].tolist(), ["Game", "Game"])
        self.assertEqual(last["event_name_2_lag_-22"].tolist(), ["Festival", "Festival"])
        self.assertEqual(last["month_lag_55"].tolist(), [2, 2])  # d_45 is in February.

    def test_calendar_shifts_require_one_row_per_day(self):
        data, calendar = sample_data()
        for invalid in [calendar.drop(index=5), pd.concat([calendar, calendar.iloc[[5]]])]:
            with self.assertRaisesRegex(ValueError, "calendar"):
                prepare_data(data, invalid)

    def test_changing_tomorrows_sales_cannot_change_todays_features(self):
        data, calendar = sample_data()
        X, y, train, validation, _ = prepare_data(data, calendar)
        first = validation.index[validation.d == "d_92"]
        data.loc[data.d == "d_92", "sales"] += 500
        new_X, new_y, *_ = prepare_data(data, calendar)
        pd.testing.assert_frame_equal(X.loc[train.index], new_X.loc[train.index])
        pd.testing.assert_series_equal(y.loc[train.index], new_y.loc[train.index])
        pd.testing.assert_frame_equal(X.loc[first], new_X.loc[first])
        pd.testing.assert_series_equal(y.loc[first] + 500, new_y.loc[first])
        pd.testing.assert_series_equal(model.rolling_mean(X).loc[first], model.rolling_mean(new_X).loc[first])

    def test_rolling_mean_stays_within_each_store_and_item(self):
        X = pd.DataFrame({
            "store_id": ["CA_1"] * 14 + ["CA_2"] * 7,
            "item_id": ["A"] * 7 + ["B"] * 7 + ["A"] * 7,
            "sales": list(range(1, 8)) + [100] * 7 + [200] * 7,
        })
        forecasts = model.rolling_mean(X)
        self.assertEqual(forecasts.dropna().tolist(), [4, 100, 200])

    @patch("src.model_eval.make_model")
    def test_fit_once_and_score_only_validation(self, make_model):
        fitted = make_model.return_value
        fitted.predict.side_effect = lambda X: X["sales"] + 1
        with redirect_stdout(StringIO()):
            results = run_evaluation(*sample_data()).set_index("variant")

        fitted.fit.assert_called_once()
        fitted.predict.assert_called_once()
        self.assertEqual(fitted.fit.call_args.args[0].shape, (180, 102))
        # The five validation targets per store are d_92 through d_96.
        X_val = fitted.predict.call_args.args[0]
        self.assertEqual(X_val["sales"].tolist(), list(range(91, 96)) + list(range(1091, 1096)))
        self.assertEqual(results["split"].tolist(), ["validation"] * 3)
        for variant, error in [("Persistence", 1), ("Rolling mean (7d)", 4), ("A+B", 0)]:
            self.assertEqual(results.loc[variant, ["RMSE", "MAE"]].tolist(), [error, error])
