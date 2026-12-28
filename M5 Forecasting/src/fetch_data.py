# Python starter
import numpy as np
import pandas as pd
from pathlib import Path
from tqdm import tqdm

rng = np.random.default_rng(seed=42)

required_files = (
    "calendar.csv",
    "sales_train_validation.csv",
    "sales_train_evaluation.csv",
    "sell_prices.csv",
    "sample_submission.csv",
)
candidates = (
    Path.cwd() / "data",
    Path.cwd() / "M5 Forecasting" / "data",
    Path("/kaggle/input/competitions/m5-forecasting-accuracy"),
    Path("/kaggle/input/m5-forecasting-accuracy"),
)
data_dir = next(
    (path for path in candidates if all((path / name).is_file() for name in required_files)),
    None,
)

# List the available input files.
for path in sorted(data_dir.glob("*.csv")):
    print(path)

calendar = pd.read_csv(data_dir / "calendar.csv")
sales_val = pd.read_csv(data_dir / "sales_train_validation.csv")
sales_eval = pd.read_csv(data_dir / "sales_train_evaluation.csv")
sell_prices = pd.read_csv(data_dir / "sell_prices.csv")

def fetch_data(state):
    products = sales_val["item_id"].unique()
    df = sales_val.melt(
        id_vars = ["item_id", "store_id"],
        value_vars = sales_val.columns[sales_val.columns.str.startswith("d_")],
        var_name="d",
        value_name="sales",
    )
    df = df.loc[df["store_id"].str.startswith(state)]
    df = pd.merge(left=df,right=calendar,how="left",left_on="d",right_on="d")
    df = pd.merge(left=df,right=sell_prices,how="left",on=["wm_yr_wk","item_id","store_id"])

    print(df.shape)

    for column in df.select_dtypes(include=["object","string"]):
        df[column] = df[column].astype("category")

    df.to_parquet(data_dir / f"features.parquet",index=False)
    


def single_day_fetch_data(state):
    feature_matrix = []
    labels = []

    days = sales_val.columns[sales_val.columns.str.startswith("d_")]

    calendar_by_day = calendar.set_index("d")
    
    price_by_key = sell_prices.set_index(
        ["item_id", "store_id", "wm_yr_wk"]
    )["sell_price"]

    selected = sales_val.loc[
        sales_val["state_id"] == state,
        ["item_id", "store_id"]
    ]

    item_stores = list(selected.itertuples(index=False, name=None))

    columns = [
        "item_id", "store_id", "d", "sell_price", "month",
        "event_name_1", "event_type_1",
        "event_name_2", "event_type_2", "snap", "sales"
    ]

    
    for day in tqdm(days[:-1]):
        cal = calendar_by_day.loc[day]
        week = cal["wm_yr_wk"]
        calendar_features = [
            cal["month"],
            cal["event_name_1"], cal["event_type_1"],
            cal["event_name_2"], cal["event_type_2"],
            cal["snap_" + state]
        ]
        
        day_sales = sales_val.loc[
            sales_val["state_id"] == state, day
        ].to_numpy()

        next_day_sales = sales_val.loc[
            sales_val["state_id"] == state, "d_"+str(int(day[2:])+1) 
        ].to_numpy()


        for (item, store), sales, next_day_sales in zip(item_stores, day_sales, next_day_sales):
            price = price_by_key.get((item, store, week), np.nan)
            labels.append(next_day_sales)
            inp = [item, store, day, price, *calendar_features, sales]
            feature_matrix.append(inp)

    
    df_X = pd.DataFrame(feature_matrix,columns = columns)
    df_y = pd.DataFrame(labels,columns=["labels"])
    
    df_X.to_csv("input.csv",index=False)
    df_y.to_csv("labels.csv",index=False)

    print(f"Saved dataframes to as csv")
    
fetch_data("CA")