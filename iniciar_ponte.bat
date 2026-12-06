@echo off
REM Inicia a ponte serial -> HTTP do Sun Time (Windows).
REM Uso: iniciar_ponte.bat            (detecta o ESP32)
REM      iniciar_ponte.bat --porta COM5
REM      iniciar_ponte.bat --simular
cd /d "%~dp0"
python -m pip install --quiet pyserial
python tools\serial_bridge.py %*
pause
