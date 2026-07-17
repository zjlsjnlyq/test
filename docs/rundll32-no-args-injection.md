# rundll32 无参数进程：疑似注入后门分析

## 结论

`rundll32.exe` **正常启动时几乎总会携带命令行参数**（DLL 路径与导出函数）。若出现：

- 进程名为 `rundll32.exe`
- **命令行为空 / 仅有可执行文件路径、无 DLL 与入口点**
- 却持续驻留、建联外联、加载异常模块

则高度可疑，常见于 **进程注入 / 进程镂空（Process Hollowing）/ 反射加载** 后的宿主进程，而非合法系统调用。

---

## 正常行为基线

合法示例：

```text
rundll32.exe shell32.dll,Control_RunDLL
rundll32.exe url.dll,FileProtocolHandler https://example.com
rundll32.exe Setupapi.dll,InstallHinfSection DefaultInstall 128 C:\path\foo.inf
```

特征：

| 项目 | 正常 | 可疑 |
|------|------|------|
| 命令行 | 含 `.dll` 与导出函数名 | 空 / 仅 `rundll32.exe` |
| 父进程 | `explorer.exe`、安装程序、系统组件 | 异常路径脚本、Office、临时目录程序 |
| 网络 | 通常无主动 C2 | 异常外联、监听端口 |
| 模块 | 系统目录 DLL | 内存中无文件模块、私有可执行内存 |

---

## 攻击手法（防御视角）

攻击者常选择 `rundll32.exe` 作为注入目标，因为：

1. **签名可信**：微软签名二进制，易绕过粗粒度白名单
2. **行为模糊**：安全产品默认对系统进程更“宽容”
3. **无参数驻留**：注入后不再依赖合法 DLL 入口，命令行可为空

常见关联技术（ATT&CK）：

- T1055 Process Injection
- T1055.012 Process Hollowing
- T1218.011 Signed Binary Proxy Execution: Rundll32
- T1071 Application Layer Protocol（外联 C2）

---

## 快速研判清单

在告警主机上按序检查：

1. **命令行**：是否为空或无 DLL/入口点
2. **父进程链**：`ParentImage` / `ParentCommandLine` / 祖先进程
3. **启动时间与用户**：是否与登录/安装无关的异常时段
4. **网络连接**：`rundll32` 是否建立 TCP/UDP 外联
5. **内存特征**：是否存在 `MEM_PRIVATE` + `PAGE_EXECUTE_*` 且无对应磁盘文件的区域
6. **签名与路径**：确认映像路径为 `%SystemRoot%\System32\rundll32.exe` 或 `SysWOW64`（注意旁加载/假冒路径）
7. **持久化**：Run 键、计划任务、服务、WMI、启动文件夹是否指向异常载荷

---

## 应急处置建议

1. **隔离主机**（断网或 VLAN 隔离），保留易失性证据
2. **记录 PID、启动时间、父进程、命令行、用户 SID**
3. **采集内存与进程 dump**（勿直接杀进程后再无痕清理）
4. **导出网络连接与 DNS 查询**，比对 IOC
5. **全盘排查同源 IOC**（哈希、C2、计划任务、启动项）
6. **凭证重置**（若确认凭据可能失窃）
7. **重装或可信镜像恢复**（深度注入场景优先）

> 不要仅依赖“结束进程”。注入型后门可被持久化组件再次拉起。

---

## 误报说明

极少场景下工具/安装程序可能短暂拉起参数不完整的 `rundll32`，但：

- 通常生命周期极短
- 无持续外联
- 父进程可解释

对 **长期驻留 + 空命令行 + 网络活动** 组合，应按真阳性优先处置。

---

## 仓库内检测资产

| 路径 | 说明 |
|------|------|
| `detections/sigma/proc_rundll32_no_cmdline.yml` | Sigma 检测规则 |
| `detections/queries/hunt-rundll32-no-args.kql` | Microsoft Defender / Sentinel 狩猎查询 |
| `detections/scripts/Investigate-Rundll32NoArgs.ps1` | 主机侧排查脚本 |
