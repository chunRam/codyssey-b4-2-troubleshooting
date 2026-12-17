# B4-2 · 리눅스 장애 분석

같은 프로그램에서 메모리 누수, CPU 과점유, 교착상태를 재현한 실험 6회를 비교합니다. 장애마다 환경변수 하나를 바꾸고 프로세스와 로그에 어떤 차이가 생겼는지 확인합니다.

## 실행 방법

<a name="replay"></a>

`replay.sh`가 있는 폴더에서 터미널을 열고 아래 명령을 실행하세요. 저장된 로그를 읽으므로 Docker와 실습 키 없이 시연할 수 있습니다.

```bash
bash replay.sh all
```

`all` 대신 `1`, `2`, `3`을 입력하면 [메모리](reports/01-memory.md), [CPU](reports/02-cpu.md), [교착상태](reports/03-deadlock.md)를 각각 확인합니다. 1~8번은 [전후 비교표](results/comparison.md)에서 수치를 확인하고 9~20번은 관제와 대응 방법을 설명합니다.

<a name="clone"></a>
<a name="key"></a>

새 실험은 [준비 및 실행 절차](GUIDE.md#setup)와 [키 설정](GUIDE.md#key)을 먼저 확인하세요. [이슈 템플릿](reports/template.md) · [관제 스크립트](monitor.sh) · [스케줄링 분석](reports/04-scheduling.md)

## 추가 증거 확인

아래 명령은 교착상태에서 수집한 호출 스택 두 건을 읽고 메모리 경보 시점을 계산합니다. Docker나 실습 키는 필요 없습니다. 실제 알림은 전송하지 않습니다.

```bash
cat results/20261217T225648Z-Cgk2Qg/stack.log
python3 replay-alerts.py
```

## 평가 문항별 바로가기

| 평가 문항 | 하이퍼링크 |
|---|---|
| 1. 메모리 증가와 종료 | [관측 근거](reports/review.md#q1) |
| 2. 메모리 한도 변경 | [관측 근거](reports/review.md#q2) |
| 3. CPU 급등과 종료 | [관측 근거](reports/review.md#q3) |
| 4. CPU 설정 변경 | [관측 근거](reports/review.md#q4) |
| 5. 살아 있는 PID와 멈춘 작업 | [관측 근거](reports/review.md#q5) |
| 6. 멀티스레드 설정 변경 | [관측 근거](reports/review.md#q6) |
| 7. 이슈 구조 | [관측 근거](reports/review.md#q7) |
| 8. PID, 시각, 핵심 문구 연결 | [관측 근거](reports/review.md#q8) |
| 9. RSS 추출 | [답변](reports/review.md#q9) |
| 10. CPU 도구 선택 | [답변](reports/review.md#q10) |
| 11. 무응답 진단 순서 | [답변](reports/review.md#q11) |
| 12. 메모리 보호 이유 | [답변](reports/review.md#q12) |
| 13. CPU 보호 이유 | [답변](reports/review.md#q13) |
| 14. 교착 원리 | [답변](reports/review.md#q14) |
| 15. 잠금 관계 추적 | [잠금 로그와 스택 2회](reports/03-deadlock.md#q15) |
| 16. 누수 조기 경보 | [샘플링·탐지·알림 검증](reports/04-operations.md#q16) |
| 17. 가장 치명적인 장애 | [치명도 비교와 예방책](reports/04-operations.md#q17) |
| 18. 메모리 부족과 교착이 겹칠 때 | [우선순위와 복구 절차](reports/04-operations.md#q18) |
| 19. 코드에서 예방하기 | [답변](reports/review.md#q19) |
| 20. 다시 실험한다면 | [개선·문서화·자동화](reports/05-retrospective.md) |
