
rem Pubblica sul sito remoto la build creata da production.bat (dist\transy\browser).
rem Credenziali in .bin\publish.config (vedi publish.config.example).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0publish.ps1"

echo "FINE!"
