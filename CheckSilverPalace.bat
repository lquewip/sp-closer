@echo off
setlocal EnableExtensions DisableDelayedExpansion

rem 다른 폴더에서 실행해도 함께 배포한 배치 파일을 찾는다.
pushd "%~dp0" || exit /b 1
if not exist ".\CloseSilverPalace.bat" (
    echo CloseSilverPalace.bat is missing. Extract both files to the same folder.
    popd
    pause
    exit /b 1
)

rem 확인 모드로만 실행하고 결과를 읽을 때까지 창을 열어 둔다.
call .\CloseSilverPalace.bat --check
set "result=%errorlevel%"
popd
pause
exit /b %result%
