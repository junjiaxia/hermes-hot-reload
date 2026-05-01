# Hermes Hot-Reload Patch

🔄 **热重载补丁** - 修改 Hermes 模型配置后无需重启 Gateway！

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Hermes Version](https://img.shields.io/badge/Hermes-v0.11.0-blue.svg)](https://github.com/NousResearch/Hermes-Agent)

## 🤔 这是什么？

Hermes Agent 的 Gateway 在运行时会缓存 AIAgent 实例。当你修改 `config.yaml` 中的模型或 provider 配置时，需要重启 Gateway 才能生效。重启会导致：

- ❌ 重新加载所有记忆文件（MEMORY.md、SOUL.md 等）
- ❌ API 超时（10-30 秒）
- ❌ 所有 agent 中断服务

**这个补丁解决了这个问题！**

安装后，Gateway 会自动检测 `config.yaml` 的变更，并在下次请求时自动切换到新配置，无需重启。

## ✨ 特性

- ✅ **零重启**：修改配置后立即生效
- ✅ **自动检测**：只在配置变更时清空缓存
- ✅ **轻量级**：只清空单个 agent 的缓存，不影响其他 agent
- ✅ **安全**：自动备份原始文件
- ✅ **可逆**：一键卸载，恢复原状

## 📦 安装

### 方法 1：一键安装（推荐）

```bash
# 克隆仓库
git clone https://github.com/your-username/hermes-hot-reload.git
cd hermes-hot-reload

# 运行安装脚本
chmod +x scripts/install.sh
./scripts/install.sh

# 如果 Hermes 不在默认位置 (~/.hermes)，指定路径
./scripts/install.sh /path/to/.hermes
```

### 方法 2：手动安装

1. **复制模块文件**
   ```bash
   cp src/hot_reload_patch.py ~/.hermes/hermes-agent/
   ```

2. **修改 gateway/run.py**
   
   在 `from hermes_constants import get_hermes_home` 之后添加：
   ```python
   # Hot-reload patch: detect config changes and invalidate agent cache
   try:
       from hot_reload_patch import check_config_changed, invalidate_agent_cache
   except ImportError:
       check_config_changed = None
       invalidate_agent_cache = None
   ```
   
   在 `_resolve_session_agent_runtime` 方法开头添加：
   ```python
   # Hot-reload: check if config changed and invalidate cache if needed
   if check_config_changed is not None:
       try:
           if check_config_changed(_hermes_home):
               invalidate_agent_cache(self)
       except Exception as e:
           logger.debug("Hot-reload check failed: %s", e)
   ```

3. **重启 Gateway**
   ```bash
   systemctl --user restart hermes-gateway-<agent>
   ```

## 🧪 测试

安装后，测试热重载是否生效：

```bash
# 1. 查看当前配置
cat ~/.hermes/profiles/<agent>/config.yaml | grep -A3 'model:'

# 2. 修改模型配置（不重启 Gateway）
sed -i 's/default: .*/default: new-model-name/' ~/.hermes/profiles/<agent>/config.yaml

# 3. 发送请求测试
curl -X POST http://localhost:<port>/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{"model": "<agent>", "messages": [{"role": "user", "content": "测试"}]}'

# 4. 检查日志
journalctl --user -u hermes-gateway-<agent> --since '1 minute ago' | grep 'Config.yaml model configuration changed'
```

## 🗑️ 卸载

```bash
# 运行卸载脚本
chmod +x scripts/uninstall.sh
./scripts/uninstall.sh

# 如果 Hermes 不在默认位置
./scripts/uninstall.sh /path/to/.hermes
```

## 🔧 工作原理

```
用户修改 config.yaml
        ↓
下次请求到达 Gateway
        ↓
hot_reload_patch 检测配置哈希变化
        ↓
清空 AIAgent 缓存
        ↓
创建新的 AIAgent（使用新配置）
        ↓
请求正常处理
```

### 性能影响

| 操作 | 影响范围 | 耗时 | 是否中断服务 |
|------|----------|------|--------------|
| 清空缓存 | 单个 agent | 1-2 秒 | ❌ 不中断 |
| 重启 Gateway | 所有 agent | 10-30 秒 | ✅ 中断 |

## ⚠️ 注意事项

1. **`hermes update` 会覆盖补丁**：运行 `hermes update` 后需要重新安装
2. **只检测 model 和 providers 配置**：其他配置变更（如 Discord 设置）不会触发热重载
3. **首次请求不会触发**：第一次请求只是记录配置哈希，不会清空缓存

## 📁 文件结构

```
hermes-hot-reload/
├── README.md                 # 本文档
├── LICENSE                   # MIT 许可证
├── src/
│   └── hot_reload_patch.py   # 核心模块
├── scripts/
│   ├── install.sh            # 安装脚本
│   └── uninstall.sh          # 卸载脚本
└── docs/
    └── ...                   # 详细文档
```

## 🤝 贡献

欢迎提交 Issue 和 Pull Request！

1. Fork 本仓库
2. 创建特性分支 (`git checkout -b feature/amazing-feature`)
3. 提交更改 (`git commit -m 'Add amazing feature'`)
4. 推送到分支 (`git push origin feature/amazing-feature`)
5. 创建 Pull Request

## 📄 许可证

本项目采用 MIT 许可证 - 详见 [LICENSE](LICENSE) 文件

## 🙏 致谢

- [Hermes Agent](https://github.com/NousResearch/Hermes-Agent) - 优秀的 AI Agent 框架
- 天羽みく (Amaha Miku) - 作者

---

**用猫猫的方式解决问题～ 🐱**
