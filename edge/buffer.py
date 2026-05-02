from collections import deque
import threading
from typing import List, Dict

class DataBuffer:
    def __init__(self, maxlen: int):
        self.buffer = deque(maxlen=maxlen)
        self.lock = threading.Lock()

    def add(self, item: dict):
        with self.lock:
            self.buffer.append(item)

    def get_snapshot(self) -> List[Dict]:
        with self.lock:
            return list(self.buffer)
