# Waline CloudBase 迁移准备

本目录用于把博客的 Waline 后端从旧 CloudBase 环境迁移到另一个 CloudBase 环境。

## 已核实的现状

- 博客评论与阅读量都由 Waline 提供，当前地址配置在 `config/site.json` 的 `walineServer`。
- 当前旧服务地址为 `https://my-project-d1gtc6ovp0ea0089a.service.tcloudbase.com/waline`。
- Waline 的 CloudBase 存储适配器会使用三张文档数据库集合：`Comment`、`Counter`、`Users`。
- 云函数名为 `waline`，入口包使用 `@waline/cloudbase`。
- 迁移以“旧环境只读、先备份、新环境验证通过后再切换”为原则。验证完成前不要删除旧环境。

### 依赖版本锁定

CloudBase 专用包装层 `@waline/cloudbase 1.0.26` 使用 ThinkJS 3，而 `@waline/vercel 1.33.0` 起切换到 ThinkJS 4，两者直接组合会在启动时报 `think.config is not a function`。因此函数包将 `@waline/vercel` 锁定为最后一个 ThinkJS 3 版本 `1.32.3`。

在 `@waline/cloudbase` 官方适配 ThinkJS 4 之前，不要盲目升级 `@waline/vercel`。当前锁定组合已在本机完成入口加载与应用启动验证。

## 需要先确认的信息

1. 旧 CloudBase 环境 ID。
2. 新 CloudBase 环境 ID。
3. 新环境是否为“免费体验版”。该套餐可能限制 HTTP 访问服务或云函数部署；若 CLI 在发布步骤被套餐权限拒绝，应停止迁移，不要改动旧环境。

环境 ID 和密钥只保存在 `migration/.local/`；该目录已被 `.gitignore` 排除，不能提交。

## 1. 登录 CloudBase

在本机项目根目录执行：

```powershell
pnpm dlx --package=@cloudbase/cli@3.11.0 tcb login --flow device
```

按终端提示在浏览器中扫码或确认授权。登录后查看账号下的环境：

```powershell
pnpm dlx --package=@cloudbase/cli@3.11.0 tcb env list --all --json
```

## 2. 只读备份旧环境

```powershell
pwsh -File .\migration\waline-cloudbase\scripts\backup-old.ps1 `
  -OldEnvId '<旧环境ID>'
```

脚本只执行读取与导出，不改动旧环境。它会在 `migration/.local/backup-时间戳/` 下保存：

- `env-detail.json`：环境详情；
- `function-detail.json`：`waline` 云函数配置；
- `waline.env`：旧云函数环境变量（可能包含密钥）；
- `Comment.json`、`Counter.json`、`Users.json`：三张业务集合的 JSON 导出。

备份完成后先确认三个文件都存在且非空，再继续。旧环境先保持原样。

## 3. 部署新环境

最小值命令：

```powershell
pwsh -File .\migration\waline-cloudbase\scripts\deploy-new.ps1 `
  -NewEnvId '<新环境ID>'
```

如果旧函数有 SMTP、通知或其他 Waline 配置，可同时传入上一步导出的环境变量文件。脚本会复制非 CloudBase 运行时凭据，并强制写入新的环境 ID、域名和站点信息：

```powershell
pwsh -File .\migration\waline-cloudbase\scripts\deploy-new.ps1 `
  -NewEnvId '<新环境ID>' `
  -OldEnvFile '.\migration\.local\backup-时间戳\waline.env'
```

脚本固定使用：

- 运行时：`Nodejs20.19`
- 入口：`index.main`
- 路径：`/waline`
- 超时：30 秒
- `TCB_ENV`：新环境 ID
- `SECURE_DOMAINS`：`upxianyu.cn`、`upxianyu.github.io`、`<新环境ID>.service.tcloudbase.com`
- `SERVER_URL`：`https://<新环境ID>.service.tcloudbase.com/waline`

部署后的候选地址为：

```text
https://<新环境ID>.service.tcloudbase.com/waline
```

如果控制台分配了其他默认域名，以 `tcb function detail waline -e <新环境ID> --json` 的结果为准。

只生成私有配置、不调用云端进行预演：

```powershell
pwsh -File .\migration\waline-cloudbase\scripts\deploy-new.ps1 `
  -NewEnvId '<新环境ID>' `
  -PrepareOnly
```

## 4. 数据导入

备份文件的格式需要从真实导出中确认后再导入，避免错误转换 `_id`、日期或扩展 JSON 字段。导入时依次处理 `Comment`、`Counter`、`Users`，并保持原 `_id`，这样回复层级、阅读量与管理员账号才能延续。

导入完成的标准：

- 三张集合的文档数量与备份一致；
- 文章页能读取历史评论与阅读量；
- 旧管理员邮箱仍可登录；
- 新建一条测试评论后可正常显示和删除。

## 5. 切换博客

验证新环境后，把 `config/site.json` 的 `walineServer` 改为新地址，然后在本地构建：

```powershell
pnpm run build
pnpm start
```

打开文章页确认评论与阅读量请求均指向新域名。提交并推送后，GitHub Actions 会自动重新部署静态博客。

## 回滚

切换前旧环境保持不变。若线上验证异常，把 `config/site.json` 的 `walineServer` 恢复为原地址，重新构建并推送即可；无需先删除新环境。

## 文件说明

- `cloudbaserc.example.json`：不含真实 ID 和密钥的配置示例。
- `fn/waline/`：可独立部署的 Waline 云函数包。
- `scripts/backup-old.ps1`：读取并备份旧环境。
- `scripts/deploy-new.ps1`：生成本机私有配置并部署新函数。
