@echo off
rem SeqCast sync only (run while the game is closed)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0SeqCastSync.ps1"
pause
