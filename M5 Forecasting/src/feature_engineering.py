SERIES = ["store_id", "item_id"]


def preprocess(df, subset):
    """Add (feature, lags) pairs, with each lag measured back from today."""
    df = df.sort_values([*SERIES, "date"]).drop(columns=["date", "wm_yr_wk", "wday","snap_CA","snap_TX","snap_WI"])
    groups = df.groupby(SERIES, observed=True, sort=False)
    for feature, lags in subset:
        for lag in lags:
            df[f"{feature}_lag_{lag}"] = groups[feature].shift(lag)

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
    return df.loc[days <= cutoff], df.loc[days >= cutoff]


def constructXy(df):
    """Pair today's inputs with tomorrow's sales within one partition."""
    y = df.groupby(SERIES, observed=True, sort=False)["sales"].shift(-1)
    valid = y.notna()
    columns = df.columns.drop(["d"])
    return df.loc[valid, columns], y.loc[valid]
