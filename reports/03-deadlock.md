# [Bug] Deadlock — 두 작업이 서로의 잠금을 기다려 실행 9초 만에 진행이 멈춤

## 1. Description (현상 설명)

2026년 12월 17일 14:22:03 UTC에 Ubuntu 24.04 ARM64 컨테이너에서 `agent-leak-app-arm64`를 멀티스레드 모드로 실행했다. **약 9초 뒤 두 작업이 차례로 대기 상태에 들어갔다.** PID 17은 살아 있었지만 45초 관찰을 마칠 때까지 약 36초간 앱 로그가 한 줄도 추가되지 않았다.

## 2. Evidence & Logs (증거 자료)

### 재현 방법

**저장 기록 확인** — [프로젝트 폴더](../README.md#replay)에서 `bash replay.sh 3`을 실행하면 아래 두 조건의 로그를 볼 수 있다. 이때 앱을 새로 실행할 필요가 없다.

**새 부하 실험** — Docker와 제공된 `agent-app-leak.zip`을 준비하고 [실습 키 설정](../README.md#key)을 마친 뒤 저장소 최상위에서 [실행 스크립트](../run-monitor.sh)를 차례로 실행한다. 메모리 512MB, CPU 설정 30%, 관찰 시간 45초를 고정하고 멀티스레드 설정만 바꿨다.

```bash
bash run-monitor.sh 512 30 true 45
bash run-monitor.sh 512 30 false 45
```

### ① 프로세스가 살아 있었나?

시작할 때 [ps -ef 출력](../results/20261217T142203Z-lcxRvC/process.log)에서 앱을 식별했다. 이후 [monitor.sh](../monitor.sh)가 같은 PID의 상태와 스레드를 약 1초마다 기록했다.

```text
UID          PID    PPID  C STIME TTY          TIME CMD
ubuntu        17      15 33 14:22 pts/0    00:00:00 ./agent-leak-app-arm64
```

[스레드별 기록](../results/20261217T142203Z-lcxRvC/threads.log#L207-L211)의 마지막 표본이다. `ps -L -p 17 -o pid,tid,stat,time,wchan:24,comm`에서 `-L`은 개별 스레드를 표시하고 `WCHAN`은 커널에서 대기 중인 위치를 보여 준다.

```text
2026-12-17T14:22:48.443Z
    PID     TID STAT     TIME WCHAN                    COMMAND
     17      17 SNl+ 00:00:00 futex_wait               agent-leak-app-
     17     112 SNl+ 00:00:00 futex_wait               agent-leak-app-
     17     113 SNl+ 00:00:00 futex_wait               agent-leak-app-
```

### ② 자원 사용량과 작업 기록이 함께 멈췄나?

[관제표](../results/20261217T142203Z-lcxRvC/monitor.csv)에서 경과 10초부터 44초까지 35개 표본 모두 CPU 0.00%, RSS 16.78 MiB였다.

| 시각(UTC) | PID | CPU | RSS | 스레드 대기 위치 |
|---|---:|---:|---:|---|
| 14:22:14.031 | 17 | 0.00% | 16.78 MiB | 세 스레드 모두 `futex_wait` |
| 14:22:48.443 | 17 | 0.00% | 16.78 MiB | 세 스레드 모두 `futex_wait` |

정상적으로 일감을 기다릴 때도 이런 모습이 나올 수 있다. 마지막에 어떤 작업이 남아 있었는지 확인하기 위해 앱 로그를 거슬러 올라갔다.

### ③ 누가 어떤 잠금을 기다렸나?

[앱 로그의 잠금 획득 및 대기 기록](../results/20261217T142203Z-lcxRvC/app.log#L7-L15)에서 같은 작업 이름을 따라가며 획득과 대기를 연결했다. 마지막 줄 이후 추가 작업 기록은 없었다.

```text
2026-12-17 14:22:10,910 [INFO] [AgentWorker][Worker-Thread-1] LOCK ACQUIRED: [Shared_Memory_A]. (Holding...)
2026-12-17 14:22:10,910 [INFO] [AgentWorker][Worker-Thread-2] LOCK ACQUIRED: [Socket_Pool_B]. (Holding...)
2026-12-17 14:22:12,928 [INFO] [AgentWorker][Worker-Thread-1] WAITING for [Socket_Pool_B]... (Status: BLOCKED)
2026-12-17 14:22:12,931 [INFO] [AgentWorker][Worker-Thread-2] WAITING for [Shared_Memory_A]... (Status: BLOCKED)
```

## 3. Root Cause Analysis (원인 분석)

| 작업 | 이미 잠근 자원 | 추가로 필요한 자원 | 잠금을 풀어야 하는 상대 |
|---|---|---|---|
| Worker-Thread-1 | 공유 메모리 A | 소켓 풀 B | 작업 2 |
| Worker-Thread-2 | 소켓 풀 B | 공유 메모리 A | 작업 1 |

두 작업이 잠금을 반대 순서로 요청했다. 한 작업이 잠근 자원은 다른 작업이 동시에 획득할 수 없다(**상호 배제**). 두 작업 모두 첫 잠금을 보유한 채 두 번째 잠금을 요청했다(**점유 대기**). 상대의 잠금을 강제로 회수할 수 없다면(**비선점**), 작업 1 → 작업 2 → 작업 1로 기다림이 이어져(**순환 대기**) 어느 쪽도 먼저 끝낼 수 없다.

이 대기 관계와 작업 진행 중단이 함께 나타나 교착상태로 판단했다. `futex_wait`는 대기 상태를 뒷받침하며, 실제 잠금의 소유 관계는 앱 로그에서 확인했다.

## 4. Workaround & Verification (조치 및 검증)

`MULTI_THREAD_ENABLE`을 `true`에서 `false`로 바꾸고 다시 실행했다.

| 항목 | 변경 전 · 켬 | 변경 후 · 끔 |
|---|---|---|
| 약 9초 이후 | 두 작업이 서로 대기 | CPU와 메모리 작업이 계속 진행 |
| 마지막 앱 로그 | [14:22:12.931 · 공유 메모리 대기](../results/20261217T142203Z-lcxRvC/app.log#L7-L15) | [14:23:33.598 · CPU 부하 기록](../results/20261217T142249Z-7UhPAy/app.log#L54-L59) |
| 마지막 관제 RSS | [16.78 MiB](../results/20261217T142203Z-lcxRvC/monitor.csv) | [366.97 MiB](../results/20261217T142249Z-7UhPAy/monitor.csv) |
| 관찰 종료 | [45초 후 스크립트가 중단](../results/20261217T142203Z-lcxRvC/run.txt) | [45초 후 스크립트가 중단](../results/20261217T142249Z-7UhPAy/run.txt) |

변경 후에는 실행 약 44초에도 새 작업 로그가 남았다. [OS 스레드 기록](../results/20261217T142249Z-7UhPAy/threads.log)에는 여러 스레드가 보이므로, 확인한 효과는 관찰 기간에 **해당 순환 대기를 피했다는 것**이다. 메모리 사용량은 계속 늘어 별도 점검이 필요하다.

근본적으로는 두 작업 모두 **공유 메모리 A를 먼저, 소켓 풀 B를 나중에** 잠그도록 순서를 통일한다. 그러면 A를 기다리는 작업이 B를 쥐고 있을 수 없어 이 순환이 끊긴다. 예외가 발생해도 획득한 잠금은 해제하도록 처리한다.
