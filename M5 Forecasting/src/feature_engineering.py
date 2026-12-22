import pandas as pd

def preprocess(df,subset): 
    '''
    Subset: (Feautre,[List of Lags]); used to specify, which features should appear lagged, and by how much
    '''
    df = df.sort_values(["item_id", "date"]).drop(columns=["date","wm_yr_wk","wday"])
    groups = df.groupby("item_id",observed=True)

    ### Lags
    for (feature,lags) in subset:
        for lag in lags:
            df[f"{feature}_lag_{lag}"] = groups[f"{feature}"].shift(lag)

    return df

def chronological_split(df,size): ### Shuffled Train Test Split introduced Data Leakage: Train on next day eval
    days = df["d"].str[2:].astype(int)
    max_day = days.max()
    df_train = df.loc[days<=max_day*size]
    df_test = df.loc[days>max_day*size]
    return df_train,df_test

def constructXy(df):
    groups = df.groupby(["store_id", "item_id"], observed=True)

    y = groups["sales"].shift(-1)
    X = df.drop(columns=["d","target"])

    valid = y.notna()

    return X.loc[valid], y.loc[valid]

