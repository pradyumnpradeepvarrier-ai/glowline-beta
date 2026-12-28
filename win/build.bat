@echo off
cd /d "%~dp0"
py -m pip install pywebview winrt-runtime winrt-Windows.Foundation winrt-Windows.Media.Control pyinstaller
py -m PyInstaller --noconsole --onefile --name "Glowline beta" --icon glowline.ico --collect-all winrt glowline.py
echo Your app is in the dist folder.
pause
