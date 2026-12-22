"""Compare feature groups on validation, then test the best next-day forecaster."""

from itertools import combinations
from pathlib import Path
import pandas as pd

# Support both running this file directly and importing it from tests.
if __package__:
    from .feature_engineering import SERIES, chronological_split, constructXy, preprocess
    from .model import make_model, persistence, rolling_mean, test_against_baseline
else:
    from feature_engineering import SERIES, chronological_split, constructXy, preprocess
    from model import make_model, persistence, rolling_mean, test_against_baseline


ROOT = Path(__file__).resolve().parents[1]
SHORT = (1,2,3,4,5,6,13,20)
LONG = (27, 55)
GROUPS = {
    "A": [("sales", SHORT)],
    "B": [("sales", LONG)],
    "C": [(name, SHORT) for name in ("weekday", "month", "year","event_name_1", "event_type_1", "event_name_2", "event_type_2")],
    "D": [(name, LONG) for name in ("weekday", "month", "year","event_name_1", "event_type_1", "event_name_2", "event_type_2")]
}

# Each experiment adds these lag groups to the same current-day features.
EXPERIMENTS = [
    combination
    for r in range(len(GROUPS) + 1)
    for combination in combinations(GROUPS, r)
]

def target_dates(frame):
    """Check that the next row of each product and store really is tomorrow."""
    tomorrow = frame.groupby(SERIES, observed=True, sort=False)["d"].shift(-1)
    today_number = frame["d"].str[2:].astype(int)
    tomorrow_number = tomorrow.str[2:].astype(float)
    consecutive = tomorrow_number == today_number + 1
    if not (consecutive | tomorrow.isna()).all():
        raise ValueError("Data Anomaly in Dates")
    return tomorrow.to_frame()


def prepare_data(df):
    """Build the lag features once, keeping history across split boundaries."""
    all_lags = []
    for group in GROUPS.values():
        all_lags.extend(group)

    frame = preprocess(df, all_lags).reset_index(drop=True)
    dates = target_dates(frame)
    X, y = constructXy(frame)

    # Split the days we predict, excluding rows with no known target.
    train, remaining = chronological_split(dates.loc[y.index], 0.90)
    validation, test = chronological_split(remaining, 0.50)
    return X, y, train, validation, test


def feature_columns(X, groups):
    columns = [name for name in X if "_lag_" not in name]
    for group in groups:
        for feature, lags in GROUPS[group]:
            for lag in lags:
                columns.append(f"{feature}_lag_{lag}")
    return columns


def result_row(split, name, n_features, scores, baseline):
    """A positive gain means lower error than persistence."""
    row = {"split": split, "variant": name, "features": n_features, **scores}
    for metric in ("RMSE", "MAE"):
        reference = baseline[metric]
        gain = 100 * (1 - scores[metric] / reference) if reference else float("nan")
        row[f"{metric}_gain_pct"] = gain
    return row


def run_ablation(df):
    X, y, train, validation, test = prepare_data(df)
    # Keep the previous week's history even for the first forecast of each split.
    baselines = [persistence(X), rolling_mean(X)]
    y_train = y.loc[train.index]
    y_val = y.loc[validation.index]
    validation_rows = []
    best_rmse = float("inf")

    # 1. Compare each candidate with both baselines on validation.
    for groups in EXPERIMENTS:
        name = "+".join(groups) or "No lags"
        columns = feature_columns(X, groups)
        print(f"Fitting {name} ({len(columns)} features)...", flush=True)
        print(f"  Features: {', '.join(columns)}", flush=True)

        X_train = X.loc[train.index, columns]

        model = make_model()
        model.fit(X_train, y_train)

        X_val = X.loc[validation.index, columns]
        scores, (val_baseline, val_mean) = test_against_baseline(model, baselines, X_val, y_val)
        validation_rows.append(result_row("validation", name, len(columns), scores, val_baseline))
        print(f"  RMSE {scores['RMSE']:.5f}   MAE {scores['MAE']:.5f}", flush=True)
        
        if scores["RMSE"] < best_rmse:
            best_rmse = scores["RMSE"]
            best_model = model
            best_name = name
            best_columns = columns

    # 2. Evaluate only the winning model on the final test period.
    X_test = X.loc[test.index, best_columns]
    y_test = y.loc[test.index]
    test_scores, (test_baseline, test_mean) = test_against_baseline(best_model, baselines, X_test, y_test)

    # 3. Report both baselines once per split. Gains stay relative to persistence.
    return pd.DataFrame([
        result_row("validation", "Persistence", 1, val_baseline, val_baseline),
        result_row("validation", "Rolling mean (7d)", 1, val_mean, val_baseline),
        *validation_rows,
        result_row("test", "Persistence", 1, test_baseline, test_baseline),
        result_row("test", "Rolling mean (7d)", 1, test_mean, test_baseline),
        result_row("test", best_name, len(best_columns), test_scores, test_baseline),
    ])


if __name__ == "__main__":
    features = pd.read_parquet(ROOT / "data" / "CA_1.parquet")
    # Keep numeric lags compact on the full 5.8-million-row panel.
    for column in features.select_dtypes(include="number"):
        features[column] = features[column].astype("float32")

    results = run_ablation(features)
    print("\nPositive gains mean lower error than persistence.")
    print(results.to_string(index=False, float_format="{:.4f}".format))
    output = ROOT / "reports" / "ablation.csv"
    output.parent.mkdir(exist_ok=True)
    results.to_csv(output, index=False, float_format="%.8f")
    print(f"Saved {output}")
