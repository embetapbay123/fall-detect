from typing import List, Dict
import os
import logging
try:
    import joblib
    import numpy as np
    ML_AVAILABLE = True
except ImportError:
    ML_AVAILABLE = False

class FallDetector:
    def __init__(self, config: dict = None, model_path: str = "model.pkl"):
        self.config = config or {}
        self.use_ml = False
        self.model = None
        
        # Thử load ML model nếu file tồn tại
        if ML_AVAILABLE and os.path.exists(model_path):
            try:
                self.model = joblib.load(model_path)
                self.use_ml = True
                logging.info(f"Loaded ML model from {model_path}. Switched to ML Mode.")
            except Exception as e:
                logging.error(f"Failed to load ML model: {e}")
        
        if not self.use_ml:
            logging.info("FallDetector initialized in Rule-based Mode (No ML model found).")

    def analyze(self, sample: dict, buffer: List[Dict]) -> bool:
        """
        Phân tích xem có té ngã hay không.
        Nếu có model ML, sẽ trích xuất đặc trưng từ buffer và predict.
        Nếu không có, fallback về rule-based.
        """
        if self.use_ml:
            return self._ml_based(buffer)
        else:
            return self._rule_based(sample)

    def _ml_based(self, buffer: List[Dict]) -> bool:
        # Cần ít nhất 50 mẫu để đoán
        if len(buffer) < 50:
            return False
            
        # Trích xuất đặc trưng cơ bản (VD: max, min, mean của amag)
        amags = [s.get('amag', 1.0) for s in buffer]
        features = np.array([[np.max(amags), np.min(amags), np.mean(amags), np.std(amags)]])
        
        try:
            # model.predict trả về array, phần tử đầu tiên là class (1 = Ngã, 0 = Bình thường)
            prediction = self.model.predict(features)
            return bool(prediction[0] == 1)
        except Exception as e:
            logging.error(f"ML Prediction error: {e}")
            return False

    def _rule_based(self, s: dict) -> bool:
        if "amag" not in s or "angleX" not in s:
            return False
        # Điều kiện té ngã: amag > 2.5g và góc nghiêng > 60 độ
        if s["amag"] > 2.5 and abs(s["angleX"]) > 60:
            return True
        return False
