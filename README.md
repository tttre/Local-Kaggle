# Local Kaggle in VS Code

Drag the **Local Kaggle** folder into VS Code, open a notebook, and click **Run All** or a cell's Run button. The workspace points to the shared `.venv` environment. No separate Jupyter server is needed.

If VS Code asks for a kernel on first opening a notebook, choose **Python Environments → .venv (Python 3.12)** from this folder. VS Code remembers the choice. Python and Jupyter extensions are already installed on this Mac.

## Current notebook

Open `CareerCon 2019/careercon-2019-2.ipynb`. Its input CSVs live in `CareerCon 2019/data/`. The original notebook is saved locally in `CareerCon 2019/backups/` (excluded from Git).

The notebook now uses local paths, fixes the FFT indexing/shape, represents complex Fourier coefficients using separate real and imaginary parts, defines the missing plotting variable, and fixes the plotting function's argument count. The active logistic regression has a larger iteration budget; cross-validation uses two workers. Model performance remains an experiment, not an environment guarantee.

## Future notebooks

Put future notebooks or project subfolders inside Local Kaggle and open Local Kaggle as your VS Code workspace. They share this environment. Paths such as `/kaggle/input/...` refer to Kaggle's servers and must be changed to your local dataset location.

Included: Jupyter/IPython, NumPy, pandas, SciPy, scikit-learn, Matplotlib, Seaborn, Plotly, PyWavelets, statsmodels, SymPy, Excel/Parquet readers, Kaggle clients, and common utilities.

For an additional package, run `%pip install package_name` in a notebook cell, then restart the kernel. Add dependencies you want to preserve to `requirements.in`. Frameworks such as PyTorch or TensorFlow can be installed when needed; this environment does not reproduce Kaggle's Linux/CUDA runtime.

## Re-create the environment

From the Local Kaggle folder, using uv and Python 3.12:

```sh
uv venv --python 3.12 .venv
uv pip sync --python .venv/bin/python requirements.txt
```

`requirements.txt` pins the exact installed package versions. To deliberately update them:

```sh
uv pip compile requirements.in --python .venv/bin/python --output-file requirements.txt
uv pip sync --python .venv/bin/python requirements.txt
```

If you move the folder, re-create `.venv` at its new location; virtual environments contain absolute paths.

## GitHub

The repository contains the notebooks, VS Code workspace settings, and pinned Python dependencies. The local `.venv`, downloaded `data/` folders, `backups/`, caches, and credentials are excluded by `.gitignore`.

### Publish from VS Code

1. Open **Local Kaggle** as a folder in VS Code.
2. Open **Source Control** (Control+Shift+G on macOS).
3. Click **Publish Branch** / **Publish to GitHub**, sign in to GitHub if prompted, and choose the repository name and visibility.
4. For later changes, stage the files, enter a commit message, commit, and use **Sync Changes**.

An initial commit is already present on `main`. To use an empty GitHub repository you created yourself, run the following from this folder, replacing the placeholder URL with your repository URL:

```sh
git remote add origin https://github.com/YOUR_USERNAME/YOUR_REPOSITORY.git
git push -u origin main
```

### Run a fresh clone

The Python environment and datasets stay local, so a new clone needs a one-time setup:

1. Open the cloned folder in VS Code and install its recommended Python and Jupyter extensions.
2. Re-create `.venv` with the commands above (requires uv and Python 3.12).
3. Download the [CareerCon 2019 competition data](https://www.kaggle.com/competitions/career-con-2019/data) and extract `X_train.csv`, `y_train.csv`, and `X_test.csv` into `CareerCon 2019/data/`. Kaggle may require signing in and accepting the competition rules.
4. Open the notebook, select this folder's `.venv` kernel, and click **Run All**.
