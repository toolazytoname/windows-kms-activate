# 修复 Windows 11 的一个缺陷: \Microsoft\Windows\Subscription\LicenseAcquisition
# 任务默认处于 Disabled (Settings.Enabled=False), 导致 KMS 激活后"每 7 天自动续期"
# 实际从不执行, 到期时间只靠首次激活一次性撑着 180 天。
# 用法: 管理员 PowerShell 运行  .\renew-license-task.ps1
# 效果: 把该任务及其子任务启用, 之后系统自己每天扫描、到期前自动续期, 无需任何人工干预。
$ErrorActionPreference = 'Stop'
$IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $IsAdmin) { Write-Error '请以管理员身份运行。' }

$path = '\Microsoft\Windows\Subscription\'
$tasks = Get-ScheduledTask -TaskPath $path
foreach ($t in $tasks) {
    if ($t.Settings.Enabled) {
        Write-Host ("已是启用状态, 跳过: " + $t.TaskName)
        continue
    }
    $xml = Export-ScheduledTask -TaskPath $path -TaskName $t.TaskName
    $xml = $xml -replace '<Enabled>false</Enabled>', '<Enabled>true</Enabled>'
    $xml = $xml -replace '<Enabled>0</Enabled>', '<Enabled>1</Enabled>'
    $xml | Set-Content -Path (Join-Path $env:SystemRoot "System32\Tasks\Microsoft\Windows\Subscription\$($t.TaskName)") -Encoding Unicode
    # 重新注册一次让任务计划服务加载新 XML (只写文件不刷新缓存会一直显示 Disabled)
    Unregister-ScheduledTask -TaskPath $path -TaskName $t.TaskName -Confirm:$false
    Register-ScheduledTask -TaskPath $path -TaskName $t.TaskName -Xml $xml -Force | Out-Null
    Write-Host ("已启用: " + $t.TaskName)
}

Write-Host '== 复核 =='
Get-ScheduledTask -TaskPath $path | ForEach-Object {
    Write-Host ("{0} : Enabled={1} State={2}" -f $_.TaskName, $_.Settings.Enabled, $_.State)
}
