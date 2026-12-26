import unittest

import pandas as pd

from feature_engineering import preprocess


class PriceAlignmentTest(unittest.TestCase):
    def test_prices_follow_item_store_and_shifted_week(self):
        # Sales end on Saturday, but Sunday's calendar and prices are known.
        calendar = pd.DataFrame({
            "d": ["d_7", "d_8", "d_9"],
            "date": ["2011-02-04", "2011-02-05", "2011-02-06"],
            "weekday": ["Friday", "Saturday", "Sunday"],
            "wm_yr_wk": [11101, 11102, 11102],
            "wday": [7, 1, 2],
            "snap_CA": 0, "snap_TX": 0, "snap_WI": 0,
        })
        prices = pd.DataFrame([
            ("CA_1", "A", 11101, 2.0), ("CA_1", "A", 11102, 3.0),
            ("CA_1", "B", 11101, 5.0), ("CA_1", "B", 11102, 7.0),
            ("CA_1", "C", 11101, 9.0), ("CA_2", "C", 11102, 12.0),
        ], columns=["store_id", "item_id", "wm_yr_wk", "sell_price"])
        items = pd.DataFrame({"store_id": "CA_1", "item_id": ["A", "B", "C"]})
        sales = calendar.iloc[:2].merge(items, how="cross").assign(sales=1)
        sales = sales.merge(prices, on=["store_id", "item_id", "wm_yr_wk"], how="left")

        subset = [("sell_price", (1, -1)), ("weekday", (-1,))]
        frame = preprocess(sales, calendar, prices, subset)
        self.assertEqual(len(frame), len(sales))
        rows = frame.set_index(["item_id", "d"], verify_integrity=True)
        self.assertEqual(rows.loc[("A", "d_7"), "sell_price_lag_-1"], 3.0)
        self.assertEqual(rows.loc[("B", "d_7"), "sell_price_lag_-1"], 7.0)
        self.assertTrue(pd.isna(rows.loc[("C", "d_7"), "sell_price_lag_-1"]))
        self.assertTrue(pd.isna(rows.loc[("B", "d_7"), "sell_price_lag_1"]))
        self.assertEqual(rows.loc[("B", "d_8"), "sell_price_lag_1"], 5.0)
        self.assertEqual(rows.loc[("A", "d_8"), "sell_price_lag_-1"], 3.0)
        self.assertEqual(rows.loc[("A", "d_8"), "weekday_lag_-1"], "Sunday")
