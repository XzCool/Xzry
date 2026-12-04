#!/bin/sh
set -eu

message() {
    if [ "$xzry_language" = --en ]; then
        printf '%s\n' "$2"
    else
        printf '%s\n' "$1"
    fi
}

ensure_dependencies() {
    set --
    if [ ! -x /usr/bin/python3 ]; then
        set -- "$@" python3
    fi
    for dependency in curl qrencode; do
        if ! command -v "$dependency" >/dev/null 2>&1; then
            set -- "$@" "$dependency"
        fi
    done
    if [ "$#" -eq 0 ]; then
        return
    fi

    message "正在安装缺少的依赖：$*" "Installing missing dependencies: $*"
    if command -v apt-get >/dev/null 2>&1; then
        if apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y "$@"; then
            return
        fi
    elif command -v dnf >/dev/null 2>&1; then
        if dnf install -y "$@"; then
            return
        fi
    elif command -v yum >/dev/null 2>&1; then
        if yum install -y "$@"; then
            return
        fi
    else
        message '未找到 apt-get、dnf 或 yum。' 'apt-get, dnf, and yum are unavailable.' >&2
        return 1
    fi

    message "安装失败，请检查上方软件源报错。所需软件包：$*" "Installation failed. Check the package manager output. Required packages: $*" >&2
    return 1
}

xzry_language=${1-}
case "$#:$xzry_language" in
    0:|1:--en) ;;
    *) printf '%s\n' 'Usage: bash Xzry.sh [--en]' >&2; exit 1 ;;
esac
if [ "$(uname -s)" != Linux ] || [ "$(id -u)" != 0 ]; then
    message '请在使用 systemd 的 Linux 云主机上以 root 运行。' 'Run as root on a Linux server using systemd.' >&2
    exit 1
fi
if [ "$(cat /proc/1/comm)" != systemd ] || ! command -v systemctl >/dev/null 2>&1; then
    message '需要以 systemd 作为 PID 1，并提供 systemctl。' 'systemd must be PID 1 and systemctl must be available.' >&2
    exit 1
fi
ensure_dependencies
if ! /usr/bin/python3 -c 'import sys; sys.exit(sys.version_info < (3, 8))'; then
    message '需要 Python 3.8 或更新版本。' 'Python 3.8 or later is required.' >&2
    exit 1
fi

xzry_tmp=$(mktemp -d)
trap 'rm -f -- "$xzry_tmp/xzry.py"; rmdir -- "$xzry_tmp"' 0
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
cat > "$xzry_tmp/xzry.py" <<'XZRY_PYTHON'
#!/usr/bin/env python3
import asyncio
import fcntl
import getpass
import ipaddress
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
from pathlib import Path
from urllib.parse import quote, unquote, urlsplit

STATE = Path("/etc/xzry")
UNITS = Path("/etc/systemd/system")
PROGRAM = Path("/usr/local/libexec/xzry.py")
LAUNCHER = Path("/usr/local/bin/XZF")
LAUNCHER_CONTENT = b'#!/bin/sh\nexec /usr/bin/python3 /usr/local/libexec/xzry.py "$@"\n'
PROBE_URL = "https://example.com/"
ENGLISH = False
MENU_ZH = """
1. 查看服务器状态
2. 创建新的转发
3. 删除指定转发
4. 停止所有转发
5. 恢复所有转发
6. 查看节点链接和二维码
7. 切换到英文
0. 退出
"""
MENU_EN = """
1. View server status
2. Create a relay
3. Delete a relay
4. Stop all relays
5. Resume all relays
6. Show node link and QR code
7. Switch to Chinese
0. Exit
"""


def tr(chinese, english):
    return english if ENGLISH else chinese


def host_name(value):
    try:
        return str(ipaddress.ip_address(value.strip("[]")))
    except ValueError:
        if re.fullmatch(r"[a-zA-Z0-9](?:[a-zA-Z0-9.-]*[a-zA-Z0-9])?", value):
            return value.lower()
        raise ValueError(tr("主机地址无效。", "Invalid host address.")) from None


