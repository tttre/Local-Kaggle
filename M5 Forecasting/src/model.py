from sklearn.metrics import mean_absolute_error, root_mean_squared_error
from xgboost import XGBRegressor


def make_model():
    return XGBRegressor(
        objective="reg:absoluteerror",
        eval_metric="mae",
        enable_categorical=True,
        random_state=42,
        n_jobs=8,
    )


def persistence(X):
    return X["sales"]


def rolling_mean(X,days):
    """Predict tomorrow from today's sales and the previous six days."""
    sales = X.groupby(["item_id"], observed=True, sort=False)["sales"]
    return sales.transform(lambda series: series.rolling(window=days).mean())

def rolling_variance(X,days):
    sales = X.groupby(["item_id"], observed=True, sort=False)["sales"]
    return sales.transform(lambda series: series.rolling(window=days).var())

def rolling_zero_sale_days(X,days):
    sales = X.groupby(["item_id"], observed=True, sort=False)["sales"]
    return sales.transform(lambda series: (series == 0).rolling(window=days).sum())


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
