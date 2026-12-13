from xgboost import XGBRegressor
from sklearn.model_selection import train_test_split
from sklearn.metrics import root_mean_squared_error
from pathlib import Path
import matplotlib.pyplot as plt
import pandas as pd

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

X = pd.read_csv(data_dir / "input.csv",low_memory = False) ### low_memory = False is important as empty strings can lead the chunk loader to infer NaN type for categorical data
y = pd.read_csv(data_dir / "labels.csv",low_memory = False) ### Also here

### Turn object data into categorical data
for column in X.select_dtypes(include=["object","string"]):
    X[column] = X[column].astype("category")
    
#model = val_model(X,y,make_model())

X_series = X.loc[X["item_id"] == "HOBBIES_1_001"].loc[X["store_id"] == "CA_1"]["sales"].reset_index(drop=True)
X_series = X_series[X_series.index > 890]

X_df = X.loc[X["item_id"] == "HOBBIES_1_001"].loc[X["store_id"] == "CA_1"].reset_index(drop = True)
print(X_df.info())
X_df = X_df[X_series.index > 890]
#prediction = model.predict(X_df)

#plt.plot(X_series)
#plt.plot(prediction)
#plt.show()


