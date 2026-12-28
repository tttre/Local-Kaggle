import pandas as pd

from single_day_model import rolling_mean, rolling_median, rolling_variance, rolling_zero_freq, zerostreak

SERIES = ["store_id", "item_id"]


def lag_name(feature, spec):
    """Use the same column name when creating and selecting a lag."""
    (unit, lag), = spec.items()
    return f"{feature}_{unit}_lag_{lag}"


def lag_offset(spec):
    """Use dedicated day and week offsets and calendar arithmetic for months and years."""
    if "days" in spec:
        return pd.offsets.Day(spec["days"])
    if "weeks" in spec:
        return pd.offsets.Week(spec["weeks"])
    return pd.DateOffset(**spec)


def preprocess(df, calendar, subset, calendar_types):
    """Forecast tomorrow using sales through today, the calendar and tomorrow's known price."""
    df = (
        df.drop(columns=["wm_yr_wk", "wday", "snap_CA", "snap_TX", "snap_WI"])
        .astype({"date": "datetime64[ns]"})
        .sort_values([*SERIES, "date"])
    )
    history = df.set_index([*SERIES, "date"], verify_integrity=True)
    target_dates = df["date"] + pd.offsets.Day(1)

    # Assumes tomorrow's price is known when we make the forecast.
    df["target_sell_price"] = df.groupby(SERIES, observed=True, sort=False)["sell_price"].shift(-1)

    cal = calendar.astype({"date": "datetime64[ns]"}).set_index("date", verify_integrity=True)
    strings = cal.select_dtypes(include=["object", "string"]).columns
    cal[strings] = cal[strings].astype("category")
    calendar_targets = cal.index + pd.offsets.Day(1)
    calendar_lags = cal[["d"]].copy()

    for feature, lags in subset:
        for spec in lags or ():
            name = lag_name(feature, spec)
            offset = lag_offset(spec)
            if feature in calendar_types:
                calendar_lags[name] = cal[feature].reindex(calendar_targets - offset).array
                continue

            dates = target_dates - offset
            if (dates >= target_dates).any():
                raise ValueError(f"{feature} must come from before the forecast date")
            keys = pd.MultiIndex.from_arrays([df["store_id"], df["item_id"], dates])
            df[name] = history[feature].reindex(keys).array

    df = df.drop(columns="date").merge(calendar_lags, on="d", how="left", validate="many_to_one")
    df["zerostreak"] = zerostreak(df)
    df["rolling_zero_freq_7days"] = rolling_zero_freq(df, 7)
    df["rolling_mean_7days"] = rolling_mean(df, 7)
    df["rolling_variance_7days"] = rolling_variance(df, 7)
    df["rolling_median_7days"] = rolling_median(df, 7)
    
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
