from sklearn.metrics import mean_absolute_error, root_mean_squared_error
from xgboost import XGBRegressor


def make_model():
    return XGBRegressor(
        objective="reg:squarederror",
        eval_metric="rmse",
        enable_categorical=True,
        random_state=42,
        n_jobs=4,
    )


def persistence(X):
    """Predict tomorrow's sales by repeating today's sales."""
    return X["sales"]


def scores(actual, predicted):
    return {
        "RMSE": root_mean_squared_error(actual, predicted),
        "MAE": mean_absolute_error(actual, predicted),
    }


def test_against_baseline(model, baseline, X, y):
    """Score an already fitted model and the baseline on the same examples."""
    model_predictions = model.predict(X)
    baseline_predictions = baseline(X)

    model_scores = scores(y, model_predictions)
    baseline_scores = scores(y, baseline_predictions)
    return model_scores, baseline_scores
