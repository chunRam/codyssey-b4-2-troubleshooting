# B4-2 · 리눅스 장애 분석

[Codyssey](https://github.com/chunRam/codyssey) / AI·SW 기초 / B4-2

Ubuntu 24.04 ARM64 컨테이너에서 `agent-leak-app`을 여섯 번 실행했습니다. 각 실험에서 환경변수 하나만 바꾸고, 포트 15034를 연 프로세스의 관제 수치와 앱 로그를 UTC 기준으로 대조했습니다.

## 장애별 분석 결과

| 이슈 보고서 | 설정 변경 | 변경 전 | 변경 후 |
| --- | --- | --- | --- |
| [메모리 누수](reports/01-memory.md) | `MEMORY_LIMIT` 64 → 128 MB | 8.256초에 [MemoryGuard가 종료](results/20261217T142048Z-cs2J2m/console.log#L30-L39) | [힙이 150 MB까지 증가](results/20261217T142057Z-lWctvX/console.log#L35-L42)해 17.319초에 종료 |
| [CPU 과점유](reports/02-cpu.md) | `CPU_MAX_OCCUPY` 100 → 30% | [PID 17의 CPU가 60.0%로 급등](results/20261217T142220Z-JkmRSi/top.log#L2863-L2879)하고 33.571초에 [Watchdog이 종료](results/20261217T142220Z-JkmRSi/console.log#L40-L46) | 앱 부하가 [30% 도달 후 감소](results/20261217T142254Z-fKGzD7/app.log#L40-L44), 40초간 실행 유지 |
| [교착상태](reports/03-deadlock.md) | `MULTI_THREAD_ENABLE` 켬 → 끔 | 약 9초에 [두 작업이 서로의 잠금을 기다리기 시작](results/20261217T142203Z-lcxRvC/app.log#L7-L15)한 뒤 진행이 멈춤 | [약 44초에도 새 작업 기록](results/20261217T142249Z-7UhPAy/app.log#L54-L59)이 남았고 45초간 순환 대기 미발생 |

메모리 한도를 높여 종료를 9.063초 늦췄지만 메모리는 계속 늘었습니다. CPU와 교착상태 실험에서 설정을 바꾼 뒤에는 관찰 시간이 끝날 때까지 앱이 살아 있어 실험 스크립트가 종료했습니다.

[6회 비교표와 실행 명령](results/comparison.md) · [이슈 템플릿](reports/template.md) · [관제 스크립트](monitor.sh) · [부팅 확인 기록](results/boot.txt)

## 재현 방법

Docker에서 Linux ARM64 컨테이너를 실행할 수 있는 환경과 Bash, unzip이 필요합니다. 교육용 앱과 실습 키는 저장소에 포함하지 않았습니다. 제공받은 `agent-app-leak.zip`을 저장소 최상위에 놓고 Bash에서 아래와 같이 실습 키를 설정하세요.

```bash
read -rs -p "실습 키 입력 " AGENT_TEST_KEY
echo
export AGENT_TEST_KEY
bash check-boot.sh
```

부팅을 확인한 뒤 같은 셸에서 원하는 보고서의 재현 명령을 실행하세요. 아래 예시는 메모리 한도를 바꾸며 두 번 실행합니다. 모든 실험을 마친 후 키를 해제하세요.

```bash
bash run-monitor.sh 64 30 false 90
bash run-monitor.sh 128 30 false 90
unset AGENT_TEST_KEY
```

[실행 스크립트](run-monitor.sh)의 인자는 메모리 한도(MB), CPU 부하 설정(%), 멀티스레드 사용 여부, 관찰 시간(초), 선택 사항인 top 측정 간격(초) 순입니다. 실행마다 `results/` 아래에 새 디렉터리를 만듭니다.

---

← [B4-1 리눅스 서버 관제](https://github.com/chunRam/codyssey-b1-1)　·　[전체 미션](https://github.com/chunRam/codyssey)　·　[B5-1 Mini Redis](https://github.com/chunRam/codyssey-b5-1-mini-redis) →
