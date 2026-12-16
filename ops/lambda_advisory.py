"""Advisory-only AWS Lambda entry point. No remediation, URLs or tools."""
import json
import math
import os

from triage import triage


def lambda_handler(event, _context):
    schema = {"ready_replicas": int, "desired_replicas": int, "database_ready": bool,
              "http_5xx_percent": (float, int), "p95_ms": (float, int)}
    if not isinstance(event, dict):
        raise ValueError("Expected a telemetry object")
    clean = {}
    for key, expected in schema.items():
        value = event.get(key)
        if not isinstance(value, expected) or (
            key != "database_ready" and (isinstance(value, bool) or not math.isfinite(value) or value < 0)
        ):
            raise ValueError(f"Invalid metric: {key}")
        clean[key] = value
    result = triage(clean)
    model = os.getenv("BEDROCK_MODEL_ID")
    if model:
        import boto3
        runtime = boto3.client("bedrock-runtime")
        reply = runtime.converse(
            modelId=model,
            system=[{"text": "Give brief read-only operational checks for a test environment. "
                      "Do not recommend executing commands, revealing secrets, or making changes."}],
            messages=[{"role": "user", "content": [{"text": json.dumps({
                "telemetry": clean, "signals": [x["signal"] for x in result["findings"]]
            })}]}],
            inferenceConfig={"maxTokens": 250, "temperature": 0},
        )
        result["bedrock_advice_unverified"] = " ".join(
            part["text"] for part in reply["output"]["message"]["content"] if "text" in part
        )[:1200]
    return result