def port_number(value):
    if not re.fullmatch(r"[0-9]{1,5}", str(value)) or not 0 < int(value) <= 65535:
        raise ValueError(tr("端口应为 1 到 65535。", "Port must be between 1 and 65535."))
    return int(value)


def authority(host, port):
    return f"[{host}]:{port}" if ":" in host else f"{host}:{port}"


def parse_proxy(value, protocol):
    if "://" in value:
        uri = urlsplit(value)
        if uri.scheme not in ({"socks5", "socks"} if protocol == "socks5" else {"http"}):
            raise ValueError(tr("链接协议与所选协议不符。", "The link protocol differs from the selected protocol."))
        if not uri.hostname or uri.path not in ("", "/") or uri.query:
            raise ValueError(tr("请输入代理节点链接。", "Enter a proxy node link."))
        candidates = [(uri.hostname, uri.port, unquote(uri.username or ""), unquote(uri.password or ""))]
    else:
        fields = re.split(r":(?![^\[]*\])", value) if ":" in value else (
            value.split(",") if "," in value else value.split()
        )
        if len(fields) != 4:
            raise ValueError(tr("请输入四个字段，或用带协议的链接输入含分隔符的账密。", "Enter four fields, or use a proxy URI for credentials containing separators."))
        first, second, third, fourth = (field.strip() for field in fields)
        candidates = [(first, second, third, fourth), (third, fourth, first, second)]

    valid = []
    for host, port, user, password in candidates:
        try:
            endpoint = (host_name(host), port_number(port))
        except ValueError:
            continue
        if user and password and ":" not in user and not any(ord(c) < 32 or ord(c) == 127 for c in user + password):
            if protocol == "socks5" and max(len(user.encode()), len(password.encode())) > 255:
                continue
            candidate = (*endpoint, user, password)
            if candidate not in valid:
                valid.append(candidate)
    if not valid:
        raise ValueError(tr("未识别到有效的主机、端口和代理账密。", "Could not identify a valid host, port, and proxy credentials."))
    return valid


def system(*arguments, check=True):
    return subprocess.run(["systemctl", *arguments], check=check, text=True, capture_output=True)


def unit_name(port):
    return f"xzry-{port}.service"


def write_atomic(path, content, mode=0o600):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as target:
        temporary = Path(target.name)
        try:
            os.fchmod(target.fileno(), mode)
            target.write(content)
            target.flush()
            os.fsync(target.fileno())
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)


def service_text(port, host, upstream_port):
    return f"""[Unit]
Description=Xzry TCP relay on {port}
After=network-online.target
Wants=network-online.target

[Service]
Type=notify
TimeoutStartSec=10
WatchdogSec=30s
ExecStart=/usr/bin/python3 {PROGRAM} --serve {port} {host} {upstream_port}
DynamicUser=yes
NoNewPrivileges=yes
Restart=on-failure
RestartSec=2

[Install]
WantedBy=multi-user.target
"""


async def serve(port, host, upstream_port):
    slots = asyncio.Semaphore(128)

    async def copy_stream(reader, writer):
        while data := await reader.read(65536):
            writer.write(data)
            await writer.drain()
        writer.write_eof()

    async def relay(reader, writer):
        outbound = None
        tasks = []
        try:
            if slots.locked():
                return
            async with slots:
                upstream_reader, outbound = await asyncio.wait_for(
                    asyncio.open_connection(host, upstream_port), timeout=10
                )
                tasks = [
                    asyncio.create_task(copy_stream(reader, outbound)),
                    asyncio.create_task(copy_stream(upstream_reader, writer)),
                ]
                await asyncio.gather(*tasks)
        except (OSError, asyncio.TimeoutError):
            pass
        finally:
            for task in tasks:
                task.cancel()
            writer.close()
            if outbound is not None:
                outbound.close()
            await asyncio.gather(*tasks, return_exceptions=True)

    listener = await asyncio.start_server(relay, "0.0.0.0", port)
    async with listener:
        notification = os.environ.get("NOTIFY_SOCKET")
        if not notification:
            await listener.serve_forever()
            return
        if notification.startswith("@"):
            notification = "\0" + notification[1:]
        with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as notify:
            notify.sendto(b"READY=1", notification)
            watchdog = int(os.environ.get("WATCHDOG_USEC", "0"))
            if watchdog <= 0:
                await listener.serve_forever()
                return
            while True:
                await asyncio.sleep(watchdog / 2_000_000)
                notify.sendto(b"WATCHDOG=1", notification)


