from itertools import product
from pathlib import Path
import pandas as pd

from feature_engineering import SERIES, chronological_split, constructXy, preprocess
from model import make_model, persistence, rolling_mean, scores


ROOT = Path(__file__).resolve().parents[1]

SHORT1 = (1,6,13)
SHORT2 = (1,2,3,4,5,6,13,20)
LONG = (27, 55)
AC = (-1,)
ACSHORT1 = (-1,-8,-15)
ACSHORT2 = (-1,-2,-3,-4,-5,-6,-7,-8,-15,-22)
CALENDAR_TYPES = ("weekday", "month", "year","event_name_1", "event_type_1", "event_name_2", "event_type_2")
GROUPS = {
    "A": [("sales", SHORT1)],
    "B": [("sales", SHORT2)],
    "C": [(name, SHORT1) for name in CALENDAR_TYPES],
    "D": [(name, SHORT2) for name in CALENDAR_TYPES],
    "E": [(name, ACSHORT1) for name in CALENDAR_TYPES],
    "F": [(name, ACSHORT2) for name in CALENDAR_TYPES],
    "G": [(name, LONG) for name in CALENDAR_TYPES],
    "H": [(name, AC) for name in CALENDAR_TYPES],
}

# Each experiment adds these lag groups to the same current-day features.
EXPERIMENTS = [
    ("B", "G", "F"),       # Reference model (102 features)
    ("A", "G", "F"),       # Reduce sales lags
    ("B", "G", "E"),       # Reduce future calendar lags
    ("B", "G", "H"),       # Limit calendar lookahead to the target day
    ("B", "F"),            # Remove long calendar lags
    ("B", "G"),            # Remove future calendar lags
    ("B", "C", "G", "F"),  # Add selected past calendar lags
    ("B", "D", "G", "F"),  # Add extensive past calendar lags
    ("A", "G", "E"),       # Reduce both sales and future calendar lags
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


def prepare_data(df,calendar):
    """Build the lag features once, keeping history across split boundaries."""
    all_lags = []
    for group in GROUPS.values():
        all_lags.extend(group)

    frame = preprocess(df,calendar,all_lags).reset_index(drop=True)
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


def run_ablation(df, calendar):
    X, y, train, validation, _ = prepare_data(df, calendar)
    y_train = y.loc[train.index]
    y_val = y.loc[validation.index]

    # All experiments share the same validation targets and baselines.
    reference = scores(y_val, persistence(X).loc[validation.index])
    rows = [result_row("validation", "Persistence", 1, reference, reference)]

    for days in (7, 14, 28):
        # Roll before slicing so the first validation day has its full history.
        forecast = rolling_mean(X, days).loc[validation.index]
        baseline_scores = scores(y_val, forecast)
        rows.append(result_row("validation", f"Rolling mean ({days}d)", 1, baseline_scores, reference))

    for groups in EXPERIMENTS:
        name = "+".join(groups) or "No lags"
        columns = feature_columns(X, groups)
        print(f"Fitting {name} ({len(columns)} features)...", flush=True)
        print(f"  Features: {', '.join(columns)}", flush=True)

        X_train = X.loc[train.index, columns]

        model = make_model()
        model.fit(X_train, y_train)

        X_val = X.loc[validation.index, columns]
        model_scores = scores(y_val, model.predict(X_val))
        rows.append(result_row("validation", name, len(columns), model_scores, reference))
        print(f"  RMSE {model_scores['RMSE']:.5f}   MAE {model_scores['MAE']:.5f}", flush=True)

    return pd.DataFrame(rows)


if __name__ == "__main__":
    features = pd.read_parquet(ROOT / "data" / "CA_1.parquet")
    calendar = pd.read_csv(ROOT / "data" / "calendar.csv")

    #Keep numeric lags compact on the full 5.8-million-row panel.
    for column in features.select_dtypes(include="number"):
       features[column] = features[column].astype("float32")

    results = run_ablation(features,calendar)
    print("\nPositive gains mean lower error than persistence.")
    print(results.to_string(index=False, float_format="{:.4f}".format))
    output = ROOT / "reports" / "ablation.csv"
    output.parent.mkdir(exist_ok=True)
    results.to_csv(output, index=False, float_format="%.8f")
    print(f"Saved {output}")
