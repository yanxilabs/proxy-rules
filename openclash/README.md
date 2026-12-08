# OpenClash 一次性接入指南

本目录提供与 U60 Pro、Mac/iPhone Shadowrocket 完全一致的多端同步方案，只需在 OpenClash 路由器导入一次，之后在 `proxy-rules` 仓库更新并推送规则时，路由器会自动定时拉取最新规则。

## 前提条件
- OpenClash 内核为 **Mihomo（Clash.Meta）**。
- 旁路由系统已安装 `ruby`（OpenClash 官方脚本依赖，默认已带；如提示缺少，可执行 `opkg update && opkg install ruby ruby-yaml`）。

## 一次配置步骤
1. 登录办公室旁路由 LuCI，进入 **服务 -> OpenClash -> 覆写设置 -> 开发者选项**，勾选启用自定义覆写脚本。
2. 先把仓库里的脚本放到旁路由（SSH 登录旁路由执行一次即可，也可以先拉取到 `/etc/openclash/custom/openclash-override.rb`）：
   ```sh
   mkdir -p /etc/openclash/custom
   curl -fsSL https://raw.githubusercontent.com/yanxilabs/proxy-rules/main/openclash/openclash-override.rb -o /etc/openclash/custom/openclash-override.rb
   ```
   如果暂不能直连 `raw.githubusercontent.com`，先暂时切换现有节点或从本机 `scp` 复制过去。
3. 在 LuCI 的 **开发者选项** 脚本框中，在 `ruby_edit` 之前或 `#!/bin/sh` 主体里加入下面一行（保留脚本首尾原有框架，`"$1"` 为 OpenClash 传入的配置路径）：
   ```sh
   ruby -E UTF-8 /etc/openclash/custom/openclash-override.rb "$1" || exit 1
   ```
4. 保存并应用配置，手动触发一次 **更新配置 / 启动 OpenClash**。
5. 打开 OpenClash 控制面板（Yacd / MetaCubeXD），确认出现 **`默认代理`**（默认 `香港 · 自动`）、**`AI · 自动`**（新/日/美自动测速）、**`流媒体`**、**`Gemini`**、**`OpenAI`**、**`Claude`**、**`Dcard`**、**`台湾服务`** 策略组，且 `Rules -> Providers` 中已加载 6 个远端规则集：`custom-direct`、`custom-reject`、`custom-ai-gemini`、`dcard`、`taiwan`、`custom-proxy`。

## 后续同步机制
- 上述 5 个 `rule-providers` 已配置 `interval: 3600`（每小时自动检查一次更新），且启用了 `etag-support: true`。
- 以后只需在 Mac 上修改本仓库 `src/*.txt` 并运行 `./sync.sh`，办公室 OpenClash 会自动拉取生效，无需再进路由器改配置。
