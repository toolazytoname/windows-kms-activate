# windows-kms-activate

Windows 10/11 免费激活工具：GVLK/KMS 一键激活、180 天自动续期修复、可选 HWID 永久激活。
全程 ¥0，不需要买密钥，5 分钟搞定，激活后**以后不用再管**。

## 原理（一句话）

Windows 批量通道（Volume/KMSCLIENT）自带各版本的公开 GVLK 密钥，只要连上一台 KMS 服务器
`slmgr /ato` 即可激活，有效期 180 天，期间系统每 7 天自动续期。**只要机器不连续离线超过
180 天，就永远不会掉回水印。**

## 快速使用

1. 以**管理员身份**打开 PowerShell（右键开始菜单 → "终端(管理员)"）。
2. 执行：

   ```powershell
   irm https://raw.githubusercontent.com/toolazytoname/windows-kms-activate/main/activate.ps1 | iex
   ```

   或者下载本仓库后运行：

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\activate.ps1
   ```

3. 看到"激活成功 / LicenseStatus=1"即可。右下角水印立即消失（个别情况重启 explorer 或注销一次）。

### 可选参数

| 参数 | 作用 | 什么时候用 |
|---|---|---|
| `--verify` | 只查看当前激活状态，不做修改 | 想检查时 |
| `--schedule` | 额外注册每天中午自动续期的计划任务 | 不放心系统自带续期时（保险） |
| `--hwid` | KMS 激活成功后再尝试切永久数字许可证 | 想搏一次"一劳永逸"时（失败自动回退，无副作用） |

### 自动续期修复（重要）

实测 Windows 11 存在一个缺陷：`\Microsoft\Windows\Subscription\LicenseAcquisition`
续期任务默认是 **Disabled** 的，导致"每 7 天自动续期"根本不跑——到期时间只靠首次激活
一次性撑 180 天。运行一次即可修复，之后**完全无需任何人工或定时任务**：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\renew-license-task.ps1
```

（该脚本幂等，已启用会自动跳过。）

## 关于"一劳永逸"

- **KMS 路线**（默认）：180 天有效期 + 修复后的 7 天自动续期 = 机器只要经常联网就永久有效。
  唯一失效场景是**连续离线超过 180 天**，届时重新跑一次 `activate.ps1` 即可。
- **HWID 路线**（`--hwid`）：把硬件 ID 上报微软服务器换取绑定硬件的永久数字许可证，重装同版本
  系统联网后自动激活。但它**不是所有机器都能成**——微软服务器可能不认你的硬件 ID
  （报 `0x803F7001`）。脚本会先 KMS 激活成功再尝试 HWID，失败自动回退 KMS，所以搏一把没有损失。
- 本方案是第三方/批量通道激活，微软不会把这台机器计为"零售正版"（设置里可能显示
  "Windows，使用批量激活激活"）。功能上与正版无差别。

## 支持版本

按 SKU 自动选 GVLK（微软公开表）：专业版/专业 N/企业版/企业 N/企业 LTS/教育版/家庭版/家庭 N/
家庭单语言/家庭特定国家版。其他版本请到微软官方 GVLK 表补充：
<https://learn.microsoft.com/zh-cn/windows-server/get-started/kmsclientkeys>

## 内置 KMS 主机

| 主机 | 状态 |
|---|---|
| `kms8.msguides.com:1688` | 主力，实测可达 |
| `kms.ztza.cz` | 备选兜底 |
| `KMSx.CLOUD-MEDIC.COM` | 备选兜底 |

都可自行替换为其他公共 KMS 服务器（脚本头部变量）。

## 已知注意事项

- 脚本必须存为 **UTF-8 with BOM**，否则 Windows PowerShell 5 按 GBK 读中文会语法报错。
- 查询状态请用 `cscript slmgr.vbs /dli` 或 `--verify`；`powershell -Command "slmgr ..."` 会吞输出。
- 开机初期网络未就绪时 `/ato` 可能失败（`0xC004F074`），重试一次即可。

## 来历

本工具从一次真实的 3090 主机激活排障中沉淀而来（含 HWID 失败回滚、`/rearm` 重启坑、
LicenseAcquisition 默认禁用缺陷等完整记录），见仓库所在工作区的 `ACTIVATION-NOTES.md`。
