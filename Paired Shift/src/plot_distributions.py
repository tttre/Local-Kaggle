"""Overlay PairedShift training and test histograms on the original feature scales."""

from pathlib import Path

import matplotlib.pyplot as plt
from matplotlib.colors import to_rgba
import numpy as np
import pandas as pd


def plot_distributions(X, X_test, bins=60):
    """Return one figure with a pair of independently normalized histograms per feature."""
    features = [col for col in X_test if col in X and col not in {"id", "label", "group"}]
    # Keep the sensors on the same scale. The proxy spans a wider range.
    maxima = pd.concat([X[features], X_test[features]]).abs().max()
    sensor_limit = np.ceil(maxima.drop("proxy", errors="ignore").max())
    rows = (len(features) + 1) // 2
    fig, axes = plt.subplots(rows, 2, figsize=(12, 3 * rows + 1.2), squeeze=False, sharey=True)
    fig.subplots_adjust(left=.08, right=.98, top=.90, bottom=.065, hspace=.50, wspace=.18)
    blue, orange = "#1664A6", "#CA510E"

    for ax, col in zip(axes.flat, features):
        train = X[col].dropna()
        test = X_test[col].dropna()

        # Both splits use identical edges, including the tails of both distributions.
        limit = np.ceil(maxima[col]) if col == "proxy" else sensor_limit
        edges = np.linspace(-limit, limit, bins + 1)
        ax.hist(train, bins=edges, density=True, histtype="stepfilled",
                facecolor=to_rgba(blue, .16), edgecolor=blue, linewidth=1.8, label="Train")
        ax.hist(test, bins=edges, density=True, histtype="step",
                color=orange, linewidth=1.8, label="Test")

        ax.set_title(col, loc="left", fontsize=14, weight="bold", pad=9)
        ax.set_xlim(edges[0], edges[-1])
        ax.set_xticks(np.linspace(-limit, limit, 5 if col == "proxy" else 7))
        ax.set_axisbelow(True)
        ax.grid(axis="y", color="#DFE6EB", linewidth=.8)
        ax.spines[["top", "left", "right"]].set_visible(False)
        ax.spines["bottom"].set_color("#A4B0BA")
        ax.tick_params(labelleft=True, length=0, pad=6, labelsize=10, colors="#435467")

    if len(features) % 2:
        axes[-1, -1].set_visible(False)

    fig.text(.08, .963, "PairedShift feature distributions", size=20, weight="bold")
    fig.text(.08, .938, "Each histogram has unit area. Missing readings are excluded per feature.",
             size=11, color="#435467")
    fig.legend(*axes[0, 0].get_legend_handles_labels(),
               loc="upper right", bbox_to_anchor=(.988, .987),
               ncol=2, frameon=False, fontsize=13, columnspacing=1.3, handlelength=1.6)
    fig.supylabel("Probability density", x=.012, fontsize=13)
    fig.supxlabel("Feature value", y=.015, fontsize=13)
    return fig


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    train_df = pd.read_csv(root / "data" / "train.csv")
    test_df = pd.read_csv(root / "data" / "test.csv")
    figure = plot_distributions(train_df, test_df)
    (root / "reports").mkdir(exist_ok=True)
    figure.savefig(root / "reports" / "train_test_distributions.png", dpi=180)
