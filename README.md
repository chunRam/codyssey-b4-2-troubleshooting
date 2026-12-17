# B4-2 · 리눅스 장애 분석과 시연

[Codyssey](https://github.com/chunRam/codyssey) / AI·SW 기초 / Linux와 OS

## 1. 프로젝트 소개

**앱이 응답하지 않을 때, 먼저 프로세스가 살아 있는지 확인합니다.** 종료됐다면 마지막 메시지에서 종료를 지시한 주체를 찾습니다. 살아 있다면 CPU와 메모리가 변하는지, 두 작업이 서로의 잠금을 기다리는지 확인합니다.

교육용 `agent-leak-app`을 Ubuntu 24.04 ARM64 컨테이너에서 여섯 번 실행했습니다. 장애마다 환경변수 하나만 바꿔 비교했습니다. 아래에서 시연 방식을 선택하세요.

| 하고 싶은 일 | 시작 위치 | 준비물과 예상 시간 |
| --- | --- | --- |
| 직접 장애를 재현하고 내 결과 확인하기 | [4. 준비](#setup) → [5. 부팅](#boot) → [6. 메모리](#memory) · [7. CPU](#cpu) · [8. 교착상태](#deadlock) | Apple Silicon Mac, OrbStack, 과제 ZIP과 실습 키. 설치 후 설명 포함 약 7~10분 |
| 저장된 기록으로 세 장애 설명하기 | [10. 빠른 시연](#replay) | GitHub 화면 또는 저장소를 내려받은 터미널. 약 3~5분 |

[파일 찾기](#files) · [관제 원리](#monitor) · [오류 해결](#trouble) · [실습 종료](#cleanup) · [보고서와 증거](#evidence)

<a name="results"></a>

## 2. 장애별 분석 결과

아래 숫자는 **2026년 12월 17일에 저장한 기록**입니다. 새 실험에서는 PID, 시각, 측정값이 달라질 수 있습니다. 시각은 모두 UTC입니다.

| 이슈 보고서 | 바꾼 설정 | 변경 전 | 변경 후 |
| --- | --- | --- | --- |
| [메모리 누수](reports/01-memory.md) | `MEMORY_LIMIT` 64 → 128 MB | 8.256초에 [MemoryGuard가 종료](results/20261217T142048Z-cs2J2m/console.log#L30-L39) | [힙이 150 MB까지 증가](results/20261217T142057Z-lWctvX/console.log#L35-L42)해 17.319초에 종료 |
| [CPU 과점유](reports/02-cpu.md) | `CPU_MAX_OCCUPY` 100 → 30% | [PID 17의 CPU가 60.0%로 급등](results/20261217T142220Z-JkmRSi/top.log#L2863-L2879)하고 33.571초에 [Watchdog이 종료](results/20261217T142220Z-JkmRSi/console.log#L40-L46) | 앱 부하가 [30%에 도달한 뒤 감소](results/20261217T142254Z-fKGzD7/app.log#L40-L44). 40초간 실행 유지 |
| [교착상태](reports/03-deadlock.md) | `MULTI_THREAD_ENABLE` 켬 → 끔 | 약 9초에 [두 작업이 서로의 잠금을 기다리며 정지](results/20261217T142203Z-lcxRvC/app.log#L7-L15) | [약 44초에도 새 작업 기록](results/20261217T142249Z-7UhPAy/app.log#L54-L59). 45초간 같은 순환 대기 없음 |

**시간을 읽는 기준**은 [실행 기록](results/20261217T142254Z-fKGzD7/run.txt)의 `observation_limit`입니다. 이 줄이 있으면 관찰 시간이 끝나 스크립트가 앱을 중단했습니다. 예를 들어 40초까지 살아 있었다면 생존 시간은 **최소 40초**입니다. 이 줄이 없으면 `start`와 `end`의 차이를 구하고 콘솔에서 종료 원인을 확인합니다.

<a name="files"></a>

## 3. 프로젝트 폴더와 파일

| 경로 | 시연할 때 열어 볼 내용 |
| --- | --- |
| [check-boot.sh](check-boot.sh) | 실행 계정, 환경변수, 키, 포트, 로그 권한, 실험 설정을 검사하고 부팅 후 종료 |
| [run-monitor.sh](run-monitor.sh) | 새 컨테이너 생성, 앱 실행, PID 식별, 관제 시작, 결과 회수 |
| [monitor.sh](monitor.sh) | Linux에서 해당 PID의 RSS, CPU 사용률, 스레드 상태를 기록 |
| [reports/](reports/) | 장애 보고서 3건과 공통 이슈 템플릿 |
| [results/](results/) | 부팅 기록, 비교표, 실행별 결과 폴더 |

<details>
<summary><strong>한 번 실행하면 생기는 파일 7개와 읽는 순서</strong></summary>

1. `run.txt`에서 설정과 시작 시각, 대상 `pid`, 관찰 제한 여부, 종료 코드를 봅니다.
2. `process.log`에서 해당 PID의 명령이 `./agent-leak-app-arm64`인지 확인합니다.
3. `monitor.csv`에서 경과 시간별 RSS와 CPU 변화를 찾습니다.
4. `top.log`에서 짧은 CPU 급등을 확인합니다.
5. `threads.log`에서 스레드별 누적 CPU 시간과 대기 위치를 봅니다.
6. `app.log`에서 힙, 부하, 잠금 획득과 대기 등 마지막 작업을 찾습니다.
7. `console.log`에서 부팅 경고와 종료 직전 메시지를 봅니다. 앱 로그에 없는 종료 문구도 있습니다.

같은 PID가 여러 실험에 나올 수 있습니다. 폴더 하나가 한 번의 실행이므로 다른 폴더의 PID와 시각을 섞지 마세요.

</details>

<a name="setup"></a>

## 4. 시연 전 준비

### 4-1. Mac과 터미널 확인

VS Code에서 **터미널 → 새 터미널**을 선택합니다. macOS의 기본 셸이 zsh여도 아래 첫 줄로 Bash에 들어갈 수 있습니다. `bash`를 입력해 Enter를 누른 뒤 다음 블록을 실행하세요.

```bash
bash
```

```bash
uname -m
command -v git bash unzip awk grep docker
git --version
```

`arm64`와 도구별 경로, Git 버전이 보이면 됩니다. 경로가 빠졌다면 [11절](#trouble)을 확인하세요. 제공된 스크립트는 ARM64 실행 파일을 선택합니다. 저장된 기록만 볼 때는 Docker와 과제 파일을 준비할 필요가 없습니다.

<a name="clone"></a>

### 4-2. GitHub 저장소 내려받기

처음 한 번만 아래 블록을 실행합니다. `git clone`은 다운로드 폴더에 프로젝트를 만들고, `cd`는 해당 폴더로 이동합니다.

```bash
cd "$HOME/Downloads"
git clone https://github.com/chunRam/codyssey-b4-2-troubleshooting.git
cd codyssey-b4-2-troubleshooting
```

이미 복제했다면 VS Code **파일 → 폴더 열기**에서 `codyssey-b4-2-troubleshooting`을 선택하세요. 새 터미널이 열리면 다시 `bash`를 입력하세요. 아래 명령으로 **저장소 최상위**인지 확인합니다.

```bash
pwd
ls README.md check-boot.sh run-monitor.sh monitor.sh reports results
```

`pwd` 출력이 프로젝트 이름으로 끝나고 위 파일이 보이면 준비됐습니다. **이후 모든 명령은 이 폴더에서 같은 Bash 터미널로 실행합니다.** 저장 기록만 볼 때는 여기서 [10절](#replay)로 이동하세요.

### 4-3. 과제 프로그램 준비

과제에서 받은 `agent-app-leak.zip`을 압축을 풀지 않은 채 README 옆에 둡니다. ZIP이 다운로드 폴더에 있다면 아래처럼 복사하세요. `cp -n`은 기존 파일을 덮어쓰지 않습니다. 이미 옮겼다면 두 번째 줄만 실행하세요.

```bash
cp -n "$HOME/Downloads/agent-app-leak.zip" .
unzip -Z1 agent-app-leak.zip | grep -x 'agent-leak-app-arm64'
```

`unzip -Z1`은 내부 파일명만 나열합니다. `agent-leak-app-arm64` 한 줄이 나와야 스크립트가 실행 파일을 찾습니다. 앱과 실습 키는 GitHub에 포함하지 않았습니다.

### 4-4. OrbStack과 Docker 확인

응용 프로그램에서 **OrbStack**을 열고 Docker가 시작될 때까지 기다린 뒤 실행합니다.

```bash
docker context show
docker info --format '{{.ServerVersion}} {{.Architecture}}'
```

이 실습에서는 `orbstack`과 `28.5.2 aarch64`가 표시됐습니다. 버전은 달라도 됩니다. 서버 정보가 나오면 아래 명령으로 시연 전에 이미지를 확인합니다. 로컬에 ARM64 이미지가 있으면 `arm64`가 표시됩니다. 이미지가 없거나 다른 아키텍처라면 인터넷에 연결해 `docker pull --platform linux/arm64 ubuntu:24.04`를 실행하세요.

```bash
docker image inspect ubuntu:24.04 --format '{{.Architecture}}'
```

스크립트는 실행마다 일반 사용자 UID 1000, CPU 1개, 메모리 1 GiB로 컨테이너를 만듭니다. 앱은 컨테이너 내부 포트 15034를 사용합니다. 외부 네트워크는 차단하며 Mac의 포트를 열 필요가 없습니다.

<a name="key"></a>

### 4-5. 실습 키 설정

아래 **한 줄만** 실행하고 입력 안내가 나오면 과제에 지정된 테스트 키를 붙여 넣고 Enter를 누릅니다. `-s` 때문에 화면에 키가 보이지 않습니다. GitHub 비밀번호를 입력하지 마세요.

```bash
read -rs -p "실습 키 입력 " AGENT_TEST_KEY
```

입력이 끝나면 다음 블록으로 자식 프로세스에 키를 전달하고 값이 비어 있지 않은지 확인합니다.

```bash
echo
export AGENT_TEST_KEY
test -n "$AGENT_TEST_KEY" && echo "실습 키 입력 완료"
```

정확한 키인지 여부는 다음 부팅 검사에서 확인합니다. 스크립트가 컨테이너의 임시 디렉터리에 `secret.key`를 만듭니다. 키를 소스 파일에 적거나 화면에 출력할 필요가 없습니다.

<a name="boot"></a>

## 5. 부팅 확인과 결과 폴더 연결

### 5-1. 앱이 실행될 수 있는지 확인

```bash
bash check-boot.sh
```

[부팅 기록](results/boot.txt)에서 확인할 핵심 출력입니다.

```text
LISTEN 0.0.0.0:15034 (Linux /proc/net/tcp)
All Boot Checks Passed!
Agent READY
Boot check complete. Stopping test run manually.
```

검사 6개가 `[OK]`이고 `Agent READY`가 보이면 성공입니다. CPU 설정 100%에 대한 `Recommend Under 50%` 경고가 함께 나올 수 있습니다. 마지막 줄은 부팅 확인을 마쳐 스크립트가 종료했다는 뜻입니다. 이 실행은 장애 비교에 포함하지 않습니다.

<a name="helper"></a>

### 5-2. 새 결과를 자동으로 찾도록 준비

**실시간 시연 전에 아래 블록 전체를 한 번 복사해 실행하세요.** Bash에 `run_case`라는 함수를 만듭니다. 저장소 파일은 바뀌지 않습니다.

```bash
run_case() {
  local output dir
  output=$(bash run-monitor.sh "$@") || return 1
  printf '%s\n' "$output" >&2
  dir=$(printf '%s\n' "$output" | awk '/^Output: / {print $2; exit}')
  test -s "$dir/run.txt" && printf '%s\n' "$dir"
}
```

`run_case`는 전달받은 인자로 `bash run-monitor.sh`를 실행하고 결과 요약을 화면에 보여 줍니다. 아래 실습의 `mem64=$(run_case 64 30 false 90)`은 `bash run-monitor.sh 64 30 false 90`을 실행한 뒤 `Output:`에 나온 폴더 경로만 `mem64`에 저장합니다. **같은 실험을 두 번 실행할 필요가 없습니다.**

| 순서 | 인자 | 의미 |
| --- | --- | --- |
| 1 | `64` | 앱 메모리 한도. 50~512 MB |
| 2 | `30` | 앱의 CPU 부하 설정. 10~100% |
| 3 | `false` | 멀티스레드 설정. `true`로 켜고 `false`로 끔 |
| 4 | `90` | 최대 관찰 시간. 10~3600초 |
| 5 | 생략 또는 `0.1` | `top` 측정 간격. 기본 1초, CPU 실험은 0.1초 |

`Monitoring PID …`가 뜨면 기다리세요. **실행이 끝나야** 결과 파일 7개를 Mac으로 가져오고 요약을 표시합니다. 터미널에 입력 표시가 돌아온 뒤 다음 블록을 실행하세요. 오류가 나거나 `Output: results/…`가 없으면 [11절](#trouble)을 먼저 보세요.

이제 원하는 장애를 하나 골라 펼치세요. 세 실험은 각각 5-2절까지만 준비하면 독립적으로 진행할 수 있습니다.

<a name="memory"></a>

## 6. 메모리 누수 시연

<details>
<summary><strong>실습 펼치기 · 한도를 두 배로 높이면 메모리 증가가 멈출까?</strong></summary>

[5-2절](#helper)의 함수를 준비한 Bash에서 진행합니다. 두 실행 모두 CPU 설정 30%, 멀티스레드 끔, 최대 90초로 고정합니다.

### 6-1. 64 MB로 실행

```bash
mem64=$(run_case 64 30 false 90)
cat "$mem64/run.txt"
```

첫 줄에서 `MEMORY_LIMIT=64`를 확인합니다. `launcher`는 앱을 시작한 프로세스이고 `pid`는 포트를 연 앱입니다. 저장 기록에서는 `launcher=11 pid=17`입니다. 90초를 채우지 않고 종료될 수 있습니다.

### 6-2. 실제 물리 메모리 증가 확인

```bash
cut -d, -f2,3,6 "$mem64/monitor.csv"
grep 'Current Heap' "$mem64/app.log"
```

`cut -d,`는 쉼표로 열을 나누고 `-f2,3,6`은 PID, 경과 초, 물리 메모리 사용량(RSS)을 고릅니다. `grep`은 앱이 기록한 힙 사용량만 찾습니다.

| 경과 시간 | PID | RSS |
| ---: | ---: | ---: |
| 0초 | 17 | 16.68 MiB |
| 3초 | 17 | 41.69 MiB |
| 5초 | 17 | 66.69 MiB |

[관제표 발췌](results/20261217T142048Z-cs2J2m/monitor.csv)에서 RSS가 증가하고, 앱 힙도 25 → 50 → 75 MB로 늘었습니다. RSS에는 코드와 라이브러리도 들어가므로 힙과 수치가 다릅니다.

### 6-3. 누가 종료했는지 확인

```bash
grep -E 'Memory limit exceeded|Self-terminating|SELF-TERMINATED' "$mem64/console.log"
tail -n 2 "$mem64/run.txt"
```

`grep -E`는 세 문구 중 하나가 들어간 줄을 찾고 `tail -n 2`는 마지막 두 줄을 보여 줍니다. 아래는 [콘솔](results/20261217T142048Z-cs2J2m/console.log#L33-L39)의 핵심 문구입니다.

```text
Memory limit exceeded (75MB >= 64MB)
Self-terminating process 17 to prevent system instability.
>>> [SYSTEM] SELF-TERMINATED (Memory Limit Exceeded) <<<
```

앱이 힙 한도 초과와 종료할 PID를 직접 기록했습니다. 이 증거로 MemoryGuard의 보호 종료를 확인합니다. 종료 코드 `137`만 보고 Linux의 OOM Killer가 개입했다고 결론 내릴 수는 없습니다.

### 6-4. 한도만 128 MB로 변경

```bash
mem128=$(run_case 128 30 false 90)
awk -F, 'NR==1 || $6!=prev {print $3, $6; prev=$6}' "$mem128/monitor.csv"
grep -E 'Current Heap|Memory limit exceeded|SELF-TERMINATED' "$mem128/console.log"
```

`awk`는 제목과 RSS가 바뀐 시점만 골라 경과 초와 RSS를 표시합니다. [두 번째 관제표](results/20261217T142057Z-lWctvX/monitor.csv)에서 약 3초마다 25 MiB씩 늘고 마지막 RSS는 141.72 MiB였습니다. 앱은 힙 150 MB를 할당한 직후 종료돼 다음 RSS 표본은 없습니다.

### 6-5. 두 번의 생존 시간 비교

```bash
for d in "$mem64" "$mem128"; do
  awk '
    function sec(t, a) {
      split(substr(t,12), a, ":")
      return a[1]*3600 + a[2]*60 + a[3]
    }
    NR==1 {print}
    /^window_s=/ {start=sec(substr($2,7))}
    /^observation_limit=/ {limited=1}
    /^end=/ {
      dt=sec(substr($1,5))-start
      if (dt<0) dt+=86400
      if (limited) print "관찰 시간 종료"
      else printf "실행 시간 %.3f초\n", dt
    }' "$d/run.txt"
done
```

`for`는 두 폴더를 차례로 읽습니다. `awk`는 UTC 시각을 초로 환산해 종료 시각에서 시작 시각을 뺍니다. 자정을 넘기면 하루를 더합니다. 관찰 제한으로 끝난 실행은 따로 표시합니다.

| 한도 | 마지막 힙 | 실행 시간 | 종료 주체 |
| --- | --- | --- | --- |
| 64 MB | 75 MB | [8.256초](results/20261217T142048Z-cs2J2m/run.txt) | MemoryGuard |
| 128 MB | 150 MB | [17.319초](results/20261217T142057Z-lWctvX/run.txt) | MemoryGuard |

> **발표 예시** “한도를 높이니 9.063초 더 실행됐지만 힙은 같은 속도로 증가했습니다. 한도를 올리면 시간을 벌 수 있습니다. 원인을 해결하려면 작업 후에도 어떤 데이터가 남아 있는지 추적해야 합니다.”

[메모리 보고서](reports/01-memory.md) · [다음 실험](#cpu) · [종료](#cleanup)

</details>

<a name="cpu"></a>

## 7. CPU 과점유 시연

<details>
<summary><strong>실습 펼치기 · 종료 코드가 같은데 왜 한쪽만 장애일까?</strong></summary>

[5-2절](#helper)의 함수를 준비한 Bash에서 진행합니다. 메모리 512 MB, 멀티스레드 끔, 관찰 40초, `top` 간격 0.1초를 고정합니다.

### 7-1. CPU 설정 100%로 실행

```bash
cpu100=$(run_case 512 100 false 40 0.1)
cat "$cpu100/run.txt" "$cpu100/process.log"
```

`top_interval_s=0.1`과 `pid`를 읽고 프로세스 목록에서 같은 번호의 앱 이름을 확인합니다. 마지막 인자 `0.1`은 짧은 급등을 포착하기 위한 측정 간격입니다.

### 7-2. 해당 PID의 최고치 찾기

아래 블록은 `cpu_peak` 함수를 정의하고 첫 번째 기록에 적용합니다. 7-4절에서 같은 함수로 변경 후 기록도 읽습니다.

```bash
cpu_peak() {
  local pid
  pid=$(awk 'NR==2 {print $2}' "$1/process.log")
  awk -v pid="$pid" '
    /^top - / {t=$3; frame++}
    $1==pid {
      if (frame>1 && (!found || $9+0>peak)) {
        found=1; peak=$9+0; at=t; prev=last; line=NR
      }
      last=$9
    }
    END {
      if (found) printf "%s UTC  PID %s  직전 %s%% → 최고 %.1f%%  (top.log %d행)\n", at,pid,prev,peak,line
      else print "비교할 표본이 부족합니다"
    }' "$1/top.log"
}
cpu_peak "$cpu100"
```

`process.log`의 두 번째 줄에서 PID를 읽어 `top.log` 첫 열과 비교합니다. 첫 화면은 직전 측정 구간이 없어 최고치 계산에서 뺍니다. 9열이 해당 프로세스의 `%CPU`입니다.

```text
14:22:54 UTC  PID 17  직전 0.0% → 최고 60.0%  (top.log 2879행)
```

VS Code에서 해당 폴더의 `top.log`를 열고 **Control + G**를 누른 뒤 출력된 행 번호로 이동하세요. [저장 기록의 두 화면](results/20261217T142220Z-JkmRSi/top.log#L2863-L2879)에서 PID 17의 행을 짚습니다. 시스템 전체 유휴율 `92.6 id`와 개별 프로세스의 `60.0%`는 집계 대상이 다릅니다.

### 7-3. Watchdog의 종료 지시 확인

```bash
grep -E 'Current Load|CPU Threshold Violated|WATCHDOG' "$cpu100/console.log" | tail -n 4
grep -E '^observation_limit=|^end=' "$cpu100/run.txt"
```

[콘솔](results/20261217T142220Z-JkmRSi/console.log#L40-L46)에는 앱 부하 `46.62% → 55.26%`에 이어 다음 문구가 남았습니다.

```text
CPU Threshold Violated! (55.26%).
>>> [SYSTEM] WATCHDOG: INITIATING EMERGENCY ABORT (SIGTERM) <<<
```

`observation_limit` 없이 `exit=143`으로 끝났고 Watchdog이 SIGTERM을 보냈습니다. 앱 설정 100%, 앱 내부 부하 55.26%, Linux가 측정한 단기 최고치 60.0%는 각각 다른 값입니다. 정확한 내부 임계치는 이 기록만으로 확정할 수 없습니다.

### 7-4. CPU 설정만 30%로 낮추기

```bash
cpu30=$(run_case 512 30 false 40 0.1)
cpu_peak "$cpu30"
grep -A 4 'Starting cooldown' "$cpu30/app.log"
```

`grep -A 4`는 일치한 줄부터 그 아래 네 줄까지 보여 줍니다. [변경 후 앱 로그](results/20261217T142254Z-fKGzD7/app.log#L40-L44)의 `Peak reached (30.00%). Starting cooldown...`과 뒤따르는 `25.66%`를 짚으세요. 이 실행에서는 메모리 작업도 함께 진행됐습니다.

### 7-5. 종료 주체와 생존 시간 비교

```bash
for d in "$cpu100" "$cpu30"; do
  grep -E '^MEMORY_LIMIT=|^window_s=|^observation_limit=|^end=' "$d/run.txt"
  cpu_peak "$d"
done
```

| CPU 설정 | Linux 최고치 | 실행 결과 | `observation_limit` |
| --- | --- | --- | --- |
| 100% | 60.0% | [33.571초에 Watchdog 종료](results/20261217T142220Z-JkmRSi/run.txt) | 없음 |
| 30% | 36.4% | [최소 40초 생존](results/20261217T142254Z-fKGzD7/run.txt) | 있음 |

> **발표 예시** “두 실행 모두 종료 코드가 143입니다. 첫 실행에서는 Watchdog이 종료 신호를 보냈고, 두 번째에서는 관찰 시간이 끝나 실험 스크립트가 종료했습니다. 30%는 앱이 부하를 조절하는 설정입니다. Linux 측정값은 순간적으로 36.4%까지 올라갔습니다.”

[CPU 보고서](reports/02-cpu.md) · [다음 실험](#deadlock) · [종료](#cleanup)

</details>

<a name="deadlock"></a>

## 8. 교착상태 시연

<details>
<summary><strong>실습 펼치기 · 프로세스는 살아 있는데 왜 작업이 멈췄을까?</strong></summary>

[5-2절](#helper)의 함수를 준비한 Bash에서 진행합니다. 두 실행에서 메모리 512 MB, CPU 설정 30%, 관찰 시간 45초를 유지합니다.

### 8-1. 멀티스레드 켜기

```bash
lock_on=$(run_case 512 30 true 45)
```

`true`로 두 작업이 함께 실행되는 조건을 만듭니다. 45초 동안 기다립니다. 터미널이 조용한 것은 결과를 모으는 동작이므로, 아래 기록을 열어 실제로 작업이 멈췄는지 확인합니다.

### 8-2. 시작과 마지막에 같은 PID가 있었는지 확인

```bash
cat "$lock_on/run.txt" "$lock_on/process.log"
tail -n 5 "$lock_on/threads.log"
```

`process.log`에서 시작할 때의 PID를 찾고, `threads.log` 마지막 시각의 PID와 비교합니다. [저장 기록](results/20261217T142203Z-lcxRvC/threads.log#L207-L211)에서는 14:22:48.443에도 PID 17 아래 TID 17, 112, 113이 남아 있었습니다. TID는 스레드 번호입니다. 세 스레드의 `WCHAN`이 모두 `futex_wait`였으므로 동기화 대기 상태였습니다.

### 8-3. CPU와 메모리 변화 확인

```bash
awk -F, 'NR==1 || $3==10 || $3==44' "$lock_on/monitor.csv"
awk -F, 'NR>1 && $3>=10 && $3<=44 {print $2, $6, $7}' "$lock_on/monitor.csv" | sort | uniq -c
```

첫 명령은 헤더와 10초, 44초 시점의 표본을 보여 줍니다. 두 번째는 그 사이의 **모든 표본**에서 PID, RSS, CPU가 같은 행을 묶어 개수를 셉니다.

```text
35 17 16.78 0.00
```

저장된 [관제표](results/20261217T142203Z-lcxRvC/monitor.csv)에는 같은 값이 35번 이어집니다. 새 실행에서는 마지막 경과 초나 표본 수가 다를 수 있습니다. 정상적으로 일감을 기다릴 때도 CPU는 낮아지므로 잠금 기록을 함께 봅니다.

### 8-4. 스레드별로 보유 자원과 요청 자원 짝짓기

```bash
grep -E 'LOCK ACQUIRED|WAITING for' "$lock_on/app.log"
tail -n 1 "$lock_on/app.log"
tail -n 1 "$lock_on/monitor.csv"
```

[잠금 로그](results/20261217T142203Z-lcxRvC/app.log#L7-L15)의 `LOCK ACQUIRED`는 이미 얻은 잠금이고 `WAITING for`는 추가로 필요한 잠금입니다. 작업 이름을 따라가며 아래 표를 읽습니다.

| 작업 | 이미 보유 | 기다리는 자원 | 누가 풀어야 하나 |
| --- | --- | --- | --- |
| Worker-Thread-1 | Shared_Memory_A | Socket_Pool_B | 작업 2 |
| Worker-Thread-2 | Socket_Pool_B | Shared_Memory_A | 작업 1 |

각 자원은 한 작업만 잠글 수 있습니다(**상호 배제**). 두 작업이 잠금 하나를 쥔 채 다른 잠금을 기다리고(**점유 대기**), 상대의 잠금을 강제로 빼앗지 못하면(**비선점**) **작업 1 → 작업 2 → 작업 1**의 순환 대기가 풀리지 않습니다.

마지막 앱 로그는 `14:22:12,931`의 `BLOCKED`였고, 관제는 `14:22:48.443`까지 이어졌습니다. 두 시간을 대조하면 앱이 살아 있으면서 약 36초간 새 작업 기록이 없었다는 것을 확인할 수 있습니다.

### 8-5. 멀티스레드 끄기

```bash
lock_off=$(run_case 512 30 false 45)
tail -n 6 "$lock_off/app.log"
grep -c 'Status: BLOCKED' "$lock_off/app.log"
```

`false`로 바꾸고 앞선 정체 시점인 약 9초를 넘겨 새 작업 로그가 있는지 확인합니다. `grep -c`는 해당 문구가 나온 줄 수입니다. 일치하는 줄이 없으면 `0`을 출력하고 종료 상태 1을 반환합니다. [변경 후 기록](results/20261217T142249Z-7UhPAy/app.log#L54-L59)에는 14:23:33.598에도 CPU 작업이 남았습니다.

### 8-6. 단순 생존과 실제 작업 진행 비교

```bash
for d in "$lock_on" "$lock_off"; do
  head -n 2 "$d/run.txt"
  tail -n 1 "$d/app.log"
  tail -n 1 "$d/monitor.csv"
done
```

| 설정 | 마지막 앱 작업 | 마지막 RSS | 45초 관찰 결과 |
| --- | --- | --- | --- |
| `true` | 약 9초에 상대 잠금 대기 | 16.78 MiB | PID 유지, 작업 정체 |
| `false` | 약 44초에 CPU 부하 기록 | 366.97 MiB | 작업 진행, 메모리 계속 증가 |

> **발표 예시** “두 실행 모두 45초 동안 프로세스가 살아 있었습니다. 멀티스레드를 켜면 두 작업이 반대 순서로 잠금을 잡고 기다렸습니다. 설정을 끄니 관찰 기간에 같은 순환 대기가 발생하지 않았습니다. 코드를 고칠 수 있다면 두 작업이 모두 A를 먼저, B를 다음에 잠그도록 순서를 통일하겠습니다.”

`false`에서도 OS 스레드는 여러 개일 수 있습니다. 이번에 확인한 효과는 해당 교착상태의 회피입니다.

[교착상태 보고서](reports/03-deadlock.md) · [관제 원리](#monitor) · [종료](#cleanup)

</details>

<a name="monitor"></a>

## 9. monitor.sh는 어떻게 측정할까?

[실행 스크립트 51~73행](run-monitor.sh#L51-L73)은 Linux의 `/proc/net/tcp`에서 포트 15034를 수신하는 소켓 번호(inode)를 찾습니다. 각 프로세스가 연 파일 목록 `/proc/<PID>/fd`에서 같은 소켓을 가진 PID를 찾아 [monitor.sh](monitor.sh)에 넘깁니다.

아래 명령은 **컨테이너 안에서 스크립트가 자동으로 실행**합니다. Mac 터미널에서 별도로 입력할 필요가 없습니다.

| 확인할 것 | 사용한 명령 또는 데이터 | 읽는 방법 |
| --- | --- | --- |
| 프로세스 | `ps -ef` | `-e`로 모든 프로세스를 보고 `-f`로 상세 정보를 출력한 뒤 대상 PID 행을 보존 |
| 물리 메모리 | `ps -p "$pid" -o etimes=,stat=,rss=` | `-p`는 PID 선택, `-o`는 열 지정, `=`는 제목 숨김. 경과 초, 상태, RSS를 읽고 KiB를 1024로 나눠 MiB로 변환 |
| 약 1초 구간 CPU | `/proc/<PID>/stat`의 14·15번째 필드와 `/proc/uptime` | 사용자·커널 CPU 시간 증가분을 초로 바꾸고 실제 경과 초로 나눈 뒤 100을 곱함. 첫 표본은 이전 값이 없어 `NA` |
| 짧은 CPU 급등 | `top -b -w 160 -d 0.1 -p "$pid"` | `-b`는 파일 기록용, `-w`는 출력 너비, `-d`는 갱신 간격, `-p`는 대상 PID. 기본 실험은 1초 간격 |
| 스레드 | `ps -L -p "$pid" -o pid,tid,stat,time,wchan:24,comm` | `-L`로 스레드별 출력. `TIME`은 누적 CPU 시간, `WCHAN`은 커널 대기 위치. 어느 잠금인지 앱 로그로 확인 |

[관제표 작성 코드](monitor.sh#L14-L36)와 [실행 종료 처리](run-monitor.sh#L75-L90)를 함께 보세요. CPU 실험에서 약 1초 간격의 [관제표](results/20261217T142220Z-JkmRSi/monitor.csv) 최고치는 4.95%였습니다. 마지막 표본이 14:22:53.433이라 다음 초의 60.0% 급등을 놓쳤습니다. 짧은 급등은 `top.log`에서 따로 확인한 이유입니다.

<a name="replay"></a>

## 10. 저장된 기록으로 3~5분 시연하기

**Docker, ZIP, 키 없이 가능합니다.** GitHub 화면에서만 시연한다면 [2절 표](#results)의 증거 링크를 순서대로 열고 아래 발표 예시를 읽으세요. 터미널에서는 [4-2절](#clone)까지 진행한 뒤 저장소 최상위에서 보여 줄 장애의 블록만 실행하세요. 각 블록은 기존 파일만 읽습니다.

> **시작** “지금부터 여섯 번 실행해 저장한 기록을 보여 드리겠습니다. 먼저 앱이 꺼졌는지 확인하고, 살아 있다면 작업도 계속되는지 살펴보겠습니다.”

### 10-1. 메모리 · RSS와 종료 시각 짚기

```bash
for d in results/20261217T142048Z-cs2J2m results/20261217T142057Z-lWctvX; do
  head -n 2 "$d/run.txt"
  awk -F, 'NR==1 || $6!=last {print $3, $6; last=$6}' "$d/monitor.csv"
  grep -E 'Memory limit exceeded|SELF-TERMINATED' "$d/console.log"
  tail -n 1 "$d/run.txt"
done
```

첫 두 줄의 설정과 시작 시각, `elapsed_s rss_mib` 아래의 증가 추이, 마지막 `end`를 차례로 짚습니다.

> “한도를 64 MB에서 128 MB로 올리자 약 8초에서 17초로 늘었습니다. 두 번 모두 메모리 증가가 계속돼 앱이 스스로 종료했습니다.”

### 10-2. CPU · 0.0%에서 60.0%로 뛴 순간과 종료 주체 짚기

```bash
before=results/20261217T142220Z-JkmRSi
after=results/20261217T142254Z-fKGzD7
sed -n '2863,2879p' "$before/top.log" | grep -E '^top -|%CPU|^[[:space:]]*17[[:space:]]'
grep -E 'CPU Threshold Violated|WATCHDOG' "$before/console.log"
grep -A 4 'Starting cooldown' "$after/app.log"
cat "$before/run.txt" "$after/run.txt"
```

`sed -n`으로 저장된 두 화면만 골라 시각과 PID 17의 CPU 열을 보여 줍니다. **여기서 지정한 행 번호와 PID는 이 저장 기록 전용**입니다. 새 기록은 [7-2절](#cpu)에서 최고치를 자동으로 찾습니다.

> “첫 실행은 약 34초에 Watchdog이 종료했습니다. 설정을 낮추자 앱이 부하를 줄였고 40초 동안 보호 종료가 발생하지 않았습니다.”

### 10-3. 교착상태 · 잠금 네 줄과 마지막 작업 시각 짚기

```bash
before=results/20261217T142203Z-lcxRvC
after=results/20261217T142249Z-7UhPAy
cat "$before/process.log"
grep -E 'LOCK ACQUIRED|WAITING for' "$before/app.log"
awk -F, 'NR==1 || $3==10 || $3==44' "$before/monitor.csv"
tail -n 5 "$before/threads.log"
head -n 2 "$after/run.txt"
tail -n 3 "$after/app.log"
```

두 작업이 각각 잠근 자원과 요청한 자원을 읽고, 10초와 44초의 CPU·RSS를 비교합니다. 변경 후 마지막 CPU 작업 시각으로 마무리합니다.

> “두 작업이 잠금을 하나씩 잡고 상대가 가진 잠금을 기다렸습니다. 작업은 약 9초에 멈췄지만 PID는 남아 있었습니다. 설정을 끈 뒤에는 약 44초에도 작업이 이어졌습니다.”

> **마무리** “이번 조치는 종료를 늦추거나 관찰 중 장애를 피한 것입니다. 코드에서는 작업 후 데이터 정리, CPU 작업량 조절, 잠금 순서 통일을 각각 검토하겠습니다.”

<a name="trouble"></a>

## 11. 자주 생기는 문제와 해결 방법

<details>
<summary><strong>준비나 실행 단계에서 막혔을 때</strong></summary>

| 증상 | 확인할 것과 해결 방법 |
| --- | --- |
| `git` 또는 `docker` 명령이 없음 | Git이 없으면 Mac에서 `xcode-select --install`로 명령줄 도구를 설치합니다. Docker가 없으면 OrbStack을 설치해 실행하고 새 터미널에서 `command -v docker`로 확인합니다. |
| `destination path … already exists` | 기존 폴더를 VS Code로 열고 `pwd`와 `git remote -v`로 위치와 저장소 주소를 확인합니다. 다시 복제할 필요가 없습니다. |
| `No such file or directory` | `pwd`와 `ls`로 README, 스크립트, ZIP이 같은 위치에 있는지 확인합니다. `results` 안에 있다면 저장소 최상위로 돌아옵니다. |
| `Cannot connect to the Docker daemon` | OrbStack을 열고 `docker context ls`로 현재 선택된 환경을 확인합니다. `docker info`에 서버 정보가 나올 때 다시 실행합니다. |
| `filename not matched` 또는 `Exec format error` | [4-3절](#setup)의 ZIP 내부 이름과 `uname -m` 결과를 확인합니다. x86 파일은 이 ARM64 실습에서 사용할 수 없습니다. |
| `AGENT_TEST_KEY` 오류 또는 키 검사 실패 | Bash에서 [4-5절](#key)로 돌아가 과제 키를 다시 입력하고 내보냅니다. 새 터미널에는 기존 키와 함수가 자동으로 옮겨지지 않습니다. |
| `run_case: command not found` 또는 `cpu_peak: command not found` | [5-2절](#helper) 또는 [7-2절](#cpu) 함수 블록을 같은 Bash에서 다시 실행합니다. |
| `Monitoring PID …` 뒤에 출력이 멈춤 | 최대 관찰 시간과 결과 회수 시간을 기다립니다. 실행 중에는 Mac의 결과 폴더가 비어 있을 수 있습니다. |
| 조회할 때 `/run.txt` 또는 `/app.log`를 찾지 못함 | 변수에 폴더 경로가 없습니다. 아래 방법으로 결과 경로를 복원하거나 해당 실행의 오류부터 해결합니다. |

</details>

<details>
<summary><strong>터미널을 닫았거나 실험 결과가 예시와 다를 때</strong></summary>

저장소 최상위에서 아래 명령을 실행하면 각 폴더의 설정과 시작 시각을 볼 수 있습니다. 같은 설정을 여러 번 실행했다면 시연한 시각도 대조하세요.

```bash
for f in results/*/run.txt; do
  echo "$f"
  head -n 2 "$f"
done
```

예를 들어 저장된 64 MB 기록을 6절에서 다시 볼 때는 `mem64=results/20261217T142048Z-cs2J2m`을 입력합니다. 새 기록이라면 목록에서 해당 폴더명만 복사해 바꾸세요. 끝의 `/run.txt`는 빼야 합니다. 다른 실험 변수도 `mem128`, `cpu100`, `cpu30`, `lock_on`, `lock_off`에 같은 방식으로 연결할 수 있습니다.

- **CPU 급등이 안 보임** — `run.txt`에 `top_interval_s=0.1`이 있는지 확인합니다. `monitor.csv`보다 짧은 구간을 담은 `top.log`와 `console.log`를 함께 확인하세요.
- **예상한 종료 메시지가 없음** — `observation_limit`이 있으면 관찰을 마친 것입니다. 설정과 앱이 선택한 작업을 확인하고 같은 조건으로 재실행하세요. 원인 메시지가 없다면 그 실행만으로 보호 종료를 확정하지 않습니다.
- **교착상태가 재현되지 않음** — `MULTI_THREAD_ENABLE=true`를 확인합니다. 서로 반대 방향의 잠금 대기와 작업 정체를 함께 확인할 수 없으면 이번 실행에서는 미확인으로 설명하세요. 필요하면 [저장된 기록](#replay)임을 밝히고 시연합니다.

</details>

<a name="cleanup"></a>

## 12. 실습 종료와 정리

마지막 실행의 요약이 나온 뒤 같은 터미널에서 아래 블록을 실행하세요.

```bash
unset AGENT_TEST_KEY
unset mem64 mem128 cpu100 cpu30 lock_on lock_off before after d f
unset -f run_case cpu_peak 2>/dev/null || true
test -z "$AGENT_TEST_KEY" && echo "실습 키 해제 완료"
git status --short
```

`unset`은 현재 셸의 변수와 함수를 정리합니다. 컨테이너는 종료 시 `--rm`으로 자동 삭제되고 `results/`의 기록은 남습니다. [제외 규칙](.gitignore)에 따라 ZIP, 키 파일, 새 실험 폴더는 기본적으로 커밋 대상에서 빠집니다. 별도 수정이 없다면 `git status --short`에 아무것도 표시되지 않습니다. 처음에 `bash`로 들어왔다면 `exit`로 원래 셸에 돌아갑니다.

<a name="evidence"></a>

## 13. 장애 보고서와 증거 자료

| 보고서 | 먼저 보여 줄 증거 | 조치 후 확인 |
| --- | --- | --- |
| [01 · 메모리 누수](reports/01-memory.md) | [64 MB 종료 메시지](results/20261217T142048Z-cs2J2m/console.log#L30-L39) | [128 MB RSS](results/20261217T142057Z-lWctvX/monitor.csv) · [종료 시각](results/20261217T142057Z-lWctvX/run.txt) |
| [02 · CPU 과점유](reports/02-cpu.md) | [PID별 급등](results/20261217T142220Z-JkmRSi/top.log#L2863-L2879) · [SIGTERM](results/20261217T142220Z-JkmRSi/console.log#L40-L46) | [부하 감소](results/20261217T142254Z-fKGzD7/app.log#L40-L44) · [관찰 종료](results/20261217T142254Z-fKGzD7/run.txt) |
| [03 · 교착상태](reports/03-deadlock.md) | [잠금 순서](results/20261217T142203Z-lcxRvC/app.log#L7-L15) · [남은 스레드](results/20261217T142203Z-lcxRvC/threads.log#L207-L211) | [작업 진행](results/20261217T142249Z-7UhPAy/app.log#L54-L59) · [관제표](results/20261217T142249Z-7UhPAy/monitor.csv) |

[6회 비교표와 실행 명령](results/comparison.md) · [이슈 템플릿](reports/template.md) · [관제 스크립트](monitor.sh) · [부팅 확인 기록](results/boot.txt)

---

← [B4-1 리눅스 서버 관제](https://github.com/chunRam/codyssey-b1-1)　·　[전체 미션](https://github.com/chunRam/codyssey)　·　[B5-1 Mini Redis](https://github.com/chunRam/codyssey-b5-1-mini-redis) →
