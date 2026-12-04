# Security gates and exception process

## Blocking rules

| Gate | Blocking threshold | Rationale |
|------|--------------------|-----------|
| Gitleaks | any finding | A leaked secret is compromised from the moment it is pushed: it must be revoked, not only removed. |
| Semgrep | severity `ERROR` | `WARNING`/`INFO` findings are reported to the Security tab without blocking, so the gate stays strict without stopping work on noise. |
| pytest | any failure, coverage < 90% | Security fixes need regression tests. |
| Checkov | any failed check that has no documented skip | Misconfiguration is the most common cloud incident cause. |
| Trivy (fs and image) | `HIGH` or `CRITICAL` **with a fix available** (`--ignore-unfixed`) | Blocking on findings with no fix would block every build and push people to switch the gate off. Unfixed ones remain visible in the reports. |
| Cosign verify | signature or identity mismatch | Proves that the published image came from this workflow, on `main`. |
| Kyverno | a non-compliant pod is admitted | Policies are tested, not only installed. |
| OWASP ZAP | any rule marked `FAIL` in `.zap/rules.tsv` | Missing security headers, information leaks, error disclosure. |

## Accepted exceptions

Every exception is versioned, reviewed in a pull request and justified next to the code it affects.

| Where | Exception | Justification |
|-------|-----------|---------------|
| `k8s/deployment.yaml` | `CKV_K8S_43` (image digest) | CI side-loads the image into kind, so there is no registry digest. Production uses a digest verified by Kyverno. |
| `k8s/deployment.yaml` | `CKV_K8S_15` (pull policy Always) | Required for side-loaded images in kind. |
| `terraform/kms.tf` | `CKV_AWS_109/111/356` | Standard KMS key policy: in a key policy, `"*"` means this key only. |
| `terraform/reports_bucket.tf` | `CKV_AWS_18`, `CKV_AWS_144`, `CKV2_AWS_62` | Access logging, cross-region replication and event notifications are out of scope for a demo archive. Access logging is a planned improvement. |
| `.zap/rules.tsv` | `10035` (HSTS) set to `WARN` | TLS terminates at the ingress, not in the pod. |

### Adding a Trivy exception

```
# .trivyignore
CVE-2099-12345 exp:2027-03-01  # vulnerable function not reachable - owner: <name>
```

The `exp:` date makes the exception expire automatically: the gate blocks again after that date.

## Incident response for a leaked secret

1. **Revoke** the credential at its source immediately.
2. Rotate it and update the secret store.
3. Check the provider's access logs for use since the leak.
4. Rewrite the history only after the first three steps. Rewriting history does not "un-leak" a secret.
