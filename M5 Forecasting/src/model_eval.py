"""Fit the fixed A+B next-day forecast and compare it with both baselines on validation."""

from pathlib import Path

import pandas as pd

from feature_engineering import SERIES, chronological_split, constructXy, preprocess
from model import make_model, persistence, rolling_mean, test_against_baseline


ROOT = Path(__file__).resolve().parents[1]
SHORT = (1, 2, 3, 4, 5, 6, 13, 20)
LONG = (27, 55)
ACSHORT = (-1, -2, -3, -4, -5, -6, -7, -8, -15, -22)
CALENDAR_FIELDS = (
    "weekday", "month", "year",
    "event_name_1", "event_type_1", "event_name_2", "event_type_2",
)

# Offsets are measured from today. Only calendar fields can look ahead.
A = [("sales", SHORT)] + [(name, LONG) for name in CALENDAR_FIELDS]
B = [(name, ACSHORT) for name in CALENDAR_FIELDS]


def target_dates(frame):
    """Check that the next row of each product and store really is tomorrow."""
    tomorrow = frame.groupby(SERIES, observed=True, sort=False)["d"].shift(-1)
    today_number = frame["d"].str[2:].astype(int)
    tomorrow_number = tomorrow.str[2:].astype(float)
    consecutive = tomorrow_number == today_number + 1
    if not (consecutive | tomorrow.isna()).all():
        raise ValueError("Expected consecutive days for each store and item.")
    return tomorrow.to_frame()


def prepare_data(df, calendar):
    """Build A+B once, then split by the day being predicted."""
    calendar = calendar.sort_values("date")
    if not calendar["d"].str[2:].astype(int).diff().dropna().eq(1).all():
        raise ValueError("Expected one calendar row per consecutive day.")

    frame = preprocess(df, calendar, A + B)
    dates = target_dates(frame)
    X, y = constructXy(frame)
    train, remaining = chronological_split(dates.loc[y.index], 0.90)
    validation, test = chronological_split(remaining, 0.50)
    return X, y, train, validation, test


def result_row(name, n_features, scores, baseline):
    """A positive gain means lower error than persistence."""
    row = {"split": "validation", "variant": name, "features": n_features, **scores}
    for metric in ("RMSE", "MAE"):
        reference = baseline[metric]
        gain = 100 * (1 - scores[metric] / reference) if reference else float("nan")
        row[f"{metric}_gain_pct"] = gain
    return row


def run_evaluation(df, calendar):
    X, y, train, validation, _ = prepare_data(df, calendar)
    print(f"Fitting A+B ({X.shape[1]} features)...", flush=True)
    print(f"  Features: {', '.join(X.columns)}", flush=True)

    model = make_model()
    model.fit(X.loc[train.index], y.loc[train.index])

    # The first validation forecast for baseline needs sales history from training.
    history = X.loc[train.index.union(validation.index), [*SERIES, "sales"]]
    baselines = [persistence(history), rolling_mean(history)]
    
    model_scores, (persistent, rolling) = test_against_baseline(
        model, baselines, X.loc[validation.index], y.loc[validation.index]
    )

    return pd.DataFrame([
        result_row("Persistence", 1, persistent, persistent),
        result_row("Rolling mean (7d)", 1, rolling, persistent),
        result_row("A+B", X.shape[1], model_scores, persistent),
    ])


if __name__ == "__main__":
    features = pd.read_parquet(ROOT / "data" / "CA_1.parquet")
    calendar = pd.read_csv(ROOT / "data" / "calendar.csv")
    for column in features.select_dtypes(include="number"):
        features[column] = features[column].astype("float32")

    results = run_evaluation(features, calendar)
    print("\nPositive gains mean lower error than persistence.")
    print(results.to_string(index=False, float_format="{:.4f}".format))
    output = ROOT / "reports" / "model_eval.csv"
    output.parent.mkdir(exist_ok=True)
    results.to_csv(output, index=False, float_format="%.8f")
    print(f"Saved {output}")