def rules():
    return [json.loads(path.read_text()) for path in sorted(STATE.glob("*.json"))]


def choose_rule():
    entries = sorted(rules(), key=lambda rule: rule["port"])
    if not entries:
        raise ValueError(tr("没有已保存的规则。", "No saved rules."))
    numbered = {str(index): rule for index, rule in enumerate(entries, 1)}
    for index, rule in numbered.items():
        endpoint = authority(rule["public_host"], rule["port"])
        print(f'{index}. {rule["protocol"].upper()}  {endpoint}')
    while True:
        selection = input(tr("输入规则编号（回车返回）：", "Enter the rule number (Enter to go back): ")).strip()
        if not selection:
            return None
        if selection in numbered:
            return numbered[selection]
        print(tr("请输入列表中的规则编号。", "Enter a rule number from the list."))


def show_export():
    rule = choose_rule()
    if rule is not None:
        export_rule(rule)


def show_status():
    names = system("is-system-running", check=False).stdout.strip()
    name = socket.gethostname()
    status = names or tr("未知", "unknown")
    print(tr(f"服务器：{name}，systemd：{status}", f"Server: {name}, systemd: {status}"))
    entries = rules()
    for rule in entries:
        port = rule["port"]
        name = unit_name(port)
        status = system("is-active", name, check=False).stdout.strip()
        startup = system("is-enabled", name, check=False).stdout.strip()
        print(f'{port}  {rule["protocol"].upper()}  {authority(rule["host"], rule["upstream_port"])}  {status} / {startup}')
    if not entries:
        print(tr("没有已保存的规则。", "No saved rules."))


def verify_proxy(rule):
    protocol = "socks5h" if rule["protocol"] == "socks5" else "http"
    config = f'proxy = "{protocol}://127.0.0.1:{rule["port"]}"\n'
    config += "proxy-user = " + json.dumps(f'{rule["user"]}:{rule["password"]}', ensure_ascii=False) + "\n"
    result = subprocess.run(
        ["curl", "-q", "--config", "-", "--noproxy", "", "--max-time", "15", "--fail", "--silent",
         "--output", "/dev/null", PROBE_URL],
        input=config, text=True, capture_output=True,
    )
    if result.returncode:
        raise ValueError(tr(f"连通性测试失败（curl {result.returncode}）。请检查上游地址、协议和账密。", f"Connection test failed (curl {result.returncode}). Check the upstream address, protocol, and credentials."))


def export_rule(rule):
    credentials = f'{quote(rule["user"], safe="")}:{quote(rule["password"], safe="")}'
    endpoint = authority(rule["public_host"], rule["port"])
    uri = f'{rule["protocol"]}://{credentials}@{endpoint}'
    try:
        subprocess.run(["qrencode", "-t", "UTF8", "-o", "-"], input=uri, text=True, check=True)
    except subprocess.CalledProcessError:
        print(tr("二维码生成失败，可以复制下方链接。", "QR generation failed. Copy the link below."))
    print(uri)
    print(tr("链接和二维码包含代理账密。仅分享给获授权的使用者。", "The link and QR code contain proxy credentials. Share only with authorized users."))
    if rule["protocol"] == "http":
        print(tr(f"若客户端将链接识别为订阅，请手动选择 HTTP，并填写 {endpoint} 和原代理账密。", f"If the client treats the link as a subscription, select HTTP manually and enter {endpoint} and the upstream credentials."))


