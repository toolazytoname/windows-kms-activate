# Windows KMS 一键激活/续期工具 (Windows 10/11 各版本)
# 仓库: https://github.com/toolazytoname/windows-kms-activate
# 用法(本机): 管理员 PowerShell 里运行  .\activate.ps1
# 用法(远程): ssh <user@host> "powershell -NoProfile -ExecutionPolicy Bypass -File C:\path\activate.ps1"
# 可选参数:
#   --hwid      KMS 激活成功后再尝试切换为永久数字许可证 (HWID)
#   --schedule  注册每天自动续期任务 WindowsKmsRenew
#   --verify    只查看当前激活状态, 不做任何修改
# 特性: 幂等 (已授权且剩余>7天直接退出) · 按 SKU 自动选 GVLK · 主机失败自动换备选
# 注意:
#   - 文件必须存成 UTF-8 with BOM, 否则 Windows PowerShell 5 会按 GBK 读中文而语法报错。
#   - 必须用 cscript slmgr.vbs 调 slmgr: 在 powershell -Command 里 slmgr 的输出会被吞。
#   - 需以管理员身份运行 (slmgr 装密钥/改注册表需要管理员)。
$ErrorActionPreference = 'Continue'
$KmsHost  = 'kms8.msguides.com'               # 主力主机, 实测可达 (209.209.9.214)
$KmsPort  = 1688
$AltHosts = @('kms.ztza.cz', 'KMSx.CLOUD-MEDIC.COM')  # 备选, 多数时候不可达, 仅作兜底
$Slmgr    = Join-Path $env:SystemRoot 'System32\slmgr.vbs'
# SKU -> GVLK 映射 (微软公开 GVLK 表的常用子集)
$Gvlks = [ordered]@{
    'ProfessionalN' = 'MH37W-N47XK-V7XM9-C7227-GCQG9'
    'Professional'  = 'W269N-WFGWX-YVC9B-4J6C9-T83GX'
    'EnterpriseN'   = 'DPHVX-J9WY2-V4XC8-8TT7B-P3V7F'
    'EnterpriseS'   = 'QPM6C-EN3P7-MQRVR-9K4C2-G83KB'  # LTS
    'Enterprise'    = 'NPPR9-FWDCX-D2C8J-H872K-2YT43'
    'Education'     = 'YNMGQ-8RYV3-4PGQ3-C8XTP-7CFBY'
    'HomeN'         = '3KHY7-WNT83-DGQKR-F7HPR-844BM'
    'Home'          = 'TX9XD-98N7V-6WMQ6-BX7FG-H8Q99'
    'CoreSingleLanguage' = 'NB4JJ-3W6RK-C8NK4-VGXX9-XVKWH'
    'CoreCountrySpecific' = 'NJ47X-DMX2K-MFMF9-HTMRD-Q8M3H'
}
$DoHwid   = $args -contains '--hwid'
$DoSched  = $args -contains '--schedule'
$DoVerify = $args -contains '--verify'

function Invoke-Slmgr([string]$Option) {
    cscript //nologo $Slmgr $Option 2>&1 | ForEach-Object { "$_" } | Write-Host
}
function Get-WindowsLicense {
    Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL" |
        Where-Object { $_.LicenseStatus -in 1,5 } | Select-Object -First 1
}
function Get-WindowsStatus { (Get-WindowsLicense).LicenseStatus }

$IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $IsAdmin) { Write-Warning '当前不是管理员会话, slmgr 可能失败; 请用"以管理员身份运行"重试。' }

if ($DoVerify) {
    Write-Host '== 当前状态 =='
    Invoke-Slmgr @('/dli'); Invoke-Slmgr @('/xpr')
    exit 0
}

Write-Host '== 当前状态 =='
Invoke-Slmgr @('/dli')

# 已授权且剩余续期 > 7 天则直接退出 (幂等, 日常运行不会重复激活)
$lic = Get-WindowsLicense
if ($lic -and $lic.LicenseStatus -eq 1 -and $lic.GracePeriodRemaining -gt 10080) {
    Write-Host ("已授权, 剩余 {0} 分钟, 无需操作" -f $lic.GracePeriodRemaining)
    if ($DoHwid -or $DoSched) { Write-Host '提示: 如需在此状态下执行 --hwid/--schedule, 请先注释掉这段提前退出。' }
    exit 0
}

