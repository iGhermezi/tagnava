@echo off
chcp 65001 >nul
cd /d %~dp0
python -m pip install -r requirements.txt pyinstaller
python -m PyInstaller --onefile --windowed --name TuneTag --icon icon.ico --add-data "fonts;fonts" --add-data "icon.png;." gui.py
echo.
echo Done: dist\TuneTag.exe
pause
