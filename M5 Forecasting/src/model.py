from xgboost import XGBRegressor
import pandas as pd
import pickle

def make_model():
    model = XGBRegressor(objective = "reg:squarederror", eval_metric = "rmse", enable_categorical=True)
    return model
    

def test_against_baseline(X_train,X_eval,X_test,y_train,y_eval,y_test,model,baseline,criterion): ### Comparison against Baseline model.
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
