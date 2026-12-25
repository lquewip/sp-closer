# SP Closer (SP 클로저)

![SPCheck에서 실버 팰리스 종료 대상 8개를 확인한 화면](assets/spcheck.png)

실버 팰리스를 게임 메뉴에서 종료하면 로그인 화면이 뜰 때까지 기다려야 하고, `Alt + F4`로 창을 닫으면 프로세스가 여러 개 남을 때가 있습니다. 매번 작업 관리자를 열어 하나씩 종료하는 게 번거로워 만들었습니다.

## 사용법

Windows 10·11용 실버 팰리스 글로벌 PC판 기준입니다.

[다운로드 페이지](https://github.com/lquewip/sp-closer/releases/latest)에서 **ZIP 하나만 받으면 됩니다.** 클로저와 체커가 모두 들어 있으니 두 배치 파일을 따로 받을 필요는 없습니다. 압축을 풀고 원하는 파일을 더블클릭하세요.

개별 다운로드도 가능합니다. 종료만 하려면 [SPCloser.bat](https://github.com/lquewip/sp-closer/releases/latest/download/SPCloser.bat) 하나면 됩니다. [SPCheck.bat](https://github.com/lquewip/sp-closer/releases/latest/download/SPCheck.bat)도 사용하려면 두 파일을 같은 폴더에 두세요.

- `SPCheck.bat`은 종료 대상의 개수, 이름, PID와 실행 경로만 보여 줍니다.
- `SPCloser.bat`은 게임과 런처, 관련 보조 프로세스를 강제 종료합니다.

터미널에서는 `.\SPCloser.bat --check`로도 확인할 수 있습니다.

**저장, 결제, 업데이트 중에는 종료하지 마세요.** 저장하지 않은 진행 상황이나 설정을 잃을 수 있습니다.

## 동작 원리

Windows PowerShell로 현재 로그인 세션의 프로세스를 조회합니다. 설치 드라이브나 폴더 이름은 고정하지 않습니다.

**게임과 웹 도우미**는 설치 폴더를 기준으로 아래 경로와 대조합니다. 다른 게임의 `EpicWebHelper.exe`가 함께 종료되지 않도록 두 클라이언트 파일이 모두 있는지 확인합니다.

```text
SilverPalaceClient.exe
SilverPalace\Binaries\Win64\SilverPalaceClient-Win64-Shipping.exe
Engine\Binaries\Win64\EpicWebHelper.exe
```

**런처**는 `Launcher.exe`, `SilverPalaceLauncherGlobal.exe`, `SilverPalaceMonitorGlobal.exe` 중 제품명이 `SilverPalaceGlobal Launcher`인 경우에만 선택합니다.

파일 정보를 읽지 못한 항목은 건너뛰고 따로 표시합니다. 안티치트 서비스는 종료하지 않습니다.

종료할 때는 같은 이름의 프로세스도 모두 처리하고 0.8초 뒤 다시 조회합니다. 남은 대상이 있으면 최대 두 번 더 시도합니다. Windows가 종료 권한을 거부하면 관리자 권한을 요청해 대상을 다시 확인합니다. 확인 모드에서는 권한을 요청하지 않습니다.