# 按 SKU 选 GVLK (取许可证描述匹配; N 版/LTS 排在前面避免被短名误配)
$licDesc = (Get-WindowsLicense).Description
$sku = $null
foreach ($k in $Gvlks.Keys) {
    if ($licDesc -and $licDesc -match [regex]::Escape($k)) { $sku = $k; break }
}
$Gvlk = if ($sku) { $Gvlks[$sku] } else { $Gvlks['Professional'] }
Write-Host ("识别 SKU: {0}, 使用 GVLK: {1}" -f ($(if ($sku) { $sku } else { '未识别, 按 Professional' })), $Gvlk)

# 1) 装 GVLK (已是 GVLK 则无变化)
Write-Host '== 安装 GVLK =='
Invoke-Slmgr @('/ipk', $Gvlk)

# 2) 指向 KMS 主机并激活, 失败则换备选主机
$ok = $false
foreach ($h in (@("${KmsHost}:${KmsPort}") + $AltHosts)) {
    Write-Host "== 尝试 KMS 主机: $h =="
    Invoke-Slmgr @('/skms', $h)
    Invoke-Slmgr @('/ato')
    $st = Get-WindowsStatus
    if ($st -eq 1) { $ok = $true; Write-Host "激活成功 (主机 $h, LicenseStatus=1)"; break }
    Write-Host "LicenseStatus=$st, 换下一台主机"
}

# 3) 可选: HWID 数字许可证 (把 180 天续期升级为永久)
# 原理: KMS 激活成功的机器其硬件 ID 已上报微软激活服务器; 切回 Retail 通道后
#       /ipk 同版本 GVLK + /ato 会换回绑定硬件的数字许可证 (激活后永久有效)。
# 前提: 机器此前已成功激活过 (KMS 激活过即可); 否则报 0x803F7001, 无副作用, 自动回退。
if ($ok -and $DoHwid) {
    Write-Host '== 尝试 HWID 数字许可证 =='
    Invoke-Slmgr @('/ipk', $Gvlk)          # 切回 Retail 通道
    Invoke-Slmgr @('/ato')
    if ((Get-WindowsStatus) -eq 1) {
        Write-Host 'HWID 成功: 已切换为零售数字许可证 (永久有效, 同版本重装联网后自动激活)。'
    } else {
        Write-Warning 'HWID 失败 (常见 0x803F7001: 微软服务器不认这台机器的硬件 ID), 回退 KMS 通道。'
        Invoke-Slmgr @('/skms', "${KmsHost}:${KmsPort}")
        Invoke-Slmgr @('/ato')
        if ((Get-WindowsStatus) -ne 1) { Write-Warning '回退后仍未激活, 请重试。'; exit 1 }
        Write-Host '已回退到 KMS 通道。'
    }
}

# 4) 可选: 每日自动续期任务 (防止机器长期离线后水印回来)
if ($DoSched) {
    Write-Host '== 注册每日续期任务 =='
    $act = New-ScheduledTaskAction -Execute 'cscript.exe' -Argument "//nologo `"$Slmgr`" /ato"
    $trg = New-ScheduledTaskTrigger -Daily -At 12:00
    $set = New-ScheduledTaskSettingsSet -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 30) -StartWhenAvailable
    Register-ScheduledTask -TaskName 'WindowsKmsRenew' -Action $act -Trigger $trg -Settings $set `
        -User 'NT AUTHORITY\SYSTEM' -RunLevel Highest -Force | Out-Null
    Write-Host '已注册任务 WindowsKmsRenew (每天 12:00, 失败每 30 分钟重试 3 次)。'
}

# 5) 结果
Write-Host '== 最终状态 =='
Invoke-Slmgr @('/dli')
Invoke-Slmgr @('/xpr')
if (-not $ok) { Write-Warning '所有 KMS 主机都未激活成功, 请检查网络 (开机初期网络未就绪时先重试一次)' }
exit ($(if ($ok) { 0 } else { 1 }))
