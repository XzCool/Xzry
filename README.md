# Xzry

[English](#english)

Xzry 是 Linux 上的 HTTP / SOCKS5 TCP 转发管理器。每个转发端口对应一个上游代理，客户端连接云主机的公网地址和转发端口，入口沿用所选代理协议，每条规则使用独立生成的客户端用户名和密码。

## 安装

需要以 systemd 247 或更新版本作为 PID 1 的 Linux 和 root 权限。脚本会通过 `apt-get`、`dnf` 或 `yum` 从系统已启用的软件源安装缺少的 Python 3、`curl` 和 `qrencode`。Python 需为 3.8 或更新版本。

```sh
wget -O Xzry.sh https://github.com/XzCool/Xzry/releases/latest/download/Xzry.sh && { if [ "$(id -u)" -eq 0 ]; then bash Xzry.sh; else sudo bash Xzry.sh; fi; }
```

以后运行 `sudo XZF` 打开菜单。默认中文，选第 7 项可切换到英文，也可以直接运行 `sudo XZF --en`。

## 使用

1. 选择「创建新的转发」，选 HTTP 或 SOCKS5，粘贴上游代理信息。支持 `主机:端口:账号:密码`、`账号:密码:主机:端口` 和带协议的代理 URI。账密含分隔符时，用 URI 并对特殊字符做百分号编码。
2. 入口地址默认使用公网 IPv4。脚本通过 ipify 检测出口 IPv4，回车采用，也可以手动输入实际入口 IPv4。若已绑定域名，选「域名」并填写指向本机公网 IPv4 的域名。指定入口端口，或留空让脚本分配。
3. 脚本启动转发，并经由该代理请求 `https://example.com/`。检查通过后显示节点链接和终端二维码，两者都只含新生成的入口账密。云防火墙或安全组需要允许客户端访问该入口端口。

菜单还可以查看状态、删除单条规则、停止或恢复全部转发，以及按规则编号重新显示链接和二维码。回车可返回菜单。停止全部转发时会保留规则，并关闭这些规则的开机启动。恢复后会重新开启开机启动。

SOCKS5 支持 TCP CONNECT。HTTP 支持 CONNECT 和带 Content-Length 的普通请求，每条非 CONNECT 连接仅处理一个请求。HTTP 和 SOCKS5 入口本身不加密。客户端若将 HTTP 链接识别为订阅，可手动选择 HTTP 并填写入口地址、端口及入口账密。

systemd 会在进程异常退出或看门狗连续 30 秒未收到心跳时重启进程。上游网络中断时，连接仍会受影响。

从旧版升级时，脚本为已有规则生成新入口账密，并重启正在运行的转发。升级后，在菜单第 6 项重新获取链接或二维码并导入客户端。如果曾分享过旧链接，请在上游平台更换原代理账密。

## English

Xzry manages HTTP and SOCKS5 TCP relays on Linux. Each listening port forwards to one upstream proxy. Clients use the relay server's public address and listening port with the configured protocol and newly generated relay credentials.

Use Linux with systemd 247 or later as PID 1 and root access. The installer uses `apt-get`, `dnf`, or `yum` to install missing Python 3, `curl`, and `qrencode` packages from the system's enabled repositories. Python 3.8 or later is required. Run the download and install commands above. Use `sudo XZF --en` to open the English menu or select option 7 to switch languages.

Select **Create a relay**, choose HTTP or SOCKS5, and paste `host:port:user:password`, `user:password:host:port`, or a proxy URI. The default is public IPv4. Press Enter to use the outbound IPv4 detected via ipify, or enter the actual inbound IPv4. Select Domain to use a hostname pointing to the server's public IPv4. Leave the listening port blank to allocate one automatically. After a successful connection check, Xzry prints a node link and a QR code containing only the relay credentials. Allow client traffic to the listening port in your cloud firewall or security group.

The menu shows service status, deletes individual rules, stops or resumes all relays, and redisplays links and QR codes by rule number. Press Enter to go back. Stopping preserves the rules and disables their startup at boot. The systemd watchdog restarts crashed or unresponsive relay processes.

Upgrades generate distinct credentials for existing rules and restart running relays. Use menu option 6 to export new links. Rotate upstream credentials if you previously shared legacy links. Plain HTTP requests use one request per connection and require Content-Length for request bodies. HTTP CONNECT and SOCKS5 TCP CONNECT are supported. Client-to-relay authentication is unencrypted.
