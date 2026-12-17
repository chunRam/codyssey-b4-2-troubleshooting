# [Bug] CPU 과점유 — 부하 상승 중 Watchdog이 SIGTERM으로 앱을 종료함

## 1. Description (현상 설명)

2026년 12월 17일 14:22:20 UTC에 Ubuntu 24.04 ARM64 컨테이너에서 `agent-leak-app-arm64`를 실행했다. `CPU_MAX_OCCUPY=100`일 때 앱이 표시한 부하가 5.00%에서 55.26%로 올라갔다. **Watchdog이 SIGTERM을 보냈고, 앱은 실행 시작 33.571초 만에 종료됐다.** 같은 시각 Linux에서 해당 프로세스의 짧은 CPU 급등도 관측했다.

## 2. Evidence & Logs (증거 자료)

### 재현 방법

**저장 기록 확인** — [프로젝트 폴더](../README.md#replay)에서 `bash replay.sh 2`을 실행하면 아래 두 조건의 로그를 볼 수 있다. 이때 앱을 새로 실행할 필요가 없다.

**새 부하 실험** — Docker와 제공된 `agent-app-leak.zip`을 준비하고 [실습 키 설정](../README.md#key)을 마친 뒤 저장소 최상위에서 [실행 스크립트](../run-monitor.sh)를 차례로 실행한다. 메모리 512MB, 멀티스레드 끔, 관찰 제한 40초, `top` 간격 0.1초를 고정했다.

```bash
bash run-monitor.sh 512 100 false 40 0.1
bash run-monitor.sh 512 30 false 40 0.1
```

### PID 17의 짧은 CPU 급등

[실행 기록](../results/20261217T142220Z-JkmRSi/run.txt)에서 포트 15034를 연 PID 17을 찾고 [프로세스 목록](../results/20261217T142220Z-JkmRSi/process.log)에서 `agent-leak-app-arm64`임을 확인했다. [monitor.sh](../monitor.sh)는 `top -b -d 0.1 -p 17`로 해당 PID만 0.1초 간격으로 파일에 기록했다. `-b`는 배치 출력, `-d`는 갱신 간격, `-p`는 대상 PID를 지정한다. 직전 측정 구간이 없는 첫 화면은 제외했다.

[종료 직전 연속된 두 화면](../results/20261217T142220Z-JkmRSi/top.log#L2863-L2879)에서 시각과 프로세스 행을 발췌했다.

```text
top - 14:22:53 up 10 min,  0 user,  load average: 0.01, 0.01, 0.00
    PID USER      PR  NI    VIRT    RES    SHR S  %CPU  %MEM     TIME+ COMMAND
     17 ubuntu    30  10   23300  17152   8608 S   0.0   0.2   0:00.30 agent-leak-app-
top - 14:22:54 up 10 min,  0 user,  load average: 0.01, 0.01, 0.00
    PID USER      PR  NI    VIRT    RES    SHR S  %CPU  %MEM     TIME+ COMMAND
     17 ubuntu    30  10   23300  17152   8608 S  60.0   0.2   0:00.36 agent-leak-app-
```

프로세스 행의 사용률은 0.0%에서 60.0%로 뛰었다. 이때 같은 화면의 시스템 전체 유휴율은 92.6%였다. [약 1초 간격의 관제표](../results/20261217T142220Z-JkmRSi/monitor.csv) 최고치는 4.95%였다. 두 도구의 집계 구간이 다르고, 관제표의 마지막 표본은 14:22:53.433으로 종료 직전의 급등보다 이르다.

### 종료를 지시한 주체

[변경 전 콘솔](../results/20261217T142220Z-JkmRSi/console.log#L40-L46)에서 부하 상승과 종료 메시지가 이어진다.

```text
2026-12-17 14:22:50,856 [INFO] [CpuWorker] Current Load: 46.62%
2026-12-17 14:22:53,977 [INFO] [CpuWorker] Current Load: 55.26%
2026-12-17 14:22:54,104 [CRITICAL] [CpuWorker] CPU Threshold Violated! (55.26%).
>>> [SYSTEM] WATCHDOG: INITIATING EMERGENCY ABORT (SIGTERM) <<<
Terminated
```

## 3. Root Cause Analysis (원인 분석)

앱은 자체 부하 지표가 보호 기준을 위반했다고 기록하고 Watchdog을 통해 SIGTERM을 보냈다. [실행 기록](../results/20261217T142220Z-JkmRSi/run.txt)에도 관찰 제한에 따른 중단 표시 없이 종료 코드 143이 남았다. 이 두 증거로 앱 보호 정책에 따른 종료로 판단했다.

특정 작업이 CPU를 계속 차지하면 같은 코어에서 실행을 기다리는 다른 작업의 응답이 늦어질 수 있다. 이번에 확인한 현상은 해당 PID의 짧은 급등과 보호 종료다. 다른 서비스의 응답 시간은 측정하지 않았다.

**앱 설정 100%, 앱이 표시한 부하 55.26%, Linux의 구간 최고치 60.0%는 구분해야 한다.** 앱은 부팅 시 50% 미만 설정을 권장했다. 실제로 100%를 초과했다는 증거는 없으며 내부 보호 기준의 정확한 값도 확인할 수 없다.

## 4. Workaround & Verification (조치 및 검증)

부팅 경고를 근거로 `CPU_MAX_OCCUPY`를 100에서 30으로 낮췄다. [변경 후 앱 로그](../results/20261217T142254Z-fKGzD7/app.log#L40-L44)에는 부하를 낮추기 시작했다는 기록이 남았다.

```text
2026-12-17 14:23:12,585 [INFO] [CpuWorker] Peak reached (30.00%). Starting cooldown...
2026-12-17 14:23:13,590 [INFO] [CpuWorker] Current Load: 30.00%
2026-12-17 14:23:16,717 [INFO] [CpuWorker] Current Load: 25.66%
```

| 항목 | 변경 전 | 변경 후 |
|---|---|---|
| CPU 설정 | 100% | 30% |
| 앱의 동작 | 55.26% 표시 후 보호 종료 | 30.00% 도달 후 부하 감소 |
| PID 17의 0.1초 구간 최고치 | [60.0%](../results/20261217T142220Z-JkmRSi/top.log#L2879) | [36.4%](../results/20261217T142254Z-fKGzD7/top.log#L2708) |
| 생존 시간 | [33.571초](../results/20261217T142220Z-JkmRSi/run.txt) | [최소 40초](../results/20261217T142254Z-fKGzD7/run.txt) |
| 종료 주체 | 앱 Watchdog | 관찰을 끝낸 실험 스크립트 |

변경 후에는 앱이 정상 모니터링 시나리오를 선택해 메모리 작업도 함께 실행했다. 40초 동안 Watchdog 종료는 재현되지 않았다. 두 실행 모두 종료 코드는 143이지만, 변경 후에만 `observation_limit`이 기록됐다.

코드를 개선한다면 작업을 작은 단위로 나누고 부하가 높아질 때 동시에 처리하는 작업 수를 줄인다. 같은 입력을 반복해 처리량과 응답 시간이 함께 개선되는지 확인한다.
