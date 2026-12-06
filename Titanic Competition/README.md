# Titanic competition locally

Open `titanic-competiton.ipynb` in VS Code, select the shared `Local Kaggle/.venv` Python kernel, and click **Run All**. You can open either the Local Kaggle parent folder or this competition folder.

- Input files: `data/train.csv`, `data/test.csv`, and `data/gender_submission.csv`.
- Generated prediction files: `outputs/`. The active second approach writes `outputs/submission_approach2.csv`.
- Original notebook: `backups/titanic-competiton.original.ipynb`.

Only input and output paths were adapted. Preprocessing, model choices, hyperparameters, validation, and training code are unchanged. The train/validation split has no fixed random seed, so scores can vary between runs.

Data, backups, and generated outputs are excluded from Git. To run a fresh clone, recreate the shared environment using the parent README and download the CSVs from [Kaggle Titanic](https://www.kaggle.com/competitions/titanic/data) into this folder's `data/` directory.
