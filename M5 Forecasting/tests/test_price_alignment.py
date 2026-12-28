import unittest

import pandas as pd

from feature_engineering import preprocess


class PriceAlignmentTest(unittest.TestCase):
    def setUp(self):
        self.calendar = pd.DataFrame({
            "d": ["d_7", "d_8", "d_9"],
            "date": ["2011-02-04", "2011-02-05", "2011-02-06"],
            "weekday": ["Friday", "Saturday", "Sunday"],
            "wm_yr_wk": [11101, 11102, 11102],
            "wday": [7, 1, 2],
            "snap_CA": 0, "snap_TX": 0, "snap_WI": 0,
        })
        items = pd.DataFrame({
            "store_id": ["CA_1", "CA_1", "CA_2"],
            "item_id": ["A", "B", "A"],
        })
        self.sales = self.calendar.merge(items, how="cross").assign(
            sales=1, sell_price=[2.0, 5.0, 9.0, 3.0, None, 12.0, 3.0, 7.0, 12.0]
        )

    def test_historical_price_follows_store_item_and_date(self):
        # Two days before tomorrow is yesterday, even across a week boundary.
        subset = [("sell_price", [{"days": 2}])]
        frame = preprocess(self.sales, self.calendar, subset, ("weekday",))
        self.assertEqual(len(frame), len(self.sales))
        prices = frame.set_index(["store_id", "item_id", "d"], verify_integrity=True)
        lag = prices["sell_price_days_lag_2"]
        self.assertEqual(lag.loc["CA_1", "A", "d_8"], 2.0)
        self.assertEqual(lag.loc["CA_1", "B", "d_8"], 5.0)
        self.assertEqual(lag.loc["CA_2", "A", "d_8"], 9.0)
        self.assertTrue(pd.isna(lag.loc["CA_1", "B", "d_9"]))
        self.assertTrue(pd.isna(lag.loc["CA_1", "A", "d_7"]))

    def test_target_sell_price_stays_within_each_store_and_item(self):
        frame = preprocess(self.sales, self.calendar, [], ("weekday",))
        target = frame.set_index(["store_id", "item_id", "d"])["target_sell_price"]
        self.assertEqual(target.loc["CA_1", "A", "d_7"], 3.0)
        self.assertEqual(target.loc["CA_2", "A", "d_7"], 12.0)
        self.assertTrue(pd.isna(target.loc["CA_1", "B", "d_7"]))
        self.assertEqual(target.loc["CA_1", "B", "d_8"], 7.0)
        self.assertTrue(target.xs("d_9", level="d").isna().all())

    def test_rejects_zero_and_negative_sell_price_lag_specs(self):
        for lag in (0, -1):
            with self.subTest(lag=lag), self.assertRaises(ValueError):
                subset = [("sell_price", [{"days": lag}])]
                preprocess(self.sales, self.calendar, subset, ("weekday",))
