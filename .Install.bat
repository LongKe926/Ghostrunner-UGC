@echo off
setlocal enabledelayedexpansion
chcp 65001 >nul
for /f %%A in ('echo prompt $E ^| cmd') do set "ESC=%%A"

set "LatestVersion="
set CurrentVersion=v1.2.3
set "GithubVersionURL=https://raw.githubusercontent.com/LongKe926/Ghostrunner-UGC/refs/heads/main/OnlineSupport/UGC_Mod_Version"
set "GiteeVersionURL=https://raw.giteeusercontent.com/longke926/Ghostrunner-UGC/raw/main/OnlineSupport/UGC_Mod_Version"

for /f "usebackq delims=" %%L in (`curl -fsSL --connect-timeout 5 --max-time 10 "%GithubVersionURL%"`)do (
    set "LatestVersion=%%L"
)
if defined LatestVersion goto :CheckVersion

for /f "usebackq delims=" %%L in (`curl -fsSL --connect-timeout 5 --max-time 10 "%GiteeVersionURL%"`) do (
    set "LatestVersion=%%L"
)
if defined LatestVersion goto :CheckVersion

if not defined LatestVersion (
    echo 无法获取最新版本信息，请检查网络 ^| Unable to get the latest version information, please check the network
    pause
    exit /b 1
)

:CheckVersion
if /i "%CurrentVersion%"=="%LatestVersion%" (
    goto:InstallMod
) else (
    echo ---
    echo 当前不是最新版！^| Not Latest Version!
    echo !ESC!]8;;https://github.com/LongKe926/Ghostrunner-UGC/releases!ESC!\Github !ESC!]8;;!ESC!\ ^| https://github.com/LongKe926/Ghostrunner-UGC/releases
    echo !ESC!]8;;https://www.nexusmods.com/ghostrunner/mods/43!ESC!\NexusMods !ESC!]8;;!ESC!\ ^| https://www.nexusmods.com/ghostrunner/mods/43
    echo ---
    pause
    exit /b 1
)

:InstallMod
echo 输入游戏根目录路径 ^| Input the game root directory path:
set /p "GamePath=> "
set "ScriptDir=%~dp0"
set "GamePath=%GamePath:"=%"
if not defined GamePath (
    echo 未输入游戏根目录路径 ^| Game root directory path was not provided
    pause
    exit /b 1
)

for %%I in ("%GamePath%") do set "GameRoot=%%~fI"
set "PaksDir=%GameRoot%\Ghostrunner\Content\Paks"
set "Win64Dir=%GameRoot%\Ghostrunner\Binaries\Win64"

if exist "%PaksDir%\Ghostrunner-WindowsNoEditor.sig" (
    set "PatchName=Laster Patch"
    set "PakModDir=!ScriptDir!pak mod\Laster Patch"
) else (
    set "PatchName=Old Patch"
    set "PakModDir=!ScriptDir!pak mod\Old Patch"
)

xcopy "!ScriptDir!scripts\*" "!Win64Dir!\" /E /I /Y >nul
if errorlevel 1 (
    echo 脚本文件安装失败 ^| Failed to install script files
    pause
    exit /b 1
)

xcopy "!PakModDir!\*" "!PaksDir!\" /E /I /Y >nul
if errorlevel 1 (
    echo pak mod 文件安装失败 ^| Failed to install pak mod files
    pause
    exit /b 1
)

echo ---
echo 安装完成 ^| Installation complete
echo ---

pause
exit /b 0
