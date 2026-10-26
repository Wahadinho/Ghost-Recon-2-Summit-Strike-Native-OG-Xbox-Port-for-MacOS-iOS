@echo off
rem Summit Strike - debugging launcher (development builds).
rem summitstrike.exe runs on its own; this starts the build in build\Release
rem with the debugging keys on and the log in build\Release\run_debug.log:
rem   F8 = mark the log ("I just saw a glitch")
rem   F7 = cyan capture (frame + per-draw probe) -- can stall a mission load
rem   F6 = audio capture (last 8 s, per mix group)
rem Settings, saves, shader cache: %LOCALAPPDATA%\GhostRecon2SummitStrike
cd /d "%~dp0build\Release"
set RECOMP_DEBUG_KEYS=1
rem GPU time by render-target size, in the log's [VKB] stats lines:
set RECOMP_VK_PASS_TIMING=1
rem To skip the intro movies while testing, uncomment: the pad presses A
rem once a second from 6 s to 25 s.
rem set RECOMP_PAD_SCRIPT=6000:a,7000:a,8000:a,9000:a,10000:a,11000:a,12000:a,13000:a,14000:a,15000:a,16000:a,17000:a,18000:a,19000:a,20000:a,21000:a,22000:a,23000:a,24000:a,25000:a
summitstrike.exe > run_debug.log 2>&1
echo Exit code: %ERRORLEVEL%  (log: %CD%\run_debug.log)
pause
