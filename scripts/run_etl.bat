@echo off
REM Corre el ETL completo (etl\main.kjb) sin abrir Spoon.
REM Uso:  set PDI_HOME=C:\ruta\a\data-integration  y despues  scripts\run_etl.bat
REM
setlocal
if "%PDI_HOME%"=="" (
  echo Defini PDI_HOME con la carpeta data-integration de PDI
  exit /b 1
)
set REPO=%~dp0..
if not exist "%REPO%\logs" mkdir "%REPO%\logs"
echo Corriendo %REPO%\etl\main.kjb - log en %REPO%\logs\etl.log
call "%PDI_HOME%\Kitchen.bat" -file="%REPO%\etl\main.kjb" -level=Basic > "%REPO%\logs\etl.log" 2>&1
set RC=%ERRORLEVEL%
type "%REPO%\logs\etl.log"
exit /b %RC%
