# SecureFlow — End-to-End DevSecOps Pipeline

[![SecureFlow DevSecOps Pipeline](https://github.com/<GITHUB_USER>/secureflow/actions/workflows/secureflow.yml/badge.svg)](https://github.com/<GITHUB_USER>/secureflow/actions/workflows/secureflow.yml)
![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)

SecureFlow is a CI/CD pipeline that builds security into every step from commit to deployment.
A small FastAPI service is the workload. The pipeline is the actual project: **seven automated security gates**, each one able to stop a release, from secret detection in the Git history to a dynamic scan of the application running in a Kubernetes cluster that enforces admission policies.

> **Principle:** nothing is published unless every gate passes. The image is pushed, signed and attested only after it has been scanned, and only from `main`.

---

## Pipeline architecture

```mermaid
flowchart LR
    A[git push / PR] --> S1[1 · Gitleaks<br/>secrets in full history]
    A --> S2[2 · Semgrep<br/>SAST + custom rules]
    A --> S3[3 · pytest<br/>coverage ≥ 90%]
    A --> S4[4 · Checkov + tf validate<br/>Terraform · K8s · Dockerfile · GHA]
    A --> S5[5 · Trivy fs<br/>vulnerable dependencies]
    S1 & S2 & S3 & S4 & S5 --> B[6 · Docker build]
    B --> T[Trivy image scan]
    T --> SB[Syft SBOM · SPDX]
    SB -->|main only| P[Push to GHCR]
    P --> C[Cosign keyless sign<br/>+ SBOM attestation]
    C --> V[cosign verify]
    SB --> K[7 · kind cluster]
    K --> KY[Kyverno policies enforced<br/>+ rejection test]
    KY --> D[Deploy API]
    D --> Z[OWASP ZAP baseline<br/>DAST]
```

## Security gates

| # | Gate | Tool | Blocks the pipeline when… | Report |
|---|------|------|---------------------------|--------|
| 1 | Secrets detection | **Gitleaks** | a secret is found anywhere in the Git history | SARIF artifact |
| 2 | Static analysis (SAST) | **Semgrep** (`p/python`, `p/owasp-top-ten`, `p/secrets` + [3 custom rules](.semgrep/secureflow-rules.yml)) | an `ERROR`-severity finding exists | SARIF → GitHub Security tab |
| 3 | Unit tests | **pytest** | a test fails or coverage drops below 90% | JUnit + coverage XML |
| 4 | IaC & configuration | **Checkov**, `terraform validate` | a Terraform, Kubernetes, Dockerfile or workflow check fails without a documented skip | SARIF → Security tab |
| 5 | Dependency scan (SCA) | **Trivy** `fs` | a HIGH/CRITICAL CVE with an available fix | JSON |
| 6 | Image scan · SBOM · signature | **Trivy** `image`, **Syft**, **Cosign** | a HIGH/CRITICAL fixable CVE in the image; signature verification fails | SARIF, SPDX SBOM |
| 7 | Admission control · DAST | **Kyverno**, **OWASP ZAP** | a non-compliant pod is admitted; the app fails to roll out; a ZAP `FAIL` rule triggers | ZAP HTML/JSON/MD |

Full blocking rules and the exception process are in [docs/security-gates.md](docs/security-gates.md).

## What is hardened, and where

| Layer | Controls | Files |
|-------|----------|-------|
| Application | constant-time token check, token read from a mounted file, input validation, security headers, no server banner, API docs off by default | [`app/main.py`](app/main.py) |
| Container | multi-stage build, non-root UID 10001, no pip in runtime, OS patches, healthcheck, read-only root FS compatible | [`Dockerfile`](Dockerfile) |
| Kubernetes | Pod Security Admission `restricted`, seccomp `RuntimeDefault`, all capabilities dropped, no privilege escalation, read-only root FS, resource limits, no service account token, default-deny NetworkPolicy | [`k8s/`](k8s/) |
| Admission policies | no privileged containers, no privilege escalation, non-root required, no `:latest`, limits + read-only root FS required, signature verification (production) | [`policies/`](policies/) |
| Cloud (AWS, Terraform) | KMS CMK with rotation, immutable ECR tags with scan on push, encrypted, versioned and private S3 bucket that refuses non-TLS requests, **GitHub OIDC federation** (no static AWS keys), least-privilege CI role restricted to `main` | [`terraform/`](terraform/) |
| Supply chain | pinned scanner versions, SBOM, keyless signing tied to this workflow's identity, SBOM attestation, Dependabot | [`.github/`](.github/) |

### Why the scanner versions are pinned
In March 2026, attackers rewrote most version tags of the `aquasecurity/trivy-action` GitHub Action to deliver credential-stealing code (CVE-2026-33634). A security scanner became the attack vector. SecureFlow therefore runs Trivy from a pinned image instead of a mutable action tag. The next step, listed in the roadmap, is to pin every action and image by digest.

## Repository layout

```
.
├── app/                    FastAPI service (the workload)
├── tests/                  pytest suite
├── Dockerfile              hardened multi-stage image
├── k8s/                    namespace, deployment, service, network policies
│   └── tests/              intentionally non-compliant pod (must be rejected)
├── policies/
│   ├── kyverno/            policies enforced in the CI cluster
│   └── kyverno-production/ image-signature verification for a real cluster
├── terraform/              AWS: KMS, ECR, S3 reports bucket, GitHub OIDC role
├── .semgrep/               custom SAST rules
├── .zap/rules.tsv          DAST pass/fail rules
├── .gitleaks.toml          secrets-scan config and allowlist
├── .trivyignore            accepted risks (with justification and expiry)
├── .github/workflows/      reference pipeline (GitHub Actions)
├── .gitlab-ci.yml          GitLab CI mirror of stages 1–6
├── scripts/local-scan.sh   run the gates locally before pushing
└── docs/
```

## Run it locally

```bash
make install        # dev dependencies
make test           # unit tests + coverage
make run            # API on http://localhost:8080 (docs at /docs)
make scan           # security gates in Docker: Gitleaks, Semgrep, Checkov, Trivy
make scan-image     # same, plus image build and scan
```

## See a gate block a release

See [docs/demo.md](docs/demo.md): it shows how to open a pull request containing a fake secret, a `==` token comparison, or a privileged pod, and watch the matching gate stop the pipeline.

## Results

Measured on the pipeline runs (update after each significant change):

| Metric | Value |
|--------|-------|
| Automated security gates | 7 |
| Security tools integrated | 8 (Gitleaks, Semgrep, Checkov, Trivy, Syft, Cosign, Kyverno, OWASP ZAP) |
| Custom Semgrep rules | 3 |
| Kyverno rules enforced at admission | 7 (4 policies) |
| Checkov checks passed (Terraform / K8s / Dockerfile) | 71 / 90 / 75, with 8 documented skips |
| Unit tests · coverage | 17 · ≥ 90% |
| SBOM components | _see the run summary_ |
| End-to-end pipeline duration | _see the Actions tab_ |

## Roadmap

- Pin every GitHub Action and container image by digest (`pinact`, Renovate)
- Migrate Kyverno `ClusterPolicy` resources to the CEL-based `ValidatingPolicy` API (Kyverno ≥ 1.17)
- Authenticated ZAP API scan from an OpenAPI definition
- Deploy to EKS with Argo CD and the production signature-verification policy
- Ship security reports to the Terraform-managed S3 bucket

## Documentation

- [Security gates & exception process](docs/security-gates.md)
- [How each tool works](docs/how-the-tools-work.md)
- [Demo scenarios](docs/demo.md)
- [Security policy](SECURITY.md)

## License

[MIT](LICENSE)
