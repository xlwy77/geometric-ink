@echo off
setlocal
chcp 65001 >nul
pushd "%~dp0" || exit /b 1
set "ink_engine="
if exist ".godot\editor\project_metadata.cfg" (
    for /f "tokens=1,* delims==" %%A in ('findstr /b /l /c:"executable_path=" ".godot\editor\project_metadata.cfg"') do set "ink_engine=%%~B"
)
if not exist "%ink_engine%" set "ink_engine="
if not defined ink_engine for %%G in (godot.exe godot4.exe) do if not defined ink_engine set "ink_engine=%%~$PATH:G"
if not defined ink_engine (
    echo 请先用 Godot 4.7.2 打开一次本目录的 project.godot，再双击此文件。
    pause
    popd
    exit /b 1
)
if not exist ".godot\global_script_class_cache.cfg" (
    start "" /wait "%ink_engine%" --headless --path . --editor --import
    if errorlevel 1 (
        echo Godot 项目导入失败，请在编辑器中检查导入信息。
        pause
        popd
        exit /b 1
    )
)
start "" "%ink_engine%" --path . res://scenes/weapon_shape_library.tscn
popd