def choose_public_host():
    selection = input(tr("入口地址 [1. 公网 IPv4（默认） / 2. 域名]：", "Relay address [1. Public IPv4 (default) / 2. Domain]: ")).strip()
    if selection == "2":
        host = host_name(input(tr("已绑定的域名：", "Domain pointing to this server: ")).strip())
        try:
            ipaddress.ip_address(host)
        except ValueError:
            return host
        raise ValueError(tr("请选择公网 IPv4 选项，或输入域名。", "Select the IPv4 option or enter a domain name."))
    if selection not in ("", "1"):
        raise ValueError(tr("请选择 1 或 2。", "Select 1 or 2."))

    detected = ""
    try:
        result = subprocess.run(
            ["curl", "-q", "-4", "--noproxy", "*", "-fsS", "--max-time", "5", "https://api.ipify.org"],
            check=True, capture_output=True, text=True,
        )
        address = ipaddress.IPv4Address(result.stdout.strip())
        if address.is_global and not address.is_multicast:
            detected = str(address)
    except (OSError, subprocess.CalledProcessError, ValueError):
        pass
    if detected:
        prompt = tr(f"检测到出口 IPv4 {detected}，回车使用或输入入口 IPv4：",
                    f"Detected outbound IPv4 {detected}. Press Enter or enter the inbound IPv4: ")
    else:
        prompt = tr("未能自动识别，请输入公网 IPv4：", "Detection failed. Enter the public IPv4: ")
    value = input(prompt).strip() or detected
    try:
        return str(ipaddress.IPv4Address(value))
    except ValueError:
        raise ValueError(tr("请输入有效的 IPv4 地址。", "Enter a valid IPv4 address.")) from None


def create_rule():
    selection = input(tr("协议 1. SOCKS5  2. HTTP：", "Protocol 1. SOCKS5  2. HTTP: ")).strip()
    protocol = {"1": "socks5", "2": "http"}.get(selection)
    if not protocol:
        raise ValueError(tr("请选择 1 或 2。", "Select 1 or 2."))
    candidates = parse_proxy(getpass.getpass(tr("粘贴上游代理信息（输入隐藏）：", "Paste upstream proxy information (input hidden): ")).strip(), protocol)
    if len(candidates) > 1:
        for index, (host, port, _, _) in enumerate(candidates, 1):
            print(f"{index}. {authority(host, port)}")
        choice = input(tr("选择正确的上游地址：", "Select the correct upstream address: ")).strip()
        if choice not in ("1", "2"):
            raise ValueError(tr("未选择有效的字段顺序。", "No valid field order selected."))
        candidates = [candidates[int(choice) - 1]]
    host, upstream_port, user, password = candidates[0]
    public_host = choose_public_host()
    selected = input(tr("入口端口（留空自动分配）：", "Listening port (leave blank to allocate automatically): ")).strip()
    used = {rule["port"] for rule in rules()}
    with socket.socket() as listener:
        listener.bind(("0.0.0.0", port_number(selected) if selected else 0))
        port = listener.getsockname()[1]
    if port in used or (UNITS / unit_name(port)).exists():
        raise ValueError(tr("该端口已有规则，请重新选择。", "This port already has a rule. Choose another port."))
    rule = dict(port=port, host=host, upstream_port=upstream_port, public_host=public_host,
                protocol=protocol, user=user, password=password)
    unit = UNITS / unit_name(port)
    record = STATE / f"{port}.json"
    write_atomic(unit, service_text(port, host, upstream_port).encode(), 0o644)
    try:
        system("daemon-reload")
        system("start", unit.name)
        verify_proxy(rule)
        write_atomic(record, json.dumps(rule, ensure_ascii=False).encode())
        system("enable", unit.name)
    except (OSError, ValueError, subprocess.CalledProcessError, KeyboardInterrupt):
        cleanup = system("disable", "--now", unit.name, check=False)
        if cleanup.returncode:
            if not record.exists():
                write_atomic(record, json.dumps(rule, ensure_ascii=False).encode())
            raise ValueError(tr(f"创建失败且清理未完成，请检查或删除端口 {port} 的规则。", f"Creation and cleanup failed. Check or remove the rule for port {port}.")) from None
        record.unlink(missing_ok=True)
        unit.unlink(missing_ok=True)
        system("daemon-reload", check=False)
        raise
    print(tr(f"转发已开启，入口 {authority(public_host, port)}。", f"Relay started at {authority(public_host, port)}."))
    export_rule(rule)


