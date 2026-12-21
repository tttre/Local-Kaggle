from xgboost import XGBRegressor
from sklearn.model_selection import train_test_split
from sklearn.metrics import root_mean_squared_error
from pathlib import Path
import matplotlib.pyplot as plt
import pandas as pd
import pickle

data_dir = Path(__file__).resolve().parent.parent / "data"

def make_model():
    model = XGBRegressor(objective = "reg:squarederror", eval_metric = "rmse", enable_categorical=True)
    return model
    

def test_against_baseline(X,y,model,baseline,criterion): ### Comparison against Baseline model
    X_train, X_evaltest, y_train, y_evaltest = train_test_split(X,y,test_size=0.2,shuffle=False) ### Data Leakage if shuffling is used
    X_eval, X_test, y_eval, y_test = train_test_split(X_evaltest,y_evaltest,test_size=0.5,shuffle=False)
    
    model.fit(
        X_train,
        y_train,
        eval_set=[(X_eval, y_eval)],
        verbose=False,
    )

    test_predictions = model.predict(X_test)
    baseline_test_predictions = baseline(X_test)

    test_score = criterion(y_test,test_predictions)
    baseline_test_score = criterion(y_test,baseline_test_predictions)
    
    print("TEst Score against Baseline: ", (test_score)/(baseline_test_score))

    with open('model.pkl','wb') as f:
        pickle.dump(model,f)

    return model

def persistence(X):
    return X["sales"]

def preprocess(df):
    df = df.sort_values(["item_id", "date"])
    groups = df.groupby("item_id",observed=True)
    X = df.drop(columns=["d","date","wm_yr_wk","wday"])

    ### Lags
    for lags in range(1,8):
        X[f"sales_{lags}"] = X["sales"].shift(lags,fill_value=0)
        X[f"event_name_1_{lags}"] = X["event_name_1"].shift(lags,fill_value=0)
        X[f"event_name_2_{lags}"] = X["event_name_2"].shift(lags,fill_value=0)
        X[f"SNAP_CA_{lags}"] = X["SNAP_CA"].shift(lags,fill_value=0)
        X[f"SNAP_TX_{lags}"] = X["SNAP_TX"].shift(lags,fill_value=0)
        X[f"SNAP_WI_{lags}"] = X["SNAP_WI"].shift(lags,fill_value=0)

    return X

features = pd.read_parquet(data_dir / "CA_1.parquet")
v1preprocess(features)

#X,y = preprocess(features)
#test_against_baseline(X,y,make_model(),persistence,root_mean_squared_error)