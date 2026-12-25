<# :
@echo off
setlocal EnableExtensions DisableDelayedExpansion

rem 옵션을 잘못 입력했을 때는 아무것도 종료하지 않는다.
set "SP_MODE="
if "%~1"=="" set "SP_MODE=close"
if /i "%~1"=="--check" set "SP_MODE=check"
if not defined SP_MODE goto usage
if not "%~2"=="" goto usage

rem 32비트 프로그램에서 열어도 64비트 게임의 실행 경로를 읽을 수 있게 한다.
set "systemDir=%SystemRoot%\System32"
if exist "%SystemRoot%\Sysnative\cmd.exe" set "systemDir=%SystemRoot%\Sysnative"

rem PowerShell은 이 배치 부분을 주석으로 읽고 아래 본문부터 실행한다.
set "SP_SCRIPT=%~f0"
"%systemDir%\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -Command ^
    "& ([ScriptBlock]::Create([IO.File]::ReadAllText($env:SP_SCRIPT)))"
set "result=%errorlevel%"
if not "%result%"=="0" if "%SP_MODE%"=="close" pause
exit /b %result%

:usage
echo Usage: CloseSilverPalace.bat [--check]
exit /b 2
#>

$ErrorActionPreference = 'Stop'

# 목록을 파일로 저장할 때도 한글 경로가 깨지지 않도록 한다.
if ([Console]::IsOutputRedirected) {
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
}

$sessionId = (Get-Process -Id $PID).SessionId
$maxAttempts = 3
$retryDelayMs = 800

# 드라이브나 설치 폴더 이름이 달라도 게임 폴더 안의 구조는 같다.
$gameFiles = @{
    'SilverPalaceClient' = '\SilverPalaceClient.exe'
    'SilverPalaceClient-Win64-Shipping' = '\SilverPalace\Binaries\Win64\SilverPalaceClient-Win64-Shipping.exe'
    'EpicWebHelper' = '\Engine\Binaries\Win64\EpicWebHelper.exe'
}
$launcherNames = 'Launcher', 'SilverPalaceLauncherGlobal', 'SilverPalaceMonitorGlobal'
$candidateNames = $launcherNames + $gameFiles.Keys

# 관리자 권한으로 실행된 게임은 일반 조회에서 경로가 비어 있을 수 있다.
# 이때만 Windows API로 경로를 다시 읽는다. 이 조회로는 프로세스를 종료할 수 없다.
function Get-ProcessPath($process) {
    $path = $process.Path
    if ($path) { return $path }

    if (-not ('ProcessImage' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32.SafeHandles;

public static class ProcessImage
{
    private const int PROCESS_QUERY_LIMITED_INFORMATION = 0x1000;

    [DllImport("kernel32.dll")]
    private static extern SafeProcessHandle OpenProcess(int access, bool inherit, int id);

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    private static extern bool QueryFullProcessImageName(
        SafeProcessHandle process, int flags, StringBuilder path, ref int size);

    // 실행 파일 이름을 조회할 권한만 요청하고 핸들은 즉시 닫는다.
    public static string GetPath(int id)
    {
        using (var process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, id))
        {
            if (process.IsInvalid) return null;
            var path = new StringBuilder(32768);
            int size = path.Capacity;
            return QueryFullProcessImageName(process, 0, path, ref size) ? path.ToString() : null;
        }
    }
}
'@
    }
    return [ProcessImage]::GetPath($process.Id)
}

function Test-SilverPalaceFile($name, $path) {
    # Launcher.exe는 다른 게임도 쓰므로 파일의 제품명을 확인한다.
    if ($name -in $launcherNames) {
        $info = [Diagnostics.FileVersionInfo]::GetVersionInfo($path)
        return $info.ProductName -eq 'SilverPalaceGlobal Launcher'
    }

    # 경로 끝부분으로 설치 위치를 구하고, 그 아래에 게임 실행 파일 두 개가 모두 있는지 확인한다.
    $suffix = $gameFiles[$name]
    if (-not $path.EndsWith($suffix, [StringComparison]::OrdinalIgnoreCase)) {
        return $false
    }

    $root = $path.Substring(0, $path.Length - $suffix.Length)
    return [IO.File]::Exists($root + $gameFiles['SilverPalaceClient']) -and
           [IO.File]::Exists($root + $gameFiles['SilverPalaceClient-Win64-Shipping'])
}

