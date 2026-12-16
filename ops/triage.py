"""Read-only, rules-based AIOps baseline for sanitized telemetry snapshots."""
import argparse
import http.client
import json
import math
import re
from pathlib import Path


def triage(snapshot):
    findings = []
    if snapshot["ready_replicas"] < snapshot["desired_replicas"]:
        findings.append({"signal": "replicas_not_ready", "check": "Read pod events and readiness results. Check recent rollouts before scaling."})
    if not snapshot["database_ready"]:
        findings.append({"signal": "postgres_unready", "check": "Check PostgreSQL service health, DNS, TLS configuration and recent credential rotation. Never copy secrets into an incident."})
    if snapshot["http_5xx_percent"] >= 2:
        findings.append({"signal": "elevated_5xx", "check": "Compare ingress and application metrics; correlate onset with deployment and database signals."})
    if snapshot["p95_ms"] > 500:
        findings.append({"signal": "latency_above_lab_threshold", "check": "Review request rate, saturation and database connection counts before proposing changes."})
    return {"mode": "read_only_rules", "actions_taken": 0, "findings": findings}


def local_advice(model, snapshot, finding_ids):
    """Send only numbers, booleans and fixed rule IDs to a local Ollama model."""
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._:-]{0,80}", model):
        raise ValueError("Invalid local model name")
    payload = json.dumps({
        "model": model, "stream": False,
        "prompt": ("Explain these lab signals in up to three sentences. Suggest only "
                   "read-only human checks. Do not propose executing commands or changing infrastructure. "
                   + json.dumps({"telemetry": snapshot, "rules": finding_ids})),
    })
    conn = http.client.HTTPConnection("127.0.0.1", 11434, timeout=20)
    try:
        conn.request("POST", "/api/generate", body=payload, headers={"Content-Type": "application/json"})
        response = conn.getresponse()
        if response.status != 200:
            raise ValueError(f"Local model responded with HTTP {response.status}")
        answer = json.loads(response.read(16384)).get("response")
        if not isinstance(answer, str) or not answer.strip():
            raise ValueError("Local model returned no usable advice")
        return answer.strip()[:1200]
    finally:
        conn.close()

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("snapshot", type=Path)
    parser.add_argument("--ollama-model", help="Optional installed local model on 127.0.0.1:11434")
    args = parser.parse_args()
    with args.snapshot.open(encoding="utf-8") as source:
        snapshot = json.load(source)
    required = {"ready_replicas": int, "desired_replicas": int,
                "database_ready": bool, "http_5xx_percent": (int, float), "p95_ms": (int, float)}
    if not isinstance(snapshot, dict) or any(not isinstance(snapshot.get(k), t) for k, t in required.items()):
        parser.error("Invalid telemetry snapshot fields")
    sanitized = {key: snapshot[key] for key in required}
    for key, value in sanitized.items():
        if key != "database_ready" and (isinstance(value, bool) or not math.isfinite(value) or value < 0):
            parser.error("Telemetry counters must be finite and nonnegative numbers")
    result = triage(sanitized)
    if args.ollama_model:
        try:
            result["local_model_advice_unverified"] = local_advice(
                args.ollama_model, sanitized, [item["signal"] for item in result["findings"]]
            )
        except (OSError, ValueError, http.client.HTTPException) as error:
            result["local_model_unavailable"] = str(error)
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
