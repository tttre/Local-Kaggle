"""Plot feature correlations for XGBoost validation groups."""

import math

import matplotlib.pyplot as plt
import seaborn as sns


def plot_feature_correlations(
    X_eval, top_quantile, truepos, *, top_quartile=None, top_half=None,
    signed=False, actual_negative_pct=None,
):
    """Compare high-scoring negatives with a reference group of positives.

    Pass precomputed groups with their original X_eval indices. By default the
    groups are the top 10% of false positives and all true positives. Set
    actual_negative_pct to label a top percentage of all actual negatives
    compared with all actual positives. This does not reselect any rows.
    With signed=True, the third panel shows r(positives) - r(negatives).
    """
    numeric = X_eval.drop(columns="id").select_dtypes(include="number")
    pos_corr = numeric.loc[truepos.index].corr()
    actual = actual_negative_pct is not None
    first_pct = actual_negative_pct if actual else 10
    rows = []
    for percent, group in [(first_pct, top_quantile), (25, top_quartile), (50, top_half)]:
        if group is not None:
            neg_corr = numeric.loc[group.index].corr()
            rows.append((percent, len(group), neg_corr, pos_corr - neg_corr))

    # Keep the same scale across rows, centered on zero for signed differences.
    largest_gap = max(diff.abs().max().max() for _, _, _, diff in rows)
    diff_max = max(.04, math.ceil(largest_gap * 25) / 25)
    short_names = {
        "salary_hike_pct": "Salary hike (%)",
        "num_prior_companies": "Prior companies",
        "commute_minutes": "Commute (min)",
        "overtime_hours_per_week": "Overtime (h/week)",
        "business_travel_days_per_year": "Business travel (days/yr)",
        "manager_support_score": "Manager support",
        "burnout_score": "Burnout",
        "engagement_score": "Engagement",
        "work_life_balance_score": "Work–life balance",
        "last_review_score": "Last review",
        "perceived_ai_job_risk": "Perceived AI job risk",
    }
    labels = [short_names.get(col, col.replace("_", " ").capitalize()) for col in numeric.columns]

    nrows = len(rows)
    height = 10.4 + 9.15 * (nrows - 1)
    fig, axes = plt.subplots(nrows, 3, figsize=(23, height), sharey=True, squeeze=False)
    fig.subplots_adjust(
        left=.102, right=.988, top=1 - 1.59 / height, bottom=2.44 / height,
        wspace=.075, hspace=.435
    )
    fig.suptitle("Feature correlations in XGBoost attrition predictions",
                 x=.102, y=1 - .16 / height, ha="left", fontsize=23,
                 weight="bold", color="#182b40")

    neg_label = "actual negatives" if actual else "false positives"
    pos_label = "actual positives" if actual else "true positives"
    pos_description = "employees who left" if actual else "employees correctly predicted to leave"
    for row_axes, (percent, count, neg_corr, difference) in zip(axes, rows):
        group_label = f"Top {percent}% of {neg_label}"
        diff_title = "Signed difference" if signed else "Absolute difference"
        diff_description = (f"All {pos_label} − top {percent}% of {neg_label}" if signed
                            else f"{group_label} vs. all {pos_label}")
        panels = [
            (neg_corr, group_label, f"{count:,} highest-scoring employees who stayed"),
            (pos_corr, f"All {pos_label}", f"{len(truepos):,} {pos_description}"),
            (difference if signed else difference.abs(), diff_title, diff_description),
        ]
        for col, (ax, (matrix, title, subtitle)) in enumerate(zip(row_axes, panels)):
            diverging = col < 2 or signed
            limit = 1 if col < 2 else diff_max
            sns.heatmap(
                matrix, ax=ax, square=True, cmap="RdBu_r" if diverging else "YlGnBu",
                vmin=-limit if diverging else 0, vmax=limit,
                xticklabels=labels, yticklabels=labels, cbar=False,
                linewidths=.22, linecolor="white"
            )
            ax.set_title(title, loc="left", pad=30, fontsize=16, weight="bold", color="#182b40")
            ax.text(0, 1.023, subtitle, transform=ax.transAxes, fontsize=11, color="#445a6d")
            ax.tick_params(length=0, pad=5, labelsize=10, colors="#263d51")
            plt.setp(ax.get_xticklabels(), rotation=58, ha="right", rotation_mode="anchor")
            plt.setp(ax.get_yticklabels(), rotation=0)

    for col, ax in enumerate(axes[-1]):
        bar_ax = ax.inset_axes([.11, -.322, .78, .028])
        bar = fig.colorbar(ax.collections[0], cax=bar_ax, orientation="horizontal")
        low, high = ax.collections[0].get_clim()
        bar.set_ticks([low + j * (high - low) / 4 for j in range(5)])
        bar.set_label("Pearson r" if col < 2 else f"{diff_title} in r", fontsize=11)
        bar.outline.set_visible(False)
        bar.ax.tick_params(length=0, pad=4, labelsize=10)

    return fig