function Get-SilverPalaceScan {
    $targets = @()
    $skipped = @()

    # 현재 로그인 세션에서 같은 이름으로 실행 중인 프로세스를 모두 찾는다.
    foreach ($process in Get-Process) {
        if ($process.ProcessName -notin $candidateNames -or $process.SessionId -ne $sessionId) {
            continue
        }

        try {
            $path = Get-ProcessPath $process
            if (-not $path) {
                throw '실행 경로를 읽을 수 없습니다.'
            }
            if (Test-SilverPalaceFile $process.ProcessName $path) {
                $process | Add-Member -NotePropertyName ImagePath -NotePropertyValue $path -Force
                $targets += $process
            }
        }
        catch {
            # 조회 도중 사라진 프로세스는 무시하고, 확인할 수 없는 항목은 따로 표시한다.
            if (Get-Process -Id $process.Id -ErrorAction SilentlyContinue) {
                $skipped += $process
            }
        }
    }

    return @{ Targets = $targets; Skipped = $skipped }
}

# 종료 요청이 거부된 경우에만 Windows 권한 확인 창을 한 번 띄운다.
# 새로 실행된 배치 파일은 경로와 제품명을 처음부터 다시 검사한다.
function Request-AdminRetry {
    Write-Host '종료 권한이 부족합니다. Windows에서 관리자 권한을 요청합니다.'
    try {
        Start-Process -FilePath $env:SP_SCRIPT -Verb RunAs -Wait
    }
    catch {
        Write-Host '관리자 권한 요청이 취소됐거나 실행하지 못했습니다.'
    }
}

function Stop-SilverPalace($scan) {
    $user = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    $isAdmin = $user.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

    for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
        if ($scan.Targets.Count -eq 0) { break }

        foreach ($process in $scan.Targets) {
            try {
                if ($process.HasExited) { continue }
                Write-Host "종료 요청 [$($process.Id)] $($process.ProcessName).exe"
                $process.Kill()
            }
            catch {
                $reason = $_.Exception.GetBaseException()
                # Windows 오류 5는 접근 거부다. 이미 관리자라면 재실행하지 않는다.
                if ($reason.NativeErrorCode -eq 5 -and -not $isAdmin) {
                    Request-AdminRetry
                    return Get-SilverPalaceScan
                }

                # 이미 닫힌 항목은 무시하고 마지막 시도까지 실패한 경우에만 이유를 알린다.
                if ($attempt -lt $maxAttempts) { continue }
                if (Get-Process -Id $process.Id -ErrorAction SilentlyContinue) {
                    Write-Warning "[$($process.Id)] $($reason.Message)"
                }
            }
        }

        # 종료 직후 다시 뜬 프로세스도 찾을 수 있도록 매번 새로 조회한다.
        Start-Sleep -Milliseconds $retryDelayMs
        $scan = Get-SilverPalaceScan
    }
    return $scan
}

# 확인할 때는 이름이 같아도 구별할 수 있도록 전체 경로를 함께 표시한다.
function Show-ProcessList($items, [switch]$ShowPath) {
    foreach ($item in $items) {
        Write-Host "[$($item.Id)] $($item.ProcessName).exe"
        if ($ShowPath) { Write-Host "    $($item.ImagePath)" }
    }
}

$scan = Get-SilverPalaceScan
$exitCode = 0

# 종료 모드에서만 프로세스를 제어한다.
if ($env:SP_MODE -eq 'close') {
    $scan = Stop-SilverPalace $scan
    if ($scan.Targets.Count) {
        Write-Host '종료하지 못한 프로세스가 있습니다. 작업 관리자에서 확인하세요.'
        Show-ProcessList $scan.Targets
        $exitCode = 1
    }
    elseif (-not $scan.Skipped.Count) {
        Write-Host '남은 종료 대상이 없습니다.'
    }
}
else {
    Write-Host "확인 전용 | 종료 대상 $($scan.Targets.Count)개"
    Show-ProcessList $scan.Targets -ShowPath
}

if ($scan.Skipped.Count) {
    Write-Host '파일 정보를 확인할 수 없어 건너뛴 프로세스'
    Show-ProcessList $scan.Skipped
    $exitCode = 1
}
exit $exitCode
