from model import rolling_mean, rolling_variance, rolling_zero_sale_days

SERIES = ["store_id", "item_id"]


def preprocess(df,calendar,subset):
    """Add (feature, lags) pairs, with each lag measured causally or anticausally from today."""
    df = df.sort_values([*SERIES, "date"]).drop(columns=["date", "wm_yr_wk", "wday","snap_CA","snap_TX","snap_WI"])
    
    calendar = calendar.drop(columns=["date", "wm_yr_wk", "wday","snap_CA","snap_TX","snap_WI"])
    for column in calendar.select_dtypes(include=["object","string"]):
        calendar[column] = calendar[column].astype("category")
    
    groups = df.groupby(SERIES, observed=True, sort=False)
    
    df["rolling_mean_7days"] = rolling_mean(df,days=7)
    df["rolling_variance_7days"] = rolling_variance(df,days=7)
    df["rolling_num_of_zeros_7days"] = rolling_zero_sale_days(df,days=7)

    df["rolling_mean_14days"] = rolling_mean(df,days=14)
    df["rolling_variance_14days"] = rolling_variance(df,days=14)
    df["rolling_num_of_zeros_14days"] = rolling_zero_sale_days(df,days=14)

    df["rolling_mean_28days"] = rolling_mean(df,days=28)
    df["rolling_variance_7days"] = rolling_variance(df,days=28)
    df["rolling_num_of_zeros_7days"] = rolling_zero_sale_days(df,days=28)

    ac_calendar = calendar[["d"]].copy()

    for feature, lags in subset:
        for lag in lags:
            if lag >= 0:
                df[f"{feature}_lag_{lag}"] = groups[feature].shift(lag)
            else:
                ac_calendar[f"{feature}_lag_{lag}"] = calendar[feature].shift(lag)

    df = df.merge(ac_calendar,on="d",how="left")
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
