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
    

def val_model(X,y,model):
    X_train, X_test, y_train, y_test = train_test_split(X,y,test_size=0.2)
    
    model.fit(
        X_train,
        y_train,
        eval_set=[(X_test, y_test)],
        verbose=False,
    )

    train_predictions = model.predict(X_train)
    test_predictions = model.predict(X_test)
    
    train_score = root_mean_squared_error(y_train,train_predictions)
    test_score = root_mean_squared_error(y_test,test_predictions)
    
    print("Train Score: ", train_score)
    print("Test Score: ", test_score)

    return model

def test_against_baseline(X,y,model,baseline): ### Comparison against Baseline model by R2 measure
    X_train, X_test, y_train, y_test = train_test_split(X,y,test_size=0.2)
    
    model.fit(
        X_train,
        y_train,
        eval_set=[(X_test, y_test)],
        verbose=False,
    )

    train_predictions = model.predict(X_train)
    test_predictions = model.predict(X_test)

    baseline_train_predictions = baseline(X_train)
    baseline_test_predictions = baseline(X_test)

    train_score = root_mean_squared_error(y_train,train_predictions)
    test_score = root_mean_squared_error(y_test,test_predictions)

    baseline_train_score = root_mean_squared_error(y_train,baseline_train_predictions)
    baseline_test_score = root_mean_squared_error(y_test,baseline_test_predictions)
    
    print("Train R2: ", 1-(train_score)/(baseline_train_score))
    print("Test R2: ", 1-(test_score)/(baseline_test_score))

    with open('model.pkl','wb') as f:
        pickle.dump(model,f)

    return model

def baseline1(X):
    return X["sales"]

X = pd.read_csv(data_dir / "input.csv",low_memory = False) ### low_memory = False is important as empty strings can lead the chunk loader to infer NaN type for categorical data
y = pd.read_csv(data_dir / "labels.csv",low_memory = False) ### Also here

### Turn object data into categorical data
for column in X.select_dtypes(include=["object","string"]):
    X[column] = X[column].astype("category")

X = X.drop(labels=["d"],axis=1)
    
model = test_against_baseline(X,y,make_model(),baseline1)
