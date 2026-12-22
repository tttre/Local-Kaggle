import pandas as pd
from sklearn.metrics import root_mean_squared_error
from pathlib import Path


from feature_engineering import preprocess, chronological_split, constructXy
from model import make_model,test_against_baseline,persistence

data_dir = Path(__file__).resolve().parent.parent / "data"

features = pd.read_parquet(data_dir / "CA_1.parquet")
print(features.info())
p_features = preprocess(features)
df_train, df_evaltest = chronological_split(p_features,size=0.9)
df_eval, df_test = chronological_split(p_features,size=0.5)

X_train,y_train = constructXy(df_train)
X_eval,y_eval = constructXy(df_eval)
X_test,y_test = constructXy(df_test)

test_against_baseline(X_train,X_eval,X_test,y_train,y_eval,y_test,make_model(),persistence,root_mean_squared_error)