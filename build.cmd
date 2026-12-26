@echo off
rem Builds out\better-shopping.asi. Needs VISE's source at ..\vise-src.
setlocal
set "SRC=%~dp0"
set "VISE=%SRC%..\vise-src"
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul || exit /b 1
if not exist "%SRC%out" mkdir "%SRC%out"
cd /d "%SRC%out" || exit /b 1
cl /nologo /std:c++20 /O2 /MT /EHsc /W4 /WX /permissive- /utf-8 /DNOMINMAX /I"%VISE%\sdk\include" /LD "%SRC%src\better_shopping.cpp" /Fo:plugin.obj /Fe:better-shopping.asi /link /IMPLIB:plugin.lib
exit /b %errorlevel%
