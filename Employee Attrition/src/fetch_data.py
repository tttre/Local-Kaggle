from pathlib import Path

import numpy as np
import pandas as pd
from tqdm import tqdm

required_files = ("train.csv", "test.csv", "sample_submission.csv")

# Resolve local paths from this file, even when Python starts in another folder.
project_dir = Path(__file__).resolve().parents[1] if "__file__" in globals() else Path.cwd()
candidates = (
    project_dir / "data",
    Path.cwd() / "Employee Attrition" / "data",
    Path("/kaggle/input/competitions/playground-series-s6e12"),
    Path("/kaggle/input/playground-series-s6e12"),
)
data_dir = next(
    (path for path in candidates if all((path / name).is_file() for name in required_files)),
    None,
)

def fetch_data():
    for path in sorted(data_dir.glob("*.csv")):
        print(path)

    train = pd.read_csv(data_dir / "train.csv")
    test = pd.read_csv(data_dir / "test.csv")   

    columns = ["id","age","job_level","monthly_income","stock_option_level",
               "salary_hike_pct","years_at_company","total_working_years",
               "num_prior_companies","commute_minutes","overtime_hours_per_week",
               "business_travel_days_per_year","training_hours","manager_support_score",
               "burnout_score","engagement_score","work_life_balance_score",
               "performance_rating","last_review_score","gender","marital_status","education_level",
               "department","job_role","work_mode","uses_ai_tools_at_work","perceived_ai_job_risk","years_since_promotion"
               ]
    
    target = ["attrition"]

    X_train = train[columns]
    y_train = train[target]
    X_test = test[columns]

    X_train.to_parquet(data_dir / "X_train.parquet",index=False)
    y_train.to_parquet(data_dir / "y_train.parquet",index=False)
    X_test.to_parquet(data_dir / "X_test.parquet",index=False)

    return train[columns],train[target],test[columns]
    

if __name__ == "__main__":
    fetch_data()