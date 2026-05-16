# 雷达目标关联后端（纯后端，Docker 启动）

## 🛠 技术栈
- Backend: FastAPI（日志规范、参数校验）
- MATLAB 代码运行：容器内使用 Octave 兼容执行 `.m` 脚本

## 🚀 启动指南（How to Run）
1. 确保已安装并启动 Docker Desktop。
2. 在项目根目录执行：`docker compose up --build`
3. 待 `lm3758-backend` 容器启动后即可使用。

## 🔗 服务地址（Services）
- 后端健康检查：`http://localhost:8207/health`
- 观测结果查询：`http://localhost:8207/observations`

## 📄 目录说明
- `backend/` 后端源码与 MATLAB 脚本
- `data/` 示例输入输出（容器挂载：`/data`）
- `prompt.md` 原始题目提示词（中文）

## 🔧 使用说明（核心功能）
- 关联处理脚本：`backend/src/scripts/classify_targets.m`
  - 输入：TXT（序号 时间 载频 脉宽 PRI 经度 纬度 高度）
  - 输出：同格式，最后一列追加“分类ID”
  - 容差：可传入（载频/脉宽/PRI），否则自动按特征范围的 10% 估计

## ✅ 验证步骤（Verification）
1. 准备输入：在 `data/sample_input.txt` 放置样例数据。
2. 触发处理：使用 `curl` 触发处理流程：
   ```bash
   curl -X POST http://localhost:8207/process \
     -H "Content-Type: application/json" \
     -d '{
       "input_path": "/data/sample_input.txt",
       "output_path": "/data/output.txt",
       "freq_tol": null,
       "pw_tol": null,
       "pri_tol": null
     }'
   ```
3. 查看结果：`data/output.txt` 将生成，并在最后一列追加分类ID。
4. API 查询：访问 `http://localhost:8207/observations`（默认读取 `/data/output.txt`）或执行：
   ```bash
   curl http://localhost:8207/observations
   ```

## 🔐 配置与安全
- 字符集统一为 `utf8`，确保中文处理正常。
- 容器挂载物理路径 `data/` 用于持久化结果文件。

