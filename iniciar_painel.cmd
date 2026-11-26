@echo off
title XMRig Dashboard - http://127.0.0.1:8080
echo Iniciando painel em http://127.0.0.1:8080 ...
start "" "http://127.0.0.1:8080"
powershell -NoProfile -ExecutionPolicy Bypass -File "C:\Mineracao\dashboard\server.ps1"
