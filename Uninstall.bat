@echo off
setlocal enabledelayedexpansion
chcp 65001 >nul

:UninstallMod
echo 输入游戏根目录路径 ^| Input the game root directory path:
set /p "GamePath=> "
set "GamePath=%GamePath:"=%"
if not defined GamePath (
    echo 未输入游戏根目录路径 ^| Game root directory path was not provided
    pause
    exit /b 1
)

for %%I in ("%GamePath%") do set "GameRoot=%%~fI"
set "PaksDir=%GameRoot%\Ghostrunner\Content\Paks"
set "Win64Dir=%GameRoot%\Ghostrunner\Binaries\Win64"

if exist "!Win64Dir!\ue4ss\" (
    rmdir /s /q "!Win64Dir!\ue4ss"
)
if exist "!Win64Dir!\ue4ss\" (
    echo 无法卸载 ue4ss 文件夹 ^| Failed to remove ue4ss folder
    pause
    exit /b 1
)

if exist "!Win64Dir!\dwmapi.dll" (
    del /f /q "!Win64Dir!\dwmapi.dll"
)
if exist "!Win64Dir!\dwmapi.dll" (
    echo 无法删除 dwmapi.dll ^| Failed to remove dwmapi.dll
    pause
    exit /b 1
)

if exist "!PaksDir!\LogicMods\GhostrunnerUGC.pak" (
    del /f /q "!PaksDir!\LogicMods\GhostrunnerUGC.pak"
)
if exist "!PaksDir!\LogicMods\GhostrunnerUGC.pak" (
    echo 无法删除 GhostrunnerUGC.pak ^| Failed to remove GhostrunnerUGC.pak
    pause
    exit /b 1
)

if exist "!PaksDir!\LogicMods\GhostrunnerUGC.sig" (
    del /f /q "!PaksDir!\LogicMods\GhostrunnerUGC.sig"
)
if exist "!PaksDir!\LogicMods\GhostrunnerUGC.sig" (
    echo 无法删除 GhostrunnerUGC.sig ^| Failed to remove GhostrunnerUGC.sig
    pause
    exit /b 1
)

echo ---
echo 卸载完成 ^| Uninstallation complete
echo ---

pause
exit /b 0
