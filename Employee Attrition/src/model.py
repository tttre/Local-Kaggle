from sklearn.linear_model import LogisticRegression
from sklearn.model_selection import train_test_split
from sklearn.preprocessing import OneHotEncoder,StandardScaler
from sklearn.pipeline import Pipeline
from sklearn.compose import ColumnTransformer
from sklearn.metrics import root_mean_squared_error
from sklearn.naive_bayes import GaussianNB
from sklearn.ensemble import RandomForestClassifier, StackingClassifier
from sklearn.multiclass import OneVsRestClassifier

from xgboost import XGBClassifier

from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
CATEGORICAL_FEATURES = ["gender","marital_status","education_level",
                        "department","job_role",
                        "work_mode","uses_ai_tools_at_work"]

def make_unweighted_logreg():
    model = Pipeline([("ColTransformer", ColumnTransformer(transformers=[("OHC", OneHotEncoder(handle_unknown="ignore"), CATEGORICAL_FEATURES)],remainder=StandardScaler())),
        ("LogReg", LogisticRegression(max_iter=20000))
    ])
    return model

def make_weighted_logreg():
    weighted_class_model = Pipeline([("ColTransformer", ColumnTransformer(transformers=[("OHC", OneHotEncoder(handle_unknown="ignore"), CATEGORICAL_FEATURES)],remainder=StandardScaler())),
        ("LogReg", LogisticRegression(max_iter=20000,class_weight="balanced"))])

    return weighted_class_model

def make_stack():
    estimator_stack = [("xgb",make_xgbclassifier()),("logreg", make_weighted_logreg())]
    stack = StackingClassifier(estimators=estimator_stack,final_estimator=LogisticRegression(max_iter=1000),cv=5,stack_method="predict_proba")
    return stack

def make_xgbclassifier():
    model = XGBClassifier(
        objective="binary:logistic",
        eval_metric="auc",
        enable_categorical=True,
        random_state=42,
        n_jobs=8,
        max_depth = 3,
    )
    return model

def make_gaussian_nb():
    model = Pipeline([("ColTransformer", ColumnTransformer(transformers=[("OHC", OneHotEncoder(handle_unknown="ignore"), CATEGORICAL_FEATURES)],remainder=StandardScaler())),
        ("Gaussian_NB", GaussianNB())
    ])
    return model

def make_unweighted_randomforest():
    model = Pipeline([("ColTransformer", ColumnTransformer(transformers=[("OHC", OneHotEncoder(handle_unknown="ignore"), CATEGORICAL_FEATURES)],remainder=StandardScaler())),
        ("RandForest", RandomForestClassifier(n_estimators=100,criterion="gini",max_depth=50,min_samples_leaf=20,max_features="sqrt",bootstrap = True, random_state=42, n_jobs=-1))
    ])
    return model


def model_eval(model,X,y):
    X_train,X_eval,y_train,y_eval = train_test_split(X,y,test_size=0.2,stratify=y)
    
    model = model.fit(X_train,y_train)

    print("Train Score:",root_mean_squared_error(y_train,model.predict(X_train)))
    print("Test Score:",root_mean_squared_error(y_eval,model.predict(X_eval)))

def submit(model,X_train,y_train,X_test,test_ids):
    model = model.fit(X_train,y_train)
    probs = model.predict_proba(X_test)[:,1]

    sub_df = pd.DataFrame({"attrition":probs},index=test_ids)
    sub_df.to_csv(ROOT / "data" / "submission.csv")


if __name__ == "__main__":
    X_train = pd.read_parquet(ROOT / "data" / "X_train.parquet").drop(columns=["id"])
    y_train = pd.read_parquet(ROOT / "data" / "y_train.parquet")["attrition"]

    df_test = pd.read_parquet(ROOT / "data" / "X_test.parquet")
    test_ids = df_test["id"]
    X_test = df_test.drop(columns=["id"])

    for column in X_train.select_dtypes(include=["object","string"]):
        X_train[column] = X_train[column].astype("category")
        X_test[column] = X_test[column].astype("category")

    submit(OneVsRestClassifier(make_xgbclassifier()),X_train,y_train,X_test,test_ids)

    

    