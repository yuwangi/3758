import os
import subprocess
from typing import Optional, List

from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field

from src.services.logging_config import setup_logging

log = setup_logging()

app = FastAPI(title="雷达目标关联后端", description="读取TXT，调用MATLAB/Octave进行三特征关联并写回TXT。", version="1.0.0")


class ProcessRequest(BaseModel):
    input_path: str = Field(..., description="输入TXT文件的绝对路径（容器内路径，例如 /data/input.txt）")
    output_path: str = Field(..., description="输出TXT文件的绝对路径（容器内路径，例如 /data/output.txt）")
    freq_tol: Optional[float] = Field(None, description="载频容差（同单位）")
    pw_tol: Optional[float] = Field(None, description="脉宽容差（同单位）")
    pri_tol: Optional[float] = Field(None, description="PRI容差（同单位）")


class ObservationOut(BaseModel):
    obs_index: int
    obs_time: str
    carrier_freq: float
    pulse_width: float
    pri: float
    longitude: float
    latitude: float
    altitude: float
    class_id: int


@app.get("/health", summary="健康检查")
def health():
    return {"status": "ok"}


@app.post("/process", summary="执行MATLAB关联")
def process(req: ProcessRequest):
    # 基础校验
    if not os.path.exists(req.input_path):
        raise HTTPException(400, f"输入文件不存在: {req.input_path}")

    # 组织 Octave 命令
    script_path = "/app/src/scripts/classify_targets.m"
    if not os.path.exists(script_path):
        raise HTTPException(500, "后端脚本缺失，请联系维护者。")

    # 将 None 转换为 NaN，便于脚本内判断
    def fmt(x):
        return "NaN" if x is None else str(x)

    in_path = req.input_path.replace("'", "''")
    out_path = req.output_path.replace("'", "''")
    octave_cmd = [
        "octave", "-qf", "--eval",
        f"addpath('/app/src/scripts'); try; classify_targets('{in_path}', '{out_path}', {fmt(req.freq_tol)}, {fmt(req.pw_tol)}, {fmt(req.pri_tol)}); catch err; disp(err.message); exit(1); end; exit(0);"
    ]

    log.info("开始执行 Octave 脚本")
    res = subprocess.run(octave_cmd, capture_output=True, text=True)
    if res.returncode != 0:
        log.error("Octave 执行失败: %s", res.stderr or res.stdout)
        raise HTTPException(500, "MATLAB/Octave 关联执行失败，详见容器日志。")
    log.info("Octave 执行完成")

    if not os.path.exists(req.output_path):
        raise HTTPException(500, f"未生成输出文件: {req.output_path}")

    return {"message": "处理完成", "output_path": req.output_path}


@app.get("/observations", response_model=List[ObservationOut], summary="查询处理结果（从文件读取）")
def list_observations(file_path: str = "/data/output.txt"):
    if not os.path.exists(file_path):
        return []
    
    results = []
    try:
        with open(file_path, "r", encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if not line:
                    continue
                parts = line.split()
                if len(parts) < 9:
                    continue
                try:
                    results.append(ObservationOut(
                        obs_index=int(float(parts[0])),
                        obs_time=str(parts[1]),
                        carrier_freq=float(parts[2]),
                        pulse_width=float(parts[3]),
                        pri=float(parts[4]),
                        longitude=float(parts[5]),
                        latitude=float(parts[6]),
                        altitude=float(parts[7]),
                        class_id=int(float(parts[8])),
                    ))
                except (ValueError, IndexError):
                    continue  # 跳过表头或格式不合法的行
        return results[-200:][::-1] # 返回最后200条并反转
    except Exception as e:
        log.exception("读取结果文件失败")
        raise HTTPException(500, f"读取结果文件失败: {e}")
