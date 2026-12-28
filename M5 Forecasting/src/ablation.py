from pathlib import Path

import pandas as pd

from feature_engineering import SERIES, chronological_split, constructXy, lag_name, preprocess
from single_day_model import make_model, persistence, rolling_median, scores


ROOT = Path(__file__).resolve().parents[1]

CALENDAR_TYPES = (
    "weekday", "month", "year", "event_name_1", "event_type_1", "event_name_2", "event_type_2",
)

CALENDAR_TYPES_SHORT = (
    "event_name_1","event_name_2"
)

# Positive lags look back from the forecast date.
LAGS = [
    {"days": 3},
    {"weeks": 1},
    {"weeks": 2},
    {"weeks": 3},
    {"months": 1},
    {"years": 1},
]

# Lag 0 is the forecast date. Negative lags look ahead in the known calendar.
AC_LAGS = [
    {"days": 0},
    {"days": -1},
    {"days": -2},
    {"days": -3},
    {"days": -4},
    {"days": -5},
    {"days": -6},
    {"weeks": -1},
    {"months": -1},
]

GROUPS = {
    "A": [(feature, LAGS) for feature in ("sales", "sell_price", *CALENDAR_TYPES_SHORT)],
    "B": [(feature, AC_LAGS) for feature in CALENDAR_TYPES_SHORT],
    "C": [(feature, LAGS) for feature in ("sales", "sell_price", *CALENDAR_TYPES)],
    "D": [(feature, AC_LAGS) for feature in CALENDAR_TYPES]
}

# C already includes A, and D already includes B. Pick at most one of each pair.
EXPERIMENTS = [
    ("B", "C"),
]


def model_path(groups):
    name = "_".join(groups) or "no_lags"
    return ROOT / "models" / f"ablation_{name}.ubj"


def load_data():
    features = pd.read_parquet(ROOT / "data" / "features.parquet")
    calendar = pd.read_csv(ROOT / "data" / "calendar.csv")
    for column in features.select_dtypes(include="number"):
        features[column] = features[column].astype("float32")
    return features, calendar


def target_dates(frame):
    """Check that the next row of each product and store really is tomorrow."""
    tomorrow = frame.groupby(SERIES, observed=True, sort=False)["d"].shift(-1)
    today_number = frame["d"].str[2:].astype(int)
    tomorrow_number = tomorrow.str[2:].astype(float)
    consecutive = tomorrow_number == today_number + 1
    if not (consecutive | tomorrow.isna()).all():
        raise ValueError("Data Anomaly in Dates")
    return tomorrow.to_frame()


def prepare_data(df, calendar, groups=GROUPS):
    """Build the lag features once, keeping history across split boundaries."""
    all_lags = []
    for group in groups:
        for pair in GROUPS[group]:
            if pair not in all_lags:
                all_lags.append(pair)
    frame = preprocess(df, calendar, all_lags, CALENDAR_TYPES)
    dates = target_dates(frame)
    X, y = constructXy(frame)

    # Split the days we predict, excluding rows with no known target.
    train, remaining = chronological_split(dates.loc[y.index], 0.90)
    validation, test = chronological_split(remaining, 0.50)

    priced = X.loc[train.index, "target_sell_price"].notna()
    train = train.loc[priced]

    return X, y, train, validation, test


def feature_columns(X, groups):
    columns = [name for name in X if "_lag_" not in name]
    for group in groups:
        for feature, lags in GROUPS[group]:
            if lags is None:
                columns.append(feature)
            else:
                columns.extend(lag_name(feature, spec) for spec in lags)
    # Keep the first occurrence if a custom combination overlaps.
    return list(dict.fromkeys(columns))


def result_row(split, name, n_features, scores, baseline):
    """A positive gain means lower error than persistence."""
    row = {"split": split, "variant": name, "features": n_features, **scores}
    for metric in ("RMSE", "MAE"):
        reference = baseline[metric]
        gain = 100 * (1 - scores[metric] / reference) if reference else float("nan")
        row[f"{metric}_gain_pct"] = gain
    return row


def run_ablation(df, calendar):
    active_groups = dict.fromkeys(group for groups in EXPERIMENTS for group in groups)
    X, y, train, validation, _ = prepare_data(df, calendar, active_groups)
    y_train = y.loc[train.index]
    y_val = y.loc[validation.index]

    # All experiments share the same validation targets and baselines.
    reference = scores(y_val, persistence(X).loc[validation.index])
    rows = [result_row("validation", "Persistence", 1, reference, reference)]

    # Baseline is rolling median, as I'm comparing to approximated conditional median
    forecast = rolling_median(X, days=7).loc[validation.index]
    baseline_scores = scores(y_val, forecast)
    rows.append(result_row("validation", f"Rolling median (7d)", 1, baseline_scores, reference))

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
        path = model_path(groups)
        path.parent.mkdir(exist_ok=True)
        model.save_model(path)
        print(f"  Saved {path}", flush=True)
        rows.append(result_row("validation", name, len(columns), model_scores, reference))
        print(f"  RMSE {model_scores['RMSE']:.5f}   MAE {model_scores['MAE']:.5f}", flush=True)

    return pd.DataFrame(rows)


if __name__ == "__main__":
    features, calendar = load_data()
    results = run_ablation(features, calendar)
    print("\nPositive gains mean lower error than persistence.")
    print(results.to_string(index=False, float_format="{:.4f}".format))
    output = ROOT / "reports" / "ablation.csv"
    output.parent.mkdir(exist_ok=True)
    results.to_csv(output, index=False, float_format="%.8f")
    print(f"Saved {output}")
