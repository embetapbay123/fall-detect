@echo off
echo ==============================================
echo PBL5 Fall Detection System - Startup Script
echo ==============================================

echo [1] Khoi dong Mosquitto MQTT Broker (Docker)...
docker-compose up -d mosquitto

echo [2] Khoi dong FastAPI Backend...
start cmd /k "cd server && uvicorn main:app --host 0.0.0.0 --port 8000"

echo [3] Doi 3 giay de server khoi dong...
timeout /t 3 >nul

echo [4] Khoi dong Edge AI Processor...
start cmd /k "cd edge && python main.py"

echo ==============================================
echo Tat ca cac dich vu da duoc khoi dong!
echo - Mosquitto: port 1883
echo - FastAPI: port 8000
echo - Edge AI: running in background
echo ==============================================
pause
