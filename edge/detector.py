from typing import List, Dict

class FallDetector:
    def __init__(self, config: dict = None):
        # Nơi load model Machine Learning sau này
        self.config = config or {}
        print("FallDetector initialized (Rule-based)")

    def analyze(self, sample: dict, buffer: List[Dict]) -> bool:
        """
        Phân tích xem có té ngã hay không.
        Hiện tại dùng thuật toán rule-based (Sprint 2).
        Đến Sprint 5 sẽ thay code ở hàm này để chạy ML Model.
        """
        return self._rule_based(sample)

    def _rule_based(self, s: dict) -> bool:
        # Check an empty or invalid sample
        if "amag" not in s or "angleX" not in s:
            return False
            
        # Điều kiện té ngã: amag > 2.5g và góc nghiêng > 60 độ
        if s["amag"] > 2.5 and abs(s["angleX"]) > 60:
            return True
        return False
