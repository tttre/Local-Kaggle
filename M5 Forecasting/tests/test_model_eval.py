import unittest
from contextlib import redirect_stdout
from io import StringIO
from unittest.mock import Mock

import pandas as pd

from src import model
from src.model_eval import feature_columns, prepare_data, run_ablation


def sample_sales():
    # Identical product in two stores. Sales rise by one each day in each store.
    days = pd.date_range("2020-01-01", periods=101)
    df = pd.DataFrame({
        "date": days,
        "d": [f"d_{i}" for i in range(1, 102)],
        "item_id": "A",
        "sales": range(1, 102),
        "wm_yr_wk": 1,
        "wday": days.dayofweek,
        "weekday": days.day_name(),
        "month": days.month,
        "year": days.year,
        "snap_CA": 0, "snap_TX": 1, "snap_WI": 0,
    })
    df.loc[5, ["event_name_1", "event_type_1"]] = ["Game", "Sport"]
    df.loc[5, ["event_name_2", "event_type_2"]] = ["Festival", "Cultural"]
    stores = [df.assign(store_id="CA_1"), df.assign(store_id="CA_2", sales=df.sales + 1000)]
    data = pd.concat(stores, ignore_index=True)
    for column in data.select_dtypes(include="object"):
        data[column] = data[column].astype("category")
    return data.sample(frac=1, random_state=42)


class AblationTest(unittest.TestCase):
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
        X, y, train, validation, test = prepare_data(sample_sales())
        self.assertTrue(X.index.equals(y.index))
        self.assertFalse({"d", "date", "target"} & set(X))
        for split, first, last in [(train, 2, 91), (validation, 92, 96), (test, 97, 101)]:
            # Sales in this fixture encode the target day and store.
            days = list(range(first, last + 1))
            self.assertEqual(y.loc[split.index].tolist(), days + [day + 1000 for day in days])
            self.assertEqual(X.loc[split.index, "sales"].tolist(), (y.loc[split.index] - 1).tolist())

        self.assertEqual(X.loc[train.index, "sales_lag_27"].isna().sum(), 2 * 27)
        for split in (validation, test):
            # Even the first forecast in each store has its full history.
            self.assertEqual(X.loc[split.index, "sales_lag_55"].tolist(), (y.loc[split.index] - 56).tolist())

    def test_lag_groups_only_add_requested_features(self):
        X, *_ = prepare_data(sample_sales())
        base = set(feature_columns(X, ()))
        self.assertIn("sales", base)
        self.assertEqual(set(feature_columns(X, ("A",))) - base,
                         {f"sales_lag_{k}" for k in (1, 2, 3, 4, 5, 6, 13, 20)})
        self.assertEqual(set(feature_columns(X, ("B",))) - base,
                         {"sales_lag_27", "sales_lag_55"})

    def test_changing_tomorrows_sales_cannot_change_todays_features(self):
        data = sample_sales()
        X, y, train, validation, _ = prepare_data(data)
        first = validation.index[validation.d == "d_92"]
        data.loc[data.d == "d_92", "sales"] += 500
        new_X, new_y, *_ = prepare_data(data)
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

    def test_persistence_and_selection(self):
        with redirect_stdout(StringIO()):
            results = run_ablation(sample_sales())
        baseline = results[results.variant == "Persistence"]
        self.assertTrue((baseline[["RMSE", "MAE"]] == 1).all().all())
        rolling = results[results.variant == "Rolling mean (7d)"]
        self.assertEqual(rolling.split.tolist(), ["validation", "test"])
        # Both periods are only five days long. The previous week's history is essential.
        self.assertTrue((rolling[["RMSE", "MAE"]] == 4).all().all())
        models = results[~results.variant.isin(["Persistence", "Rolling mean (7d)"])]
        val = models[models.split == "validation"]
        self.assertIn("D", val.variant.tolist())
        self.assertIn("A+D", val.variant.tolist())
        winner = val.loc[val.RMSE.idxmin(), "variant"]
        self.assertEqual(models[models.split == "test"].variant.tolist(), [winner])
