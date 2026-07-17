<#
.SYNOPSIS
  排查命令行为空或未指定 DLL 的 rundll32.exe 进程（疑似注入宿主）。

.DESCRIPTION
  只读采集：进程、命令行、父进程、模块、TCP 连接。
  不执行任何利用、注入或攻击性操作。

.NOTES
  建议以管理员权限在可疑 Windows 主机上运行。
#>

[CmdletBinding()]
param(
    [switch]$IncludeModules
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Continue'

function Get-CimParentProcess {
    param([int]$ProcessId)
    try {
        Get-CimInstance Win32_Process -Filter "ProcessId=$ProcessId" -ErrorAction Stop
    } catch {
        $null
    }
}

Write-Host '=== rundll32 无参数 / 可疑命令行排查 ===' -ForegroundColor Cyan
Write-Host ("采集时间: {0:yyyy-MM-dd HH:mm:ss} UTC" -f (Get-Date).ToUniversalTime())

$targets = Get-CimInstance Win32_Process -Filter "Name='rundll32.exe'" -ErrorAction SilentlyContinue
if (-not $targets) {
    Write-Host '未发现运行中的 rundll32.exe。' -ForegroundColor Green
    return
}

$findings = foreach ($proc in $targets) {
    $cmd = if ($null -eq $proc.CommandLine) { '' } else { $proc.CommandLine.Trim() }
    $hasDll = $cmd -match '(?i)\.dll'
    $onlyBinary = [string]::IsNullOrWhiteSpace($cmd) -or (
        $cmd -match '(?i)^"?[a-z]:\\windows\\(system32|syswow64)\\rundll32\.exe"?$' -or
        $cmd -match '(?i)^"?rundll32\.exe"?$'
    )

    $suspicious = (-not $hasDll) -and $onlyBinary
    $parent = Get-CimParentProcess -ProcessId ([int]$proc.ParentProcessId)

    $net = @()
    try {
        $net = Get-NetTCPConnection -OwningProcess $proc.ProcessId -ErrorAction SilentlyContinue |
            Select-Object LocalAddress, LocalPort, RemoteAddress, RemotePort, State
    } catch { }

    [pscustomobject]@{
        ProcessId       = $proc.ProcessId
        ParentProcessId = $proc.ParentProcessId
        ParentName      = if ($parent) { $parent.Name } else { $null }
        ParentCommandLine = if ($parent) { $parent.CommandLine } else { $null }
        ExecutablePath  = $proc.ExecutablePath
        CommandLine     = $proc.CommandLine
        CreationDate    = $proc.CreationDate
        SuspiciousNoArgs = $suspicious
        TcpConnections  = $net
    }
}

$findings | Format-List *

$suspects = @($findings | Where-Object { $_.SuspiciousNoArgs })
if ($suspects.Count -eq 0) {
    Write-Host '当前 rundll32 进程均包含可解释的 DLL 参数。' -ForegroundColor Green
} else {
    Write-Host ("发现 {0} 个高可疑 rundll32（无 DLL/空命令行）：" -f $suspects.Count) -ForegroundColor Yellow
    foreach ($s in $suspects) {
        Write-Host ("  PID={0} Parent={1} Path={2}" -f $s.ProcessId, $s.ParentName, $s.ExecutablePath)
        if ($s.TcpConnections) {
            Write-Host '  TCP:' -ForegroundColor Yellow
            $s.TcpConnections | Format-Table -AutoSize | Out-String | Write-Host
        }
    }
}

if ($IncludeModules) {
    Write-Host "`n=== 模块列表（可疑 PID）===" -ForegroundColor Cyan
    foreach ($s in $suspects) {
        Write-Host ("--- PID {0} ---" -f $s.ProcessId)
        try {
            Get-Process -Id $s.ProcessId -Module -ErrorAction Stop |
                Select-Object ModuleName, FileName, Size |
                Format-Table -AutoSize
        } catch {
            Write-Warning ("无法枚举模块 PID={0}: {1}" -f $s.ProcessId, $_.Exception.Message)
        }
    }
}

Write-Host "`n建议：对 SuspiciousNoArgs=True 的进程采集内存 dump，并核对父进程链与外联 IOC。" -ForegroundColor Cyan
