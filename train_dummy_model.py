import numpy as np
import joblib
from sklearn.ensemble import RandomForestClassifier

# Tạo dữ liệu giả: [max_amag, min_amag, mean_amag, std_amag]
# Ngã: max cao, min thấp, std cao
# Bình thường: max, min, mean xoay quanh 1.0, std thấp
X = np.array([
    [3.5, 0.2, 1.2, 1.5], # Ngã
    [4.0, 0.1, 1.3, 1.8], # Ngã
    [2.8, 0.3, 1.1, 1.2], # Ngã
    [1.1, 0.9, 1.0, 0.1], # Bình thường
    [1.0, 1.0, 1.0, 0.0], # Bình thường
    [1.5, 0.8, 1.1, 0.2], # Bình thường
])
y = np.array([1, 1, 1, 0, 0, 0])

model = RandomForestClassifier(n_estimators=10, random_state=42)
model.fit(X, y)

joblib.dump(model, "edge/model.pkl")
print("Tạo thành công file edge/model.pkl với dummy model!")
