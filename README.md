# proxy-rules

多端统一代理规则仓库（U60 Pro、办公室 OpenClash、第五端 OpenClash、Mac Shadowrocket、iPhone Shadowrocket）。

安全原则：本仓库仅存放纯规则与客户端配置模板，严禁包含任何订阅链接、token、密码、节点 IP 或私钥。

## 目录结构
- `src/`：唯一手工编辑入口（`direct.txt`、`reject.txt`、`ai-gemini.txt`、`taiwan.txt`、`proxy.txt`）。
- `clash/`：由 `build.py` 自动生成的 Clash / Mihomo `rule-providers` 文件。
- `shadowrocket/`：由 `build.py` 自动生成的 Shadowrocket `RULE-SET` 规则文件。
- `openclash/`：办公室旁路由 OpenClash 开发者覆写脚本（[openclash-override.rb](openclash/openclash-override.rb)）及接入说明（[README.md](openclash/README.md)）。
- `build.py`：规则编译与零敏感信息安全校验脚本。
- `sync.sh`：一键生成、推送 GitHub、更新 iCloud Shadowrocket 并热刷新在线 U60 Pro。

## 日常改规则流程
1. 编辑 `src/*.txt` 中的域名或网段规则。
2. 在仓库根目录执行：
   ```bash
   ./sync.sh "规则更新说明"
   ```
3. 自动同步到四端：
   - GitHub 远端规则更新后，U60 Pro 与办公室 OpenClash 会在 1 小时内自动刷新 `rule-providers`（若 U60 Pro 在线，`sync.sh` 会立刻触发热重载）。
   - Mac Shadowrocket 与 iPhone Shadowrocket 通过 iCloud Drive 自动同步配置变更，并在客户端更新远程规则列表时拉取新规则。
