SERIES = ["store_id", "item_id"]


def preprocess(df, subset):
    """Add (feature, lags) pairs, with each lag measured back from today."""
    df = df.sort_values([*SERIES, "date"]).drop(columns=["date", "wm_yr_wk", "wday"])
    groups = df.groupby(SERIES, observed=True, sort=False)
    for feature, lags in subset:
        for lag in lags:
            df[f"{feature}_lag_{lag}"] = groups[feature].shift(lag)

    return df


def chronological_split(df, size):
    """Split the distinct days present, even when the first day is not d_1."""
    days = df["d"].str[2:].astype(int)
    ordered = sorted(days.unique())
    n_train = int(len(ordered) * size)
    if not 0 < n_train < len(ordered):
        raise ValueError("Both partitions must contain at least one day.")
    train = days < ordered[n_train]
    return df.loc[train], df.loc[~train]


def constructXy(df):
    """Pair today's inputs with tomorrow's sales before splitting by target day."""
    y = df.groupby(SERIES, observed=True, sort=False)["sales"].shift(-1)
    valid = y.notna()
    columns = df.columns.drop(["d"])
    return df.loc[valid, columns], y.loc[valid]
