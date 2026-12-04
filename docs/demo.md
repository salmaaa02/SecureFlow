# Demo: watch the gates block a release

Each scenario is a short-lived branch and pull request. **Never merge them.** Close the PR and delete the branch afterwards.

## 1. Secret in a commit → Gitleaks blocks

```bash
git checkout -b demo/leaked-secret
# Fake AWS-style key, generated on the fly so it is never written in this repo.
printf 'AWS_SECRET_ACCESS_KEY=%s\n' "$(head -c 30 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 40)" > config.env
git add config.env && git commit -m "demo: leaked secret" && git push -u origin demo/leaked-secret
```
Expected result: job **1 · Secrets detection** fails, and every later stage is skipped.

## 2. Timing-attack token comparison → Semgrep blocks

In `app/main.py`, replace `secrets.compare_digest(x_api_token, expected)` with `x_api_token == expected`.
Expected result: job **2 · SAST** fails with `secureflow-non-constant-time-token-compare`.

## 3. Insecure Kubernetes manifest → Checkov blocks

In `k8s/deployment.yaml`, set `allowPrivilegeEscalation: true`.
Expected result: job **4 · IaC** fails (`CKV_K8S_20`).

## 4. Vulnerable dependency → Trivy blocks

In `requirements.txt`, pin an old version with known HIGH CVEs, for example `jinja2==2.10`.
Expected result: job **5 · Dependency scan** fails.

## 5. Privileged pod → Kyverno rejects

Already automated: every run applies `k8s/tests/non-compliant-pod.yaml` and **expects** a rejection. The rejection message appears in the run summary.

## 6. Missing security header → ZAP blocks

In `app/main.py`, remove `"X-Frame-Options"` from `SECURITY_HEADERS`.
Expected result: job **7** fails with ZAP rule `10020`.
