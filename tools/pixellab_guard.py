"""
PixelLab API v2 budget tracker and safety guard for Project Snow.
Enforces:
  - Hard ban on `pixminimax` and `keep_first_frame=False`.
  - Hard ban on `baked_weapon=True` and weapon-holding body prompts.
  - Hard spend cap per stage and sprint (tracked in tools/pixellab_budget.json).
  - Secret hygiene: reads PIXELLAB_API_KEY from env or .env and never prints it.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, Optional

TOOLS_DIR = Path(__file__).resolve().parent
ROOT = TOOLS_DIR.parent
BUDGET_PATH = TOOLS_DIR / "pixellab_budget.json"
API_BASE = os.environ.get("PIXELLAB_API_BASE", "https://api.pixellab.ai/v2").rstrip("/")

FORBIDDEN_WEAPON_PATTERNS = (
    r"\bholding\s+(?:a\s+|an\s+|the\s+)?(?:sword|greatsword|longsword|axe|greataxe|spear|halberd|weapon|shield|dagger|bow|crossbow|staff|mace)\b",
    r"\bwith\s+(?:a\s+|an\s+|the\s+)?(?:sword|greatsword|longsword|axe|greataxe|spear|halberd|weapon|shield|dagger|bow|crossbow|staff|mace)\b",
)


def load_api_key() -> str:
    key = os.environ.get("PIXELLAB_API_KEY", "").strip()
    if key:
        return key
    env_file = ROOT / ".env"
    if env_file.exists():
        for raw_line in env_file.read_text(encoding="utf-8").splitlines():
            line = raw_line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            if k.strip() == "PIXELLAB_API_KEY":
                return v.strip().strip('"').strip("'")
    return ""


def _require_api_key() -> str:
    key = load_api_key()
    if not key:
        raise RuntimeError("PIXELLAB_API_KEY is not set in environment or .env")
    return key


def load_budget(path: Path = BUDGET_PATH) -> Dict[str, Any]:
    if not path.exists():
        raise FileNotFoundError(f"Budget file not found: {path}")
    return json.loads(path.read_text(encoding="utf-8"))


def save_budget(data: Dict[str, Any], path: Path = BUDGET_PATH) -> None:
    tmp_path = path.with_suffix(".json.tmp")
    tmp_path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    os.replace(tmp_path, path)


def _normalize_url(endpoint: str) -> str:
    if endpoint.startswith("http://") or endpoint.startswith("https://"):
        return endpoint
    return f"{API_BASE}/{endpoint.lstrip('/')}"


def api_get_json(endpoint: str, timeout: int = 30) -> Dict[str, Any]:
    key = _require_api_key()
    req = urllib.request.Request(
        _normalize_url(endpoint),
        headers={"Authorization": f"Bearer {key}"},
        method="GET",
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def api_get_bytes(endpoint: str, timeout: int = 90) -> bytes:
    key = _require_api_key()
    req = urllib.request.Request(
        _normalize_url(endpoint),
        headers={"Authorization": f"Bearer {key}"},
        method="GET",
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def fetch_balance() -> Dict[str, Any]:
    raw = api_get_json("/balance", timeout=30)
    sub = raw.get("subscription") or {}
    cred = raw.get("credits") or {}
    generations = sub.get("generations")
    total = sub.get("total")
    usd = cred.get("usd")
    return {
        "generations": float(generations) if generations is not None else None,
        "total": float(total) if total is not None else None,
        "usd": float(usd) if usd is not None else None,
        "plan": sub.get("plan"),
        "status": sub.get("status"),
    }


def _check_unarmed_text(text: str, field_name: str) -> None:
    low = text.lower()
    for pat in FORBIDDEN_WEAPON_PATTERNS:
        m = re.search(pat, low)
        if m:
            prefix = low[max(0, m.start() - 16):m.start()]
            if re.search(r"\b(no|without|not)\s+$", prefix):
                continue
            raise ValueError(
                f"Blocked weapon phrase in payload['{field_name}']: '{m.group(0)}' "
                "(hero/body sprites must be unarmed; set allow_weapon_icon=True only for standalone 32x32 weapons)."
            )


def validate_request(
    endpoint: str,
    payload: Dict[str, Any],
    estimated_cost: float,
    stage: str = "sprint",
    budget: Optional[Dict[str, Any]] = None,
    allow_weapon_icon: bool = False,
) -> None:
    ep_low = endpoint.lower()
    mode_low = str(payload.get("mode", "")).lower()

    if "pixminimax" in ep_low or mode_low == "pixminimax":
        raise ValueError("Blocked request: pixminimax is strictly forbidden in Project Snow pipeline.")

    if "keep_first_frame" in payload and payload.get("keep_first_frame") is False:
        raise ValueError("Blocked request: keep_first_frame=False is strictly forbidden.")

    if payload.get("baked_weapon") is True:
        raise ValueError("Blocked request: baked_weapon=True is strictly forbidden.")

    if not allow_weapon_icon:
        for field in ("description", "prompt", "action_description", "action"):
            val = payload.get(field)
            if isinstance(val, str) and val.strip():
                _check_unarmed_text(val, field)

    if estimated_cost < 0:
        raise ValueError(f"Invalid estimated_cost: {estimated_cost}")

    b = budget if budget is not None else load_budget()
    spent = float(b.get("spent_generations", 0.0))
    sprint_cap = float(b.get("sprint_hard_cap", 60.0))
    stage1_cap = float(b.get("stage1_hard_cap", 6.0))

    if spent + estimated_cost > sprint_cap + 1e-9:
        raise ValueError(
            f"Blocked request: projected spend {spent + estimated_cost:.2f} exceeds sprint_hard_cap ({sprint_cap:.2f})."
        )
    if stage == "stage1" and spent + estimated_cost > stage1_cap + 1e-9:
        raise ValueError(
            f"Blocked request: projected spend {spent + estimated_cost:.2f} exceeds stage1_hard_cap ({stage1_cap:.2f})."
        )


def poll_background_job(
    job_id: str,
    interval_sec: float = 6.0,
    timeout_sec: float = 300.0,
) -> Dict[str, Any]:
    deadline = time.monotonic() + timeout_sec
    attempt = 0
    while True:
        attempt += 1
        data = api_get_json(f"/background-jobs/{job_id}", timeout=30)
        status = str(data.get("status", "")).lower()
        last = data.get("last_response") if isinstance(data.get("last_response"), dict) else {}
        qpos = last.get("queue_position")
        eta = last.get("estimated_wait_seconds")
        extra = f" queue={qpos} eta={eta}s" if (qpos is not None or eta is not None) else ""
        print(f"[poll #{attempt}] job={job_id} status={status}{extra}", flush=True)
        if status == "completed":
            return data
        if status == "failed":
            raise RuntimeError(f"Background job {job_id} failed: {json.dumps(last, ensure_ascii=False)}")
        if time.monotonic() >= deadline:
            raise TimeoutError(f"Timed out waiting for background job {job_id} after {timeout_sec:.0f}s")
        time.sleep(interval_sec)


def guarded_post(
    endpoint: str,
    payload: Dict[str, Any],
    estimated_cost: float,
    label: str,
    stage: str = "sprint",
    allow_weapon_icon: bool = False,
    poll_job: bool = False,
    poll_interval: float = 6.0,
    poll_timeout: float = 300.0,
    timeout: int = 90,
) -> Dict[str, Any]:
    budget = load_budget()
    validate_request(
        endpoint=endpoint,
        payload=payload,
        estimated_cost=estimated_cost,
        stage=stage,
        budget=budget,
        allow_weapon_icon=allow_weapon_icon,
    )

    before_bal = fetch_balance()
    before_gen = before_bal.get("generations")
    if before_gen is None:
        raise RuntimeError("Could not read subscription.generations from /balance before POST.")

    key = _require_api_key()
    req = urllib.request.Request(
        _normalize_url(endpoint),
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Authorization": f"Bearer {key}",
            "Content-Type": "application/json",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            post_resp = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", errors="replace")
        raise RuntimeError(f"HTTP {exc.code} on POST {endpoint}: {body}") from exc

    job_id = post_resp.get("background_job_id")
    char_id = post_resp.get("character_id")
    job_result: Optional[Dict[str, Any]] = None
    if poll_job and job_id:
        job_result = poll_background_job(str(job_id), interval_sec=poll_interval, timeout_sec=poll_timeout)

    after_bal = fetch_balance()
    after_gen = after_bal.get("generations")
    if after_gen is None:
        after_gen = before_gen

    delta = round(float(before_gen) - float(after_gen), 4)
    spent_new = round(float(budget.get("spent_generations", 0.0)) + max(0.0, delta), 4)
    budget["spent_generations"] = spent_new
    budget["last_verified_generations"] = round(float(after_gen), 4)
    if char_id:
        budget["active_character_id"] = str(char_id)
    budget.setdefault("history", []).append({
        "timestamp_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "stage": stage,
        "label": label,
        "endpoint": endpoint,
        "estimated_cost": estimated_cost,
        "before_generations": round(float(before_gen), 4),
        "after_generations": round(float(after_gen), 4),
        "delta_generations": delta,
        "character_id": char_id,
        "background_job_id": job_id,
        "job_status": (job_result or {}).get("status", post_resp.get("status")),
    })
    save_budget(budget)

    return {
        "response": post_resp,
        "job": job_result,
        "balance_before": before_bal,
        "balance_after": after_bal,
        "delta_generations": delta,
    }


def _expect_blocked(name: str, fn) -> None:
    try:
        fn()
    except ValueError as exc:
        print(f"[PASS] {name}: blocked ({exc})")
        return
    raise AssertionError(f"[FAIL] {name}: expected ValueError but request was allowed!")


def run_self_test() -> int:
    fake_budget = {
        "spent_generations": 4.0,
        "sprint_hard_cap": 60.0,
        "stage1_hard_cap": 6.0,
    }
    _expect_blocked(
        "pixminimax endpoint",
        lambda: validate_request("/animate-pixminimax", {"action": "walk"}, 1.0, budget=fake_budget),
    )
    _expect_blocked(
        "pixminimax mode",
        lambda: validate_request("/characters/animations", {"mode": "pixminimax"}, 1.0, budget=fake_budget),
    )
    _expect_blocked(
        "keep_first_frame=False",
        lambda: validate_request("/characters/animations", {"keep_first_frame": False}, 1.0, budget=fake_budget),
    )
    _expect_blocked(
        "baked_weapon=True",
        lambda: validate_request("/create-character-v3", {"baked_weapon": True}, 2.0, budget=fake_budget),
    )
    _expect_blocked(
        "positive weapon phrase",
        lambda: validate_request("/create-character-v3", {"description": "knight holding sword"}, 2.0, budget=fake_budget),
    )
    _expect_blocked(
        "stage1 cap exceeded",
        lambda: validate_request("/create-character-v3", {"description": "unarmed knight"}, 3.0, stage="stage1", budget=fake_budget),
    )
    _expect_blocked(
        "sprint cap exceeded",
        lambda: validate_request("/characters/animations", {"description": "unarmed knight"}, 57.0, stage="sprint", budget=fake_budget),
    )
    # Positive valid case
    validate_request(
        "/create-character-v3",
        {"description": "semi-chibi knight, empty unarmed hands, without weapons"},
        2.0,
        stage="stage1",
        budget=fake_budget,
    )
    print("[PASS] valid unarmed stage1 request allowed (4.0 + 2.0 <= 6.0).")
    return 0


def main(argv: Optional[list[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="PixelLab budget tracker and safety guard.")
    parser.add_argument("--self-test", action="store_true", help="Run offline guard assertions (0 network calls).")
    parser.add_argument("--check-balance", action="store_true", help="Query GET /v2/balance (0 credits) and sync budget JSON.")
    args = parser.parse_args(argv)

    if args.self_test:
        return run_self_test()

    if args.check_balance:
        bal = fetch_balance()
        gens = bal.get("generations")
        total = bal.get("total")
        usd = bal.get("usd")
        budget = load_budget()
        if gens is not None:
            budget["last_verified_generations"] = round(float(gens), 4)
            save_budget(budget)
        print(
            f"[BALANCE] generations={gens:.2f}/{total:.0f} usd={usd} "
            f"plan={bal.get('plan')} status={bal.get('status')} "
            f"sprint_spent={budget.get('spent_generations', 0.0):.2f}/{budget.get('sprint_hard_cap', 60.0):.2f}"
        )
        return 0

    parser.print_help()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
