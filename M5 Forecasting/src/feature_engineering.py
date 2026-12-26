from single_day_model import rolling_mean, rolling_variance, zerostreak
import pandas as pd

SERIES = ["store_id", "item_id"]


def preprocess(df,calendar,sell_prices,subset):
    """Add (feature, lags) pairs, with each lag measured causally or anticausally from today."""
    df = df.sort_values([*SERIES, "date"]).drop(columns=["date", "wm_yr_wk", "wday","snap_CA","snap_TX","snap_WI"])
    
    calendar = calendar.sort_values("date")
    week_by_day = calendar.set_index("d", verify_integrity=True)["wm_yr_wk"]
    prices = sell_prices.loc[sell_prices["store_id"].isin(df["store_id"].unique())]
    prices = prices.set_index([*SERIES, "wm_yr_wk"], verify_integrity=True)["sell_price"]
    calendar = calendar.drop(columns=["date", "wm_yr_wk", "wday","snap_CA","snap_TX","snap_WI"])
    for column in calendar.select_dtypes(include=["object","string"]):
        calendar[column] = calendar[column].astype("category")
    
    for days in (7, 14, 28):
        df[f"rolling_mean_{days}days"] = rolling_mean(df, days=days)
        df[f"rolling_variance_{days}days"] = rolling_variance(df, days=days)

    df["zerostreak"] = zerostreak(df)

    groups = df.groupby(SERIES, observed=True, sort=False)

    ac_calendar = calendar[["d"]].copy()

    for feature, lags in subset:
        if lags is None:
            # Current-day features are already in df.
            continue
        for lag in lags:
            if lag >= 0:
                df[f"{feature}_lag_{lag}"] = groups[feature].shift(lag)
            elif feature == "sell_price":
                # Group C assumes the future price schedule is known at forecast time.
                future_week = df["d"].map(week_by_day.shift(lag))
                keys = pd.MultiIndex.from_arrays([df["store_id"], df["item_id"], future_week])
                df[f"sell_price_lag_{lag}"] = prices.reindex(keys).to_numpy(dtype="float32")
            else:
                ac_calendar[f"{feature}_lag_{lag}"] = calendar[feature].shift(lag)

    df = df.merge(ac_calendar, on="d", how="left", validate="many_to_one")
    return df


def chronological_split(df, size):
    """Split next-day forecasts, sharing one day of history at the boundary."""
    days = df["d"].str[2:].astype(int)
    ordered = sorted(days.unique())
    n_targets = len(ordered) - 1  # The first day supplies inputs only.
    n_train = int(n_targets * size)
    if not 0 < n_train < n_targets:
        raise ValueError("Both partitions must contain at least one target day.")

    # The last target on the left supplies the first inputs on the right.
    cutoff = ordered[n_train]
    return df.loc[days <= cutoff], df.loc[days > cutoff]


def constructXy(df):
    """Pair today's inputs with tomorrow's sales within one partition."""
    y = df.groupby(SERIES, observed=True, sort=False)["sales"].shift(-1)
    valid = y.notna()
    columns = df.columns.drop(["d"])
    return df.loc[valid, columns], y.loc[valid]
