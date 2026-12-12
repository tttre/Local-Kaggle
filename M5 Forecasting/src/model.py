from xgboost import XGBRegressor
from sklearn.model_selection import train_test_split
from sklearn.metrics import root_mean_squared_error
from fetch_data import single_day_fetch_data

from pathlib import Path
import pandas as pd

data_dir = Path(__file__).resolve().parent.parent / "data"

def make_model():
    model = XGBRegressor(objective = "reg:squared_error", eval_metric = "rmse", enable_categorical=True)
    return model

def val_model(X,y,model):
    y=y.reshape(-1)
    y.shape()
    X_train, X_test, y_train, y_test = train_test_split(X,y,test_size=0.2,stratify=y)
    
    model.fit(
        X_train,
        y_train,
        eval_set=[(X_test, y_test)],
        verbose=False,
    )

    predictions = model.predict(X_test)
    score = root_mean_squared_error(y_test,predictions)
    print("RMSE Score: ", score)

X = pd.read_csv(data_dir / "input.csv")
val_model(X,y,make_model())