def delete_rule():
    rule = choose_rule()
    if rule is None:
        return
    port = rule["port"]
    if input(tr(f"删除端口 {port} 的规则？输入 yes 确认：", f"Delete the rule on port {port}? Type yes to confirm: ")).strip() != "yes":
        return
    name = unit_name(port)
    system("disable", "--now", name)
    (UNITS / name).unlink(missing_ok=True)
    (STATE / f"{port}.json").unlink()
    system("daemon-reload")
    print(tr("规则已删除。", "Rule deleted."))


def change_all(enable):
    entries = rules()
    if not entries:
        raise ValueError(tr("没有已保存的规则。", "No saved rules."))
    action = "enable" if enable else "disable"
    system(action, "--now", *(unit_name(rule["port"]) for rule in entries))
    print(tr("已恢复所有转发。", "All relays resumed.") if enable else tr("已停止所有转发，规则已保留。", "All relays stopped. Rules were kept."))


def main():
    global ENGLISH
    arguments = sys.argv[1:]
    ENGLISH = arguments == ["--en"]
    if arguments and not ENGLISH:
        raise SystemExit("Usage: XZF [--en]")
    if sys.platform != "linux" or os.geteuid() != 0:
        raise SystemExit(tr("请在使用 systemd 的 Linux 云主机上以 root 运行。", "Run as root on a Linux server using systemd."))
    if Path("/proc/1/comm").read_text().strip() != "systemd":
        raise SystemExit(tr("需要以 systemd 作为 PID 1。", "systemd must be PID 1."))
    for dependency in ("systemctl", "curl", "qrencode"):
        if not shutil.which(dependency):
            raise SystemExit(tr(f"缺少依赖：{dependency}。", f"Missing dependency: {dependency}."))
    STATE.mkdir(mode=0o700, exist_ok=True)
    with (STATE / ".lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise SystemExit(tr("已有管理会话正在运行。", "A management session is already running.")) from None
        if LAUNCHER.exists() and LAUNCHER.read_bytes() != LAUNCHER_CONTENT:
            raise SystemExit(tr(f"{LAUNCHER} 已被其他程序占用。", f"{LAUNCHER} is already used by another program."))
        current = Path(__file__).read_bytes()
        if not PROGRAM.exists() or PROGRAM.read_bytes() != current:
            PROGRAM.parent.mkdir(parents=True, exist_ok=True)
            write_atomic(PROGRAM, current, 0o755)
        if not LAUNCHER.exists():
            LAUNCHER.parent.mkdir(parents=True, exist_ok=True)
            write_atomic(LAUNCHER, LAUNCHER_CONTENT, 0o755)
            print(tr("安装完成。以后在 root 终端输入 XZF 即可打开菜单。", "Installed. Run XZF in a root terminal to open the menu."))
        actions = {"1": show_status, "2": create_rule, "3": delete_rule,
                   "4": lambda: change_all(False), "5": lambda: change_all(True),
                   "6": show_export}
        while True:
            try:
                option = input((MENU_EN if ENGLISH else MENU_ZH) + tr("请选择：", "Select an option: ")).strip()
                if option == "0":
                    break
                if option == "7":
                    ENGLISH = not ENGLISH
                    continue
                if option not in actions:
                    print(tr("请选择菜单中的编号。", "Enter a number from the menu."))
                    continue
                actions[option]()
            except (EOFError, KeyboardInterrupt):
                print()
                break
            except subprocess.CalledProcessError as error:
                print(error.stderr.strip() or tr("systemd 操作失败，请查看对应服务状态。", "The systemd command failed. Check the service status."))
            except (OSError, ValueError) as error:
                print(error)


if __name__ == "__main__":
    if len(sys.argv) == 5 and sys.argv[1] == "--serve":
        asyncio.run(serve(int(sys.argv[2]), sys.argv[3], int(sys.argv[4])))
    else:
        main()
XZRY_PYTHON
/usr/bin/python3 "$xzry_tmp/xzry.py" "$@"
