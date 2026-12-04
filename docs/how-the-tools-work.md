# How each tool works

## Gitleaks: secrets detection
Gitleaks walks every commit (`fetch-depth: 0`) and matches the content of each diff against a set of regular expressions, one per secret type (AWS keys, GitHub tokens, private keys, and so on). Some rules add an **entropy** threshold: a random-looking string next to a keyword such as `api_key` is flagged even when it matches no known format. Matches can be allowlisted by path or regex (`.gitleaks.toml`).
*Limit:* a secret with no known format and low entropy can get through.

## Semgrep: static analysis (SAST)
Semgrep parses the source into a syntax tree and matches **code patterns**, not text: `$A == $B` matches any equality comparison, whatever the spacing or variable names. Rules can add `metavariable-regex` (here: the variable name contains `token`) and `pattern-not` exclusions. The public rulesets cover OWASP Top 10 classes such as injection, insecure deserialization and weak cryptography. The open-source engine analyses within a single file.
*Limit:* no cross-file data-flow analysis in the open-source engine, so false negatives are possible.

## Checkov: IaC scanning
Checkov parses Terraform (HCL), Kubernetes YAML, Dockerfiles and workflows into a resource graph. It then evaluates about a thousand policies against the attributes of each resource, for example "`aws_s3_bucket` has a matching `public_access_block` with all four flags set to true". Graph checks (`CKV2_*`) follow relationships between resources. Exceptions are inline comments with a justification.
*Limit:* static analysis only. It sees the declared configuration, not the deployed one (drift).

## Trivy: vulnerability scanning (SCA and image)
Trivy inventories packages: Debian packages from the dpkg database, and Python packages from `site-packages` metadata or `requirements.txt`. It then matches each name and version against its vulnerability database, built from NVD, the Debian security tracker and GitHub advisories. `--ignore-unfixed` hides CVEs with no patched version.
*Limit:* it finds known CVEs only, and cannot tell whether the vulnerable code is actually reachable.

## Syft: SBOM
Syft uses the same kind of package catalogers to list every component of the image, with its version, licence and PURL, in SPDX or CycloneDX format. When a new CVE is published, the SBOM answers "are we affected?" without rescanning everything.

## Cosign: signing (Sigstore, keyless)
1. The GitHub runner obtains an OIDC token that states "this workflow, this repository, this branch".
2. **Fulcio** exchanges that token for a short-lived X.509 certificate (about 10 minutes) that carries this identity.
3. Cosign signs the image **digest** with an ephemeral key and records the signature in **Rekor**, a public append-only transparency log.
4. `cosign verify` checks the signature, the certificate identity and issuer, and the Rekor inclusion proof.

There is no private key to store, rotate or leak.

## Kyverno: admission control
Kyverno registers as a **validating admission webhook**. The API server sends it every create or update request before storing it in etcd. Kyverno evaluates the policies (YAML patterns such as `=(privileged): "false"`, where `=()` means "if present") and answers allow or deny. Policies written for `Pod` are **auto-generated** for Deployments, StatefulSets, Jobs and other controllers. `verifyImages` rules check Cosign signatures at admission and replace tags with digests.

## OWASP ZAP: dynamic analysis (DAST)
The baseline scan **spiders** the running application and examines every response *passively*: headers, cookies, error messages and information leaks. It sends no attack payloads, so it is safe to run in CI. `rules.tsv` decides whether each alert is `FAIL`, `WARN` or `IGNORE`. A full or API scan adds active attacks such as injection.
