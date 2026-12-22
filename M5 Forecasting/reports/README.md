# CA_1 next-day ablation

Run `../.venv/bin/python src/model_eval.py` from the M5 Forecasting project directory to regenerate [ablation.csv](ablation.csv). To try another combination, edit `EXPERIMENTS` in [model_eval.py](../src/model_eval.py).

## What each row measures

Persistence predicts tomorrow's sales by repeating today's sales. Every XGBoost model uses the same 13 current-day inputs, including sales, item and store IDs, calendar, event and SNAP fields. The **No lags** row measures how well those inputs work alone. Each letter adds historical copies of the listed fields.

| Group | Fields | Days before today |
|---|---|---|
| A | Sales | 28, 56 |
| B | Weekday, month, year | 28, 56 |
| C1 | Names and types of both events | 28, 56 |
| C2 | SNAP in TX, CA and WI | 28, 56 |
| D | Sales | 1, 2, 3, 4, 5, 6, 7, 14 |

Compare **D** with **A+D** to ask whether longer sales lags help once recent sales are available. Compare **A** with **A+D** to ask the reverse question. In both comparisons, today's sales and calendar features stay fixed.

## Follow one experiment

1. In [model_eval.py](../src/model_eval.py), find `("D",)` in `EXPERIMENTS`. The loop selects today's features plus the eight recent sales lags and fits one model.
2. In [model.py](../src/model.py), `test_against_baseline(model, persistence, X_val, y_val)` makes two predictions for each row. XGBoost calls `model.predict(X_val)`. The persistence function reads today's sales from `X_val`.
3. Both predictions are scored against the same `y_val`. The helper returns two dictionaries, each containing RMSE and MAE. It never trains or saves a model.
4. The loop keeps the model with the lowest validation RMSE. The same helper scores that model on the test period once.

## How to interpret the scores

Each day after closing, the model uses observed sales through that day to predict the next day. For example, on Tuesday the current sales field holds Tuesday's sales, lag 1 holds Monday's sales, and the target is Wednesday's sales. This requires daily updates to sales history. The model stays fixed.

| Purpose | Target days | Predictions |
|---|---|---:|
| Fit each model | d_2 through d_1721 | 5,244,280 |
| Compare all models | d_1722 through d_1817 | 292,704 |
| Check the lowest validation RMSE model against persistence | d_1818 through d_1913 | 292,704 |

Both errors are in units sold per item per day. Lower is better. Each gain column reports `100 × (1 − model error / persistence error)` for that same period. Positive values mean the model reduced error.

The final period was excluded from model selection in this run. Earlier project experiments already examined these dates, so use it as a historical check. Issuing all 28 forecasts at once would require a different evaluation.
