from sklearn.metrics import mean_absolute_error, root_mean_squared_error
from xgboost import XGBRegressor
import pandas as pd


def make_model():
    return XGBRegressor(
        objective="reg:absoluteerror",
        eval_metric="mae",
        enable_categorical=True,
        random_state=42,
        n_jobs=8,
    )

def make_model_RMSE():
    return XGBRegressor(
        objective="reg:squarederror",
        eval_metric="rmse",
        enable_categorical=True,
        random_state=42,
        n_jobs=8,
    )



def persistence(X):
    return X["sales"]

def rolling_mean(X,days):
    """Predict tomorrow from today's sales and the previous six days."""
    sales = X.groupby(["store_id","item_id"], observed=True, sort=False)["sales"]
    return sales.transform(lambda series: series.rolling(window=days).mean())

def rolling_median(X,days):
    """Predict tomorrow with the trailing median through today."""
    sales = X.groupby(["store_id","item_id"], observed=True, sort=False)["sales"]
    return sales.transform(lambda series: series.rolling(window=days).median())

def rolling_variance(X,days):
    sales = X.groupby(["store_id","item_id"], observed=True, sort=False)["sales"]
    return sales.transform(lambda series: series.rolling(window=days).var())

def rolling_zero_freq(X,days):
    sales = X.groupby(["store_id","item_id"], observed=True, sort=False)["sales"]
    return sales.transform(lambda series: series.eq(0).rolling(days).mean())

def count_zero_day_sales(series):
    count = 0
    l = []
    for e in series:
        if e == 0:
            count += 1
        else:
            count = 0
        l.append(count)
    return pd.Series(l,index=series.index)

def zerostreak(X):
    """Return consecutive zero-sales days through today for each store and item."""
    sales = X.groupby(["store_id", "item_id"], observed=True, sort=False)["sales"]
    return sales.transform(count_zero_day_sales)

def scores(actual, predicted):
    return {
        "RMSE": root_mean_squared_error(actual, predicted),
        "MAE": mean_absolute_error(actual, predicted),
    }


def test_against_baseline(model, baselines, X, y):
    """Score the model and precomputed forecasts on the same rows."""
    model_scores = scores(y, model.predict(X))
    baseline_scores = [scores(y, forecast.loc[y.index]) for forecast in baselines]
    return model_scores, baseline_scores
