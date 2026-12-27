@echo off
chcp 65001 >nul
cd /d %~dp0
python -m pip install mutagen pyinstaller
python -m PyInstaller --onefile --name MusicFixer app.py
echo.
echo Done: dist\MusicFixer.exe
pause
