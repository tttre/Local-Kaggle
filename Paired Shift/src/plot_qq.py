"""Two-sample Q–Q plots for the features shared by PairedShift train and test."""

from pathlib import Path

import matplotlib.pyplot as plt
import numpy as np
import pandas as pd


def plot_qq(X, X_test):
    """Compare raw train (x) and test (y) quantiles, excluding missing values per feature."""
    features = [c for c in X_test if c in X and c not in {"id", "group", "label"}]
    # Match the same percentiles even when the two samples differ in size.
    # More closely spaced percentiles in the tails make curvature easier to see.
    tail = np.geomspace(0.001, 0.10, 18, endpoint=False)
    p = np.r_[tail, np.linspace(0.10, 0.90, 49), 1 - tail[::-1]]

    rows = (len(features) + 1) // 2
    fig, axes = plt.subplots(rows, 2, figsize=(11, 4.8 * rows + 1.6), squeeze=False)
    fig.subplots_adjust(left=.085, right=.98, top=.904, bottom=.047, hspace=.24, wspace=.17)
    blue, orange, gray = "#1664A6", "#CA510E", "#67788A"

    for ax, col in zip(axes.flat, features):
        train, test = X[col].dropna(), X_test[col].dropna()
        x, y = np.quantile(train, p), np.quantile(test, p)

        # The line through the two quartile pairs describes a shift and stretch.
        x25, x75 = np.quantile(train, [.25, .75])
        y25, y75 = np.quantile(test, [.25, .75])
        a = (y75 - y25) / (x75 - x25)
        b = y25 - a * x25

        limit = np.ceil(1.04 * max(abs(x).max(), abs(y).max()))
        ends = np.array([-limit, limit])
        ax.scatter(x, y, s=21, color=blue, edgecolors="white", linewidths=.45,
                   zorder=3, label="Matched quantiles")
        ax.plot(ends, ends, "--", color=gray, lw=1.7, label="Identity  y = x")
        ax.plot(ends, a * ends + b, color=orange, lw=1.8, label="Line through quartiles")

        sign = "+" if b >= 0 else "−"
        ax.set_title(col, loc="left", size=15, weight="bold", pad=10)
        ax.set_title(f"y = {a:.3f}x {sign} {abs(b):.3f}", loc="right", size=12, color=orange)
        ax.set(xlim=ends, ylim=ends, aspect="equal")
        step = max(1, int(limit // 2))
        ticks = np.arange(-2, 3) * step
        ax.set_xticks(ticks)
        ax.set_yticks(ticks)
        ax.set_axisbelow(True)
        ax.grid(color="#DFE6EB", lw=.8)
        ax.spines[:].set_visible(False)
        ax.tick_params(length=0, pad=6, labelsize=11, colors="#435467")

    if len(features) % 2:
        axes[-1, -1].set_visible(False)

    fig.text(.09, .974, "PairedShift Q–Q plots", size=22, weight="bold")
    fig.text(.09, .954, "Matched percentiles from 0.1% to 99.9%. Missing readings are excluded separately for each feature.",
             size=12, color="#435467")
    fig.legend(*axes[0, 0].get_legend_handles_labels(), loc="upper left",
               bbox_to_anchor=(.084, .950), ncol=3, frameon=False, fontsize=12,
               columnspacing=2, handlelength=2.2, markerscale=1.6)
    fig.supylabel("Test quantile", x=.013, fontsize=14)
    fig.supxlabel("Train quantile", y=.014, fontsize=14)
    return fig


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    train_df = pd.read_csv(root / "data" / "train.csv")
    test_df = pd.read_csv(root / "data" / "test.csv")
    figure = plot_qq(train_df, test_df)
    (root / "reports").mkdir(exist_ok=True)
    figure.savefig(root / "reports" / "train_test_qq.png", dpi=180)
