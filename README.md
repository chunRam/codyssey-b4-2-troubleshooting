# B4-2 · 리눅스 장애 분석

[Codyssey](https://github.com/chunRam/codyssey) / AI·SW 기초 / B4-2

**Docker · Bash · 프로세스 로그**

## 장애별 분석 결과

Ubuntu 24.04 ARM64 컨테이너에서 설정을 하나씩 바꾸며 여섯 번 실행했습니다. 각 보고서에서 관제 시각과 앱 로그를 대조할 수 있습니다.

| 보고서 | 설정 변경 | 관찰 결과 |
| --- | --- | --- |
| [메모리 누수](reports/01-memory.md) | 64 → 128 MB | 종료 시점이 8.256초에서 17.319초로 늦춰졌지만 힙은 계속 증가했습니다. |
| [CPU 과점유](reports/02-cpu.md) | 부하 100% → 30% | 33.571초에 종료되던 프로세스가 40초 관찰 종료 시점까지 실행됐습니다. |
| [교착상태](reports/03-deadlock.md) | 멀티스레드 켬 → 끔 | 두 작업이 서로의 잠금을 기다리던 현상이 재현되지 않았습니다. |

[비교 실험과 실행 명령](results/comparison.md) · [관제 스크립트](monitor.sh) · [부팅 확인 기록](results/boot.txt)

## 재현 방법

Docker에서 Linux ARM64 컨테이너를 실행할 수 있는 환경과 Bash, unzip이 필요합니다. 교육용 앱과 실습 키는 저장소에 포함하지 않았습니다. 제공받은 `agent-app-leak.zip`을 저장소 최상위에 놓고 Bash에서 실행하세요.

```bash
read -rs -p "실습 키 입력 " AGENT_TEST_KEY
echo
export AGENT_TEST_KEY
bash check-boot.sh
bash run-monitor.sh 64 30 false 90
unset AGENT_TEST_KEY
```

[실행 스크립트](run-monitor.sh)의 인자는 메모리 한도(MB), CPU 부하 설정(%), 멀티스레드 사용 여부, 관찰 시간(초), 선택 사항인 top 측정 간격(초) 순입니다. 실행마다 `results/` 아래에 새 디렉터리를 만듭니다.

---

← [B4-1 리눅스 서버 관제](https://github.com/chunRam/codyssey-b1-1)　·　[전체 미션](https://github.com/chunRam/codyssey)　·　[B5-1 Mini Redis](https://github.com/chunRam/codyssey-b5-1-mini-redis) →
