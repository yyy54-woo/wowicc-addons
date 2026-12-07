@echo off
rem SeqCast sync: collect every account's settings, start the game, and sync again after the game closes
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0SeqCastSync.ps1" -NoMeter
start "" /wait "%~dp0Wow.exe"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0SeqCastSync.ps1"