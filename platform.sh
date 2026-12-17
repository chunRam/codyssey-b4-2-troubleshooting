# Sourced by check-boot.sh and run-monitor.sh after changing to the project root.
case "$(uname -m)" in
    arm64|aarch64) platform=linux/arm64; binary=agent-leak-app-arm64 ;;
    x86_64|amd64) platform=linux/amd64; binary=agent-leak-app-x86 ;;
    *) echo "지원하지 않는 CPU: $(uname -m)" >&2; exit 1 ;;
esac
if ! unzip -Z1 agent-app-leak.zip 2>/dev/null | grep -Fx "$binary" >/dev/null; then
    echo "과제 ZIP(agent-app-leak.zip) 안에 $binary 파일이 필요합니다. README 4절을 확인하세요." >&2
    exit 1
fi
