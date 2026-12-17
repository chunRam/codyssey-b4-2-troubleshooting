# [Bug] OOM Crash — 힙이 약 3초마다 25MB씩 늘어 MemoryGuard가 프로세스를 종료함

## 1. Description (현상 설명)

2026년 12월 17일 14:20:48 UTC에 Ubuntu 24.04 ARM64 컨테이너에서 `agent-leak-app-arm64`를 실행했다. 메모리 한도를 64MB로 두자 **8.256초 만에 앱이 스스로 종료됐다.** 128MB로 높이자 17.319초까지 실행됐지만 같은 원인으로 종료됐다.

## 2. Evidence & Logs (증거 자료)

### 재현 방법

**저장 기록 확인** — [프로젝트 폴더](../README.md#replay)에서 `bash replay.sh 1`을 실행하면 아래 두 조건의 로그를 볼 수 있다. 이때 앱을 새로 실행할 필요가 없다.

**새 부하 실험** — 제공된 `agent-app-leak.zip`을 준비하고 [실습 키 설정](../README.md#key)을 마친 뒤 저장소 최상위에서 Docker를 실행한 상태로 아래 두 명령을 차례로 수행한다. [실행 스크립트](../run-monitor.sh)는 매번 새 컨테이너를 만들며, 두 실행 모두 CPU 설정 30%, 멀티스레드 끔, 관찰 제한 90초를 사용한다.

```bash
bash run-monitor.sh 64 30 false 90
bash run-monitor.sh 128 30 false 90
```

### 물리 메모리와 힙이 함께 증가했다

[실행 기록](../results/20261217T142057Z-lWctvX/run.txt)에서 포트 15034를 연 PID 17을 찾고 [프로세스 목록](../results/20261217T142057Z-lWctvX/process.log)에서 앱 이름을 확인했다. [monitor.sh](../monitor.sh)는 `ps -p "$pid" -o etimes=,stat=,rss=`로 약 1초마다 물리 메모리에 올라와 있는 양(RSS)을 읽고 KiB를 1024로 나눠 MiB로 기록한다. 아래는 128MB 실행의 [관제표](../results/20261217T142057Z-lWctvX/monitor.csv)와 [앱 로그](../results/20261217T142057Z-lWctvX/app.log)를 시각순으로 맞춘 결과다.

| 관제 시각(UTC) | 경과 | PID | RSS | 가장 최근 앱 힙 기록 |
|---|---:|---:|---:|---:|
| 14:20:57.449 | 0초 | 17 | 16.70 MiB | 기록 전 |
| 14:20:59.470 | 2초 | 17 | 41.71 MiB | 25MB |
| 14:21:02.504 | 5초 | 17 | 66.71 MiB | 50MB |
| 14:21:05.541 | 8초 | 17 | 91.71 MiB | 75MB |
| 14:21:08.584 | 11초 | 17 | 116.72 MiB | 100MB |
| 14:21:11.624 | 14초 | 17 | 141.72 MiB | 125MB |

### 두 실행의 종료 직전과 직후

[64MB 실행 콘솔](../results/20261217T142048Z-cs2J2m/console.log#L30-L39)에서 힙 75MB에 도달한 시점의 기록을 발췌했다.

```text
2026-12-17 14:20:57,085 [CRITICAL] [MemoryGuard] Memory limit exceeded (75MB >= 64MB) / (Recommend Over 256MB)
2026-12-17 14:20:57,085 [CRITICAL] [MemoryGuard] Self-terminating process 17 to prevent system instability.
>>> [SYSTEM] SELF-TERMINATED (Memory Limit Exceeded) <<<
Killed
```

[128MB 실행 콘솔](../results/20261217T142057Z-lWctvX/console.log#L35-L42)에서도 같은 보호 기능이 작동했다.

```text
2026-12-17 14:21:14,631 [INFO] [MemoryWorker] Current Heap: 150MB
2026-12-17 14:21:14,631 [CRITICAL] [MemoryGuard] Memory limit exceeded (150MB >= 128MB) / (Recommend Over 256MB)
2026-12-17 14:21:14,631 [CRITICAL] [MemoryGuard] Self-terminating process 17 to prevent system instability.
>>> [SYSTEM] SELF-TERMINATED (Memory Limit Exceeded) <<<
Killed
```

## 3. Root Cause Analysis (원인 분석)

**직접적인 종료 원인은 앱의 메모리 보호 정책이다.** 두 실행의 종료 코드는 모두 137이다. 이 코드만으로는 누가 종료했는지 알 수 없지만, 앱이 한도 초과량과 종료 대상 PID를 직접 기록했다. 커널이 시스템 전체 메모리 부족으로 프로세스를 선택했다는 증거는 없다.

128MB 실행에서 RSS가 141.72 MiB에 도달했을 때도 앱은 계속 실행됐다. RSS에는 힙 외에 코드와 라이브러리 등도 포함된다. 앱이 한도와 비교한 값은 로그상 힙 사용량이었다. 마지막 할당 직후 종료돼 힙 150MB에 대응하는 다음 RSS 표본은 없다.

일정한 간격으로 메모리가 늘고 회수되는 구간이 없어, 작업 데이터가 반복적으로 쌓이는 누수 패턴으로 판단했다. 이 상태가 이어지면 다른 프로세스가 쓸 수 있는 메모리가 줄어든다. 어떤 객체가 남는지는 이 로그만으로 특정할 수 없다.

## 4. Workaround & Verification (조치 및 검증)

`MEMORY_LIMIT`만 64MB에서 128MB로 높였다. 실행 시간은 `run.txt`에서 앱을 실행하기 직전의 `start`와 실행 명령이 끝난 직후의 `end` 차이다. 각 실행에서 PID 17이 새로 할당됐다.

| 항목 | 변경 전 | 변경 후 |
|---|---:|---:|
| 메모리 한도 | 64MB | 128MB |
| 처음 → 마지막 RSS | [16.68 → 66.69 MiB](../results/20261217T142048Z-cs2J2m/monitor.csv) | [16.70 → 141.72 MiB](../results/20261217T142057Z-lWctvX/monitor.csv) |
| 실행 시간 | [8.256초](../results/20261217T142048Z-cs2J2m/run.txt) | [17.319초](../results/20261217T142057Z-lWctvX/run.txt) |
| 종료 원인 | 힙 75MB에서 한도 초과 | 힙 150MB에서 한도 초과 |

**9.063초를 더 확보했지만 증가 속도는 줄지 않았다.** 소스를 수정할 수 있다면 작업이 끝난 뒤에도 참조가 남는 객체부터 추적한다. 불필요한 참조를 제거하고, 반복 작업 후 메모리가 일정 범위 안에서 유지되는지 같은 방법으로 재검증한다.

## 운영 환경에서의 예방과 대응

[16번 · 누수 탐지와 경보 시점 검증](04-operations.md#q16) · [17번 · 장애별 치명도와 예방책](04-operations.md#q17) · [18번 · 메모리 부족과 교착상태 동시 대응](04-operations.md#q18)
